//------------------------------------------------------------------------------
// std_perf.c - Hardened performance metrics C/DPI core for RTL simulation
//
// CONTRACT:
//   1. Dynamic metric registry (g_reg + O(1) FNV-1a hash table) scales cleanly
//      past 16k+ labelled {k=v} metrics with no fixed 4096 ceiling.
//   2. Histogram bucket arrays (hist_t.c) are lazily heap-allocated via calloc
//      on first sample only for K_HIST, K_SPAN, and K_GAUGE. K_RATE, K_BINS,
//      K_COUNTER, K_RATIO, and untouched children allocate 0 histogram bytes.
//   3. DPI open-array entrypoints (std_perf_span_batch, std_perf_hist_load)
//      validate n >= 0 and n <= svSize(..., 1) and index from svLow(..., 1).
//   4. K_SPAN JSON ("std_perf/1") and text reports scale outstanding by weight
//      (via span_open_now) and emit aborted counts ("aborted" / aborted=%llu).
//   5. Every malloc/calloc/realloc return value is checked; OOM unwinds cleanly
//      and records a diagnostic via dv_set_error without dereferencing NULL.
//------------------------------------------------------------------------------
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include "dv_dpi.h"

#define STD_MAGIC_PERF 0x53505246u /* SPRF */
#define STD_MAGIC_SNAP 0x53534e50u /* SSNP */

enum { K_HIST = 1, K_SPAN, K_RATE, K_GAUGE, K_BINS, K_COUNTER, K_RATIO };
static const char* kind_name[] = {"", "hist", "span", "rate", "gauge", "bins", "counter", "ratio"};
#define NAME_MAX_LEN 256

//------------------------------------------------------------------------------
// HDR-style log-linear histogram (lazy bucket allocation)
//------------------------------------------------------------------------------
typedef struct {
  int hb, hsub, hn;
  uint64_t* c;
  uint64_t n;
  int64_t min, max;
  double sum, sumsq;
} hist_t;

static int g_hist_bits = 7;

static inline int msb64(uint64_t v) { return 63 - __builtin_clzll(v); }

static inline int h_idx(const hist_t* h, int64_t sv) {
  uint64_t v = sv < 0 ? 0 : (uint64_t)sv;
  int shift;
  if (v < (1ull << h->hb)) return (int)v;
  shift = msb64(v) - (h->hb - 1);
  return (1 << h->hb) + (shift - 1) * h->hsub + (int)((v >> shift) - (uint64_t)h->hsub);
}

static void h_bounds(const hist_t* h, int i, double* lo, double* hi) {
  int shift, sub;
  if (i < (1 << h->hb)) {
    *lo = *hi = i;
    return;
  }
  i -= 1 << h->hb;
  shift = i / h->hsub + 1;
  sub = i % h->hsub + h->hsub;
  *lo = ldexp(sub, shift);
  *hi = ldexp(sub + 1, shift) - 1;
}

static void h_clear(hist_t* h) {
  if (h->c) memset(h->c, 0, (size_t)h->hn * sizeof *h->c);
  h->n = 0;
  h->sum = h->sumsq = 0;
  h->min = INT64_MAX;
  h->max = INT64_MIN;
}

static void h_init(hist_t* h, int bits) {
  if (bits < 1) bits = 1;
  if (bits > 16) bits = 16;
  free(h->c);
  h->c = NULL;
  h->hb = bits;
  h->hsub = 1 << (bits - 1);
  h->hn = (1 << bits) + (64 - bits) * h->hsub;
  h_clear(h);
}

static int h_ensure(hist_t* h) {
  if (h->c) return 0;
  if (h->hn <= 0) h_init(h, g_hist_bits);
  h->c = (uint64_t*)calloc((size_t)h->hn, sizeof *h->c);
  if (!h->c) {
    dv_set_error("std_perf: out of memory allocating %d histogram buckets", h->hn);
    return -1;
  }
  return 0;
}

static inline int h_rec(hist_t* h, int64_t v, uint64_t w) {
  if (!w) return 0;
  if (!h->c && h_ensure(h)) return -1;
  if (v < 0) v = 0;
  h->c[h_idx(h, v)] += w;
  h->n += w;
  if (v < h->min) h->min = v;
  if (v > h->max) h->max = v;
  h->sum += (double)v * (double)w;
  h->sumsq += (double)v * (double)v * (double)w;
  return 0;
}

static double h_pct(const hist_t* h, double p) {
  uint64_t target, acc = 0;
  int i;
  double lo, hi, v;
  if (!h->n || !h->c) return 0;
  if (p <= 0) return (double)h->min;
  if (p >= 100) return (double)h->max;
  {
    double r = p / 100.0 * (double)h->n;
    target = (uint64_t)ceil(r);
    if (target > 1 && (double)(target - 1) >= r * (1 - 1e-12)) target--;
  }
  if (target < 1) target = 1;
  for (i = 0; i < h->hn - 1; i++) {
    acc += h->c[i];
    if (acc >= target) break;
  }
  h_bounds(h, i, &lo, &hi);
  v = lo == hi ? lo : floor((lo + hi) / 2);
  if (v < (double)h->min) v = (double)h->min;
  if (v > (double)h->max) v = (double)h->max;
  return v;
}

static double h_mean(const hist_t* h) { return h->n ? h->sum / (double)h->n : 0; }

static double h_std(const hist_t* h) {
  double m = h_mean(h), var;
  if (h->n < 2) return 0;
  var = h->sumsq / (double)h->n - m * m;
  return var > 0 ? sqrt(var) : 0;
}

//------------------------------------------------------------------------------
// Metric objects & dynamic registry
//------------------------------------------------------------------------------
typedef struct node {
  int64_t t;
  uint64_t seq;
  uint32_t roi;
  struct node* next;
} node_t;

typedef struct key_ent {
  int64_t key;
  node_t *head, *tail;
  struct key_ent* next;
} key_ent_t;

typedef struct perf {
  dv_hdr_t hdr;
  int kind;
  char name[NAME_MAX_LEN];
  int enabled;
  hist_t h;
  // span
  key_ent_t** tab;
  int tab_n, nkeys;
  node_t* free_nodes;
  key_ent_t* free_ents;
  int tr_gen, tr_ok;
  int64_t outstanding, out_max, last_t, first_t, off_t;
  double out_area;
  uint64_t seq, max_done_seq, reorders, unmatched, begins, ends, aborted;
  uint32_t gen;
  int64_t weight;
  int out_exact;
  // rate
  int64_t win, cur_w;
  double cur, total, peak, minw, frac_win;
  uint64_t nwin;
  double* series;
  int series_n, series_cap, keep_series;
  // gauge
  int64_t level;
  int have_level;
  // bins
  int nbins;
  char** bin_names;
  uint64_t* bin_cnt;
  // rate capacity
  double peak_cap;
  // ratio
  char* r_num;
  char* r_num_stat;
  char* r_den;
  char* r_den_stat;
  // labels
  struct perf* parent;
  struct perf** kids;
  int nkids, kids_cap, kid_id, overflowed;
} perf_t;

static perf_t** g_reg;
static int g_nreg, g_reg_cap;
static int* g_htab;
static int g_htab_cap;
static int g_roi = 1;

static void tr_counter(const perf_t* p, int64_t t, double v);
static void tr_span(const perf_t* p, char ph, int64_t t, uint64_t id, int64_t key);

static uint64_t str_hash(const char* s) {
  uint64_t h = 14695981039346656037ull;
  const unsigned char* u = (const unsigned char*)s;
  while (*u) {
    h ^= (uint64_t)(*u++);
    h *= 1099511628211ull;
  }
  return h;
}

static void htab_insert_raw(int* tab, int cap, const char* name, int idx) {
  int mask = cap - 1;
  int slot = (int)(str_hash(name) & (uint64_t)mask);
  while (tab[slot] != 0) slot = (slot + 1) & mask;
  tab[slot] = idx + 1;
}

static int htab_rehash(int new_cap) {
  int* nt = (int*)calloc((size_t)new_cap, sizeof *nt);
  int i;
  if (!nt) {
    dv_set_error("std_perf: out of memory growing registry hash table");
    return -1;
  }
  for (i = 0; i < g_nreg; i++) htab_insert_raw(nt, new_cap, g_reg[i]->name, i);
  free(g_htab);
  g_htab = nt;
  g_htab_cap = new_cap;
  return 0;
}

static perf_t* find_exact(const char* name) {
  int mask, slot;
  if (!name || !g_htab || !g_nreg) return NULL;
  mask = g_htab_cap - 1;
  slot = (int)(str_hash(name) & (uint64_t)mask);
  while (g_htab[slot] != 0) {
    int idx = g_htab[slot] - 1;
    if (idx >= 0 && idx < g_nreg && !strcmp(g_reg[idx]->name, name)) return g_reg[idx];
    slot = (slot + 1) & mask;
  }
  return NULL;
}

static void reg_pop_last(perf_t* p) {
  if (g_nreg > 0 && g_reg[g_nreg - 1] == p) {
    g_nreg--;
    if (g_htab_cap > 0) (void)htab_rehash(g_htab_cap);
  }
}

static perf_t* p_new(const char* name, int kind) {
  perf_t* p;
  if (!name || !*name) {
    dv_set_error("std_perf: empty metric name");
    return NULL;
  }
  if (strlen(name) >= NAME_MAX_LEN) {
    dv_set_error("std_perf: metric name '%s' exceeds %d bytes", name, NAME_MAX_LEN - 1);
    return NULL;
  }
  if (find_exact(name)) {
    dv_set_error("std_perf: duplicate metric name '%s'", name);
    return NULL;
  }
  if (g_nreg == g_reg_cap) {
    int nc = g_reg_cap ? 2 * g_reg_cap : 256;
    perf_t** nr = (perf_t**)realloc(g_reg, (size_t)nc * sizeof *nr);
    if (!nr) {
      dv_set_error("std_perf: out of memory growing metric registry");
      return NULL;
    }
    g_reg = nr;
    g_reg_cap = nc;
  }
  if ((g_nreg + 1) * 2 > g_htab_cap) {
    int nhc = g_htab_cap ? 2 * g_htab_cap : 512;
    if (htab_rehash(nhc)) return NULL;
  }
  p = (perf_t*)calloc(1, sizeof *p);
  if (!p) {
    dv_set_error("std_perf: out of memory");
    return NULL;
  }
  p->hdr.magic = STD_MAGIC_PERF;
  p->kind = kind;
  p->gen = 1;
  p->enabled = 1;
  p->first_t = -1;
  p->cur_w = -1;
  p->weight = 1;
  snprintf(p->name, sizeof p->name, "%s", name);
  if (kind == K_HIST || kind == K_SPAN || kind == K_GAUGE) {
    h_init(&p->h, g_hist_bits);
  }
  g_reg[g_nreg] = p;
  htab_insert_raw(g_htab, g_htab_cap, p->name, g_nreg);
  g_nreg++;
  return p;
}

static perf_t* p_get(void* h, int kind, const char* fn) {
  perf_t* p = (perf_t*)h;
  if (p && p->hdr.magic == STD_MAGIC_PERF && (!kind || p->kind == kind)) return p;
  p = (perf_t*)dv_check_handle(h, STD_MAGIC_PERF, fn);
  if (p && kind && p->kind != kind) {
    dv_set_error("%s: '%s' is a %s, not a %s", fn, p->name, kind_name[p->kind], kind_name[kind]);
    return NULL;
  }
  return p;
}

static inline int on(const perf_t* p) { return g_roi && p->enabled; }

// Enable or disable the global region-of-interest gate.
DV_API void std_perf_roi(int enable) { g_roi = enable != 0; }

// Return 1 if the global region-of-interest gate is currently active, else 0.
DV_API int std_perf_roi_on(void) { return g_roi; }

// Return the total number of registered metrics (parents and labelled children).
DV_API int std_perf_count(void) { return g_nreg; }

// Enable or disable recording on an individual metric handle.
DV_API int std_perf_enable(void* h, int en) {
  perf_t* p = p_get(h, 0, "std_perf_enable");
  if (!p) return DV_ERR_HANDLE;
  p->enabled = en != 0;
  return DV_OK;
}

static int lbl_canon(const char* in, char* out, size_t cap, const char* who);

