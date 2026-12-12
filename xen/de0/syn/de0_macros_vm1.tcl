# String macros of the DE0 VM1 project. The Quartus project script written by FuseSoC does not
# escape quotes in macro values, so they are set here (as in the original de0.qsf).
set_global_assignment -name VERILOG_MACRO "CPU_TEST_FILE=\"vm1.mif\""
set_global_assignment -name VERILOG_MACRO "VM1_REG_MIF=\"vm1_reg.mif\""
