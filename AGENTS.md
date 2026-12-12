# AGENTS.md — FuseSoC support for the CPU11 repository

Instructions for coding agents working in this repo.

## Goal

Make this repository usable as a **FuseSoC library**
([docs](https://fusesoc.readthedocs.io/en/stable/user/introduction.html)) so that downstream projects can:

1. Instantiate any of the replicated PDP-11 CPUs (`vm1`, `vm2`, `vm3`, `lsi`, `t11`, `f11`, `am4`) as a dependency.
2. Add emulated PDP-11 peripherals around them (UART, vector interrupt controller, reset logic, memory, ...).
3. Run simulation and synthesize for the FPGA boards listed in `readme.md` ("Supported FPGA development boards").

Read `readme.md` first, then the per-CPU `readme.md` before touching a CPU.

## Repository map

| Path | Contents |
|------|----------|
| `<cpu>/hdl/org/` | Original asynchronous (gate-level) Verilog model. **Do not modify** unless asked. |
| `<cpu>/hdl/syn/rtl/` | Synchronous, FPGA-ready core RTL (the part to export as FuseSoC cores). |
| `<cpu>/hdl/wbc/rtl/` | Wishbone-compatible wrappers / PLM / MMU helpers (`*_plm.v`, `*_tve.v`, `*_mmu.v`, `*_wb.v`). |
| `<cpu>/hdl/syn/tbe/` | Test-bench environment and DE0 top files (`config.v`, `de0_tb*.v`, `de0_top.v`, `de0_alib.v`). |
| `<cpu>/hdl/syn/sim/de0/` | `iverilog.cf` (**source of truth for the file list**), `run_iverilog.sh`, ModelSim `run.do`/`run_vsim.sh`. |
| `<cpu>/hdl/syn/syn/de0/` | Per-CPU standalone Quartus project (`*.qsf`). |
| `<cpu>/tst/` | PDP-11 test software and outputs (`tst/out/` is generated). |
| `xen/lib/` | Shared SoC library: `wbc_<cpu>.v` CPU wrappers (full Wishbone SoC: CPU + reset + UART + VIC + RAM; `wbc_t11.v` included), `wbc_uart.v`, `wbc_vic.v`, `wbc_rst.v`, `config.v`. `xen/lib/fusesoc/`: FuseSoC-only helpers (generic RAM, SoC testbench, include-dir marker). |
| `xen/<board>/` | Per-board SoC: `de0`, `de1`, `de10-lite`, `de2-115`, `ax309`, `qc5`, `qc10`, `qa7`, `eg4`, `sn9`, `sn20`, `qk7`. Each has `rtl/`, `syn/` (constraints, `.qsf`/`.xdc`/`.sdc`), sometimes `sim/`. |
| `xen/rt11/`, `xen/tools/`, `xen/tst/` | RT-11 images, PDP-11 build tooling, SoC tests. |
| `docker/` | Ubuntu 24.04 (noble) image with iverilog, SIMH, RT-11, pdp11-aout binutils/gcc. |
| `xen/soc_qa7.core` | **Done**: QA7 board SoC (`1801bm1:cpu11:soc_qa7`), Vivado, one target per CPU; copy its structure for other boards |
| `xen/soc_de0.core` | **Done (not compiled, no Quartus here)**: DE0 board SoC, Quartus, `vm1 vm2 vm3 lsi f11 am4` |
| `xen/wbc_lib.core` | **Done**: SoC library core (`1801bm1:cpu11:wbc_lib`), flags `cpu_<name>`, targets `cpu_<name>` simulate the SoC |
| `<cpu>/<cpu>.core` for all 7 CPUs | **Done**: FuseSoC cores (targets `default`, `lint`, `sim`). Copy their structure. |

Gotchas:
- `config.v` files define macros (e.g. `CONFIG_WBC_CPU=wbc_vm3` in `xen/qa7`) that select the CPU in the SoC top.
  Preserve this mechanism; map it to FuseSoC `vlogdefine` parameters.
- Some filesets are order-sensitive for ModelSim but not iverilog. Keep the order from `iverilog.cf`.
- `f11` `iverilog.cf` includes `de0_top.v` and `dc_*.v`; `vm1` uses `vm1_simlib.v` in sim in place of `vm1_alib.v`
  (vendor-primitive library). Treat vendor `*_alib.v` files as device-specific, not generic RTL.
- Untracked build artifacts (`rtl_work/`, `*.vvp`, `transcript`, `vsim.wlf`, `modelsim.ini`, `tst/out/`,
  `xen/qa7/qa7-*/`) must never be added to cores or committed. Check `.gitignore`.

## Target layout

Use CAPI=2 `.core` files, one per CPU, placed at the **root of the CPU folder**, `<cpu>/<cpu>.core` (FuseSoC deprecates files outside the core's
directory, and cores need `rom/` and `tst/`). Paths are then `hdl/syn/rtl/...`, `hdl/wbc/rtl/...`, `rom/...`. `lsi/lsi.core` is the reference. A `fusesoc.conf` at the repo root should register the repo
as a library (`fusesoc library add cpu11 <path>` must work). Naming (VLNV):

```
1801bm1:cpu11:<cpu>:<version>        # cpu in vm1 vm2 vm3 lsi t11 f11 am4
1801bm1:cpu11:wbc_lib:<version>      # xen/lib shared peripherals + wbc_<cpu> wrappers
1801bm1:cpu11:board_<board>:<ver>    # per-board top, constraints, pin assignments
1801bm1:cpu11:soc_<board>:<ver>      # optional: full SoC (cpu + peripherals + board) for synthesis
```

Cores per CPU should expose:
- `default` target / `rtl` fileset: synchronous core only (no testbench, no vendor libs).
- `wbc` fileset (separate, optional): Wishbone wrapper files from `hdl/wbc/rtl`.
- `sim` target: testbench fileset taken from `iverilog.cf`, `default_tool: icarus`, correct `toplevel`
  (`tb1` vm1, `tb2` vm2, `tb3` vm3, `tbl` lsi, `tb_f11` f11, `tb_t11` t11, `tb4` am4 — from each `run_iverilog.sh`).
- `include_files` entries with `is_include_file: true` and `include_path` for `config.v` (replaces `+incdir+`).
- Parameters for config macros as `paramtype: vlogdefine`, and generics for sizes/frequencies as `vlogparam`.

**Wishbone requirement:** every CPU core's `default` target must have the Wishbone master model as `toplevel`
(`<cpu>_wb`: `wbm_adr_o`, `wbm_dat_o/i`, `wbm_cyc_o`, `wbm_stb_o`, `wbm_we_o`, `wbm_sel_o`, `wbm_ack_i`, `wbm_ios_o`).
Present in `lsi_wb`, `vm1_wb`, `vm2_wb`, `vm3_wb`, `f11_wb`, `am4_wb`, and `t11_wb` (new wrapper around the pin-level
`t11`, `t11/hdl/wbc/rtl/t11_wb.v`, 16-bit address, own `t11_*` interrupt inputs; the T-11 interrupt-acknowledge cycle has
fixed timing, so the vector comes in via `wbi_dat_i` combinationally with a `wbi_stb_o` strobe and no ack).
Keep the `wbm_*` port naming identical across CPUs. `t11.core` also has a `sim_wb` target (`tb_t11_wb`).

Downstream usage must work with only the `rtl`/`wbc` filesets and **no testbench or board files pulled in**.

## Lessons from `lsi` (apply to every CPU)

- Each CPU has two RTL variants with the same module names: `hdl/syn/rtl` (QBUS, simulation) and `hdl/wbc/rtl`
  (Wishbone, synthesizable, used by `xen/lib/wbc_<cpu>.v`). Put them in **separate filesets**; the `default`
  target/library use the `wbc` one, `sim` uses the `syn` one. Never mix both in one target.
- Sources hard-code paths relative to `sim/de0` (`$readmemb("../../../../rom/...")`, `$readmemh("../../../../tst/out/test.mem")`,
  `` `include "../../tbe/config.v" ``). FuseSoC runs in `build/.../sim-icarus/`, so these break. Fix: wrap in
  `` `ifdef <MACRO> `` keeping the old path as the `` `else `` default (the `wbc` MicROM already does this with
  `LSI11_FILE_MICROM`), copy the file with `file_type: user, copyto: <name>`, and set the macro as a
  `vlogdefine` parameter. String defines need embedded quotes: `default: '"name.rom"'`. Change testbench includes to
  `` `include "config.v" `` and list `config.v` with `is_include_file: true`.
- `tst/out/test.mem` is gitignored and built by the PDP-11 toolchain (docker image); the `sim` target requires it.
- Acceptance check: the `tty:`/`ODT`/`Processor` lines of `fusesoc run --target=sim` must be identical to those of
  `run_iverilog.sh`. Baselines for all 7 CPUs exit 0. `vm2` and `vm3` have no `tst/out/test.mem` by default
  (they halt at once); for them copy the prebuilt image first: `mkdir -p vm2/tst/out && cp xen/tst/vm2.mem vm2/tst/out/test.mem`
  (same for `vm3`), then take the baseline.
- Use `--build-root` outside the repo (e.g. the scratchpad) so no `build/` dir appears in the tree.

## Lessons from `wbc_lib` (xen/lib)

- `CONFIG_WBC_CPU` is the **module name** of the wrapper (`wbc_vm3`), the board top instantiates it as
  `` `CONFIG_WBC_CPU cpu(...) ``. `CONFIG_CPU_<X>` only selects test image names in `config.v`. Both are `vlogdefine`
  parameters of `wbc_lib` (bool ones need `=true` in a target's `parameters`). The CPU is selected with the flag
  `cpu_<name>` (pulls in the CPU core and wrapper); fileset names for flags use the `"flag? (fileset)"` syntax.
- The wrappers need a RAM module `wbc_mem` / `wbc_mem_32k` that boards define themselves (e.g. in `qa7_top.v`).
  `xen/lib/fusesoc/wbc_mem_generic.v` is for simulation only; never add it to a board target.
- The wrappers `` `include "../../lib/config.v" `` only resolves from a directory two levels below `xen/`
  (`xen/<board>/rtl`). The marker file `xen/lib/fusesoc/wbc_incdir.vh` (include file) makes the same path resolve in FuseSoC.
  Do not edit the wrappers' include, the Quartus/Vivado flows rely on it.
- SoC simulation (`wbc_tb.v`): the UART transmitter enable `uart_cts` is **active low**; force the reset debouncer
  (`count_db`, `key_down`) as `qa7_tb.v` does; use `CONFIG_BAUD_RATE=921600` to keep runs short. A 5 ms SoC run takes minutes.
- `xen/tst/<cpu>.mem` images are gitignored; `t11` has none by default: copy `t11/tst/out/test.mem` there.
- When debugging with a hand-made `iverilog -c <fusesoc>.scr` run, run `vvp` **from the FuseSoC build directory**,
  otherwise the `$readmemh` images are not found and the CPU runs zeros.
- t11 specifics: no bus timeout (no trap to 4; unmapped addresses are acknowledged by `wbc_t11`), no timer (vector 100 comes
  through the VIC), the test program needs the `IREQ`/`IVEC` registers (177700/177702) that `wbc_t11` emulates, the
  interrupt-acknowledge cycle cannot be stalled (`t11_wb` strobes `wbi_stb_o` while SEL=10 starting one clock before RAS).

## Lessons from `soc_qa7` (boards)

- edalize's Vivado backend reads files with `read_verilog`, so macros from a `*_defs.v` do not reach other files and
  there is no global include. Turn the defs into `vlogdefine` parameters of the board target, and flag the shared
  `lib/config.v` as a global include with a small Tcl file (`xen/qa7/syn/global_include.tcl`).
- Parameters of dependency cores are set by their plain names and must be listed in that core's `default` target
  (`wbc_lib` lists `CONFIG_WBC_CPU`, `CONFIG_CPU_*`, ...).
- Memory images and ROMs read by `$readmemh/b` need `file_type: mem` (Vivado `read_mem`), together with `copyto`
  so the name has no directory. Never use `wbc_mem_generic.v` on a board, the top defines `wbc_mem`.
- The board core lives in `xen/` (core root) so that it can reference `lib/`, `qa7/` and `tst/` without leaving its
  directory. Vivado 2023.2 is in `/opt/xilinx/Vivado/2023.2` (`. settings64.sh`); a `vm2` build takes a few minutes.
  Check `impl_1/*timing_summary_routed.rpt` (WNS/WHS >= 0) and `synth_1/runme.log` for "`$readmem data file ... read
  successfully`" after a build.

## Lessons from `soc_de0` (Quartus boards)

- Quartus is not installed on the dev machine (only ModelSim ASE under `/tank/modelsim-q13`). Check a Quartus board with
  `--setup`, compare the generated `VERILOG_FILE` list with the original `.qsf`, and elaborate with Icarus using stand-in
  `altpll`/`altsyncram` modules (the real Altera models in `altera_mf.v` do not parse with Icarus). Say plainly that it
  was not compiled.
- edalize's Quartus project script writes `set_global_assignment -name VERILOG_MACRO "NAME=value"` with no escaping, so a
  string value with quotes breaks the Tcl. Do not give such defines a default in a core and do not put them in the
  `vlogdefine` parameters of a Quartus target; set them from a Tcl file with `\"` (`de0/syn/de0_macros_<cpu>.tcl`). FuseSoC's
  `name=value` parameter syntax cannot carry backslashes. Consumers using Vivado/Icarus set the ROM file name defines
  explicitly in their target; a dependency core's `default` target must list them (names only) so they can be set.
- Pin locations and fitter options are taken from the original `.qsf` by a Tcl script that evaluates only whitelisted
  assignment lines (brackets in node names must be escaped for `eval`), so the board data stays in one place.
- Vendor RAM replacement: the flag `ram_vendor` removes the generic RAM modules from `vm1`, `vm3` and `f11`
  (`ram_generic` fileset, `"!ram_vendor? (ram_generic)"` in the default target); the board supplies `vm1_vcram`, `vm3_mmu`,
  `dc_mmu`. The flag `config_first` compiles `lib/config.v` as a source before the wrappers (Quartus carries macros to
  the following files).
- `config.v` selects `CONFIG_CPU_VM2` and `CONFIG_PLL_100` by default unless `CONFIG_WBC_CPU` / `CONFIG_WBC_PLL` are
  defined, define them in every board target or two CPUs/PLLs get instantiated.

## Workflow

1. **Derive, don't guess.** For each CPU, build the fileset from `<cpu>/hdl/syn/sim/de0/iverilog.cf`, split into
   RTL / wrapper / testbench, and verify each file exists. Reuse the `lsi.core` structure
   (YAML anchor `default: &default`, `filesets_append`).
2. **Baseline first.** Before editing, run `./run_iverilog.sh` in each CPU's `sim/de0` dir and record the pass/fail
   behaviour. The FuseSoC sim must reproduce the same output.
3. **Add one CPU at a time**, starting from `lsi` (fix its core: it is a stub; the `pulses` parameter and the
   commented synth target are placeholders), then `vm2`, `vm3`, `vm1`, `t11`, `f11`, `am4`.
4. **Then the shared library** (`xen/lib`) and the **board layer**, one board at a time. Start with `qa7`
   (Vivado, already scripted in `xen/qa7/*.tcl`) and `de0` (Quartus), then the rest. Reuse pin/constraint
   files in place; do not copy them.
5. **Validate** each core:
   ```sh
   fusesoc --cores-root . core list | grep cpu11
   fusesoc --cores-root . core show 1801bm1:cpu11:vm2
   fusesoc --cores-root . run --target=sim 1801bm1:cpu11:vm2
   ```
   `fusesoc` lint/`--setup` must succeed without missing files. Also run
   `fusesoc ... run --target=sim --setup` and diff the generated iverilog command file against `iverilog.cf`.
6. **Do not break existing flows.** `run_iverilog.sh`, ModelSim `run.do`, `.qsf`, and `xen/qa7/*.tcl` flows must
   keep working. Existing scripts may later be switched to FuseSoC only if the user asks.
7. **Synthesis targets** (`synth`/board targets) use tool `quartus`, `vivado`, `ise` (AX309/Spartan-6),
   or `td` (Lichee Tang / Anlogic Eagle, may need a custom flow) with part/board names taken from the
   existing `.qsf`/`.xpr`/`.tcl`. If a vendor tool is not installed, only verify `--setup` generation and say
   so explicitly; never claim a bitstream was built when it was not.

## Environment

- Linux, Ubuntu 24.04. Simulation uses **iverilog** (v12 recommended) + `vvp`; use `-g2005` as in `lsi.core`.
- Install FuseSoC with `pipx install fusesoc` (or a venv). Do not install into system Python.
- The `docker/` image (`run_noble.sh`) provides iverilog and PDP-11 toolchain (`pdp11-aout-*`,
  `comp_mac2sav.sh`, SIMH) for tests that need PDP-11 binaries. Add FuseSoC there only via the Dockerfile
  and tell the user, since `docker/` has uncommitted changes.
- ModelSim and Quartus/Vivado are external; do not assume they exist.

## Conventions

- Verilog files stay untouched unless a fix is needed for tool compatibility; if so, keep it minimal and
  explain why. Original files in `hdl/org` are historical reverse-engineering results.
- YAML: 2-space indent, include the vim modeline used in `lsi.core`, license/description fields filled in
  (see `license.md`).
- Keep commits small: one CPU or one board per commit. Don't commit generated files or untracked artifacts listed above.
- Pre-existing uncommitted changes in the working tree (`docker/`, `xen/rt11/boot.ini`, `xen/tools/unix/build.sh`)
  belong to the user — don't revert or include them in your commits.
- Document: add a "FuseSoC" section to `readme.md` (library registration, example core dependency, sim and
  synth commands) once at least one CPU and one board work.

## Definition of done

- [x] `fusesoc.conf` registers the repo; all 7 CPU cores listed with `core list`.
- [x] Each of the 7 CPUs has a core whose `sim` target runs under icarus with the same result as `run_iverilog.sh`.
- [x] Shared Wishbone/peripheral library core `xen/wbc_lib.core` exists, CPU selected by flag `cpu_<name>` and `CONFIG_WBC_CPU`; the SoC simulation (`--target=cpu_<name>`) runs all 7 CPUs and prints the test program console (5 ms limit; vm1/vm3/t11 take 10-30 minutes).
- [x] `qa7` (built with Vivado) and `de0` (project generated, elaborated, not compiled) have board cores/targets that generate valid tool projects (`--setup`), ideally
      full builds where the tool is available; remaining boards listed in `readme.md` tracked as TODO.
- [x] An example downstream `.core` (tested with `--target=lint`) is in `docs/fusesoc.md`; a CPU + custom peripheral example is described there in words only.
- [x] `readme.md` links `docs/fusesoc.md`. Keep that document in sync when cores, targets or parameters change.