// Look up a metric handle by name (canonicalizing any {k=v} label set).
DV_API void* std_perf_find(const char* name) {
  perf_t* p;
  const char* b;
  size_t n;
  if (!name) {
    dv_set_error("std_perf_find: NULL metric name");
    return NULL;
  }
  p = find_exact(name);
  b = strchr(name, '{');
  n = strlen(name);
  if (!p && b && b > name && n > 2 && name[n - 1] == '}' && n < NAME_MAX_LEN) {
    char base[NAME_MAX_LEN], lbl[NAME_MAX_LEN], canon[NAME_MAX_LEN], full[2 * NAME_MAX_LEN + 2];
    memcpy(base, name, (size_t)(b - name));
    base[b - name] = 0;
    memcpy(lbl, b + 1, n - (size_t)(b - name) - 2);
    lbl[n - (size_t)(b - name) - 2] = 0;
    if (lbl_canon(lbl, canon, sizeof canon, "std_perf_find") == DV_OK) {
      snprintf(full, sizeof full, "%s{%s}", base, canon);
      p = find_exact(full);
    }
  }
  if (!p) dv_set_error("std_perf_find: no metric '%s'", name);
  return p;
}

// Return the full registered name of a metric handle ("" for an invalid handle).
DV_API const char* std_perf_name(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_name");
  return dv_ret_str(p ? p->name : "");
}

//------------------------------------------------------------------------------
// Histogram API
//------------------------------------------------------------------------------
// Create and register a new HDR-style log-linear histogram metric.
DV_API void* std_perf_hist_new(const char* name) { return p_new(name, K_HIST); }

// Set default precision bits (1..16, default 7) for subsequently created histograms.
DV_API void std_perf_set_hist_bits(int bits) { g_hist_bits = bits < 1 ? 1 : bits > 16 ? 16 : bits; }

// Override precision bits (1..16) for a specific metric's histogram and clear it.
DV_API int std_perf_hist_bits(void* h, int bits) {
  perf_t* p = p_get(h, 0, "std_perf_hist_bits");
  if (!p) return DV_ERR_HANDLE;
  h_init(&p->h, bits);
  return DV_OK;
}

// Record one sample value v into a histogram metric (hot path).
DV_API void std_perf_hist_rec(void* h, int64_t v) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_HIST || !on(p)) return;
  (void)h_rec(&p->h, v, 1);
  if (p->parent) std_perf_hist_rec(p->parent, v);
}

// Record sample value v with multiplicity n into a histogram metric.
DV_API void std_perf_hist_rec_n(void* h, int64_t v, int64_t n) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_HIST || !on(p) || n <= 0) return;
  (void)h_rec(&p->h, v, (uint64_t)n);
  if (p->parent) std_perf_hist_rec_n(p->parent, v, n);
}

// Merge histogram state from src into dst (both must have matching precision bits).
DV_API int std_perf_hist_merge(void* dst, void* src) {
  perf_t *d = p_get(dst, 0, "std_perf_hist_merge"), *s;
  int i;
  if (!d) return DV_ERR_HANDLE;
  s = p_get(src, 0, "std_perf_hist_merge");
  if (!s) return DV_ERR_HANDLE;
  if (d->h.hb != s->h.hb) {
    dv_set_error("std_perf_hist_merge: '%s' and '%s' have different precision", d->name, s->name);
    return DV_ERR_ARG;
  }
  if (!s->h.n || !s->h.c) return DV_OK;
  if (h_ensure(&d->h)) return DV_ERR_NOMEM;
  for (i = 0; i < d->h.hn; i++) d->h.c[i] += s->h.c[i];
  d->h.n += s->h.n;
  d->h.sum += s->h.sum;
  d->h.sumsq += s->h.sumsq;
  if (s->h.min < d->h.min) d->h.min = s->h.min;
  if (s->h.max > d->h.max) d->h.max = s->h.max;
  return DV_OK;
}

//------------------------------------------------------------------------------
// Span API
//------------------------------------------------------------------------------
static key_ent_t* span_ent(perf_t* p, int64_t key, int create) {
  uint64_t hv = (uint64_t)key * 0x9e3779b97f4a7c15ull;
  int b;
  key_ent_t* e;
  if (!p->tab) {
    if (!create) return NULL;
    p->tab_n = 256;
    p->tab = (key_ent_t**)calloc((size_t)p->tab_n, sizeof *p->tab);
    if (!p->tab) {
      p->tab_n = 0;
      dv_set_error("std_perf: out of memory allocating span key table");
      return NULL;
    }
  }
  b = (int)(hv >> 32) & (p->tab_n - 1);
  for (e = p->tab[b]; e; e = e->next)
    if (e->key == key) return e;
  if (!create) return NULL;
  if (p->nkeys >= 2 * p->tab_n) {
    int i, nn = p->tab_n * 4;
    key_ent_t** nt = (key_ent_t**)calloc((size_t)nn, sizeof *nt);
    if (!nt) {
      dv_set_error("std_perf: out of memory growing span key table");
      return NULL;
    }
    for (i = 0; i < p->tab_n; i++) {
      key_ent_t* x = p->tab[i];
      while (x) {
        key_ent_t* nx = x->next;
        int nb = (int)(((uint64_t)x->key * 0x9e3779b97f4a7c15ull) >> 32) & (nn - 1);
        x->next = nt[nb];
        nt[nb] = x;
        x = nx;
      }
    }
    free(p->tab);
    p->tab = nt;
    p->tab_n = nn;
    b = (int)(hv >> 32) & (nn - 1);
  }
  if ((e = p->free_ents)) {
    p->free_ents = e->next;
    e->head = e->tail = NULL;
  } else if (!(e = (key_ent_t*)calloc(1, sizeof *e))) {
    dv_set_error("std_perf: out of memory allocating span key entry");
    return NULL;
  }
  e->key = key;
  e->next = p->tab[b];
  p->tab[b] = e;
  p->nkeys++;
  return e;
}

static void span_drop_ent(perf_t* p, key_ent_t* e) {
  int b = (int)(((uint64_t)e->key * 0x9e3779b97f4a7c15ull) >> 32) & (p->tab_n - 1);
  key_ent_t** pp = &p->tab[b];
  while (*pp && *pp != e) pp = &(*pp)->next;
  if (*pp) *pp = e->next;
  e->next = p->free_ents;
  p->free_ents = e;
  p->nkeys--;
}

static inline void span_area(perf_t* p, int64_t t) {
  if (!on(p)) {
    if (p->first_t >= 0 && t > p->last_t) p->off_t += t - p->last_t;
    p->last_t = t;
    return;
  }
  if (p->first_t < 0) p->first_t = p->last_t = t;
  if (t > p->last_t) {
    p->out_area += (double)p->outstanding * (double)p->weight * (double)(t - p->last_t);
    p->last_t = t;
  }
}

static inline int64_t span_open_now(const perf_t* p) {
  return p->out_exact ? p->outstanding : p->outstanding * p->weight;
}

// Create and register a new span metric for keyed begin/end latency tracking.
DV_API void* std_perf_span_new(const char* name) { return p_new(name, K_SPAN); }

static int span_begin_one(void* h, int64_t key, int64_t t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_begin");
  key_ent_t* e;
  node_t* n;
  if (!p) return DV_ERR_HANDLE;
  span_area(p, t);
  e = span_ent(p, key, 1);
  if (!e) return DV_ERR_NOMEM;
  if (p->free_nodes) {
    n = p->free_nodes;
    p->free_nodes = n->next;
  } else if (!(n = (node_t*)malloc(sizeof *n))) {
    if (!e->head) span_drop_ent(p, e);
    dv_set_error("std_perf: out of memory allocating span node");
    return DV_ERR_NOMEM;
  }
  n->t = t;
  n->seq = ++p->seq;
  n->roi = on(p) ? p->gen : 0;
  n->next = NULL;
  if (e->tail) e->tail->next = n;
  else e->head = n;
  e->tail = n;
  p->outstanding++;
  if (n->roi && p->outstanding * p->weight > p->out_max) p->out_max = p->outstanding * p->weight;
  if (n->roi) p->begins += (uint64_t)p->weight;
  tr_span(p, 'b', t, n->seq, key);
  return DV_OK;
}

static int64_t span_end_one(void* h, int64_t key, int64_t t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_end");
  key_ent_t* e;
  node_t* n;
  int64_t lat;
  if (!p) return -1;
  span_area(p, t);
  e = span_ent(p, key, 0);
  if (!e || !e->head) {
    if (on(p)) p->unmatched++;
    dv_set_error("std_perf_span_end: '%s' has no open span for key %lld", p->name, (long long)key);
    return -1;
  }
  n = e->head;
  e->head = n->next;
  if (!e->head) {
    e->tail = NULL;
    span_drop_ent(p, e);
  }
  p->outstanding--;
  lat = t - n->t;
  if (n->roi == p->gen && on(p)) {
    if (h_rec(&p->h, lat, (uint64_t)p->weight) == 0) {
      p->ends += (uint64_t)p->weight;
      if (n->seq < p->max_done_seq) p->reorders++;
    }
  }
  if (n->seq > p->max_done_seq) p->max_done_seq = n->seq;
  tr_span(p, 'e', t, n->seq, key);
  n->next = p->free_nodes;
  p->free_nodes = n;
  return lat;
}

static inline int64_t parent_key(const perf_t* p, int64_t key) {
  return (int64_t)((uint64_t)key + (uint64_t)p->kid_id * 0x9E3779B97F4A7C15ull);
}

// Open a span for key at tick t (propagating to any parent metric).
DV_API int std_perf_span_begin(void* h, int64_t key, int64_t t) {
  int rc = span_begin_one(h, key, t);
  perf_t* p = (perf_t*)h;
  if (rc == DV_OK && p->parent) (void)std_perf_span_begin(p->parent, parent_key(p, key), t);
  return rc;
}

// Close the oldest open span for key at tick t and return its latency (-1 if unmatched).
DV_API int64_t std_perf_span_end(void* h, int64_t key, int64_t t) {
  int64_t lat = span_end_one(h, key, t);
  perf_t* p = (perf_t*)h;
  if (p && p->hdr.magic == STD_MAGIC_PERF && p->parent) (void)std_perf_span_end(p->parent, parent_key(p, key), t);
  return lat;
}

// Cancel the oldest open span for key at tick t without recording latency; increments aborted.
DV_API int std_perf_span_cancel(void* h, int64_t key, int64_t t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_cancel");
  key_ent_t* e;
  node_t* n;
  if (!p) return -1;
  span_area(p, t);
  e = span_ent(p, key, 0);
  if (!e || !e->head) return -1;
  n = e->head;
  e->head = n->next;
  if (!e->head) {
    e->tail = NULL;
    span_drop_ent(p, e);
  }
  p->outstanding--;
  if (on(p)) p->aborted += (uint64_t)p->weight;
  n->next = p->free_nodes;
  p->free_nodes = n;
  if (p->parent) (void)std_perf_span_cancel(p->parent, parent_key(p, key), t);
  return 0;
}

// Return the number of currently open spans across all keys (scaled by weight).
DV_API int64_t std_perf_span_outstanding(void* h) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_outstanding");
  return p ? span_open_now(p) : -1;
}

// Return the number of currently open spans for one specific key.
DV_API int64_t std_perf_span_open_for(void* h, int64_t key) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_open_for");
  key_ent_t* e;
  node_t* n;
  int64_t c = 0;
  if (!p) return -1;
  e = span_ent(p, key, 0);
  for (n = e ? e->head : NULL; n; n = n->next) c++;
  return c;
}

// Return the age in ticks of the oldest open span at tick t, or -1 when none are open.
DV_API int64_t std_perf_span_oldest_age(void* h, int64_t t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_oldest_age");
  int i;
  int64_t oldest = INT64_MAX;
  if (!p || !p->tab) return -1;
  for (i = 0; i < p->tab_n; i++) {
    key_ent_t* e;
    for (e = p->tab[i]; e; e = e->next)
      if (e->head && e->head->t < oldest) oldest = e->head->t;
  }
  return oldest == INT64_MAX ? -1 : t - oldest;
}

// Set the sampling weight (>= 1) applied to span counts, throughput, and outstanding depth.
DV_API int std_perf_span_weight(void* h, int64_t n) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_weight");
  if (!p) return DV_ERR_HANDLE;
  p->weight = n < 1 ? 1 : n;
  return DV_OK;
}

