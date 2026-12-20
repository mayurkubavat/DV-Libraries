# Abstract BFM Boundary

Entry: `catalog/cfg-abstract-bfm.md`. Smell removed: `catalog/cfg-parameter-leakage.md`.

`before.sv` drives one bus protocol at two widths. `bus_if` is parameterized on `DW` and `AW`, so
the driver's virtual interface handle is, so `bus_driver` is, so `bus_agent` is. The environment
declares `bus_agent #(32, 16)` and `bus_agent #(64, 40)`, unrelated types that cannot share an
array.

## Refactoring steps

1. **Declare the contract.** Add `virtual class bus_bfm extends uvm_object` with a `pure virtual`
   method per operation the class world needs: `drive`, plus `data_width` for the parameter
   read.
2. **Move the pin-touching code into the interface.** Declare `class bfm_impl extends bus_bfm`
   inside `bus_if`, put the clock wait and signal assignments there, and construct one
   `bfm_impl` as a member. `DW` and `AW` are in lexical scope, so the implementation
   captures them without any class naming them.
3. **Depend on the abstraction.** Delete the parameter lists from `bus_driver` and `bus_agent` and
   give each a `bus_bfm bfm` member. Each null-checks it in `build_phase` before the agent passes
   it down.
4. **Publish at the boundary.** The top module does one `uvm_config_db#(bus_bfm)::set` per
   interface instance and the environment a matching `get`. The example stops short of that module,
   which needs a clock generator and a DUT.

## Outcome

Two parameterized agent types become one. `soc_env` holds `bus_agent agts[string]`, builds one
agent per published BFM, naming no width, and fatals on a missing key. The widths move to the omitted top module, which
instantiates `bus_if #(32, 16)` and `bus_if #(64, 40)` and publishes each `bfm`.

## Tool notes

Both files parse under Verible, including the class inside the interface the pattern depends on.
Verilator lint is best effort, logged in `build/verilator.log`, not blocking. It stops on
`before.sv` at `UNSUPPORTED: virtual interface never assigned any actual interface`, and warns
`UNDRIVEN` on `after.sv`'s pure virtual `data_width`. Neither is a defect here.
