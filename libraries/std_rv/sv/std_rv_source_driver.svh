//------------------------------------------------------------------------------
//
// CLASS: std_rv_source_driver
//
// Reset-aware parameterized UVM transmitter driving `valid` and `data` on
// <std_rv_if #(T)> from sequence items supplied via `seq_item_port`.
//
// CONTRACT
//   * [rv.src_rst] Drives `valid <= 1'b0` whenever `rst_n !== 1'b1`. If warm
//     `!rst_n` asserts during pre-beat bubbles or while awaiting `ready`, the
//     driver immediately clears `valid <= 1'b0`, increments `reset_aborts`, and
//     completes `item_done()` so the UVM sequencer never deadlocks.
//   * [rv.src_stable] Once `valid <= 1'b1` is asserted out of reset, holds both
//     `valid` and `data` strictly unchanged across clock edges until
//     `ready === 1'b1` (or warm `!rst_n`).
//   * [rv.src_bubbles] Inserts idle cycles prior to asserting `valid` according
//     to per-item `pre_bubbles` (when non-zero) or `m_cfg.bubble_mode`
//     (`STD_RV_ZERO_GAP`, `STD_RV_RANDOM_GAP`, `STD_RV_BURST_STALL`).
//
//------------------------------------------------------------------------------

`ifndef STD_RV_SOURCE_DRIVER_SVH
`define STD_RV_SOURCE_DRIVER_SVH