// Abort every open span at tick t (e.g. during warm reset), counting each in aborted.
DV_API int64_t std_perf_span_abort_all(void* h, int64_t t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_abort_all");
  int i;
  int64_t n = 0;
  if (!p || !p->tab) return 0;
  span_area(p, t);
  for (i = 0; i < p->tab_n; i++) {
    key_ent_t* e = p->tab[i];
    while (e) {
      key_ent_t* ne = e->next;
      while (e->head) {
        node_t* x = e->head;
        if (p->parent) (void)std_perf_span_cancel(p->parent, parent_key(p, e->key), t);
        e->head = x->next;
        x->next = p->free_nodes;
        p->free_nodes = x;
        n++;
      }
      e->next = p->free_ents;
      p->free_ents = e;
      e = ne;
    }
    p->tab[i] = NULL;
  }
  p->nkeys = 0;
  p->outstanding = 0;
  if (on(p)) p->aborted += (uint64_t)(n * p->weight);
  return n;
}

// Apply n batched span begin/end operations (op 1 = begin, 0 = end) with DPI bounds validation.
DV_API int std_perf_span_batch(void* h, const svOpenArrayHandle ops, const svOpenArrayHandle keys,
                               const svOpenArrayHandle ts, int n) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_batch");
  int i, lo_ops, lo_keys, lo_ts, sz_ops, sz_keys, sz_ts;
  if (!p) return DV_ERR_HANDLE;
  if (n < 0) {
    dv_set_error("std_perf_span_batch: negative batch count %d", n);
    return DV_ERR_ARG;
  }
  if (n == 0) return DV_OK;
  if (!ops || !keys || !ts) {
    dv_set_error("std_perf_span_batch: NULL open-array handle");
    return DV_ERR_ARG;
  }
  sz_ops = svSize(ops, 1);
  sz_keys = svSize(keys, 1);
  sz_ts = svSize(ts, 1);
  if (n > sz_ops || n > sz_keys || n > sz_ts) {
    dv_set_error("std_perf_span_batch: count %d exceeds array size (ops=%d, keys=%d, ts=%d)", n, sz_ops, sz_keys,
                 sz_ts);
    return DV_ERR_ARG;
  }
  lo_ops = svLow(ops, 1);
  lo_keys = svLow(keys, 1);
  lo_ts = svLow(ts, 1);
  for (i = 0; i < n; i++) {
    const unsigned char* op = (const unsigned char*)svGetArrElemPtr1(ops, lo_ops + i);
    const int64_t* k = (const int64_t*)svGetArrElemPtr1(keys, lo_keys + i);
    const int64_t* t = (const int64_t*)svGetArrElemPtr1(ts, lo_ts + i);
    if (!op || !k || !t) {
      dv_set_error("std_perf_span_batch: NULL element pointer at index %d", i);
      return DV_ERR_ARG;
    }
    if (*op) (void)std_perf_span_begin(h, *k, *t);
    else (void)std_perf_span_end(h, *k, *t);
  }
  return DV_OK;
}

// Load a pre-aggregated SV histogram open-array into C with bounds checking.
DV_API int std_perf_hist_load(void* h, const svOpenArrayHandle counts, int nb, int bits, int64_t n, double sum,
                              double sumsq, int64_t mn, int64_t mx) {
  perf_t* p = p_get(h, 0, "std_perf_hist_load");
  int i, lo;
  if (!p) return DV_ERR_HANDLE;
  if (bits != p->h.hb || nb != p->h.hn) {
    dv_set_error("std_perf_hist_load: '%s' has %d bits / %d buckets, got %d / %d", p->name, p->h.hb, p->h.hn, bits, nb);
    return DV_ERR_ARG;
  }
  if (!counts || nb > svSize(counts, 1)) {
    dv_set_error("std_perf_hist_load: open-array size %d smaller than nb=%d", counts ? svSize(counts, 1) : 0, nb);
    return DV_ERR_ARG;
  }
  if (!on(p) || n <= 0) return DV_OK;
  if (h_ensure(&p->h)) return DV_ERR_NOMEM;
  lo = svLow(counts, 1);
  for (i = 0; i < nb; i++) {
    const int64_t* c = (const int64_t*)svGetArrElemPtr1(counts, lo + i);
    if (c && *c > 0) p->h.c[i] += (uint64_t)*c;
  }
  p->h.n += (uint64_t)n;
  p->h.sum += sum;
  p->h.sumsq += sumsq;
  if (mn < p->h.min) p->h.min = mn;
  if (mx > p->h.max) p->h.max = mx;
  return DV_OK;
}

// Load pre-aggregated SV span histogram and outstanding statistics into C.
DV_API int std_perf_span_load(void* h, const svOpenArrayHandle counts, int nb, int bits, int64_t n, double sum,
                              double sumsq, int64_t mn, int64_t mx, int64_t begins, int64_t open_now,
                              int64_t out_max, double out_area, int64_t t0, int64_t t1, int64_t reorders,
                              int64_t unmatched, int64_t aborted, int64_t weight) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_load");
  int rc;
  if (!p) return DV_ERR_HANDLE;
  rc = std_perf_hist_load(h, counts, nb, bits, n, sum, sumsq, mn, mx);
  if (rc) return rc;
  p->ends = (uint64_t)n;
  p->begins = (uint64_t)begins;
  p->outstanding = open_now;
  p->out_exact = 1;
  p->out_max = out_max;
  p->out_area = out_area;
  p->first_t = t0;
  p->last_t = t1;
  p->reorders = (uint64_t)reorders;
  p->unmatched = (uint64_t)unmatched;
  p->aborted = (uint64_t)aborted;
  p->weight = weight < 1 ? 1 : weight;
  p->off_t = 0;
  return DV_OK;
}

// Add cnt observations directly to bucket idx of a histogram with precision bits.
DV_API int std_perf_hist_add_bucket(void* h, int bits, int idx, int64_t cnt) {
  perf_t* p = p_get(h, 0, "std_perf_hist_add_bucket");
  if (!p) return DV_ERR_HANDLE;
  if (bits != p->h.hb || idx < 0 || idx >= p->h.hn) {
    dv_set_error("std_perf_hist_add_bucket: '%s' has %d bits, got %d (index %d)", p->name, p->h.hb, bits, idx);
    return DV_ERR_ARG;
  }
  if (!on(p) || cnt <= 0) return DV_OK;
  if (h_ensure(&p->h)) return DV_ERR_NOMEM;
  p->h.c[idx] += (uint64_t)cnt;
  return DV_OK;
}

// Add pre-computed summary moments (n, sum, sumsq, mn, mx) to a histogram.
DV_API int std_perf_hist_add_summary(void* h, int64_t n, double sum, double sumsq, int64_t mn, int64_t mx) {
  perf_t* p = p_get(h, 0, "std_perf_hist_add_summary");
  if (!p) return DV_ERR_HANDLE;
  if (!on(p) || n <= 0) return DV_OK;
  if (h_ensure(&p->h)) return DV_ERR_NOMEM;
  p->h.n += (uint64_t)n;
  p->h.sum += sum;
  p->h.sumsq += sumsq;
  if (mn < p->h.min) p->h.min = mn;
  if (mx > p->h.max) p->h.max = mx;
  return DV_OK;
}

// Set span summary fields tracked by the SV fast span engine after loading its histogram.
DV_API int std_perf_span_set(void* h, int64_t begins, int64_t open_now, int64_t out_max, double out_area, int64_t t0,
                             int64_t t1, int64_t reorders, int64_t unmatched, int64_t aborted, int64_t weight) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_set");
  if (!p) return DV_ERR_HANDLE;
  p->ends = p->h.n;
  p->begins = (uint64_t)begins;
  p->outstanding = open_now;
  p->out_exact = 1;
  p->out_max = out_max;
  p->out_area = out_area;
  p->first_t = t0;
  p->last_t = t1;
  p->reorders = (uint64_t)reorders;
  p->unmatched = (uint64_t)unmatched;
  p->aborted = (uint64_t)aborted;
  p->weight = weight < 1 ? 1 : weight;
  p->off_t = 0;
  return DV_OK;
}

// Record ROI-off ticks elapsed inside [t0, t1] for an SV-loaded span metric.
DV_API int std_perf_span_set_off(void* h, int64_t off_t) {
  perf_t* p = p_get(h, K_SPAN, "std_perf_span_set_off");
  if (!p) return DV_ERR_HANDLE;
  p->off_t = off_t < 0 ? 0 : off_t;
  return DV_OK;
}

// Add pre-aggregated duration ticks spent at level into a gauge metric.
DV_API void std_perf_gauge_add(void* h, int64_t level, int64_t ticks) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_GAUGE || !on(p) || ticks <= 0) return;
  (void)h_rec(&p->h, level, (uint64_t)ticks);
}

//------------------------------------------------------------------------------
// Rate API
//------------------------------------------------------------------------------
static void rate_close(perf_t* p, double v) {
  p->nwin++;
  if (p->nwin == 1 || v > p->peak) p->peak = v;
  if (p->nwin == 1 || v < p->minw) p->minw = v;
  if (p->keep_series) {
    if (p->series_n == p->series_cap) {
      int nc = p->series_cap ? 2 * p->series_cap : 1024;
      double* ns = (double*)realloc(p->series, (size_t)nc * sizeof *ns);
      if (!ns) {
        dv_set_error("std_perf: out of memory growing rate time series");
        return;
      }
      p->series = ns;
      p->series_cap = nc;
    }
    p->series[p->series_n++] = v;
  }
}

static void rate_roll(perf_t* p, int64_t t) {
  int64_t w = t / p->win;
  if (p->cur_w < 0) {
    p->cur_w = w;
    return;
  }
  if (w <= p->cur_w) return;
  rate_close(p, p->cur);
  tr_counter(p, p->cur_w * p->win, p->cur);
  if (w > p->cur_w + 1) {
    int64_t k, gap = w - p->cur_w - 1;
    if (p->keep_series && gap > 1000000) gap = 1000000;
    for (k = 0; k < gap; k++) rate_close(p, 0);
    tr_counter(p, (p->cur_w + 1) * p->win, 0);
  }
  p->cur_w = w;
  p->cur = 0;
}

// Create and register a tumbling-window rate metric with window > 0 ticks.
DV_API void* std_perf_rate_new(const char* name, int64_t window, int keep_series) {
  perf_t* p;
  if (window <= 0) {
    dv_set_error("std_perf_rate_new: window must be > 0");
    return NULL;
  }
  p = p_new(name, K_RATE);
  if (p) {
    p->win = window;
    p->keep_series = keep_series;
  }
  return p;
}

// Add amount at tick t to a rate metric, rolling completed windows as needed.
DV_API void std_perf_rate_add(void* h, int64_t t, double amount) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_RATE || !on(p)) return;
  rate_roll(p, t);
  if (t > p->last_t) p->last_t = t;
  p->cur += amount;
  p->total += amount;
  if (p->parent) std_perf_rate_add(p->parent, t, amount);
}

static void rate_finalize(perf_t* p) {
  int64_t len;
  if (p->cur_w < 0) return;
  len = p->last_t + 1 - p->cur_w * p->win;
  if (len >= p->win) rate_close(p, p->cur);
  else if (len > 0) p->frac_win += (double)len / (double)p->win;
  p->cur = 0;
  p->cur_w = -1;
}

// Close the active tumbling window of every registered rate metric.
DV_API void std_perf_finalize(void) {
  int i;
  for (i = 0; i < g_nreg; i++)
    if (g_reg[i]->kind == K_RATE) rate_finalize(g_reg[i]);
}

// Read closed window idx of a rate metric created with keep_series != 0.
DV_API int std_perf_rate_series(void* h, int idx, double* v) {
  perf_t* p = p_get(h, K_RATE, "std_perf_rate_series");
  if (!p) return DV_ERR_HANDLE;
  if (!v || idx < 0 || idx >= p->series_n) return DV_ERR_ARG;
  *v = p->series[idx];
  return DV_OK;
}

//------------------------------------------------------------------------------
// Gauge API
//------------------------------------------------------------------------------
// Create and register a time-weighted level gauge metric.
DV_API void* std_perf_gauge_new(const char* name) { return p_new(name, K_GAUGE); }

