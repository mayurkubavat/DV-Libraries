// dv_dpi_common.c - error reporting, string return ring, handle checks.
#include "dv_dpi.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__cplusplus)
#define DV_TLS thread_local
#else
#define DV_TLS _Thread_local
#endif

#define DV_RING 8
#define DV_RING_LEN 4096

static DV_TLS char g_err[1024];
static DV_TLS char g_ring[DV_RING][DV_RING_LEN];
static DV_TLS char* g_big[DV_RING];
static DV_TLS unsigned g_ring_idx;

void dv_set_error(const char* fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(g_err, sizeof g_err, fmt, ap);
  va_end(ap);
}

const char* dv_ret_str(const char* s) {
  unsigned i = (g_ring_idx++) % DV_RING;
  size_t n;
  if (!s) s = "";
  n = strlen(s);
  free(g_big[i]);
  g_big[i] = NULL;
  if (n < DV_RING_LEN) {
    memcpy(g_ring[i], s, n + 1);
    return g_ring[i];
  }
  g_big[i] = (char*)malloc(n + 1);
  if (!g_big[i]) return "";
  memcpy(g_big[i], s, n + 1);
  return g_big[i];
}

void* dv_check_handle(void* h, uint32_t magic, const char* fn) {
  dv_hdr_t* hdr = (dv_hdr_t*)h;
  if (!hdr) {
    dv_set_error("%s: null handle", fn);
    return NULL;
  }
  if (hdr->magic != magic) {
    dv_set_error("%s: invalid or freed handle (magic 0x%08x)", fn, hdr->magic);
    return NULL;
  }
  return h;
}

size_t dv_arr_len(const svOpenArrayHandle a) {
  int n = svSize(a, 1);
  return n < 0 ? 0 : (size_t)n;
}

uint8_t* dv_arr_bytes(const svOpenArrayHandle a) {
  return (uint8_t*)svGetArrayPtr(a);
}

DV_API const char* dv_dpi_last_error(void) { return dv_ret_str(g_err); }
DV_API void dv_dpi_clear_error(void) { g_err[0] = 0; }
DV_API const char* dv_dpi_version(void) { return "dv_dpi 0.1.0"; }

void dv_arr_get(const svOpenArrayHandle a, uint8_t* dst, size_t n) {
  uint8_t* p = dv_arr_bytes(a);
  size_t i;
  int lo = svLow(a, 1);
  if (p) {
    memcpy(dst, p, n);
    return;
  }
  for (i = 0; i < n; i++) dst[i] = *(uint8_t*)svGetArrElemPtr1(a, lo + (int)i);
}

void dv_arr_put(const svOpenArrayHandle a, const uint8_t* src, size_t n) {
  uint8_t* p = dv_arr_bytes(a);
  size_t i;
  int lo = svLow(a, 1);
  if (p) {
    memcpy(p, src, n);
    return;
  }
  for (i = 0; i < n; i++) *(uint8_t*)svGetArrElemPtr1(a, lo + (int)i) = src[i];
}

int dv_arr_n(const svOpenArrayHandle a, int n, size_t* out, const char* fn) {
  size_t sz = dv_arr_len(a);
  if (n < 0) { *out = sz; return DV_OK; }
  if ((size_t)n > sz) {
    dv_set_error("%s: length %d exceeds array size %zu", fn, n, sz);
    return DV_ERR_ARG;
  }
  *out = (size_t)n;
  return DV_OK;
}
