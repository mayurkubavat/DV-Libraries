# Test-Intent Oracle

Entry: `catalog/seq-test-intent-oracle.md`. Smell removed: `catalog/seq-test-that-cannot-fail.md`.

In `before.sv` an interrupt-controller test drives request masks whose constraint has been
tightened to `4'h0`, so no source ever requests, the monitor publishes nothing, the scoreboard
compares nothing, and the run prints no `uvm_error`. Three SMELL comments mark the constraint,
the starved compare and the test that declares nothing.

## Refactoring steps

1. **Write down what the run must observe.** The mask-encoding assertion attempted once per
   sampled item, at least four interrupts raised, at least four scoreboard compares.
2. **Add an intent tracker.** `intent_tracker` keeps a declared minimum and an observed count per
   name, and its `check_phase` raises one `uvm_error` per name that fell short.
3. **Count at the observation points.** The monitor calls `hit` where it samples and where it
   publishes, the scoreboard where it compares.
4. **Declare the minimums before the stimulus runs.** Three `expect_min` calls in the test.

## Count

`before.sv` holds 5 classes in 66 lines, `after.sv` 6 in 79. The stimulus is unchanged, so the
after run meets `a_mask_legal` with 8, misses `irq_raised` and `sb_compares` with 0 against 4,
and prints two `uvm_error` lines naming those two.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052, with no stub change and no
suppression. Verible accepts `end endtask` and a statement on the `endfunction` line, which is
where the 80-line ceiling was won.

The stub has no assertion API, so Larson's form, a test declaring the assertions it expects to
exercise, is represented by the counter `a_mask_legal`, hit where the assertion would be
evaluated. The stub's `uvm_analysis_port::write` and `connect` are no-ops, so no item reaches
`irq_scoreboard.write`: the connection is structure the example shows, not delivery. The test
also stands in for a predictor and for pin sampling, which the stub cannot provide.
