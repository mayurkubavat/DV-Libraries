# Driver as Protocol State Machine

Entry: `catalog/agt-driver-state-machine.md`. Smell removed:
`catalog/agt-whole-driver-override.md`.

`before.sv` is a link-layer driver whose whole protocol is one `case (state)` inside one
`run_phase` of 20 lines, with arms for IDLE, ADDR, DATA and RESP. A user wanting a bad response
writes `link_driver_bad_resp extends link_driver` and copies all 20 lines to change 2 of them.

## Refactoring steps

1. **Give each state a class.** `link_state` is an abstract base with `pure virtual task run` and
   `pure virtual function link_state next`; `idle_state`, `addr_state`, `data_state` and
   `resp_state` are one case arm each.
2. **Make the loop state-agnostic.** `run_phase` becomes `st.run(this, it); st = st.next(this);`.
   It holds no `case` and names only its starting state.
3. **Create the states through the factory.** The driver's `build_phase` fills
   `link_state states[string]`, and each state's `next` looks its successor up there, so replacing
   an entry redirects the machine.
4. **Delete the copied subclass.** `link_driver_bad_resp` is gone. `bad_resp_state extends
   resp_state` replaces it, overriding one method.

## Count

`run_phase` goes from 20 lines to 6. The variant goes from a 20-line copied method to a 5-line
class holding a constructor and the one overriding method. The file goes from 3 classes to 9.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052. Three stub limits shaped it.
The stub has no factory override API and its `get_type()` returns null, so the real call,
`set_type_override_by_type(resp_state::get_type(), bad_resp_state::get_type())`, is named in a
comment and `link_test` demonstrates the swap by assigning `drv.states["RESP"]`. It sits in
`end_of_elaboration_phase` because the driver's own `build_phase` runs later and would overwrite
it. `link_state` carries no `` `uvm_object_utils ``, because the stub registry constructs its
parameter and an abstract class cannot be constructed. Verilator rejects a `for` initializer
assigning to a member select, so `data_state` advances `drv.beat` in a `while` loop.