// Set the current gauge level at tick t, integrating the prior level over elapsed ticks.
DV_API void std_perf_gauge_set(void* h, int64_t t, int64_t level) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_GAUGE) return;
  if (p->parent) {
    perf_t* q = p->parent;
    std_perf_gauge_set(q, t, q->level + level - p->level);
  }
  if (p->have_level && t > p->last_t && on(p)) (void)h_rec(&p->h, p->level, (uint64_t)(t - p->last_t));
  if (!p->have_level || t > p->last_t) p->last_t = t;
  if (!p->have_level || level != p->level) tr_counter(p, t, (double)level);
  p->level = level;
  p->have_level = 1;
}

// Clear a pre-aggregated gauge's instantaneous level to 0 at reset without double-counting ticks.
DV_API void std_perf_gauge_reset_level(void* h, int64_t t) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_GAUGE) return;
  if (p->parent && p->level != 0) {
    perf_t* q = p->parent;
    std_perf_gauge_set(q, t, q->level - p->level);
  }
  if (p->have_level && p->level != 0) tr_counter(p, t, 0.0);
  p->level = 0;
  p->have_level = 0;
  p->last_t = t;
}

//------------------------------------------------------------------------------
// Bins API
//------------------------------------------------------------------------------
static char* str_dup(const char* s) {
  size_t n = strlen(s ? s : "");
  char* d = (char*)malloc(n + 1);
  if (d) memcpy(d, s ? s : "", n + 1);
  return d;
}

static int bins_names_bad(const char* name, const char* csv, int n) {
  const char** st = (const char**)calloc((size_t)n, sizeof *st);
  size_t* ln = (size_t*)calloc((size_t)n, sizeof *ln);
  const char* s = csv;
  const char* who = name ? name : "";
  int i, j, bad = 0;
  if (!st || !ln) {
    free(st);
    free(ln);
    dv_set_error("std_perf: out of memory");
    return 1;
  }
  for (i = 0; i < n && !bad; i++) {
    const char* e = strchr(s, ',');
    size_t len = e ? (size_t)(e - s) : strlen(s), k;
    while (len && *s == ' ') s++, len--;
    while (len && s[len - 1] == ' ') len--;
    st[i] = s;
    ln[i] = len;
    if (len == 0) {
      dv_set_error("std_perf_bins_new: '%s' bin %d has an empty name", who, i);
      bad = 1;
    }
    for (k = 0; k < len && !bad; k++)
      if (strchr(".{}= ", s[k])) {
        dv_set_error("std_perf_bins_new: '%s' bin name '%.*s' may not contain '%c'", who, (int)len, s, s[k]);
        bad = 1;
      }
    if (!bad && len == 5 && !strncmp(s, "total", 5)) {
      dv_set_error("std_perf_bins_new: '%s' bin name 'total' is reserved (the sum of the bins)", who);
      bad = 1;
    }
    for (j = 0; j < i && !bad; j++)
      if (ln[j] == len && !strncmp(st[j], s, len)) {
        dv_set_error("std_perf_bins_new: '%s' has bin '%.*s' twice", who, (int)len, s);
        bad = 1;
      }
    s = e ? e + 1 : s + len;
  }
  free(st);
  free(ln);
  return bad;
}

// Create and register a cycle-classification bins metric from comma-separated bin names.
DV_API void* std_perf_bins_new(const char* name, const char* csv_names) {
  perf_t* p;
  const char* s = csv_names;
  int n = 1, i;
  if (!csv_names || !*csv_names) {
    dv_set_error("std_perf_bins_new: no bin names");
    return NULL;
  }
  while (*s)
    if (*s++ == ',') n++;
  if (bins_names_bad(name, csv_names, n)) return NULL;
  p = p_new(name, K_BINS);
  if (!p) return NULL;
  p->nbins = n;
  p->bin_names = (char**)calloc((size_t)n, sizeof(char*));
  p->bin_cnt = (uint64_t*)calloc((size_t)n, sizeof(uint64_t));
  if (!p->bin_names || !p->bin_cnt) {
    reg_pop_last(p);
    free(p->bin_names);
    free(p->bin_cnt);
    p->hdr.magic = DV_MAGIC_DEAD;
    free(p);
    dv_set_error("std_perf: out of memory");
    return NULL;
  }
  s = csv_names;
  for (i = 0; i < n; i++) {
    const char* e = strchr(s, ',');
    size_t len = e ? (size_t)(e - s) : strlen(s);
    while (len && *s == ' ') s++, len--;
    while (len && s[len - 1] == ' ') len--;
    p->bin_names[i] = (char*)calloc(len + 1, 1);
    if (!p->bin_names[i]) {
      int j;
      reg_pop_last(p);
      for (j = 0; j < i; j++) free(p->bin_names[j]);
      free(p->bin_names);
      free(p->bin_cnt);
      p->hdr.magic = DV_MAGIC_DEAD;
      free(p);
      dv_set_error("std_perf: out of memory");
      return NULL;
    }
    memcpy(p->bin_names[i], s, len);
    s = e ? e + 1 : s + len;
  }
  return p;
}

// Increment bin idx by 1 (ignoring out-of-range indices).
DV_API void std_perf_bins_inc(void* h, int idx) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_BINS || !on(p)) return;
  if (idx >= 0 && idx < p->nbins) p->bin_cnt[idx]++;
  if (p->parent) std_perf_bins_inc(p->parent, idx);
}

// Add n counts to bin idx (ignoring n <= 0 or out-of-range indices).
DV_API void std_perf_bins_add(void* h, int idx, int64_t n) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_BINS || !on(p)) return;
  if (idx >= 0 && idx < p->nbins && n > 0) p->bin_cnt[idx] += (uint64_t)n;
  if (p->parent) std_perf_bins_add(p->parent, idx, n);
}

//------------------------------------------------------------------------------
// Reset API
//------------------------------------------------------------------------------
static void p_reset(perf_t* p) {
  int i;
  h_clear(&p->h);
  p->out_area = 0;
  p->first_t = -1;
  p->off_t = 0;
  p->out_max = span_open_now(p);
  p->reorders = p->unmatched = p->begins = p->ends = p->aborted = 0;
  p->max_done_seq = p->seq;
  p->gen++;
  p->cur = p->total = p->peak = p->minw = p->frac_win = 0;
  p->last_t = 0;
  p->nwin = 0;
  p->cur_w = -1;
  p->series_n = 0;
  p->have_level = 0;
  for (i = 0; i < p->nbins; i++) p->bin_cnt[i] = 0;
}

// Clear accumulated statistics on a single metric handle while preserving open spans.
DV_API int std_perf_reset(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_reset");
  if (!p) return DV_ERR_HANDLE;
  p_reset(p);
  return DV_OK;
}

// Clear accumulated statistics across all registered metrics (warm-up boundary).
DV_API void std_perf_reset_all(void) {
  int i;
  for (i = 0; i < g_nreg; i++) p_reset(g_reg[i]);
}

//------------------------------------------------------------------------------
// Statistics Query API
//------------------------------------------------------------------------------
static double rate_nwin(const perf_t* p) {
  double n = (double)p->nwin + p->frac_win;
  if (p->cur_w >= 0) {
    int64_t len = p->last_t + 1 - p->cur_w * p->win;
    if (len > 0) n += (double)(len > p->win ? p->win : len) / (double)p->win;
  }
  return n;
}

static double span_tput(const perf_t* p) {
  int64_t dt = p->last_t - p->first_t - p->off_t;
  return dt > 0 ? (double)p->ends / (double)dt : 0;
}

static double span_out_mean(const perf_t* p) {
  int64_t dt = p->last_t - p->first_t - p->off_t;
  return dt > 0 ? p->out_area / (double)dt : 0;
}

static int hist_stat(const hist_t* h, const char* s, double* v) {
  if (!strcmp(s, "count")) *v = (double)h->n;
  else if (!strcmp(s, "mean")) *v = h_mean(h);
  else if (!strcmp(s, "min")) *v = h->n ? (double)h->min : 0;
  else if (!strcmp(s, "max")) *v = h->n ? (double)h->max : 0;
  else if (!strcmp(s, "std")) *v = h_std(h);
  else if (!strcmp(s, "p999")) *v = h_pct(h, 99.9);
  else if (s[0] == 'p' && s[1] >= '0' && s[1] <= '9') *v = h_pct(h, atof(s + 1));
  else return DV_ERR_NOTFOUND;
  return DV_OK;
}

static double h_ticks_in(const hist_t* h, double lo, double hi) {
  double acc = 0, blo, bhi;
  int i;
  if (!h->n || !h->c) return 0;
  for (i = 0; i < h->hn; i++) {
    double a, b;
    if (!h->c[i]) continue;
    h_bounds(h, i, &blo, &bhi);
    a = blo > lo ? blo : lo;
    b = bhi < hi ? bhi : hi;
    if (b < a) continue;
    acc += (double)h->c[i] * (b - a + 1) / (bhi - blo + 1);
  }
  return acc;
}

static int level_stat(const hist_t* h, const char* s, double* v) {
  int frac;
  const char* op;
  double n, t;
  if (!strncmp(s, "ticks_", 6)) frac = 0;
  else if (!strncmp(s, "frac_", 5)) frac = 1;
  else return DV_ERR_NOTFOUND;
  op = s + (frac ? 5 : 6);
  if (strlen(op) < 4 || op[2] != '.') return DV_ERR_NOTFOUND;
  n = atof(op + 3);
  if (!strncmp(op, "ge", 2)) t = h_ticks_in(h, n, 1e300);
  else if (!strncmp(op, "le", 2)) t = h_ticks_in(h, -1e300, n);
  else if (!strncmp(op, "at", 2)) t = h_ticks_in(h, n, n);
  else return DV_ERR_NOTFOUND;
  *v = frac ? (h->n ? t / (double)h->n : 0) : t;
  return DV_OK;
}

static int p_stat(const perf_t* p, const char* s, double* v) {
  int i;
  switch (p->kind) {
    case K_COUNTER:
      if (!strcmp(s, "value") || !strcmp(s, "count")) *v = p->total;
      else return DV_ERR_NOTFOUND;
      return DV_OK;
    case K_RATIO: {
      double a, b;
      perf_t *pn = (perf_t*)std_perf_find(p->r_num), *pd = (perf_t*)std_perf_find(p->r_den);
      if (!pn || !pd || p_stat(pn, p->r_num_stat, &a) || p_stat(pd, p->r_den_stat, &b)) return DV_ERR_NOTFOUND;
      if (!strcmp(s, "value")) *v = b != 0 ? a / b : 0;
      else if (!strcmp(s, "num")) *v = a;
      else if (!strcmp(s, "den")) *v = b;
      else return DV_ERR_NOTFOUND;
      return DV_OK;
    }
    case K_HIST:
      return hist_stat(&p->h, s, v);
    case K_SPAN:
      if (!strcmp(s, "outstanding")) *v = (double)span_open_now(p);
      else if (!strcmp(s, "outstanding_max")) *v = (double)p->out_max;
      else if (!strcmp(s, "outstanding_mean")) *v = span_out_mean(p);
      else if (!strcmp(s, "throughput")) *v = span_tput(p);
      else if (!strcmp(s, "reorders")) *v = (double)p->reorders;
      else if (!strcmp(s, "unmatched")) *v = (double)p->unmatched;
      else if (!strcmp(s, "begins")) *v = (double)p->begins;
      else if (!strcmp(s, "aborted")) *v = (double)p->aborted;
      else if (!strcmp(s, "weight")) *v = (double)p->weight;
      else if (!strcmp(s, "littles_ratio")) {
        double lw = span_tput(p) * h_mean(&p->h);
        *v = lw > 0 ? span_out_mean(p) / lw : 0;
      } else return hist_stat(&p->h, s, v);
      return DV_OK;
    case K_RATE:
      if (!strcmp(s, "total")) *v = p->total;
      else if (!strcmp(s, "windows")) *v = rate_nwin(p);
      else if (!strcmp(s, "mean")) *v = rate_nwin(p) > 0 ? p->total / rate_nwin(p) : 0;
      else if (!strcmp(s, "peak")) *v = p->peak;
      else if (!strcmp(s, "min")) *v = p->minw;
      else if (!strcmp(s, "per_tick")) *v = rate_nwin(p) > 0 ? p->total / (rate_nwin(p) * (double)p->win) : 0;
      else if (!strcmp(s, "window")) *v = (double)p->win;
      else if (!strcmp(s, "efficiency") && p->peak_cap > 0)
        *v = rate_nwin(p) > 0 ? p->total / (rate_nwin(p) * (double)p->win) / p->peak_cap : 0;
      else if (!strcmp(s, "peak_efficiency") && p->peak_cap > 0) *v = p->peak / ((double)p->win * p->peak_cap);
      else return DV_ERR_NOTFOUND;
      return DV_OK;
    case K_GAUGE:
      if (!strcmp(s, "level")) *v = (double)p->level;
      else if (!strcmp(s, "ticks")) *v = (double)p->h.n;
      else if (level_stat(&p->h, s, v) == DV_OK) return DV_OK;
      else return hist_stat(&p->h, s, v);
      return DV_OK;
    case K_BINS: {
      uint64_t tot = 0;
      int frac = !strncmp(s, "frac.", 5);
      const char* b = frac ? s + 5 : s;
      for (i = 0; i < p->nbins; i++) tot += p->bin_cnt[i];
      if (!strcmp(s, "total")) {
        *v = (double)tot;
        return DV_OK;
      }
      for (i = 0; i < p->nbins; i++)
        if (!strcmp(p->bin_names[i], b)) {
          *v = frac ? (tot ? (double)p->bin_cnt[i] / (double)tot : 0) : (double)p->bin_cnt[i];
          return DV_OK;
        }
      return DV_ERR_NOTFOUND;
    }
  }
  return DV_ERR_NOTFOUND;
}

