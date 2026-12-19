//------------------------------------------------------------------------------
//
// FILE: before.sv
//
// Shallow Test Hierarchy (fnd-shallow-hierarchy) — Intentional BEFORE smell baseline documented with UVM-style NaturalDocs.
//
//------------------------------------------------------------------------------

`include "uvm_macros.svh"
import uvm_pkg::*;
//----------------------------------------------------------------------------
// Class: mc_env
//
// BEFORE: every variant of the memory-controller test is a class, and each new
// variant extends the last one. Five extends links separate uvm_test from the
// most specific test, and every test class below base_test has a build_phase
// whose whole body is super.build_phase plus one assignment.
//----------------------------------------------------------------------------
class mc_env extends uvm_env;
  `uvm_component_utils(mc_env)
  int unsigned mem_kb = 16;      bit ecc_en = 1'b0;
  int unsigned stress_len = 100; int unsigned seed_knob = 0;
  // Function: new
  //
  // Constructs `mc_env`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
endclass
//----------------------------------------------------------------------------
// Class: base_test
//
// Level 1. The only test class here that builds anything.
//----------------------------------------------------------------------------
class base_test extends uvm_test;
  `uvm_component_utils(base_test)
  mc_env env;
  // Function: new
  //
  // Constructs `base_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = mc_env::type_id::create("env", this);
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: mc_test
//
// Level 2. Changing the 256 below changes it for the four classes that descend
// from mc_test, and none of those four names a memory size, so the decision is
// not visible from the classes it reaches.
//----------------------------------------------------------------------------
class mc_test extends base_test;
  `uvm_component_utils(mc_test)
  // Function: new
  //
  // Constructs `mc_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase); env.mem_kb = 256;
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: mc_ecc_test
//
// Level 3.
//----------------------------------------------------------------------------
class mc_ecc_test extends mc_test;
  `uvm_component_utils(mc_ecc_test)
  // Function: new
  //
  // Constructs `mc_ecc_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase); env.ecc_en = 1'b1;
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: mc_perf_test
//
// Level 3 as well, a sibling: a long run without ECC. It reaches the same knob
// as mc_ecc_stress_test below, from a different branch of the same chain.
//----------------------------------------------------------------------------
class mc_perf_test extends mc_test;
  `uvm_component_utils(mc_perf_test)
  // Function: new
  //
  // Constructs `mc_perf_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase); env.stress_len = 4000;
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: mc_ecc_stress_test
//
// Level 4.
//----------------------------------------------------------------------------
class mc_ecc_stress_test extends mc_ecc_test;
  `uvm_component_utils(mc_ecc_stress_test)
  // Function: new
  //
  // Constructs `mc_ecc_stress_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase); env.stress_len = 10000;
  endfunction
endclass
//----------------------------------------------------------------------------
// Class: mc_ecc_stress_seed7_test
//
// Level 5. The name carries the three knobs the chain accumulated, and the
// class body carries only the last of them.
//----------------------------------------------------------------------------
class mc_ecc_stress_seed7_test extends mc_ecc_stress_test;
  `uvm_component_utils(mc_ecc_stress_seed7_test)
  // Function: new
  //
  // Constructs `mc_ecc_stress_seed7_test`.
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase); env.seed_knob = 7;
  endfunction
endclass
// Six test classes on five levels for five runnable variants. Reading what
// mc_ecc_stress_seed7_test configures means reading four other classes.
