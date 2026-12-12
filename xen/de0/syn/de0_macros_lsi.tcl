# String macros of the DE0 LSI project. The Quartus project script written by FuseSoC does not
# escape quotes in macro values, so they are set here (as in the original de0.qsf).
set_global_assignment -name VERILOG_MACRO "CPU_TEST_FILE=\"lsi.mif\""
set_global_assignment -name VERILOG_MACRO "LSI11_FILE_MICROM=\"all_22b.rom\""
