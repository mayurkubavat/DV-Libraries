`include "uvm_macros.svh"
import uvm_pkg::*;
class smoke_cfg extends uvm_object;
  `uvm_object_utils(smoke_cfg)
  int unsigned depth = 4;
  function new(string name = "smoke_cfg"); super.new(name); endfunction
endclass
