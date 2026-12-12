# Using CPU11 with FuseSoC

This repository is a [FuseSoC](https://fusesoc.readthedocs.io/en/stable/user/introduction.html) library.
Every CPU model is a FuseSoC core with a Wishbone master interface, and a shared SoC library core
provides the PDP-11 peripherals around them. A separate project can depend on these cores to embed a CPU,
add its own peripherals and simulate or synthesize the result.

Status: all seven CPU cores and the SoC library are simulated with Icarus Verilog, and the QMTech QA7 board
(Artix-7) can be built with Vivado. The Terasic DE0 (Cyclone III) project is generated for Quartus, but it
has not been compiled, see [Limitations](#limitations). Other boards are not covered yet.

## Setup

```sh
python3 -m venv .venv && . .venv/bin/activate
pip install fusesoc
sudo apt install iverilog        # Icarus Verilog 12 recommended
```

The repository root has a `fusesoc.conf` that registers the repository as a library, so commands run from the
repository root work as is:

```sh
fusesoc list-cores | grep cpu11
```

To use the cores from another directory register the library once, or point to it for a single run:

```sh
fusesoc library add cpu11 /path/to/cpu11         # permanent
fusesoc --cores-root /path/to/cpu11 run ...       # one-off
```

Keep the build directory out of the tree, `--build-root /tmp/fs` is convenient.

## Cores

| Core (VLNV)                | File                | Contents |
|----------------------------|---------------------|----------|
| `1801bm1:cpu11:vm1:1.0.0`  | `vm1/vm1.core`      | 1801BM1 |
| `1801bm1:cpu11:vm2:1.0.0`  | `vm2/vm2.core`      | 1801BM2 |
| `1801bm1:cpu11:vm3:1.0.0`  | `vm3/vm3.core`      | 1801BM3 |
| `1801bm1:cpu11:lsi:1.0.0`  | `lsi/lsi.core`      | LSI-11 (MCP-1600 chipset) |
| `1801bm1:cpu11:t11:1.0.0`  | `t11/t11.core`      | T-11 (1807BM1) with the `t11_wb` Wishbone wrapper |
| `1801bm1:cpu11:f11:1.0.0`  | `f11/f11.core`      | F-11 (DC302/DC303/DC304) |
| `1801bm1:cpu11:am4:1.0.0`  | `am4/am4.core`      | M4 (Am2900 bit-slices) |
| `1801bm1:cpu11:wbc_lib:1.0.0` | `xen/wbc_lib.core` | Wishbone SoC wrappers `wbc_<cpu>`, reset/timer, UART, vector interrupt controller |
| `1801bm1:cpu11:soc_qa7:1.0.0` | `xen/soc_qa7.core` | SoC for the QMTech QA7 board (Artix-7 XC7A35T), one target per CPU |
| `1801bm1:cpu11:soc_de0:1.0.0` | `xen/soc_de0.core` | SoC for the Terasic DE0 board (Cyclone III EP3C16), one target per CPU |

## CPU cores

Each CPU core has the same targets:

| Target    | What it does |
|-----------|--------------|
| `default` | the library entry: the synchronous Wishbone model (`<cpu>_wb` is the top), no testbench |
| `lint`    | elaborates the Wishbone model with Icarus |
| `sim`     | simulates the QBUS model with the original testbench running the CPU test program |
| `sim_wb`  | (`t11` only) simulates the Wishbone wrapper with its own testbench |

```sh
fusesoc run --build-root /tmp/fs --target=lint 1801bm1:cpu11:vm2
fusesoc run --build-root /tmp/fs --target=sim  1801bm1:cpu11:vm2
```

The output of `sim` is the same as of the `run_iverilog.sh` script in `<cpu>/hdl/syn/sim/de0/`.

### Test program image

The `sim` target runs `<cpu>/tst/out/test.mem`. It is a generated file (git-ignored), built by the PDP-11 tool
chain from `<cpu>/tst/test.mac` (see `docker/`). Prebuilt images for the SoC are in `xen/tst/<cpu>.mem`; to get
one for the CPU testbench copy it:

```sh
mkdir -p vm2/tst/out && cp xen/tst/vm2.mem vm2/tst/out/test.mem
```

The `vm3` simulation takes about 10 minutes, the others from seconds to a few minutes.

### Wishbone interface

`<cpu>_wb` (`vm1_wb`, `vm2_wb`, `vm3_wb`, `lsi_wb`, `f11_wb`, `am4_wb`, `t11_wb`) is a classic Wishbone master:
`wbm_adr_o`, `wbm_dat_o`, `wbm_dat_i`, `wbm_cyc_o`, `wbm_stb_o`, `wbm_we_o`, `wbm_sel_o`, `wbm_ack_i`, `wbm_ios_o`
(I/O page select), plus an interrupt vector port `wbi_*` and CPU specific control inputs. See the header of each
file for the details. The T-11 is different:
- 16 bit address, its interrupt inputs are `t11_halt`, `t11_pf`, `t11_virq`, `t11_cp[3:0]` (coded priority)
  and `t11_bsel[2:0]` (start address selector)
- the interrupt acknowledge cycle cannot be stalled: `wbi_stb_o` is asserted while it lasts and the vector is read
  from `wbi_dat_i` combinationally; there is no `wbi_ack_i`
- the T-11 has no bus timeout: a Wishbone access nobody acknowledges hangs the CPU

### Parameters

Memory image and ROM file names are `vlogdefine` parameters of the cores; the cores copy the files into the work
directory, so the usual values need no thought:

| Core | Parameter | Usual value | Default |
|------|-----------|-------------|---------|
| all `sim` targets | `SIM_CONFIG_TEST_FILE` | `"test.mem"` | yes |
| `lsi` | `LSI11_FILE_MICROM` | `"all_22b.rom"` | no, set by the consumer |
| `f11` | `F11_FILE_MICROM_000/001/002` | `"000.rom"` ... | no, set by the consumer |
| `am4` | `M4_FILE_MICROM` | `"mc.rom"` | no, set by the consumer |

The ROM names have no default because tools escape string macros differently: Vivado and Icarus take the quoted
value from the target (`'LSI11_FILE_MICROM="all_22b.rom"'`), Quartus needs `\"` and gets it from a Tcl file (see
the DE0 board). Their own `lint` and `sim` targets, `wbc_lib` and `soc_qa7` set them already; a core that uses the
bare `lsi`, `f11` or `am4` core with Icarus or Vivado must add them to its target `parameters`.

Parameters are given after the core name, string values need embedded quotes:
`fusesoc run --target=sim 1801bm1:cpu11:lsi --SIM_CONFIG_TEST_FILE='"my.mem"'`.

## SoC library

`wbc_lib` provides `wbc_<cpu>` modules (`xen/lib/wbc_*.v`): a complete Wishbone SoC with the CPU, system reset and
timer (`wbc_rst`), UART at 177560, vector interrupt controller, 7-segment registers at 1777xx and RAM. The boards in
`xen/` are built from them.

**CPU selection.** Use the flag `cpu_<name>` (`vm1 vm2 vm3 lsi f11 am4 t11`), it pulls in the CPU core and its
wrapper. The board top instantiates the wrapper by the macro `CONFIG_WBC_CPU` (a module name), so set it and the
CPU type define in the same place:

| Parameter | Meaning |
|-----------|---------|
| `CONFIG_WBC_CPU` | wrapper module name, e.g. `wbc_vm3` |
| `CONFIG_CPU_VM1` ... `CONFIG_CPU_T11` | CPU type, selects the test image names (`true`) |
| `CONFIG_BAUD_RATE` | console baud rate, default 115200 |
| `CONFIG_TIMER_TICK` | system timer tick in microseconds, default 20000 |

**RAM.** The wrappers instantiate `wbc_mem` (`wbc_mem_32k` for `vm3` and `f11`), which the board provides. For
simulation add the flag `mem_generic` for a behavioural one (`xen/lib/fusesoc/wbc_mem_generic.v`). It loads
`<cpu>.mem` (copied from `xen/tst/`). Do not use it together with a board that defines its own RAM.

**Simulating a SoC.** The targets `cpu_<name>` simulate the SoC with a generic testbench; it prints the characters
the test program writes to the console and stops on `@`:

```sh
fusesoc run --build-root /tmp/fs --target=cpu_vm2 1801bm1:cpu11:wbc_lib
```

A run is limited to 5 ms of simulated time and takes 5-30 minutes (the longest for `vm1`, `vm3` and `t11`), the
output of the program is shown when the run ends. It needs `xen/tst/<cpu>.mem` (git-ignored); for the T-11 copy it
from `t11/tst/out/test.mem`.

**T-11 notes.** `wbc_t11` has no timer hardware: the 50 Hz tick uses the internal vector mode (priority 6,
vector 100), the UART interrupts use external vectors from the vector interrupt controller. Unmapped addresses are
acknowledged (reads give zero) because there is no bus timeout. The registers `IREQ` (177700) and `IVEC` (177702)
used by the T-11 test program to request interrupts are emulated.

## FPGA boards

### QMTech QA7 (Artix-7)

`1801bm1:cpu11:soc_qa7` builds the SoC for the QA7 core board with its daughter board (LEDs, buttons,
7-segment display, UART). It uses the top `xen/qa7/rtl/qa7_top.v` and the constraints `xen/qa7/syn/qa7.xdc`. There
is one target per CPU (`vm1 vm2 vm3 lsi f11 am4 t11`) with the system clock of the original Vivado projects
(`xen/qa7/qa7-<cpu>.tcl`): vm1 125 MHz, vm2 105 MHz, lsi/am4 85 MHz, f11 100 MHz; `vm3` runs at 75 MHz (85 MHz of the original project
misses the timing by 0.1 ns with FuseSoC) and the T-11 target, which is new, at 75 MHz.

```sh
. /opt/xilinx/Vivado/2023.2/settings64.sh
fusesoc run --build-root /tmp/fs --target=vm2 1801bm1:cpu11:soc_qa7
```

The bitstream is `qa7_top.bit` in `<build-root>/.../vm2-vivado/*.runs/impl_1/` and a copy `*.bit` in the work
directory; the reports are in the same `impl_1` directory. `--setup` only generates the Vivado project.
The test program image is `xen/tst/<cpu>.mem` (see [Test program image](#test-program-image)) and is loaded
into the RAM at configuration time.

Results of the builds with Vivado 2023.2 (all timing met; not tried on hardware):

| CPU  | MHz | WNS, ns | LUTs | Registers | Block RAM |
|------|-----|---------|------|-----------|-----------|
| vm1  | 125 | +0.014  | 1292 | 644       | 4   |
| vm2  | 105 | +0.181  | 1563 | 807       | 4   |
| vm3  |  75 | +0.789  | 2468 | 1646      | 8   |
| lsi  |  85 | +0.507  | 1131 | 607       | 5   |
| f11  | 100 | +0.320  | 3861 | 1462      | 8.5 |
| am4  |  85 | +0.145  | 575  | 413       | 6   |
| t11  |  75 | +0.288  | 1114 | 558       | 4   |

A build takes 3-5 minutes. Do not run several Vivado builds at once: a parallel run crashed the router once.

How it maps the original project: the macros from `xen/qa7/rtl/<cpu>_defs.v` (CPU wrapper name, RAM module, PLL,
system clock) are `vlogdefine` parameters of the target, and `lib/config.v` is made a Vivado global include
by `xen/qa7/syn/global_include.tcl`.

### Terasic DE0 (Cyclone III)

`1801bm1:cpu11:soc_de0` generates the Quartus project of the DE0 SoC: top `xen/de0/rtl/de0_top.v`, the Altera
megafunctions in `xen/de0/rtl/*_alib.v`, the timing constraints `xen/de0/syn/de0-<MHz>.sdc` and the pin locations.
Targets: `vm1 vm2 vm3 lsi f11 am4` (the T-11 is not supported, `de0_top.v` does not instantiate it) with the PLL
frequency 100 MHz, except `lsi` 75 MHz and `am4` 50 MHz.

```sh
fusesoc run --build-root /tmp/fs --target=vm2 --setup 1801bm1:cpu11:soc_de0   # project only
fusesoc run --build-root /tmp/fs --target=vm2 1801bm1:cpu11:soc_de0           # Quartus required
```

How it differs from the original `xen/de0/syn/de0.qsf` project:
- the pin locations, I/O standards and fitter options are applied from the unchanged `de0.qsf` by
  `xen/de0/syn/de0_settings.tcl`, nothing is duplicated;
- flags `ram_vendor` (the CPU cores leave out their generic RAM models, the `*_alib.v` megafunctions are used instead)
  and `config_first` (`lib/config.v` is compiled ahead of the wrappers, as in the original project) are set;
- the CPU is selected by `CONFIG_CPU_<X>` and `CONFIG_WBC_CPU`; a dummy `CONFIG_WBC_PLL` value on the 75 and 50 MHz targets
  keeps `config.v` from also selecting the 100 MHz PLL;
- the memory file names are set by `xen/de0/syn/de0_macros_<cpu>.tcl` (the test image is `xen/tst/<cpu>.mif`).

Quartus prints "unknown file type 'mem'" for the memory images; they are only copied into the work directory.

Status: Quartus is not available here, so the project has not been compiled and the clocks are not verified.
What was checked: the generated project lists exactly the Verilog files of the original project for the CPU, and
the sources elaborate with Icarus Verilog (the Altera `altpll`/`altsyncram` replaced by empty models) without any
missing or duplicate module.

## Using the cores in your project

A core of your own depends on `1801bm1:cpu11:wbc_lib`, selects the CPU with a flag and sets the parameters by
name. A complete example, tested with `--target=lint` (`my_top` instantiates `` `CONFIG_WBC_CPU ``):

```yaml
CAPI=2:
name: example:soc:my_t11_soc:0.1.0

filesets:
  rtl:
    files: [my_top.v]
    file_type: verilogSource
    depend: ["1801bm1:cpu11:wbc_lib"]

targets:
  default: &default
    filesets: [rtl]
    flags: {cpu_t11: true, mem_generic: true}
    parameters: [CONFIG_WBC_CPU=wbc_t11, CONFIG_CPU_T11=true]
    toplevel: my_top
  lint:
    <<: *default
    default_tool: icarus
```

```sh
fusesoc --cores-root /path/to/cpu11 --cores-root . run --target=lint example:soc:my_t11_soc
```

To add your own peripherals to a bare CPU, depend on the CPU core instead (`1801bm1:cpu11:vm2`, top
`vm2_wb`) and connect its Wishbone master to your interconnect. The CPU cores need no flags.

## Limitations

- Only the QA7 (built with Vivado) and DE0 (project generation only) boards have FuseSoC cores. The other boards in
  `xen/` are not covered, and the Quartus/Vivado projects there are unchanged.
- Only Icarus Verilog is exercised. The ModelSim scripts in `<cpu>/hdl/syn/sim/de0/` still work.
- The generic RAM and testbench are for simulation only.

## Troubleshooting

- *`$readmemh: Unable to open ...`* - a test image is missing, see [Test program image](#test-program-image).
  Run a simulator by hand from the FuseSoC build directory, not from another one, or the images are not found.
- *`Parameter 'X', requested by target 'Y', was not found`* - a consumer sets a parameter by its plain name, not
  with `core::name`, and the dependency's `default` target must list it (`wbc_lib` does).
- *Include file `../../lib/config.v` not found* - the wrappers include `config.v` relative to a board directory.
  `wbc_lib` supplies the include path; a custom flow needs `xen/lib/fusesoc` as an include directory.
- *No UART output in simulation* - `uart_cts` is active low.
