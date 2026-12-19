`include "uvm_macros.svh"
import uvm_pkg::*;
// AFTER: two test classes on two levels. base_test builds the environment,
// mc_test is the only concrete test, and the variation lives in a config object
// filled from a table keyed on a variant string. A new variant is a row.
class mc_test_cfg extends uvm_object;
  `uvm_object_utils(mc_test_cfg)
  int unsigned mem_kb = 256;     bit ecc_en = 1'b0;
  int unsigned stress_len = 100; int unsigned seed_knob = 0;
  function new(string name = "mc_test_cfg"); super.new(name); endfunction
endclass
class mc_env extends uvm_env;
  `uvm_component_utils(mc_env)
  mc_test_cfg cfg;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(mc_test_cfg)::get(this, "", "cfg", cfg)) `uvm_fatal("MC", "no mc_test_cfg")
  endfunction
endclass
// Behaviour no knob expresses stays in a sequence, swapped by factory override.
class mc_seq extends uvm_sequence;
  `uvm_object_utils(mc_seq)
  function new(string name = "mc_seq"); super.new(name); endfunction
  virtual task body();
    `uvm_info("MC", "back-to-back reads", UVM_LOW)
  endtask
endclass
class mc_stress_seq extends mc_seq;
  `uvm_object_utils(mc_stress_seq)
  function new(string name = "mc_stress_seq"); super.new(name); endfunction
  virtual task body();
    `uvm_info("MC", "mixed traffic against refresh", UVM_LOW)
  endtask
endclass
class base_test extends uvm_test;
  `uvm_component_utils(base_test)
  mc_env env;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = mc_env::type_id::create("env", this);
  endfunction
  virtual task run_phase(uvm_phase phase);
    // In real UVM a type override on mc_seq makes this create return the
    // replacement. The stub has no sequencer, so start() is elided.
    mc_seq seq = mc_seq::type_id::create("seq");
    seq.body();
  endtask
endclass
// Level 2 and the last one. Every variant before.sv spelled as a class is a row.
class mc_test extends base_test;
  `uvm_component_utils(mc_test)
  mc_test_cfg cfg;
  string      variant;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    cfg = mc_test_cfg::type_id::create("cfg");
    if (!uvm_config_db#(string)::get(this, "", "VARIANT", variant))
      `uvm_fatal("MC", "no VARIANT string set for mc_test")
    case (variant)                                            // ecc / len / seed
      "mc_base":             ;                                //   0 /   100 / 0
      "mc_ecc":              cfg.ecc_en = 1'b1;               //   1 /   100 / 0
      "mc_perf":             cfg.stress_len = 4000;           //   0 /  4000 / 0
      "mc_ecc_stress": begin cfg.ecc_en = 1'b1; cfg.stress_len = 10000;
        // This variant also wants different traffic, which is behaviour and not
        // a value, so it swaps the sequence by factory call. In UVM, but not in
        // this stub, which has no override API and whose get_type() returns null:
        //   set_type_override_by_type(mc_seq::get_type(), mc_stress_seq::get_type());
      end
      "mc_ecc_stress_seed7": begin cfg.ecc_en = 1'b1; cfg.stress_len = 10000;
                                   cfg.seed_knob = 7; end
      default: `uvm_fatal("MC", "unknown variant string")
    endcase
    uvm_config_db#(mc_test_cfg)::set(this, "env", "cfg", cfg);
  endfunction
endclass