//------------------------------------------------------------------------------
// Class: std_rv_source_driver
//
// Active ready/valid source driver supporting zero-gap, random-gap, and
// burst-stall bubble profiles with clean warm-reset recovery.
//------------------------------------------------------------------------------
class std_rv_source_driver #(type T = logic [31:0]) extends uvm_driver #(std_rv_item #(T));

  `uvm_component_param_utils(std_rv_source_driver #(T))

  typedef std_rv_cfg #(T) cfg_t;

  const static string type_name = "std_rv_source_driver";

  protected std_rv_cfg #(T)  m_cfg;
  protected longint unsigned m_cycle        = 64'd0;
  protected longint unsigned m_driven_count = 64'd0;
  protected longint unsigned m_reset_aborts = 64'd0;
  protected int unsigned     m_burst_idx    = 32'd0;

  // Function: new
  //
  // Creates a new source driver component under ~parent~.
  function new(string name = "std_rv_source_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction : new

  // Function: get_type_name
  //
  // Returns the canonical class type name `"std_rv_source_driver"`.
  virtual function string get_type_name();
    return type_name;
  endfunction : get_type_name

  // Function: set_cfg
  //
  // Assigns configuration handle ~cfg~ directly prior to `run_phase`.
  virtual function void set_cfg(cfg_t cfg);
    m_cfg = cfg;
  endfunction : set_cfg

  // Function: get_cfg
  //
  // Returns the active <std_rv_cfg #(T)> handle used by this driver.
  extern virtual function cfg_t get_cfg();

  // Function: get_driven_count
  //
  // Returns total beats completed with `valid && ready` out of reset.
  extern virtual function longint unsigned get_driven_count();

  // Function: get_reset_aborts
  //
  // Returns total in-flight sequence items cleanly aborted by warm `!rst_n`.
  extern virtual function longint unsigned get_reset_aborts();

  // Function: build_phase
  //
  // Resolves `cfg` from `uvm_config_db` when not pre-assigned and validates `vif`.
  extern virtual function void build_phase(uvm_phase phase);

  // Task: run_phase
  //
  // Executes reset-aware sequence-item pull and synchronous ready/valid driving.
  extern virtual task run_phase(uvm_phase phase);

  extern protected function void m_drive_idle();
  extern protected function int unsigned m_compute_bubbles(std_rv_item #(T) item);
  extern protected task m_wait_bubbles(int unsigned bubbles, output bit aborted);
  extern protected task m_drive_item(std_rv_item #(T) item);
  extern protected task m_track_cycles();

endclass : std_rv_source_driver

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Returns the active configuration handle.
function std_rv_source_driver::cfg_t std_rv_source_driver::get_cfg();
  return m_cfg;
endfunction : get_cfg

// Returns total completed ready/valid beats.
function longint unsigned std_rv_source_driver::get_driven_count();
  return m_driven_count;
endfunction : get_driven_count

// Returns total in-flight items aborted by warm reset.
function longint unsigned std_rv_source_driver::get_reset_aborts();
  return m_reset_aborts;
endfunction : get_reset_aborts

// Retrieves and validates m_cfg and m_cfg.vif in build_phase.
function void std_rv_source_driver::build_phase(uvm_phase phase);
  super.build_phase(phase);
  if (m_cfg == null) begin
    if (!uvm_config_db #(std_rv_cfg #(T))::get(this, "", STD_RV_CFG_FIELD, m_cfg)) begin
      uvm_report_fatal("STD_RV_CFG",
        $sformatf("[%s] Missing std_rv_cfg in uvm_config_db under field '%s'",
          get_full_name(), STD_RV_CFG_FIELD),
        UVM_NONE);
      return;
    end
  end
  if (m_cfg.vif == null) begin
    uvm_report_fatal("STD_RV_CFG",
      $sformatf("[%s] std_rv_cfg.vif is null", get_full_name()),
      UVM_NONE);
  end
endfunction : build_phase

// Drives valid low and clears payload to deterministic default.
function void std_rv_source_driver::m_drive_idle();
  T idle_data;
  m_cfg.vif.valid <= 1'b0;
  m_cfg.vif.data  <= idle_data;
endfunction : m_drive_idle

// Computes pre-beat idle bubble count from item override or configured mode.
function int unsigned std_rv_source_driver::m_compute_bubbles(std_rv_item #(T) item);
  if (item.pre_bubbles > 32'd0) begin
    return item.pre_bubbles;
  end
  case (m_cfg.bubble_mode)
    STD_RV_ZERO_GAP: begin
      return 32'd0;
    end
    STD_RV_RANDOM_GAP: begin
      int unsigned hi;
      hi = (m_cfg.max_gap >= m_cfg.min_gap) ? m_cfg.max_gap : m_cfg.min_gap;
      return $urandom_range(hi, m_cfg.min_gap);
    end
    STD_RV_BURST_STALL: begin
      int unsigned eff_period;
      eff_period = (m_cfg.stall_period > 32'd0) ? m_cfg.stall_period : 32'd1;
      if (m_burst_idx >= eff_period) begin
        m_burst_idx = 32'd1;
        return m_cfg.stall_len;
      end
      m_burst_idx++;
      return 32'd0;
    end
    default: begin
      return 32'd0;
    end
  endcase
endfunction : m_compute_bubbles

// Counts rising clock edges for item.accept_cycle stamping.
task std_rv_source_driver::m_track_cycles();
  forever begin
    @(posedge m_cfg.vif.clk);
    m_cycle++;
  end
endtask : m_track_cycles

// Waits bubbles idle clock edges while monitoring warm reset assertion.
task std_rv_source_driver::m_wait_bubbles(
  int unsigned bubbles,
  output bit   aborted
);
  aborted = 1'b0;
  if (bubbles > 32'd0) begin
    m_drive_idle();
    repeat (bubbles) begin
      @(posedge m_cfg.vif.clk or negedge m_cfg.vif.rst_n);
      if (m_cfg.vif.rst_n !== 1'b1) begin
        m_drive_idle();
        m_burst_idx = 32'd0;
        m_reset_aborts++;
        aborted = 1'b1;
        return;
      end
    end
  end
endtask : m_wait_bubbles

// Drives a single item with optional bubbles, holding valid/data until ready or reset.
task std_rv_source_driver::m_drive_item(std_rv_item #(T) item);
  int unsigned bubbles;
  int unsigned stalls = 32'd0;
  bit          aborted;

  bubbles = m_compute_bubbles(item);
  m_wait_bubbles(bubbles, aborted);
  if (aborted) begin
    return;
  end

  if (m_cfg.vif.rst_n !== 1'b1) begin
    m_drive_idle();
    m_burst_idx = 32'd0;
    m_reset_aborts++;
    return;
  end

  m_cfg.vif.valid <= 1'b1;
  m_cfg.vif.data  <= item.payload;

  forever begin
    @(posedge m_cfg.vif.clk or negedge m_cfg.vif.rst_n);
    if (m_cfg.vif.rst_n !== 1'b1) begin
      m_drive_idle();
      m_burst_idx = 32'd0;
      m_reset_aborts++;
      return;
    end
    if (m_cfg.vif.ready === 1'b1) begin
      item.stall_cycles = stalls;
      item.accept_cycle = m_cycle;
      m_driven_count++;
      return;
    end
    stalls++;
  end
endtask : m_drive_item

// Main reset-aware pull-and-drive loop.
task std_rv_source_driver::run_phase(uvm_phase phase);
  super.run_phase(phase);
  m_drive_idle();

  fork
    m_track_cycles();
  join_none

  forever begin
    if (m_cfg.vif.rst_n !== 1'b1) begin
      m_drive_idle();
      m_burst_idx = 32'd0;
      @(posedge m_cfg.vif.clk);
      continue;
    end

    seq_item_port.try_next_item(req);
    if (req == null) begin
      m_drive_idle();
      @(posedge m_cfg.vif.clk or negedge m_cfg.vif.rst_n);
      continue;
    end

    m_drive_item(req);
    seq_item_port.item_done();
  end
endtask : run_phase

`endif // STD_RV_SOURCE_DRIVER_SVH
