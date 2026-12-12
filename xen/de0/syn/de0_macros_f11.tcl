# String macros of the DE0 F11 project. The Quartus project script written by FuseSoC does not
# escape quotes in macro values, so they are set here (as in the original de0.qsf).
set_global_assignment -name VERILOG_MACRO "CPU_TEST_FILE=\"f11.mif\""
set_global_assignment -name VERILOG_MACRO "F11_FILE_MICROM_000=\"000.rom\""
set_global_assignment -name VERILOG_MACRO "F11_FILE_MICROM_001=\"001.rom\""
set_global_assignment -name VERILOG_MACRO "F11_FILE_MICROM_002=\"002.rom\""
