# Layered Sequencer

Entry: `catalog/seq-layered-sequencer.md`. Smell removed: `catalog/seq-god-sequence.md`.

`before.sv` is an Ethernet-like stack driven by one sequence. `big_traffic_seq.body` builds a
packet, fragments it into frames with a CRC, and pushes link bytes. The first two are protocol
layers, the third the byte framing; the class carries four knobs, two per protocol layer. The
packet header appears three times there, marked `HEADER 1 of 3` to `HEADER 3 of 3`.

## Refactoring steps

1. **List the concerns.** Of the three marked `SMELL` in `body()`, two are protocol layers.
2. **Give each layer its own item and sequence.** `pkt_seq` makes a `pkt_item`; `frame_seq`
   fragments bytes into `frame_item`s with a CRC.
3. **Move each knob to the sequence that owns it.** `pkt_seq` keeps `n_words` and `etype`,
   `frame_seq` keeps `mtu` and `crc_on`.
4. **Move each format into one class.** The packet header lives in `pkt_item.serialize` alone, so
   two of the three edit sites collapse into one; the third is the dropped byte layer's.
5. **Add the translation component and simplify the test.** `pkt_to_frame_layer` pulls a `pkt_item`
   and runs a `frame_seq` over its bytes; `eth_test` starts `pkt_seq` and sets one knob, not three.

## Count

`before.sv` holds 4 classes in 65 lines, `after.sv` 7 in 79.

## Tool notes

Both sides parse under Verible and lint clean under Verilator 5.052. `pkt_item.etype` carries an
initializer because Verilator reports `UNDRIVEN` for a field written only through a handle.

The stub has no `uvm_seq_item_pull_port`, no `start` and no `get_next_item`, so each layer's
sequencer is a local class extending `uvm_sequencer#(T)` holding a queue with `put` and `get`,
written once as a parameterized `q_sequencer#(T)` typedefed for both layers. A sequence is run by
calling `body()`.

The byte-level driver is left out of both sides, so `before.sv` ends at a byte item and `after.sv`
at a frame item, one layer fewer.
