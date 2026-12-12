# Board settings of the DE0 project: pin locations, I/O standards and the
# fitter/timing options are taken from the original project file de0.qsf
# next to this script, so they are kept in one place.
#
# Only the assignments of these kinds are applied: pin locations, instance
# assignments and the whitelisted global assignments. The source file lists,
# the device, the top level and the macros of the original project are not.

set _qsf [file join [file dirname [info script]] de0.qsf]

set _global_ok {
  AUTO_RESTART_CONFIGURATION USE_CONFIGURATION_DEVICE OPTIMIZE_HOLD_TIMING
  OPTIMIZE_MULTI_CORNER_TIMING FITTER_EFFORT MIN_CORE_JUNCTION_TEMP
  MAX_CORE_JUNCTION_TEMP DEVICE_FILTER_SPEED_GRADE DEVICE_FILTER_PACKAGE
  DEVICE_FILTER_PIN_COUNT TIMEQUEST_MULTICORNER_ANALYSIS SMART_RECOMPILE
  ALLOW_POWER_UP_DONT_CARE SYNTH_TIMING_DRIVEN_SYNTHESIS
  PHYSICAL_SYNTHESIS_COMBO_LOGIC PHYSICAL_SYNTHESIS_EFFORT
  PHYSICAL_SYNTHESIS_COMBO_LOGIC_FOR_AREA NUM_PARALLEL_PROCESSORS
  TIMEQUEST_DO_CCPP_REMOVAL PHYSICAL_SYNTHESIS_REGISTER_RETIMING
  CYCLONEII_OPTIMIZATION_TECHNIQUE ENABLE_BENEFICIAL_SKEW_OPTIMIZATION
  TIMEQUEST_DO_REPORT_TIMING AUTO_RESOURCE_SHARING
  PHYSICAL_SYNTHESIS_ASYNCHRONOUS_SIGNAL_PIPELINING
  PHYSICAL_SYNTHESIS_REGISTER_DUPLICATION CRC_ERROR_OPEN_DRAIN
  CYCLONEII_RESERVE_NCEO_AFTER_CONFIGURATION
}

# the qsf format takes [] in node names literally, Tcl would substitute them
set _esc [list \[ \\\[ \] \\\]]

set _fd [open $_qsf r]
while {[gets $_fd _line] >= 0} {
  set _line [string map $_esc $_line]
  if {[regexp {^set_(location|instance)_assignment } $_line]} {
    eval $_line
  } elseif {[regexp {^set_global_assignment -name ([A-Z0-9_]+) } $_line -> _name]} {
    if {[lsearch -exact $_global_ok $_name] >= 0} {
      eval $_line
    } elseif {$_name eq "VERILOG_MACRO" && [string match {*LSI11_DEPTH_MICROM*} $_line]} {
      eval $_line
    }
  }
}
close $_fd