// Query named statistic stat of metric name into *v.
DV_API int std_perf_stat(const char* name, const char* stat, double* v) {
  perf_t* p = (perf_t*)std_perf_find(name);
  int rc;
  if (!v) return DV_ERR_ARG;
  *v = 0;
  if (!p) return DV_ERR_NOTFOUND;
  if (!stat) return DV_ERR_ARG;
  rc = p_stat(p, stat, v);
  if (rc) dv_set_error("std_perf_stat: %s '%s' has no stat '%s'", kind_name[p->kind], name, stat);
  return rc;
}

// Query named statistic stat of metric handle h into *v.
DV_API int std_perf_stat_h(void* h, const char* stat, double* v) {
  perf_t* p = p_get(h, 0, "std_perf_stat_h");
  int rc;
  if (!v) return DV_ERR_ARG;
  *v = 0;
  if (!p) return DV_ERR_HANDLE;
  if (!stat) return DV_ERR_ARG;
  rc = p_stat(p, stat, v);
  if (rc) dv_set_error("std_perf_stat: %s '%s' has no stat '%s'", kind_name[p->kind], p->name, stat);
  return rc;
}

//------------------------------------------------------------------------------
// Reporting (JSON schema "std_perf/1" and aligned text summary)
//------------------------------------------------------------------------------
static int glob_match(const char* g, const char* s) {
  if (!*g) return !*s;
  if (*g == '*') return glob_match(g + 1, s) || (*s && glob_match(g, s + 1));
  if (*s && (*g == '?' || *g == *s)) return glob_match(g + 1, s + 1);
  return 0;
}

// Match string s against wildcard glob g ('*' and '?'); NULL glob matches "*".
DV_API int std_perf_glob(const char* g, const char* s) { return glob_match(g ? g : "*", s ? s : ""); }

static void json_str(FILE* f, const char* s) {
  fputc('"', f);
  for (; *s; s++) {
    if (*s == '"' || *s == '\\') fputc('\\', f);
    if ((unsigned char)*s >= 0x20) fputc(*s, f);
  }
  fputc('"', f);
}

static void json_hist(FILE* f, const hist_t* h, int buckets) {
  int i, first = 1;
  fprintf(f, "\"count\": %llu, \"mean\": %.4f, \"std\": %.4f, \"min\": %lld, \"max\": %lld, ",
          (unsigned long long)h->n, h_mean(h), h_std(h), (long long)(h->n ? h->min : 0),
          (long long)(h->n ? h->max : 0));
  fprintf(f, "\"p50\": %.1f, \"p90\": %.1f, \"p99\": %.1f, \"p999\": %.1f", h_pct(h, 50), h_pct(h, 90),
          h_pct(h, 99), h_pct(h, 99.9));
  if (!buckets) return;
  fprintf(f, ", \"buckets\": [");
  if (h->c) {
    for (i = 0; i < h->hn; i++)
      if (h->c[i]) {
        double lo, hi;
        h_bounds(h, i, &lo, &hi);
        fprintf(f, "%s[%.0f, %.0f, %llu]", first ? "" : ", ", lo, hi, (unsigned long long)h->c[i]);
        first = 0;
      }
  }
  fprintf(f, "]");
}

static void json_metric(FILE* f, const perf_t* p, int buckets) {
  int i;
  fprintf(f, "{\"name\": ");
  json_str(f, p->name);
  fprintf(f, ", \"kind\": \"%s\", ", kind_name[p->kind]);
  switch (p->kind) {
    case K_HIST:
      json_hist(f, &p->h, buckets);
      break;
    case K_SPAN: {
      double lr = 0;
      p_stat(p, "littles_ratio", &lr);
      json_hist(f, &p->h, buckets);
      fprintf(f,
              ", \"begins\": %llu, \"outstanding\": %lld, \"outstanding_max\": %lld, \"outstanding_mean\": %.4f, "
              "\"throughput\": %.6f, \"reorders\": %llu, \"unmatched\": %llu, \"aborted\": %llu, "
              "\"littles_ratio\": %.4f",
              (unsigned long long)p->begins, (long long)span_open_now(p), (long long)p->out_max, span_out_mean(p),
              span_tput(p), (unsigned long long)p->reorders, (unsigned long long)p->unmatched,
              (unsigned long long)p->aborted, lr);
      break;
    }
    case K_RATE:
      fprintf(f,
              "\"window\": %lld, \"windows\": %.3f, \"total\": %.4f, \"mean\": %.4f, \"per_tick\": %.6f, "
              "\"peak\": %.4f, \"min\": %.4f",
              (long long)p->win, rate_nwin(p), p->total, rate_nwin(p) > 0 ? p->total / rate_nwin(p) : 0,
              rate_nwin(p) > 0 ? p->total / (rate_nwin(p) * (double)p->win) : 0, p->peak, p->minw);
      if (p->peak_cap > 0) {
        double e = 0, pe = 0;
        p_stat(p, "efficiency", &e);
        p_stat(p, "peak_efficiency", &pe);
        fprintf(f, ", \"capacity\": %.6f, \"efficiency\": %.6f, \"peak_efficiency\": %.6f", p->peak_cap, e, pe);
      }
      if (p->keep_series) {
        fprintf(f, ", \"series\": [");
        for (i = 0; i < p->series_n; i++) fprintf(f, "%s%.4g", i ? ", " : "", p->series[i]);
        fprintf(f, "]");
      }
      break;
    case K_GAUGE:
      json_hist(f, &p->h, buckets);
      fprintf(f, ", \"level\": %lld", (long long)p->level);
      break;
    case K_COUNTER:
      fprintf(f, "\"value\": %.0f", p->total);
      break;
    case K_RATIO: {
      double a = 0, b = 0, r = 0;
      p_stat(p, "num", &a);
      p_stat(p, "den", &b);
      p_stat(p, "value", &r);
      fprintf(f, "\"value\": %.6f, \"num\": %.4f, \"den\": %.4f, \"of\": ", r, a, b);
      fprintf(f, "\"%s.%s / %s.%s\"", p->r_num, p->r_num_stat, p->r_den, p->r_den_stat);
      break;
    }
    case K_BINS: {
      uint64_t tot = 0;
      for (i = 0; i < p->nbins; i++) tot += p->bin_cnt[i];
      fprintf(f, "\"total\": %llu, \"bins\": {", (unsigned long long)tot);
      for (i = 0; i < p->nbins; i++) {
        fprintf(f, "%s", i ? ", " : "");
        json_str(f, p->bin_names[i]);
        fprintf(f, ": %llu", (unsigned long long)p->bin_cnt[i]);
      }
      fprintf(f, "}");
      break;
    }
  }
  fprintf(f, "}");
}

static void text_metric(FILE* f, const perf_t* p) {
  int i;
  const hist_t* h = &p->h;
  switch (p->kind) {
    case K_HIST:
    case K_SPAN:
    case K_GAUGE:
      fprintf(f, "%-40s %-5s n=%-9llu mean=%-9.2f p50=%-7.0f p90=%-7.0f p99=%-7.0f max=%-7lld", p->name,
              kind_name[p->kind], (unsigned long long)h->n, h_mean(h), h_pct(h, 50), h_pct(h, 90), h_pct(h, 99),
              (long long)(h->n ? h->max : 0));
      if (p->kind == K_SPAN) {
        double lr = 0;
        p_stat(p, "littles_ratio", &lr);
        fprintf(f, " out_max=%lld out_mean=%.2f reorder=%llu unmatched=%llu aborted=%llu open=%lld L/(lW)=%.3f",
                (long long)p->out_max, span_out_mean(p), (unsigned long long)p->reorders,
                (unsigned long long)p->unmatched, (unsigned long long)p->aborted, (long long)span_open_now(p), lr);
      }
      if (p->kind == K_GAUGE) fprintf(f, " (time-weighted)");
      break;
    case K_RATE:
      fprintf(f, "%-40s %-5s total=%-10.0f per_tick=%-8.4f win=%lld mean=%.2f peak=%.2f min=%.2f", p->name,
              kind_name[p->kind], p->total, rate_nwin(p) > 0 ? p->total / (rate_nwin(p) * (double)p->win) : 0,
              (long long)p->win, rate_nwin(p) > 0 ? p->total / rate_nwin(p) : 0, p->peak, p->minw);
      break;
    case K_BINS: {
      uint64_t tot = 0;
      for (i = 0; i < p->nbins; i++) tot += p->bin_cnt[i];
      fprintf(f, "%-40s %-5s", p->name, kind_name[p->kind]);
      for (i = 0; i < p->nbins; i++)
        fprintf(f, " %s=%.1f%%", p->bin_names[i], tot ? 100.0 * (double)p->bin_cnt[i] / (double)tot : 0);
      fprintf(f, " (of %llu)", (unsigned long long)tot);
      break;
    }
    case K_COUNTER:
      fprintf(f, "%-40s %-5s value=%.0f", p->name, "count", p->total);
      break;
    case K_RATIO: {
      double r = 0;
      p_stat(p, "value", &r);
      fprintf(f, "%-40s %-5s value=%.4f (%s.%s / %s.%s)", p->name, "ratio", r, p->r_num, p->r_num_stat, p->r_den,
              p->r_den_stat);
      break;
    }
  }
  if (p->kind == K_RATE && p->peak_cap > 0) {
    double e = 0;
    p_stat(p, "efficiency", &e);
    fprintf(f, " eff=%.1f%%", 100 * e);
  }
  fputc('\n', f);
}

static void regions_report(FILE* f, int json, const char* glob);

// Write metrics matching glob to file ("" = stdout); JSON ("std_perf/1") if file ends in .json, else text.
DV_API int std_perf_report(const char* file, const char* glob) {
  FILE* f = (file && *file) ? fopen(file, "w") : stdout;
  size_t n = file ? strlen(file) : 0;
  int i, first = 1, json = n > 5 && !strcmp(file + n - 5, ".json");
  const char* g = (glob && *glob) ? glob : "*";
  if (!f) {
    dv_set_error("std_perf_report: cannot open '%s'", file);
    return DV_ERR_IO;
  }
  if (json) fprintf(f, "{\"schema\": \"std_perf/1\", \"metrics\": [");
  for (i = 0; i < g_nreg; i++) {
    if (!glob_match(g, g_reg[i]->name)) continue;
    if (json) {
      fprintf(f, "%s\n  ", first ? "" : ",");
      json_metric(f, g_reg[i], 1);
    } else {
      text_metric(f, g_reg[i]);
    }
    first = 0;
  }
  if (json) fprintf(f, "\n]");
  regions_report(f, json, g);
  if (json) fprintf(f, "}\n");
  if (f != stdout) fclose(f);
  else fflush(f);
  return DV_OK;
}

//------------------------------------------------------------------------------
// Chrome / Perfetto Trace Event JSON API
//------------------------------------------------------------------------------
static FILE* g_tr;
static uint64_t g_tr_events, g_tr_max;
static double g_tr_scale = 1.0;
static char g_tr_glob[256] = "*";
static int g_tr_gen;

