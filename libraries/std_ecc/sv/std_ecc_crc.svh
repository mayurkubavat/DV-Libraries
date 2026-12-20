//------------------------------------------------------------------------------
//
// CLASS: std_ecc_crc
//
// Pure-SystemVerilog CRC and parity calculator supporting canonical profiles
// (`STD_CRC8_ATM`, `STD_CRC16_CCITT`, `STD_CRC32_IEEE`, `STD_CRC32C`),
// arbitrary 1..32-bit Rocksoft parameterized CRCs, and 1..64-bit even/odd
// parity reduction.
//
// Example:
//| byte unsigned msg[9] = '{"1","2","3","4","5","6","7","8","9"};
//| int unsigned c32 = std_ecc_crc::calc_crc(STD_CRC32_IEEE, msg);
//| bit par = std_ecc_crc::even_parity(64'hDEAD_BEEF_CAFE_BABE, 32'd64);
//
// CONTRACT
//   * [crc.profiles] <calc_crc> matches standard ASCII `"123456789"` check
//     digests: `STD_CRC8_ATM -> 8'hF4`, `STD_CRC16_CCITT -> 16'h29B1`,
//     `STD_CRC32_IEEE -> 32'hCBF4_3926`, and `STD_CRC32C -> 32'hE306_9283`.
//   * [crc.custom] <calc_custom_crc> evaluates any `1 .. 32`-bit Rocksoft
//     specification `(width, poly, init_val, refin, refout, xorout)` over a
//     byte array, masking the returned digest to `width` bits.
//   * [crc.parity] <even_parity> returns the XOR reduction of the lower
//     `width` bits (`1 .. 64`) of `val`, and <odd_parity> returns its bitwise
//     complement.
//
//------------------------------------------------------------------------------

`ifndef STD_ECC_CRC_SVH
`define STD_ECC_CRC_SVH

