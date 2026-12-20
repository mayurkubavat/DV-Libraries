# Composition over Inheritance

Entry: `catalog/fnd-compose-over-inherit.md`. Smell removed:
`catalog/fnd-clipboard-inheritance.md`.

`before.sv` gives a packet driver two optional behaviours, rate limiting and error injection, by
subclassing. Each behaviour is a class and the combination is a third, so `pkt_driver`,
`pkt_driver_rate`, `pkt_driver_err` and `pkt_driver_rate_err` cover two behaviours between them.

`pkt_driver_rate_err` is the clone. Single inheritance lets it name one parent, so it extends
`pkt_driver_rate` and copies the error-injection body out of `pkt_driver_err`. The copies then
drift. `pkt_driver_err::drive` counts before it tests the counter, so packet zero is clean; the
copy tests before it counts and still corrupts packet zero. The fix reached one copy.

## Refactoring steps

1. **Extract the varying behaviour into a policy interface.** `virtual class pkt_policy extends
   uvm_object` declares `pure virtual task apply(ref pkt_item it)` and nothing else. It carries no
   factory registration, because an abstract class cannot be constructed.
2. **Move each copy into one policy class.** `rate_policy`, `err_policy` and `log_policy` each hold
   one behaviour and its own state. The error rule now exists once, in its fixed form.
3. **Make the component hold a list.** `pkt_driver` declares `pkt_policy policies[$]`, null-checks
   each entry in `build_phase`, and applies them in list order through the abstract base. The
   environment pushes whatever subset a test needs.

## Count

Four driver classes become one driver, one abstract base and three policies. Two behaviours cost
four classes before. Three behaviours cost five after, and cover all eight combinations of them.

## Tool notes

Both files parse under Verible and lint clean under Verilator with no warnings, logged in
`build/verilator.log`.
