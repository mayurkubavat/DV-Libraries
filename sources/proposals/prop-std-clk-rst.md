# std_clk_rst API Proposal

## std_clk_if (Clock Agent)
- `function void set_freq(real period_ps, real jitter_ps = 0)`: Change frequency on-the-fly.
- `function void set_phase(real offset_ps)`: Shift phase.
- `function void inject_glitch(int pulses, real glitch_period_ps)`: Inject glitches.
- `function void stop_clock()`: Immediately stop.
- `function void start_clock()`: Resume clock.
- `function void set_ppm_drift(real drift_per_cycle)`: Simulate PLL drift.

## std_rst_if (Reset Agent)
- `function void assert_rst(time duration)`: Assert reset for N time.
- `function void set_polarity(bit active_high)`: Configure polarity.
- `function void set_sync_mode(bit sync_deassert)`: Configure deassertion timing relative to posedge clock.

## std_uvm_clk_rst_monitor (UVM Component)
- `monitor_frequency()`: Check for PPM drift/glitch violations.
- `monitor_reset_seq()`: Ensure reset deassertion occurs relative to stable clocks.

