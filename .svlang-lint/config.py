"""svlang-lint project configuration for DV-Libraries.

Enables the full `all` preset (soundness, methodology, performance, security,
style, smells, advisory, reuse, guide, and UVM 1800.2 rules) along with strict
style and Accellera UVM naming checks.
"""

from svlang_lint.config import ProjectConfig, RuleConfig, Severity, Waiver


class Project(ProjectConfig):
    # Third-party UVM BCL and minimal stubs: compiled for elaboration, never reported.
    library_paths = [
        "$UVM_HOME",
        "patterns/examples/uvm_stub/**",
    ]

    # Do not report findings inside Accellera UVM macro expansions (`uvm_*_utils).
    report_library_macro_expansions = False

    # Exclude intentionally broken anti-pattern `before.sv` fragments and build outputs.
    exclude_paths = [
        "**/build/**",
        "**/obj_dir/**",
        "patterns/examples/*/before.sv",
        "patterns/examples/_smoke/**",
    ]

    # Enable every rule category including Style, Naming, Smells, and Performance.
    preset = "all"

    class MaxLineLength(RuleConfig):
        max_columns = 120

    # Enforce strict house rule: zero clocking blocks or modport declarations.
    # Also promote style-engine errors for tabs, trailing whitespace, and headers.
    style = {
        "max_line_length": 120,
        "allow_tabs": False,
        "allow_trailing_whitespace": False,
        "one_statement_per_line": True,
        "mandatory_matching_end_label": True,
        "require_file_header": True,
        "file_header_pattern": r"(CLASS|Class|PACKAGE|Package|INTERFACE|Interface|Title|Section|FILE|File|MODULE|Module):",
    }

    naming = {
        "Package": {"suffix": "_pkg", "casing": "snake_case", "severity": "WARNING"},
        "Interface": {"suffix": "_if", "casing": "snake_case", "severity": "WARNING"},
        "VirtualInterface": {"suffix": "_vif", "casing": "snake_case", "severity": "INFO"},
        "Class": {"casing": "snake_case", "enabled": False},
        "UvmDriver": {"suffix": "_driver", "severity": "WARNING"},
        "UvmMonitor": {"suffix": "_monitor", "severity": "WARNING"},
        "UvmSequencer": {"suffix": "_sequencer", "severity": "WARNING"},
        "UvmSequence": {"suffix": "_seq", "severity": "INFO"},
        "UvmSequenceItem": {"suffix": "_item", "severity": "WARNING"},
        "UvmAgent": {"suffix": "_agent", "severity": "WARNING"},
        "UvmEnv": {"suffix": "_env", "severity": "WARNING"},
        "UvmTest": {"suffix": "_test", "severity": "WARNING"},
        "UvmScoreboard": {"suffix": "_scoreboard", "severity": "WARNING"},
        "Covergroup": {"suffix": "_cg", "severity": "WARNING"},
        "Coverpoint": {"prefix": "cp_", "severity": "WARNING"},
        "Cross": {"prefix": "cross_", "severity": "WARNING"},
        "Assertion": {"suffix": "_a", "severity": "WARNING"},
        "Parameter": {"casing": "ALL_CAPS", "severity": "WARNING"},
        "TypedefEnum": {"suffix": "_e", "severity": "WARNING"},
        "Typedef": {"suffix": "_t", "severity": "WARNING"},
        "Constraint": {"suffix": "_c", "severity": "WARNING"},
    }

    waivers = [
        Waiver(
            "SVL-PRF-006",
            path="libraries/std_perf/**",
            reason="std_perf telemetry registers metrics and blame categories by human-readable metric name strings (cold control path).",
            owner="dv-libraries",
        ),
        Waiver(
            "SVL-MNT-040",
            path="libraries/std_rv/sv/std_rv_pkg.sv",
            reason="std_rv_pkg imports std_uvm_pkg strictly for std_uvm_heartbeat registration (shared infrastructure layer).",
            owner="dv-libraries",
        ),
        Waiver(
            "SVL-DEP-003",
            path="libraries/std_perf/sv/std_perf_probes.sv",
            reason="Non-synthesizable verification probe interface invoking DPI/class telemetry hooks on posedge clk.",
            owner="dv-libraries",
        ),
        Waiver(
            "SVL-NAM-003",
            path="libraries/std_uvm_config/sv/std_uvm_plusarg_types.svh",
            reason="Spec-mandated compatibility alias std_uvm_plusarg_entry_s alongside std_uvm_plusarg_entry_t.",
            owner="dv-libraries",
        ),
        Waiver(
            "SVL-NAM-111",
            path="libraries/std_uvm_config/sv/std_uvm_plusarg_types.svh",
            reason="Spec-mandated compatibility alias std_uvm_plusarg_entry_s alongside std_uvm_plusarg_entry_t.",
            owner="dv-libraries",
        ),
    ]
