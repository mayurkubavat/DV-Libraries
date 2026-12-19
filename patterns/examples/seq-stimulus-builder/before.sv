`include "uvm_macros.svh"
import uvm_pkg::*;
// BEFORE: pkt_factory is an Object Mother. Twelve static make_* functions cover three sizes,
// vlan on or off and CRC good or bad, and each one assigns every field. Three SMELL comments
// mark the mother, the growth and the call site. See README.
class pkt_item extends uvm_sequence_item;
  `uvm_object_utils(pkt_item)
  rand int size; rand bit vlan; rand bit crc_ok; rand bit prio;
  constraint c_size { size inside {[64:9216]}; }
  function new(string name = "pkt_item"); super.new(name); endfunction
endclass
// SMELL 1 of 3: one function per combination, 3 sizes x 2 vlan x 2 crc, so twelve of them. Each
// pins prio to 0 and assigns every other field, so no packet built here is random and c_size is
// never solved.
class pkt_factory extends uvm_object;
  `uvm_object_utils(pkt_factory)
  function new(string name = "pkt_factory"); super.new(name); endfunction
  static function pkt_item make_small(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 64; p.vlan = 0; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_large(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 1518; p.vlan = 0; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_jumbo(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 9000; p.vlan = 0; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_small_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 64; p.vlan = 1; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_large_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 1518; p.vlan = 1; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_jumbo_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 9000; p.vlan = 1; p.crc_ok = 1; p.prio = 0; return p; endfunction
  static function pkt_item make_small_bad_crc(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 64; p.vlan = 0; p.crc_ok = 0; p.prio = 0; return p; endfunction
  static function pkt_item make_large_bad_crc(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 1518; p.vlan = 0; p.crc_ok = 0; p.prio = 0; return p; endfunction
  static function pkt_item make_jumbo_bad_crc(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 9000; p.vlan = 0; p.crc_ok = 0; p.prio = 0; return p; endfunction
  static function pkt_item make_small_bad_crc_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 64; p.vlan = 1; p.crc_ok = 0; p.prio = 0; return p; endfunction
  static function pkt_item make_large_bad_crc_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 1518; p.vlan = 1; p.crc_ok = 0; p.prio = 0; return p; endfunction
  static function pkt_item make_jumbo_bad_crc_vlan(); pkt_item p = pkt_item::type_id::create("p");
    p.size = 9000; p.vlan = 1; p.crc_ok = 0; p.prio = 0; return p; endfunction
  // SMELL 2 of 3: the next test wants a high-priority small packet and adds make_small_hi_prio
  // here. Priority crosses the other three attributes, so the twelve become twenty-four.
endclass
class pkt_seq extends uvm_sequence#(pkt_item);
  `uvm_object_utils(pkt_seq)
  pkt_item sent[$];
  function new(string name = "pkt_seq"); super.new(name); endfunction
  // SMELL 3 of 3: neither call site says what its packet contains. The reader opens pkt_factory
  // to find out, and the first name joins three attributes into one identifier.
  task body(); sent.push_back(pkt_factory::make_small_bad_crc_vlan());
    sent.push_back(pkt_factory::make_jumbo()); endtask
endclass
class pkt_test extends uvm_test;
  `uvm_component_utils(pkt_test)
  pkt_seq seq;
  function new(string name, uvm_component parent); super.new(name, parent); endfunction
  function void build_phase(uvm_phase phase); super.build_phase(phase);
    seq = pkt_seq::type_id::create("seq"); endfunction
  task run_phase(uvm_phase phase); seq.body(); endtask
endclass
