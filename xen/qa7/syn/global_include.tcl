# Make lib/config.v a global include: it is compiled in front of every
# Verilog file, as the original Vivado projects (xen/qa7/qa7-<cpu>.tcl) do
# with the per-CPU *_defs.v file that includes it.
set _cfg [get_files -quiet -filter {NAME =~ "*/lib/config.v"}]
if {[llength $_cfg] > 0} {
  set_property is_global_include true $_cfg
}