static int tr_want(const perf_t* cp) {
  perf_t* p = (perf_t*)cp;
  if (!g_tr || g_tr_events >= g_tr_max) return 0;
  if (p->tr_gen != g_tr_gen) {
    p->tr_ok = glob_match(g_tr_glob, p->name);
    p->tr_gen = g_tr_gen;
  }
  return p->tr_ok;
}

static void tr_sep(void) { fputs(g_tr_events++ ? ",\n" : "\n", g_tr); }

static void tr_span(const perf_t* p, char ph, int64_t t, uint64_t id, int64_t key) {
  if (!tr_want(p)) return;
  tr_sep();
  fprintf(g_tr, "{\"ph\":\"%c\",\"cat\":", ph);
  json_str(g_tr, p->name);
  fprintf(g_tr, ",\"name\":");
  json_str(g_tr, p->name);
  fprintf(g_tr, ",\"id\":\"0x%llx\",\"pid\":1,\"tid\":1,\"ts\":%.3f", (unsigned long long)id, (double)t * g_tr_scale);
  if (ph == 'b') fprintf(g_tr, ",\"args\":{\"key\":%lld}", (long long)key);
  fputc('}', g_tr);
}

static void tr_counter(const perf_t* p, int64_t t, double v) {
  if (!tr_want(p)) return;
  tr_sep();
  fprintf(g_tr, "{\"ph\":\"C\",\"name\":");
  json_str(g_tr, p->name);
  fprintf(g_tr, ",\"pid\":1,\"ts\":%.3f,\"args\":{\"v\":%.6g}}", (double)t * g_tr_scale, v);
}

// Open a Chrome/Perfetto trace-event JSON stream filtered by glob.
DV_API int std_perf_trace_open(const char* file, const char* glob, int64_t max_events, double scale) {
  if (g_tr) {
    dv_set_error("std_perf_trace_open: trace already open");
    return DV_ERR_ARG;
  }
  if (!file || !*file) {
    dv_set_error("std_perf_trace_open: empty file path");
    return DV_ERR_ARG;
  }
  g_tr = fopen(file, "w");
  if (!g_tr) {
    dv_set_error("std_perf_trace_open: cannot open '%s'", file);
    return DV_ERR_IO;
  }
  snprintf(g_tr_glob, sizeof g_tr_glob, "%s", (glob && *glob) ? glob : "*");
  g_tr_max = max_events > 0 ? (uint64_t)max_events : 1000000;
  g_tr_scale = scale > 0 ? scale : 1.0;
  g_tr_events = 0;
  g_tr_gen++;
  fputs("[", g_tr);
  return DV_OK;
}

// Emit an instant global trace marker at tick t.
DV_API void std_perf_trace_mark(const char* name, int64_t t) {
  if (!g_tr || g_tr_events >= g_tr_max || !name) return;
  tr_sep();
  fprintf(g_tr, "{\"ph\":\"i\",\"s\":\"g\",\"name\":");
  json_str(g_tr, name);
  fprintf(g_tr, ",\"pid\":1,\"tid\":0,\"ts\":%.3f}", (double)t * g_tr_scale);
}

// Finalize and close the active trace file, returning the number of events written.
DV_API int64_t std_perf_trace_close(void) {
  int64_t n = (int64_t)g_tr_events;
  if (!g_tr) return 0;
  fputs("\n]\n", g_tr);
  fclose(g_tr);
  g_tr = NULL;
  return n;
}

static void regions_free(void);

//------------------------------------------------------------------------------
// Teardown & Wall Clock
//------------------------------------------------------------------------------
// Free every registered metric, snapshot region, and dynamic registry buffer.
DV_API void std_perf_free_all(void) {
  int i, j;
  if (g_tr) (void)std_perf_trace_close();
  for (i = 0; i < g_nreg; i++) {
    perf_t* p = g_reg[i];
    node_t* n;
    if (p->tab) {
      for (j = 0; j < p->tab_n; j++) {
        key_ent_t* e = p->tab[j];
        while (e) {
          key_ent_t* ne = e->next;
          while (e->head) {
            n = e->head;
            e->head = n->next;
            free(n);
          }
          free(e);
          e = ne;
        }
      }
      free(p->tab);
    }
    while (p->free_ents) {
      key_ent_t* e = p->free_ents;
      p->free_ents = e->next;
      free(e);
    }
    while ((n = p->free_nodes)) {
      p->free_nodes = n->next;
      free(n);
    }
    for (j = 0; j < p->nbins; j++) free(p->bin_names[j]);
    free(p->bin_names);
    free(p->bin_cnt);
    free(p->series);
    free(p->h.c);
    free(p->kids);
    free(p->r_num);
    free(p->r_num_stat);
    free(p->r_den);
    free(p->r_den_stat);
    p->hdr.magic = DV_MAGIC_DEAD;
    free(p);
  }
  free(g_reg);
  g_reg = NULL;
  g_nreg = g_reg_cap = 0;
  free(g_htab);
  g_htab = NULL;
  g_htab_cap = 0;
  regions_free();
}

// Return monotonic wall-clock time in seconds.
DV_API double std_perf_wall(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec + (double)t.tv_nsec * 1e-9;
}

//------------------------------------------------------------------------------
// Counter, Ratio, Rate Capacity, and Gauge Increment API
//------------------------------------------------------------------------------
// Create and register a monotonic event counter metric.
DV_API void* std_perf_counter_new(const char* name) { return p_new(name, K_COUNTER); }

// Add n to a counter metric (propagating to any parent metric).
DV_API void std_perf_counter_add(void* h, int64_t n) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_COUNTER || !on(p)) return;
  p->total += (double)n;
  if (p->parent) std_perf_counter_add(p->parent, n);
}

// Create and register a derived ratio metric (num.num_stat / den.den_stat).
DV_API void* std_perf_ratio_new(const char* name, const char* num, const char* num_stat, const char* den,
                                const char* den_stat) {
  perf_t* p;
  if (!num || !*num || !den || !*den || !num_stat || !*num_stat || !den_stat || !*den_stat) {
    dv_set_error("std_perf_ratio_new: '%s' needs a numerator and a denominator metric and stat", name ? name : "");
    return NULL;
  }
  p = p_new(name, K_RATIO);
  if (!p) return NULL;
  p->r_num = str_dup(num);
  p->r_num_stat = str_dup(num_stat);
  p->r_den = str_dup(den);
  p->r_den_stat = str_dup(den_stat);
  if (!p->r_num || !p->r_num_stat || !p->r_den || !p->r_den_stat) {
    reg_pop_last(p);
    free(p->r_num);
    free(p->r_num_stat);
    free(p->r_den);
    free(p->r_den_stat);
    p->hdr.magic = DV_MAGIC_DEAD;
    free(p);
    dv_set_error("std_perf: out of memory");
    return NULL;
  }
  return p;
}

// Set link peak capacity per tick (> 0) on a rate metric to enable efficiency stats.
DV_API int std_perf_rate_set_capacity(void* h, double per_tick) {
  perf_t* p = p_get(h, K_RATE, "std_perf_rate_set_capacity");
  int i;
  if (!p) return DV_ERR_HANDLE;
  if (per_tick <= 0) {
    dv_set_error("std_perf_rate_set_capacity: '%s' capacity must be > 0", p->name);
    return DV_ERR_ARG;
  }
  p->peak_cap = per_tick;
  for (i = 0; i < p->nkids; i++) p->kids[i]->peak_cap = per_tick;
  return DV_OK;
}

// Increment or decrement a gauge metric's current level by delta at tick t.
DV_API void std_perf_gauge_inc(void* h, int64_t t, int64_t delta) {
  perf_t* p = (perf_t*)h;
  if (!p || p->hdr.magic != STD_MAGIC_PERF || p->kind != K_GAUGE) return;
  std_perf_gauge_set(h, t, p->level + delta);
}

// Return the current instantaneous level of a gauge metric (0 for bad handle).
DV_API int64_t std_perf_gauge_level(void* h) {
  perf_t* p = p_get(h, K_GAUGE, "std_perf_gauge_level");
  return p ? p->level : 0;
}

//------------------------------------------------------------------------------
// Label-Set Children & Class Aggregation API
//------------------------------------------------------------------------------
static int g_max_kids = 16384;

// Set the maximum number of distinct {k=v} label-set children per parent metric.
DV_API void std_perf_set_max_label_sets(int n) { g_max_kids = n < 1 ? 1 : n; }

static int lbl_char_ok(char c) {
  return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_' || c == '.' ||
         c == '-' || c == '/' || c == ':';
}

static int lbl_canon(const char* in, char* out, size_t cap, const char* who) {
  char k[32][64], v[32][128];
  int n = 0, i, j;
  const char* s = in;
  size_t len = 0;
  if (!in || !*in) {
    dv_set_error("%s: empty label set", who);
    return DV_ERR_ARG;
  }
  while (*s) {
    size_t a = 0, b = 0;
    while (*s == ' ') s++;
    while (*s && *s != '=' && *s != ',') {
      if (!lbl_char_ok(*s) || a >= sizeof k[0] - 1) goto bad;
      k[n][a++] = *s++;
    }
    if (*s != '=' || !a) goto bad;
    s++;
    while (*s && *s != ',') {
      if (*s == ' ') {
        s++;
        continue;
      }
      if (!lbl_char_ok(*s) || b >= sizeof v[0] - 1) goto bad;
      v[n][b++] = *s++;
    }
    if (!b) goto bad;
    k[n][a] = 0;
    v[n][b] = 0;
    for (i = 0; i < n; i++)
      if (!strcmp(k[i], k[n])) {
        dv_set_error("%s: label '%s' given twice in '%s'", who, k[n], in);
        return DV_ERR_ARG;
      }
    if (++n == 32 && *s) goto bad;
    if (*s == ',') s++;
  }
  for (i = 1; i < n; i++)
    for (j = i; j > 0 && strcmp(k[j - 1], k[j]) > 0; j--) {
      char tk[64], tv[128];
      strcpy(tk, k[j]), strcpy(tv, v[j]);
      strcpy(k[j], k[j - 1]), strcpy(v[j], v[j - 1]);
      strcpy(k[j - 1], tk), strcpy(v[j - 1], tv);
    }
  out[0] = 0;
  for (i = 0; i < n; i++) {
    int w = snprintf(out + len, cap - len, "%s%s=%s", i ? "," : "", k[i], v[i]);
    if (w < 0 || (size_t)w >= cap - len) {
      dv_set_error("%s: label set too long", who);
      return DV_ERR_ARG;
    }
    len += (size_t)w;
  }
  return DV_OK;
bad:
  dv_set_error("%s: bad label set '%s' (want k=v[,k=v]; letters, digits, _ . - / :)", who, in);
  return DV_ERR_ARG;
}

static perf_t* kid_make(perf_t* p, const char* canon) {
  char nm[NAME_MAX_LEN];
  perf_t* c;
  int i;
  if (snprintf(nm, sizeof nm, "%s{%s}", p->name, canon) >= (int)sizeof nm) {
    dv_set_error("std_perf_child: name '%s{%s}' too long", p->name, canon);
    return NULL;
  }
  c = find_exact(nm);
  if (c && c->parent == p) return c;
  if (p->nkids == p->kids_cap) {
    int nc = p->kids_cap ? 2 * p->kids_cap : 8;
    perf_t** nk = (perf_t**)realloc(p->kids, (size_t)nc * sizeof *nk);
    if (!nk) {
      dv_set_error("std_perf: out of memory growing child array");
      return NULL;
    }
    p->kids = nk;
    p->kids_cap = nc;
  }
  c = p_new(nm, p->kind);
  if (!c) return NULL;
  if (p->kind == K_BINS) {
    c->nbins = p->nbins;
    c->bin_names = (char**)calloc((size_t)p->nbins, sizeof(char*));
    c->bin_cnt = (uint64_t*)calloc((size_t)p->nbins, sizeof(uint64_t));
    if (!c->bin_names || !c->bin_cnt) {
      reg_pop_last(c);
      free(c->bin_names);
      free(c->bin_cnt);
      c->hdr.magic = DV_MAGIC_DEAD;
      free(c);
      dv_set_error("std_perf: out of memory");
      return NULL;
    }
    for (i = 0; i < p->nbins; i++) {
      c->bin_names[i] = str_dup(p->bin_names[i]);
      if (!c->bin_names[i]) {
        int j;
        reg_pop_last(c);
        for (j = 0; j < i; j++) free(c->bin_names[j]);
        free(c->bin_names);
        free(c->bin_cnt);
        c->hdr.magic = DV_MAGIC_DEAD;
        free(c);
        dv_set_error("std_perf: out of memory");
        return NULL;
      }
    }
  }
  p->kids[p->nkids++] = c;
  c->parent = p;
  c->kid_id = p->nkids;
  c->enabled = p->enabled;
  c->win = p->win;
  c->keep_series = p->keep_series;
  c->weight = p->weight;
  c->peak_cap = p->peak_cap;
  if ((p->kind == K_HIST || p->kind == K_SPAN || p->kind == K_GAUGE) && c->h.hb != p->h.hb) {
    h_init(&c->h, p->h.hb);
  }
  return c;
}

