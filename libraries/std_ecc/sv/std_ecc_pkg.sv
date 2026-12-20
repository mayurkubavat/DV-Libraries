//------------------------------------------------------------------------------
//
// PACKAGE: std_ecc_pkg
//
// Reusable SystemVerilog and UVM ECC and CRC verification package providing
// parameterized Extended Hamming SECDED encoding/decoding (<std_ecc_secded>),
// standard and custom Rocksoft CRC/parity calculation (<std_ecc_crc>),
// deterministic single/double-bit and PPM error injection
// (<std_ecc_injector>), sequence/analysis items (<std_ecc_item>), and passive
// combinational/pipelined decoder monitoring (<std_ecc_monitor>). Pair with
// <std_ecc_if> compiled prior to this package.
//
// CONTRACT
//   See <std_ecc_types.svh> for the normative clause list.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_PKG_SV
`define STD_ECC_PKG_SV

package std_ecc_pkg;

  timeunit 1ns;
  timeprecision 1ps;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  `include "std_ecc_types.svh"
  `include "std_ecc_secded.svh"
  `include "std_ecc_crc.svh"
  `include "std_ecc_injector.svh"
  `include "std_ecc_item.svh"
  `include "std_ecc_monitor.svh"

endpackage : std_ecc_pkg

`endif // STD_ECC_PKG_SV
