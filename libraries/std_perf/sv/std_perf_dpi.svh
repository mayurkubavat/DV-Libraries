//------------------------------------------------------------------------------
// File: std_perf_dpi.svh
//
// Raw DPI-C imports binding <std_perf_pkg> to ~libstd_perf.so~ (c/std_perf.c).
//------------------------------------------------------------------------------
`ifndef STD_PERF_DPI_SVH
`define STD_PERF_DPI_SVH

import "DPI-C" function string  dv_dpi_last_error();

import "DPI-C" function void    std_perf_roi(int enable);
import "DPI-C" function int     std_perf_roi_on();
import "DPI-C" function int     std_perf_count();
import "DPI-C" function int     std_perf_enable(chandle h, int en);
import "DPI-C" function chandle std_perf_find(string name);
import "DPI-C" function string  std_perf_name(chandle h);
import "DPI-C" function string  std_perf_kind(chandle h);
import "DPI-C" function chandle std_perf_at(int i);
import "DPI-C" function int     std_perf_glob(string g, string s);

import "DPI-C" function chandle std_perf_hist_new(string name);
import "DPI-C" function void    std_perf_set_hist_bits(int bits);
import "DPI-C" function int     std_perf_hist_bits(chandle h, int bits);
import "DPI-C" function void    std_perf_hist_rec(chandle h, longint v);
import "DPI-C" function void    std_perf_hist_rec_n(chandle h, longint v, longint n);
import "DPI-C" function int     std_perf_hist_merge(chandle dst, chandle src);
import "DPI-C" function int     std_perf_hist_load(chandle h, input longint counts[], input int nb, input int bits,
                                                   input longint n, input real sum, input real sumsq,
                                                   input longint mn, input longint mx);
import "DPI-C" function int     std_perf_hist_add_bucket(chandle h, int bits, int idx, longint cnt);
import "DPI-C" function int     std_perf_hist_add_summary(chandle h, longint n, real sum, real sumsq,
                                                          longint mn, longint mx);

import "DPI-C" function chandle std_perf_span_new(string name);
import "DPI-C" function int     std_perf_span_begin(chandle h, longint key, longint t);
import "DPI-C" function longint std_perf_span_end(chandle h, longint key, longint t);
import "DPI-C" function int     std_perf_span_cancel(chandle h, longint key, longint t);
import "DPI-C" function longint std_perf_span_outstanding(chandle h);
import "DPI-C" function longint std_perf_span_open_for(chandle h, longint key);
import "DPI-C" function longint std_perf_span_oldest_age(chandle h, longint t);
import "DPI-C" function int     std_perf_span_weight(chandle h, longint n);
import "DPI-C" function longint std_perf_span_abort_all(chandle h, longint t);
import "DPI-C" function int     std_perf_span_batch(chandle h, input byte unsigned ops[], input longint keys[],
                                                    input longint ts[], input int n);
import "DPI-C" function int     std_perf_span_load(chandle h, input longint counts[], input int nb, input int bits,
                                                   input longint n, input real sum, input real sumsq,
                                                   input longint mn, input longint mx, input longint begins,
                                                   input longint open_now, input longint out_max,
                                                   input real out_area, input longint t0, input longint t1,
                                                   input longint reorders, input longint unmatched,
                                                   input longint aborted, input longint weight);
import "DPI-C" function int     std_perf_span_set(chandle h, longint begins, longint open_now, longint out_max,
                                                  real out_area, longint t0, longint t1, longint reorders,
                                                  longint unmatched, longint aborted, longint weight);
import "DPI-C" function int     std_perf_span_set_off(chandle h, longint off_t);

import "DPI-C" function chandle std_perf_rate_new(string name, longint window, int keep_series);
import "DPI-C" function void    std_perf_rate_add(chandle h, longint t, real amount);
import "DPI-C" function int     std_perf_rate_series(chandle h, int idx, output real v);
import "DPI-C" function int     std_perf_rate_set_capacity(chandle h, real per_tick);
import "DPI-C" function void    std_perf_finalize();

import "DPI-C" function chandle std_perf_gauge_new(string name);
import "DPI-C" function void    std_perf_gauge_set(chandle h, longint t, longint level);
import "DPI-C" function void    std_perf_gauge_inc(chandle h, longint t, longint delta);
import "DPI-C" function longint std_perf_gauge_level(chandle h);
import "DPI-C" function void    std_perf_gauge_add(chandle h, longint level, longint ticks);
import "DPI-C" function void    std_perf_gauge_reset_level(chandle h, longint t);

import "DPI-C" function chandle std_perf_bins_new(string name, string csv_names);
import "DPI-C" function void    std_perf_bins_inc(chandle h, int idx);
import "DPI-C" function void    std_perf_bins_add(chandle h, int idx, longint n);

import "DPI-C" function chandle std_perf_counter_new(string name);
import "DPI-C" function void    std_perf_counter_add(chandle h, longint n);

import "DPI-C" function chandle std_perf_ratio_new(string name, string num, string num_stat,
                                                   string den, string den_stat);

import "DPI-C" function void    std_perf_set_max_label_sets(int n);
import "DPI-C" function chandle std_perf_child(chandle h, string labels);
import "DPI-C" function int     std_perf_child_overflows(chandle h);
import "DPI-C" function int     std_perf_child_count(chandle h);
import "DPI-C" function chandle std_perf_child_at(chandle h, int i);
import "DPI-C" function chandle std_perf_parent(chandle h);
import "DPI-C" function string  std_perf_label(chandle h, string key);
import "DPI-C" function int     std_perf_class_stat(chandle h, string key, string val, string stat, output real v);

import "DPI-C" function int     std_perf_reset(chandle h);
import "DPI-C" function void    std_perf_reset_all();
import "DPI-C" function int     std_perf_stat(string name, string stat, output real v);
import "DPI-C" function int     std_perf_stat_h(chandle h, string stat, output real v);
import "DPI-C" function int     std_perf_report(string file, string glob);

import "DPI-C" function int     std_perf_trace_open(string file, string glob, longint max_events, real scale);
import "DPI-C" function void    std_perf_trace_mark(string name, longint t);
import "DPI-C" function longint std_perf_trace_close();

import "DPI-C" function chandle std_perf_snap_take(longint t);
import "DPI-C" function void    std_perf_snap_free(chandle h);
import "DPI-C" function longint std_perf_snap_time(chandle h);
import "DPI-C" function int     std_perf_snap_delta(chandle ha, chandle hb, string name, string stat, output real v);

import "DPI-C" function int     std_perf_region_add(string name, chandle ha, chandle hb);
import "DPI-C" function int     std_perf_region_count();
import "DPI-C" function string  std_perf_region_name(int i);
import "DPI-C" function int     std_perf_region_stat(string region, string name, string stat, output real v);
import "DPI-C" function int     std_perf_region_stat_i(int i, string name, string stat, output real v);

import "DPI-C" function void    std_perf_free_all();
import "DPI-C" function real    std_perf_wall();

`endif // STD_PERF_DPI_SVH