//------------------------------------------------------------------------------
// Class: std_ecc_crc
//
// UVM-registered CRC and parity reference utility class.
//------------------------------------------------------------------------------
class std_ecc_crc extends uvm_object;

  `uvm_object_utils(std_ecc_crc)

  // Function: new
  //
  // Creates a CRC and parity calculator object named ~name~.
  extern function new(string name = "std_ecc_crc");

  // Function: calc_crc
  //
  // Computes the CRC digest of ~data~ using canonical profile ~kind~.
  extern static function int unsigned calc_crc(
    std_crc_kind_e kind,
    byte unsigned  data[]
  );

  // Function: calc_custom_crc
  //
  // Computes a `width`-bit (`1 .. 32`) Rocksoft parameterized CRC digest over
  // ~data~ using ~poly~, ~init_val~, ~refin~, ~refout~, and ~xorout~.
  extern static function int unsigned calc_custom_crc(
    int unsigned  width,
    int unsigned  poly,
    int unsigned  init_val,
    bit           refin,
    bit           refout,
    int unsigned  xorout,
    byte unsigned data[]
  );

  // Function: even_parity
  //
  // Returns the even parity bit (XOR reduction) across the lower ~width~ bits
  // (`0 .. 64`) of ~val~.
  extern static function bit even_parity(
    logic [63:0] val,
    int unsigned width = 32'd64
  );

  // Function: odd_parity
  //
  // Returns the odd parity bit (`~even_parity(val, width)`) across the lower
  // ~width~ bits (`0 .. 64`) of ~val~.
  extern static function bit odd_parity(
    logic [63:0] val,
    int unsigned width = 32'd64
  );

  extern protected static function byte unsigned m_reflect8(byte unsigned b);
  extern protected static function int unsigned  m_reflect_w(
    int unsigned val,
    int unsigned width
  );

endclass : std_ecc_crc

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Constructs std_ecc_crc uvm_object.
function std_ecc_crc::new(string name = "std_ecc_crc");
  super.new(name);
endfunction : new

// Reverses bit order of an 8-bit unsigned byte.
function byte unsigned std_ecc_crc::m_reflect8(byte unsigned b);
  byte unsigned r;
  r = 8'h00;
  for (int unsigned i = 32'd0; i < 32'd8; i++) begin
    if (((b >> i) & 8'h01) != 8'h00) begin
      r |= (8'h01 << (32'd7 - i));
    end
  end
  return r;
endfunction : m_reflect8

// Reverses the lower width bits of val.
function int unsigned std_ecc_crc::m_reflect_w(
  int unsigned val,
  int unsigned width
);
  int unsigned r;
  r = 32'd0;
  for (int unsigned i = 32'd0; i < width; i++) begin
    if (((val >> i) & 32'd1) != 32'd0) begin
      r |= (32'd1 << (width - 32'd1 - i));
    end
  end
  return r;
endfunction : m_reflect_w

// Dispatches standard CRC profile parameters to calc_custom_crc.
function int unsigned std_ecc_crc::calc_crc(
  std_crc_kind_e kind,
  byte unsigned  data[]
);
  case (kind)
    STD_CRC8_ATM: begin
      return calc_custom_crc(
        .width    (32'd8),
        .poly     (32'h0000_0007),
        .init_val (32'h0000_0000),
        .refin    (1'b0),
        .refout   (1'b0),
        .xorout   (32'h0000_0000),
        .data     (data)
      );
    end
    STD_CRC16_CCITT: begin
      return calc_custom_crc(
        .width    (32'd16),
        .poly     (32'h0000_1021),
        .init_val (32'h0000_FFFF),
        .refin    (1'b0),
        .refout   (1'b0),
        .xorout   (32'h0000_0000),
        .data     (data)
      );
    end
    STD_CRC32_IEEE: begin
      return calc_custom_crc(
        .width    (32'd32),
        .poly     (32'h04C1_1DB7),
        .init_val (32'hFFFF_FFFF),
        .refin    (1'b1),
        .refout   (1'b1),
        .xorout   (32'hFFFF_FFFF),
        .data     (data)
      );
    end
    STD_CRC32C: begin
      return calc_custom_crc(
        .width    (32'd32),
        .poly     (32'h1EDC_6F41),
        .init_val (32'hFFFF_FFFF),
        .refin    (1'b1),
        .refout   (1'b1),
        .xorout   (32'hFFFF_FFFF),
        .data     (data)
      );
    end
    default: begin
      return 32'd0;
    end
  endcase
endfunction : calc_crc

// Evaluates parameterized Rocksoft bit-serial LFSR over data[].
function int unsigned std_ecc_crc::calc_custom_crc(
  int unsigned  width,
  int unsigned  poly,
  int unsigned  init_val,
  bit           refin,
  bit           refout,
  int unsigned  xorout,
  byte unsigned data[]
);
  int unsigned mask;
  int unsigned top_bit;
  int unsigned crc;
  int unsigned poly_m;

  if ((width == 32'd0) || (width > 32'd32)) begin
    return 32'd0;
  end

  mask    = (width == 32'd32) ? 32'hFFFF_FFFF : ((32'd1 << width) - 32'd1);
  top_bit = 32'd1 << (width - 32'd1);
  poly_m  = poly & mask;
  crc     = init_val & mask;

  foreach (data[i]) begin
    byte unsigned b;
    b = refin ? m_reflect8(data[i]) : data[i];
    for (int unsigned k = 32'd0; k < 32'd8; k++) begin
      int unsigned b_pos;
      bit          in_bit;
      bit          fb;
      b_pos  = 32'd7 - k;
      in_bit = bit'((b >> b_pos) & 8'h01);
      fb     = (((crc & top_bit) != 32'd0) ^ in_bit);
      crc    = (crc << 32'd1) & mask;
      if (fb) begin
        crc = crc ^ poly_m;
      end
    end
  end

  if (refout) begin
    crc = m_reflect_w(crc, width);
  end

  return (crc ^ xorout) & mask;
endfunction : calc_custom_crc

// Computes XOR reduction across lower width bits of val.
function bit std_ecc_crc::even_parity(
  logic [63:0] val,
  int unsigned width = 32'd64
);
  int unsigned w;
  bit          p;
  w = (width > 32'd64) ? 32'd64 : width;
  p = 1'b0;
  for (int unsigned i = 32'd0; i < w; i++) begin
    p ^= bit'(val[i]);
  end
  return p;
endfunction : even_parity

// Computes odd parity bit across lower width bits of val.
function bit std_ecc_crc::odd_parity(
  logic [63:0] val,
  int unsigned width = 32'd64
);
  return ~even_parity(val, width);
endfunction : odd_parity

`endif // STD_ECC_CRC_SVH
