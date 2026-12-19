# dv_testkit: spec / model / SV unit testing for dv_* libraries

Every dv_* library is verified three ways against one specification:

```
              spec (CONTRACT text with [clause] ids, in the SV headers)
             /                                   \
  hand-written vectors: expected values       dv_spec.py: every clause is
  worked out from the spec text               cited by a vector or a unit test
           |                                           |
     +-----+------------------+                        |
     v                        v                        |
 reference model          SV library  <---- unit tests (tests/suite, cite [ids])
 (SystemC / C++)          (+ DPI-C)
     |                        |
     +--> results <-- vs --> results      dv_xcheck.py, spec/tolerance.rules
           ^
  random vectors (tools/gen_vec.py, many seeds): no expected values,
  the model is the reference
```

* **spec vs model** and **spec vs SV**: a hand-written vector carries
  `expect` lines whose values come from reading the CONTRACT, not from
  running either implementation. Both runners check them.
* **model vs SV**: both runners write every queried stat to a results file;
  `dv_xcheck.py` compares them under the accuracy the spec promises
  (`spec/tolerance.rules`). Random vectors make this a constrained-random
  regression with the model as scoreboard.
* **coverage of the spec**: `dv_spec.py` fails when a clause is checked by
  nothing, when the model does not cite a clause a vector checks, or when a
  test cites a clause that does not exist.

Why the model has to be independent: if it reused the implementation's
algorithm (for dv_perf: the log-linear histogram), model and SV would agree
on the same mistake. The dv_perf model keeps every sample and computes exact
values; the comparison allows only the spec's own error bound.

## Layout

```
dv_testkit/                  shared by every library (its own repo)
  model/dv_vec.h             C++ vector runner (header only, no SystemC dependency)
  sv/dv_vec_pkg.sv           SV vector runner (same checks, same results format)
  tools/dv_xcheck.py         compare two results files under tolerance rules
  tools/dv_spec.py           clause traceability matrix (build/trace.md)
  tools/dv_docs.py           every public API has a docstring (build/docs.md)
  mk/dv_lib.mk               make model / spec / docs / vec / xcheck / tri
  tests/                     the testkit's own self-test (make unit here):
    toy/                     a toy library on both runners (plain C++, no SystemC)
    vec/pass.vec fail.vec    every runner rule, passing and failing
    test_tools.py            dv_xcheck / dv_spec / dv_docs against their clauses
  Makefile                   make test / spec / docs / unit

<lib>/                       one repo per library, same shape
  sv/   c/                   the implementation; CONTRACT headers ARE the spec
  model/                     reference model: <lib>_ref.h (C++), <lib>_model.h
                             (sc_module + sc_export), <lib>_model_main.cpp (vector replay)
  spec/vectors/*.vec         hand-written vectors, one per area, expected values from the spec
  spec/tolerance.rules       accuracy the spec promises, per kind and stat
  spec/waivers.txt           clauses no vector can reach, and which test checks them
  tests/vec/vec_top.sv       SV side of the vector runner (the library's ops)
  tests/suite/  tests/py/    unit tests; check messages cite clauses: "[span.fifo] ..."
  tools/gen_vec.py           random vector generator
  Makefile                   includes ../dv_testkit/mk/dv_lib.mk
```

## Contracts and docstrings

The testkit is specified the same way as the libraries: the runner rules
are the `vec.*` CONTRACT clauses in `model/dv_vec.h` (the SV runner follows
the same clauses and cites them), and each tool's clauses (`xcheck.*`,
`spec.*`, `docs.*`) are in its module docstring. `make unit` in this
directory checks that every clause is exercised and that both runners agree.

Every library's `make unit` runs `make docs` first: `tools/dv_docs.py`
fails when a public class, function, task, module, DPI entry point, C++
public function or Python function has no docstring (rules: its
`docs.*` clauses). A docstring is a comment directly above the declaration
or trailing on its line; one comment may cover a run of one-line
declarations right below it. In spec files, a docstring line must not
start with `[id]`: dv_spec reads that as a clause definition.

## Vector format (.vec)

One call per line, whitespace separated, `#` starts a comment. Integers
(arguments and `@t`) are decimal or `0x` hex, never octal.

| Line | Meaning |
|---|---|
| `clause <id>` | the following checks belong to spec clause `<id>` (failures print it; `dv_spec.py` counts it) |
| `at <t>` | advance simulation time to `t` (SV `#`, SystemC `wait`); ops without `@t` then use "now" |
| `<op> <args...> [@t] [=> v]` | a library call; `@t` passes an explicit time, `=> v` checks its return value |
| `error [text]` | the previous line must report an error containing text (one token) |
| `errors record` / `errors check` | from here on, an op's error count goes to the results (compared like any value) instead of failing: for random streams that include bad input |
| `expect <obj> <stat> <op> <v> [tol]` | check a stat against a value from the spec; `op` is `== ~ <= >= < > !=`, `~` takes an absolute tolerance |
| `query <obj> <s1>,<s2>,...` | record stats for the cross-check (no expected value) |

Every line that is not followed by `error` must report no error.

Results file, one line per value: `<vec line> <kind> <object> <stat> <value>`
(or `missing`). A returned value is recorded as stat `ret:<op>`.

## Adding a library

0. Give every public API a docstring (`make docs`).

1. Give each checkable CONTRACT bullet an id: `//   * [area.name] ...`.
2. Write `model/<lib>_ref.h` from the CONTRACT text only, citing the
   clauses it implements. Wrap it in an sc_module with an `sc_export`.
3. Implement the library's ops in a `dv_vec_lib` (SV) and a `dv_vec::lib`
   (C++); the op names are the library's vector vocabulary, listed in
   `spec/README.md`.
4. Write `spec/vectors/<area>.vec` with hand-computed `expect` values.
5. Write `tools/gen_vec.py` for random streams inside the spec's exact or
   bounded region, and `spec/tolerance.rules`.
6. Set the variables at the top of `mk/dv_lib.mk` and include it.

## Tools needed

* Verilator 5.0xx for the SV side (the only simulator in the cloud sandbox).
  `vec_top` uses plain SV classes and DPI-C, so VCS / Xcelium / Questa need
  only a different `VEC_SIM` line; none has been run yet.
* SystemC 2.3.3+ (tested 2.3.4 from Ubuntu `libsystemc-dev`; 3.0 should
  work, the model uses only sc_module / sc_export / sc_time). On a Mac:
  `brew install systemc`, then `SYSTEMC_HOME=$(brew --prefix systemc)`.
  The core model (`<lib>_ref.h`) is plain C++17 if no SystemC is available.
* Python 3.8+.
