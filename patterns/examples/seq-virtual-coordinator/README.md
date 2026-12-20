# Virtual Sequence Coordinator

Entry: `catalog/seq-virtual-coordinator.md`. Smell removed: `catalog/seq-layer-reach-through.md`.

A test coordinates two agents. The CPU agent writes a control register that arms a DMA engine,
and the DMA agent runs the transfer. In `before.sv` it is split between `dma_test` and
`dma_xfer_seq`, and both reach through the hierarchy. The four reach-throughs are marked
`REACH 1 of 4` to `REACH 4 of 4`.

## Refactoring steps

1. **List every cross-agent reference.** `dma_test` writes four paths through `env`, each naming
   two components below it: `env.cpu_agt.drv` twice, `env.dma_agt.mon` once and `env.dma_agt.sqr`
   once. `dma_xfer_seq` holds another agent's `bus_driver` and writes its `ctrl`.
2. **Give the coordinating sequence its handles.** `dma_vseq` holds `cpu_sqr` and `dma_sqr`, and
   nothing else.
3. **Move the coordination into it.** `dma_vseq.body` runs `cpu_reg_write_seq` then
   `dma_transfer_seq`, each on its own sequencer.
4. **Delete the reach-throughs.** The two per-agent sequences each name one sequencer, their own,
   and `dma_test.run_phase` is one statement, `env.vseq.body()`.
5. **Wire it in the environment.** `sys_env.connect_phase` sets both sequencer handles, which
   `build_phase` cannot do because a child's sub-components do not exist yet.

## Count

`before.sv` holds 8 classes in 74 lines, `after.sv` 10 in 78.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052. Both share one `bus_agent`,
`bus_driver` and `bus_monitor` class rather than a pair of each, to stay under the 80-line
ceiling.

The stub has no pull port, no `start` and no `get_next_item`, so `bus_sqr` holds a queue with
`put` and a sequence runs by calling `body()`. Nothing drains that queue, and with no pins
`last_item` is never set on either side. `after.sv` leaves that field in place and reads it
nowhere. Where a bench needs the engine to signal completion rather than the register write
returning, `dma_vseq` names the analysis-imp component that would carry it in a comment rather
than building one.
