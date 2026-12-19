//------------------------------------------------------------------------------
//
// CLASS: std_uvm_sequence_runner
//
// Factory-driven UVM sequence expression executor supporting single sequences,
// ';'-separated sequential stages, and '|'-separated parallel branches.
//
// CONTRACT
//   * [seq.syntax] Splits spec on ';' into sequential stages and splits each
//     stage on '|' into parallel branches executed via fork..join_none +
//     wait fork inside an isolated fork..join scope.
//   * [seq.factory] Instantiates each named sequence via
//     uvm_factory::get().create_object_by_name, verifies $cast to
//     uvm_sequence_base (emitting STD_SEQ_UNKNOWN fatal on failure), and
//     executes seq.start(sqr).
//
// Example:
//| std_uvm_sequence_runner::run("init_vseq;axi_vseq|dma_vseq;drain_vseq", m_vsqr, this);
//
//------------------------------------------------------------------------------

`ifndef STD_UVM_SEQUENCE_RUNNER_SVH
`define STD_UVM_SEQUENCE_RUNNER_SVH

//------------------------------------------------------------------------------
// Class: std_uvm_sequence_runner
//
// Static sequence-chain and parallel-branch executor for `+UVM_SEQUENCE` specs.
//------------------------------------------------------------------------------
class std_uvm_sequence_runner;

  // Task: run
  //
  // Parses ~spec~ into `;`-separated stages and `|`-separated parallel branches,
  // factory-creates each sequence, and starts it on ~sqr~.
  extern static task run(
    string             spec,
    uvm_sequencer_base sqr,
    uvm_component      cntxt = null
  );

  // Function: create_seq
  //
  // Factory-creates sequence ~seq_name~ under ~sqr~ (or ~cntxt~) and casts it
  // to <uvm_sequence_base>, emitting ~STD_SEQ_UNKNOWN~ fatal on failure.
  extern static function uvm_sequence_base create_seq(
    string             seq_name,
    uvm_sequencer_base sqr,
    uvm_component      cntxt = null
  );

  extern static protected function void m_split_tokens(
    string        text,
    byte unsigned delim,
    ref string    tokens[$]
  );
  extern static protected task m_run_branch(
    string             seq_name,
    uvm_sequencer_base sqr,
    uvm_component      cntxt
  );
  extern static protected task m_spawn_branch(
    string             seq_name,
    uvm_sequencer_base sqr,
    uvm_component      cntxt
  );
  extern static protected task m_run_stage(
    string             stage_spec,
    uvm_sequencer_base sqr,
    uvm_component      cntxt
  );

endclass : std_uvm_sequence_runner

//------------------------------------------------------------------------------
// IMPLEMENTATION
//------------------------------------------------------------------------------

// Splits text on ASCII byte delim into trimmed non-empty tokens.
function void std_uvm_sequence_runner::m_split_tokens(
  string        text,
  byte unsigned delim,
  ref string    tokens[$]
);
  int start_idx = 0;
  tokens.delete();
  for (int i = 0; i <= text.len(); i++) begin
    if ((i == text.len()) || (m_std_pa_char(text, i) == delim)) begin
      string tok;
      tok = (i > start_idx) ? m_std_pa_trim(text.substr(start_idx, i - 1)) : "";
      if (tok != "") begin
        tokens.push_back(tok);
      end
      start_idx = i + 1;
    end
  end
endfunction : m_split_tokens

// Creates seq_name via uvm_factory and verifies uvm_sequence_base type.
function uvm_sequence_base std_uvm_sequence_runner::create_seq(
  string             seq_name,
  uvm_sequencer_base sqr,
  uvm_component      cntxt = null
);
  uvm_factory       fac = uvm_factory::get();
  uvm_object        obj;
  uvm_sequence_base seq;
  string            scope_s;

  scope_s = (sqr != null) ? sqr.get_full_name() :
            ((cntxt != null) ? cntxt.get_full_name() : "");
  obj = fac.create_object_by_name(seq_name, scope_s, seq_name);
  if ((obj == null) || !$cast(seq, obj)) begin
    uvm_report_fatal("STD_SEQ_UNKNOWN",
      $sformatf("Sequence '%s' is not registered with uvm_factory as a uvm_sequence_base",
        seq_name),
      UVM_NONE);
    return null;
  end
  return seq;
endfunction : create_seq

// Creates and starts a single sequence branch on sqr.
task std_uvm_sequence_runner::m_run_branch(
  string             seq_name,
  uvm_sequencer_base sqr,
  uvm_component      cntxt
);
  uvm_sequence_base seq;
  seq = create_seq(seq_name, sqr, cntxt);
  if (seq != null) begin
    seq.start(sqr);
  end
endtask : m_run_branch

// Spawns a single non-blocking branch inside the caller's fork scope.
task std_uvm_sequence_runner::m_spawn_branch(
  string             seq_name,
  uvm_sequencer_base sqr,
  uvm_component      cntxt
);
  string branch_copy;
  branch_copy = seq_name;
  fork
    automatic string b_name = branch_copy;
    begin
      m_run_branch(b_name, sqr, cntxt);
    end
  join_none
endtask : m_spawn_branch

// Executes one stage sequentially or as parallel '|'-separated branches.
task std_uvm_sequence_runner::m_run_stage(
  string             stage_spec,
  uvm_sequencer_base sqr,
  uvm_component      cntxt
);
  string branches[$];
  m_split_tokens(stage_spec, 8'h7c, branches);
  if (branches.size() == 0) begin
    return;
  end
  if (branches.size() == 1) begin
    m_run_branch(branches[0], sqr, cntxt);
    return;
  end

  fork
    begin
      for (int idx = 0; idx < branches.size(); idx++) begin
        m_spawn_branch(branches[idx], sqr, cntxt);
      end
      wait fork;
    end
  join
endtask : m_run_stage

// Runs all ';'-delimited stages in spec sequentially on sqr.
task std_uvm_sequence_runner::run(
  string             spec,
  uvm_sequencer_base sqr,
  uvm_component      cntxt = null
);
  string stages[$];
  m_split_tokens(spec, 8'h3b, stages);
  for (int s = 0; s < stages.size(); s++) begin
    m_run_stage(stages[s], sqr, cntxt);
  end
endtask : run

`endif // STD_UVM_SEQUENCE_RUNNER_SVH