// Get or create the labelled child metric "<name>{<canon_labels>}" for parent handle h.
DV_API void* std_perf_child(void* h, const char* labels) {
  perf_t* p = p_get(h, 0, "std_perf_child");
  char canon[NAME_MAX_LEN], nm[NAME_MAX_LEN];
  perf_t* existing;
  if (!p) return NULL;
  if (p->parent) {
    dv_set_error("std_perf_child: '%s' is already a labelled child; label the base metric", p->name);
    return NULL;
  }
  if (p->kind == K_RATIO) {
    dv_set_error("std_perf_child: ratio '%s' cannot have labels; make a ratio of two labelled metrics", p->name);
    return NULL;
  }
  if (lbl_canon(labels, canon, sizeof canon, "std_perf_child")) return NULL;
  if (snprintf(nm, sizeof nm, "%s{%s}", p->name, canon) >= (int)sizeof nm) {
    dv_set_error("std_perf_child: name '%s{%s}' too long", p->name, canon);
    return NULL;
  }
  existing = find_exact(nm);
  if (existing && existing->parent == p) return existing;
  if (p->nkids >= g_max_kids) {
    p->overflowed++;
    return kid_make(p, "overflow=true");
  }
  return kid_make(p, canon);
}

// Return the count of label-set child requests routed to {overflow=true}.
DV_API int std_perf_child_overflows(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_child_overflows");
  return p ? p->overflowed : 0;
}

// Return the number of distinct labelled children attached to handle h.
DV_API int std_perf_child_count(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_child_count");
  return p ? p->nkids : 0;
}

// Return child i of parent handle h (NULL if out of range).
DV_API void* std_perf_child_at(void* h, int i) {
  perf_t* p = p_get(h, 0, "std_perf_child_at");
  if (!p) return NULL;
  if (i < 0 || i >= p->nkids) {
    dv_set_error("std_perf_child_at: '%s' has %d children, asked for %d", p->name, p->nkids, i);
    return NULL;
  }
  return p->kids[i];
}

// Return the parent metric handle of a labelled child (NULL for a root metric).
DV_API void* std_perf_parent(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_parent");
  return p ? p->parent : NULL;
}

// Return the value of label key on a labelled child metric ("" if absent).
DV_API const char* std_perf_label(void* h, const char* key) {
  perf_t* p = p_get(h, 0, "std_perf_label");
  const char *b, *s;
  size_t kl = strlen(key ? key : "");
  static char out[NAME_MAX_LEN];
  if (!p || !p->parent || !kl) return dv_ret_str("");
  b = strchr(p->name, '{');
  for (s = b ? b + 1 : NULL; s && *s && *s != '}';) {
    const char* e = s;
    while (*e && *e != ',' && *e != '}') e++;
    if ((size_t)(e - s) > kl && !strncmp(s, key, kl) && s[kl] == '=') {
      size_t n = (size_t)(e - s) - kl - 1;
      if (n >= sizeof out) n = sizeof out - 1;
      memcpy(out, s + kl + 1, n);
      out[n] = 0;
      return dv_ret_str(out);
    }
    s = *e == ',' ? e + 1 : e;
  }
  return dv_ret_str("");
}

static int label_is(const perf_t* p, const char* key, const char* val) {
  const char *b = strchr(p->name, '{'), *s;
  size_t kl = strlen(key), vl = strlen(val);
  for (s = b ? b + 1 : NULL; s && *s && *s != '}';) {
    const char* e = s;
    while (*e && *e != ',' && *e != '}') e++;
    if ((size_t)(e - s) == kl + 1 + vl && !strncmp(s, key, kl) && s[kl] == '=' && !strncmp(s + kl + 1, val, vl))
      return 1;
    s = *e == ',' ? e + 1 : e;
  }
  return 0;
}

// Query statistic stat across all labelled children of h matching key=val.
DV_API int std_perf_class_stat(void* h, const char* key, const char* val, const char* stat, double* v) {
  perf_t* p = p_get(h, 0, "std_perf_class_stat");
  char nm[NAME_MAX_LEN];
  hist_t m;
  int i, n = 0, rc;
  perf_t* only = NULL;
  if (!v || !key || !val || !stat) return DV_ERR_ARG;
  *v = 0;
  if (!p) return DV_ERR_HANDLE;
  for (i = 0; i < p->nkids; i++)
    if (label_is(p->kids[i], key, val)) n++, only = p->kids[i];
  if (n == 0) {
    dv_set_error("std_perf_class_stat: '%s' has no label set with %s=%s", p->name, key, val);
    return DV_ERR_NOTFOUND;
  }
  snprintf(nm, sizeof nm, "%s{%s=%s}", p->name, key, val);
  if (n == 1 && !strcmp(only->name, nm)) {
    rc = p_stat(only, stat, v);
    if (rc) dv_set_error("std_perf_stat: %s '%s' has no stat '%s'", kind_name[only->kind], only->name, stat);
    return rc;
  }
  if (p->kind != K_HIST && p->kind != K_SPAN && p->kind != K_GAUGE) {
    dv_set_error("std_perf_class_stat: '%s' is a %s; a class over several label sets needs a hist, span or gauge",
                 p->name, kind_name[p->kind]);
    return DV_ERR_ARG;
  }
  memset(&m, 0, sizeof m);
  h_init(&m, p->h.hb);
  if (h_ensure(&m)) return DV_ERR_NOMEM;
  for (i = 0; i < p->nkids; i++) {
    const hist_t* c = &p->kids[i]->h;
    int j;
    if (!label_is(p->kids[i], key, val)) continue;
    if (c->c) {
      for (j = 0; j < m.hn; j++) m.c[j] += c->c[j];
    }
    m.n += c->n;
    m.sum += c->sum;
    m.sumsq += c->sumsq;
    if (c->n) {
      if (c->min < m.min) m.min = c->min;
      if (c->max > m.max) m.max = c->max;
    }
  }
  rc = hist_stat(&m, stat, v);
  if (rc)
    dv_set_error("std_perf_class_stat: class %s=%s of '%s' has no stat '%s' (merged classes: count mean std pNN min max)",
                 key, val, p->name, stat);
  free(m.c);
  return rc;
}

// Return the kind string ("hist", "span", "rate", "gauge", "bins", "counter", "ratio") of handle h.
DV_API const char* std_perf_kind(void* h) {
  perf_t* p = p_get(h, 0, "std_perf_kind");
  return dv_ret_str(p ? kind_name[p->kind] : "");
}

// Return metric handle at registry index i (NULL if out of range).
DV_API void* std_perf_at(int i) { return (i >= 0 && i < g_nreg) ? g_reg[i] : NULL; }

//------------------------------------------------------------------------------
// Snapshots & Regions API
//------------------------------------------------------------------------------
typedef struct {
  perf_t* p;
  hist_t h;
  uint64_t begins, ends, reorders, unmatched, aborted;
  double out_area, total;
  uint64_t* bins;
} snap_ent_t;

typedef struct {
  dv_hdr_t hdr;
  int64_t t;
  int n;
  snap_ent_t* e;
} snap_t;

static void snap_free(snap_t* s) {
  int i;
  if (!s) return;
  for (i = 0; i < s->n; i++) {
    free(s->e[i].h.c);
    free(s->e[i].bins);
  }
  free(s->e);
  s->hdr.magic = DV_MAGIC_DEAD;
  free(s);
}

// Capture a point-in-time additive snapshot of all registered metrics at tick t.
DV_API void* std_perf_snap_take(int64_t t) {
  snap_t* s = (snap_t*)calloc(1, sizeof *s);
  int i;
  if (!s || !(s->e = (snap_ent_t*)calloc((size_t)(g_nreg ? g_nreg : 1), sizeof *s->e))) {
    free(s);
    dv_set_error("std_perf_snap_take: out of memory");
    return NULL;
  }
  s->hdr.magic = STD_MAGIC_SNAP;
  s->t = t;
  for (i = 0; i < g_nreg; i++) {
    perf_t* p = g_reg[i];
    snap_ent_t* e = &s->e[s->n];
    if (p->kind == K_GAUGE && p->have_level && t > p->last_t && on(p)) {
      (void)h_rec(&p->h, p->level, (uint64_t)(t - p->last_t));
      p->last_t = t;
    }
    e->p = p;
    e->h = p->h;
    e->h.c = NULL;
    if (p->h.c && p->h.n > 0) {
      e->h.c = (uint64_t*)malloc((size_t)p->h.hn * sizeof *e->h.c);
      if (!e->h.c) {
        snap_free(s);
        dv_set_error("std_perf_snap_take: out of memory");
        return NULL;
      }
      memcpy(e->h.c, p->h.c, (size_t)p->h.hn * sizeof *e->h.c);
    }
    e->begins = p->begins;
    e->ends = p->ends;
    e->reorders = p->reorders;
    e->unmatched = p->unmatched;
    e->aborted = p->aborted;
    e->out_area = p->out_area;
    if (p->kind == K_SPAN && on(p) && p->first_t >= 0 && t > p->last_t)
      e->out_area += (double)p->outstanding * (double)p->weight * (double)(t - p->last_t);
    e->total = p->total;
    if (p->nbins) {
      e->bins = (uint64_t*)malloc((size_t)p->nbins * sizeof *e->bins);
      if (!e->bins) {
        snap_free(s);
        dv_set_error("std_perf_snap_take: out of memory");
        return NULL;
      }
      memcpy(e->bins, p->bin_cnt, (size_t)p->nbins * sizeof *e->bins);
    }
    s->n++;
  }
  return s;
}

// Release a snapshot handle previously captured with std_perf_snap_take.
DV_API void std_perf_snap_free(void* h) {
  snap_t* s = (snap_t*)dv_check_handle(h, STD_MAGIC_SNAP, "std_perf_snap_free");
  snap_free(s);
}

// Return the tick timestamp at which snapshot handle h was captured (-1 if invalid).
DV_API int64_t std_perf_snap_time(void* h) {
  snap_t* s = (snap_t*)dv_check_handle(h, STD_MAGIC_SNAP, "std_perf_snap_time");
  return s ? s->t : -1;
}

static const snap_ent_t* snap_find(const snap_t* s, const perf_t* p) {
  int i;
  for (i = 0; i < s->n; i++)
    if (s->e[i].p == p) return &s->e[i];
  return NULL;
}

static int snap_view(perf_t* v, const snap_ent_t* a, const snap_ent_t* b) {
  int i, lo = -1, hi = -1;
  double blo, bhi;
  memset(v, 0, sizeof *v);
  v->kind = b->p->kind;
  memcpy(v->name, b->p->name, sizeof v->name);
  v->nbins = b->p->nbins;
  v->bin_names = b->p->bin_names;
  v->peak_cap = b->p->peak_cap;
  v->r_num = b->p->r_num;
  v->r_num_stat = b->p->r_num_stat;
  v->r_den = b->p->r_den;
  v->r_den_stat = b->p->r_den_stat;
  v->h = b->h;
  v->h.c = NULL;
  if (a && a->h.hn && b->h.hn && a->h.hn != b->h.hn) {
    dv_set_error("std_perf_snap_delta: '%s' changed precision between the snapshots", v->name);
    return DV_ERR_ARG;
  }
  if (b->h.c && b->h.n > 0) {
    v->h.c = (uint64_t*)malloc((size_t)b->h.hn * sizeof *v->h.c);
    if (!v->h.c) {
      dv_set_error("std_perf_snap_delta: out of memory");
      return DV_ERR_NOMEM;
    }
    for (i = 0; i < b->h.hn; i++) {
      v->h.c[i] = b->h.c[i] - (a && a->h.c ? a->h.c[i] : 0);
      if (v->h.c[i]) {
        if (lo < 0) lo = i;
        hi = i;
      }
    }
  }
  if (v->nbins) {
    v->bin_cnt = (uint64_t*)calloc((size_t)v->nbins, sizeof *v->bin_cnt);
    if (!v->bin_cnt) {
      free(v->h.c);
      v->h.c = NULL;
      dv_set_error("std_perf_snap_delta: out of memory");
      return DV_ERR_NOMEM;
    }
  }
  v->h.n = b->h.n - (a ? a->h.n : 0);
  v->h.sum = b->h.sum - (a ? a->h.sum : 0);
  v->h.sumsq = b->h.sumsq - (a ? a->h.sumsq : 0);
  v->h.min = INT64_MAX;
  v->h.max = INT64_MIN;
  if (lo >= 0) {
    h_bounds(&v->h, lo, &blo, &bhi);
    v->h.min = (int64_t)blo;
    h_bounds(&v->h, hi, &blo, &bhi);
    v->h.max = (int64_t)bhi;
    if (v->h.min < b->h.min) v->h.min = b->h.min;
    if (v->h.max > b->h.max) v->h.max = b->h.max;
  }
  v->begins = b->begins - (a ? a->begins : 0);
  v->ends = b->ends - (a ? a->ends : 0);
  v->reorders = b->reorders - (a ? a->reorders : 0);
  v->unmatched = b->unmatched - (a ? a->unmatched : 0);
  v->aborted = b->aborted - (a ? a->aborted : 0);
  v->out_area = b->out_area - (a ? a->out_area : 0);
  v->total = b->total - (a ? a->total : 0);
  for (i = 0; i < v->nbins; i++) v->bin_cnt[i] = (b->bins ? b->bins[i] : 0) - (a && a->bins ? a->bins[i] : 0);
  return DV_OK;
}

static int snap_stat(const snap_t* a, const snap_t* b, const char* name, const char* stat, double* out);

static int view_stat(const snap_t* a, const snap_t* b, const perf_t* v, const char* s, double* out) {
  double dt = (double)(b->t - a->t);
  switch (v->kind) {
    case K_SPAN:
      if (!strcmp(s, "throughput")) *out = dt > 0 ? (double)v->ends / dt : 0;
      else if (!strcmp(s, "outstanding_mean")) *out = dt > 0 ? v->out_area / dt : 0;
      else if (!strcmp(s, "begins")) *out = (double)v->begins;
      else if (!strcmp(s, "reorders")) *out = (double)v->reorders;
      else if (!strcmp(s, "unmatched")) *out = (double)v->unmatched;
      else if (!strcmp(s, "aborted")) *out = (double)v->aborted;
      else if (!strcmp(s, "littles_ratio")) {
        double lw = (dt > 0 ? (double)v->ends / dt : 0) * h_mean(&v->h);
        *out = lw > 0 ? (v->out_area / dt) / lw : 0;
      } else return hist_stat(&v->h, s, out);
      return DV_OK;
    case K_RATE:
      if (!strcmp(s, "total")) *out = v->total;
      else if (!strcmp(s, "per_tick")) *out = dt > 0 ? v->total / dt : 0;
      else if (!strcmp(s, "efficiency") && v->peak_cap > 0) *out = dt > 0 ? v->total / dt / v->peak_cap : 0;
      else return DV_ERR_NOTFOUND;
      return DV_OK;
    case K_GAUGE:
      if (!strcmp(s, "ticks")) *out = (double)v->h.n;
      else if (level_stat(&v->h, s, out) == DV_OK) return DV_OK;
      else return hist_stat(&v->h, s, out);
      return DV_OK;
    case K_RATIO: {
      double x, y;
      if (snap_stat(a, b, v->r_num, v->r_num_stat, &x) || snap_stat(a, b, v->r_den, v->r_den_stat, &y))
        return DV_ERR_NOTFOUND;
      if (!strcmp(s, "value")) *out = y != 0 ? x / y : 0;
      else if (!strcmp(s, "num")) *out = x;
      else if (!strcmp(s, "den")) *out = y;
      else return DV_ERR_NOTFOUND;
      return DV_OK;
    }
    default:
      return p_stat(v, s, out);
  }
}

static int snap_stat(const snap_t* a, const snap_t* b, const char* name, const char* stat, double* out) {
  perf_t* p = (perf_t*)std_perf_find(name);
  const snap_ent_t *ea, *eb;
  perf_t v;
  int rc;
  *out = 0;
  if (!p) return DV_ERR_NOTFOUND;
  eb = snap_find(b, p);
  if (!eb) {
    dv_set_error("std_perf_snap_delta: '%s' did not exist at the later snapshot", name);
    return DV_ERR_NOTFOUND;
  }
  ea = snap_find(a, p);
  rc = snap_view(&v, ea, eb);
  if (rc == DV_OK) {
    rc = view_stat(a, b, &v, stat, out);
    if (rc == DV_ERR_NOTFOUND)
      dv_set_error("std_perf_snap_delta: %s '%s' has no interval stat '%s'", kind_name[v.kind], name, stat);
  }
  free(v.h.c);
  free(v.bin_cnt);
  return rc;
}

// Compute interval statistic stat of metric name between snapshots ha and hb.
DV_API int std_perf_snap_delta(void* ha, void* hb, const char* name, const char* stat, double* v) {
  snap_t* a = (snap_t*)dv_check_handle(ha, STD_MAGIC_SNAP, "std_perf_snap_delta");
  snap_t* b = (snap_t*)dv_check_handle(hb, STD_MAGIC_SNAP, "std_perf_snap_delta");
  if (!v) return DV_ERR_ARG;
  *v = 0;
  if (!a || !b) return DV_ERR_HANDLE;
  if (b->t < a->t) {
    dv_set_error("std_perf_snap_delta: snapshots out of order (%lld after %lld)", (long long)a->t, (long long)b->t);
    return DV_ERR_ARG;
  }
  return snap_stat(a, b, name, stat, v);
}

typedef struct {
  char name[NAME_MAX_LEN];
  snap_t *a, *b;
} region_t;

static region_t* g_reg_r;
static int g_nreg_r, g_cap_r;

// Register named interval region [ha, hb] for report and region_stat queries (takes ownership).
DV_API int std_perf_region_add(const char* name, void* ha, void* hb) {
  snap_t* a = (snap_t*)dv_check_handle(ha, STD_MAGIC_SNAP, "std_perf_region_add");
  snap_t* b = (snap_t*)dv_check_handle(hb, STD_MAGIC_SNAP, "std_perf_region_add");
  if (!a || !b) return DV_ERR_HANDLE;
  if (!name || !*name) {
    dv_set_error("std_perf_region_add: empty region name");
    return DV_ERR_ARG;
  }
  if (g_nreg_r == g_cap_r) {
    int nc = g_cap_r ? 2 * g_cap_r : 16;
    region_t* nr = (region_t*)realloc(g_reg_r, (size_t)nc * sizeof *nr);
    if (!nr) {
      dv_set_error("std_perf_region_add: out of memory");
      return DV_ERR_NOMEM;
    }
    g_reg_r = nr;
    g_cap_r = nc;
  }
  snprintf(g_reg_r[g_nreg_r].name, NAME_MAX_LEN, "%s", name);
  g_reg_r[g_nreg_r].a = a;
  g_reg_r[g_nreg_r].b = b;
  g_nreg_r++;
  return DV_OK;
}

// Return the number of closed regions registered so far.
DV_API int std_perf_region_count(void) { return g_nreg_r; }

// Return the name of registered region i ("" if out of range).
DV_API const char* std_perf_region_name(int i) {
  return dv_ret_str((i >= 0 && i < g_nreg_r) ? g_reg_r[i].name : "");
}

// Query interval statistic stat of metric name inside the most recent region named region.
DV_API int std_perf_region_stat(const char* region, const char* name, const char* stat, double* v) {
  int i;
  if (!v) return DV_ERR_ARG;
  *v = 0;
  if (!region) return DV_ERR_ARG;
  for (i = g_nreg_r - 1; i >= 0; i--)
    if (!strcmp(g_reg_r[i].name, region)) return snap_stat(g_reg_r[i].a, g_reg_r[i].b, name, stat, v);
  dv_set_error("std_perf_region_stat: no region '%s'", region);
  return DV_ERR_NOTFOUND;
}

// Query interval statistic stat of metric name inside registered region index i.
DV_API int std_perf_region_stat_i(int i, const char* name, const char* stat, double* v) {
  if (!v) return DV_ERR_ARG;
  *v = 0;
  if (i < 0 || i >= g_nreg_r) {
    dv_set_error("std_perf_region_stat_i: no region %d", i);
    return DV_ERR_NOTFOUND;
  }
  return snap_stat(g_reg_r[i].a, g_reg_r[i].b, name, stat, v);
}

static void regions_free(void) {
  int i;
  for (i = 0; i < g_nreg_r; i++) {
    snap_free(g_reg_r[i].a);
    snap_free(g_reg_r[i].b);
  }
  free(g_reg_r);
  g_reg_r = NULL;
  g_nreg_r = g_cap_r = 0;
}

static void regions_report(FILE* f, int json, const char* glob) {
  int r, i;
  static const char* hs[] = {"count", "mean", "p50", "p90", "p99", "max"};
  if (json) fprintf(f, ", \"regions\": [");
  for (r = 0; r < g_nreg_r; r++) {
    const region_t* g = &g_reg_r[r];
    int first = 1;
    if (json) {
      fprintf(f, "%s\n  {\"name\": ", r ? "," : "");
      json_str(f, g->name);
      fprintf(f, ", \"t0\": %lld, \"t1\": %lld, \"metrics\": [", (long long)g->a->t, (long long)g->b->t);
    } else {
      fprintf(f, "region %s [%lld, %lld)\n", g->name, (long long)g->a->t, (long long)g->b->t);
    }
    for (i = 0; i < g->b->n; i++) {
      const snap_ent_t* eb = &g->b->e[i];
      const perf_t* p = eb->p;
      double x;
      int k;
      if (!glob_match(glob, p->name)) continue;
      if (json) {
        fprintf(f, "%s\n    {\"name\": ", first ? "" : ",");
        json_str(f, p->name);
        fprintf(f, ", \"kind\": \"%s\"", kind_name[p->kind]);
      } else {
        fprintf(f, "  %-38s %-5s", p->name, kind_name[p->kind]);
      }
      first = 0;
      switch (p->kind) {
        case K_HIST:
        case K_SPAN:
        case K_GAUGE:
          for (k = 0; k < 6; k++) {
            snap_stat(g->a, g->b, p->name, hs[k], &x);
            fprintf(f, json ? ", \"%s\": %.4f" : " %s=%.2f", hs[k], x);
          }
          if (p->kind == K_SPAN) {
            snap_stat(g->a, g->b, p->name, "throughput", &x);
            fprintf(f, json ? ", \"throughput\": %.6f" : " tput=%.4f", x);
            snap_stat(g->a, g->b, p->name, "outstanding_mean", &x);
            fprintf(f, json ? ", \"outstanding_mean\": %.4f" : " out_mean=%.2f", x);
            snap_stat(g->a, g->b, p->name, "aborted", &x);
            fprintf(f, json ? ", \"aborted\": %.0f" : " aborted=%.0f", x);
          }
          break;
        case K_RATE:
          snap_stat(g->a, g->b, p->name, "total", &x);
          fprintf(f, json ? ", \"total\": %.4f" : " total=%.0f", x);
          snap_stat(g->a, g->b, p->name, "per_tick", &x);
          fprintf(f, json ? ", \"per_tick\": %.6f" : " per_tick=%.4f", x);
          break;
        case K_BINS:
          for (k = 0; k < p->nbins; k++) {
            snap_stat(g->a, g->b, p->name, p->bin_names[k], &x);
            if (json) {
              fprintf(f, ", ");
              json_str(f, p->bin_names[k]);
              fprintf(f, ": %.0f", x);
            } else {
              fprintf(f, " %s=%.0f", p->bin_names[k], x);
            }
          }
          break;
        case K_COUNTER:
        case K_RATIO:
          snap_stat(g->a, g->b, p->name, "value", &x);
          fprintf(f, json ? ", \"value\": %.6f" : " value=%.4f", x);
          break;
      }
      if (json) fprintf(f, "}");
      else fputc('\n', f);
    }
    if (json) fprintf(f, "]}");
  }
  if (json) fprintf(f, "\n]");
}
