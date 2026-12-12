//
// Generic Wishbone RAM for simulation and for boards without own memory,
// replacement for the board-specific wbc_mem / wbc_mem_32k modules
// (the boards define them themselves, so this file must not be used there).
//______________________________________________________________________________
//
// The memory image file is CPU_TEST_MEMN (see config.v), "test.mem" otherwise
//
`include "config.v"
`ifndef CPU_TEST_MEMN
`define CPU_TEST_MEMN "test.mem"
`endif

module wbc_mem_generic
#(parameter ADDR_WIDTH = 13, parameter MEMF = `CPU_TEST_MEMN)
(
   input          wb_clk_i,
   input  [15:0]  wb_adr_i,
   input  [15:0]  wb_dat_i,
   output reg [15:0] wb_dat_o,
   input          wb_cyc_i,
   input          wb_we_i,
   input  [1:0]   wb_sel_i,
   input          wb_stb_i,
   output         wb_ack_o
);
reg [15:0]  ram [0:(2**ADDR_WIDTH)-1];
reg [1:0]   ack;
integer     i;

initial
begin
   for (i = 0; i < 2**ADDR_WIDTH; i = i + 1)
      ram[i] = 16'h0000;
   $readmemh(MEMF, ram, 0, 2**ADDR_WIDTH-1);
end

always @(posedge wb_clk_i)
begin
   if (wb_cyc_i & wb_stb_i)
   begin
      if (wb_we_i)
      begin
         if (wb_sel_i[0]) ram[wb_adr_i[ADDR_WIDTH:1]][7:0]  <= wb_dat_i[7:0];
         if (wb_sel_i[1]) ram[wb_adr_i[ADDR_WIDTH:1]][15:8] <= wb_dat_i[15:8];
      end
      wb_dat_o <= ram[wb_adr_i[ADDR_WIDTH:1]];
   end
   ack[0] <= wb_cyc_i & wb_stb_i;
   ack[1] <= wb_cyc_i & ack[0];
end

assign wb_ack_o = wb_cyc_i & wb_stb_i & (ack[1] | wb_we_i);
endmodule

// 8K words
module wbc_mem
(
   input          wb_clk_i,
   input  [15:0]  wb_adr_i,
   input  [15:0]  wb_dat_i,
   output [15:0]  wb_dat_o,
   input          wb_cyc_i,
   input          wb_we_i,
   input  [1:0]   wb_sel_i,
   input          wb_stb_i,
   output         wb_ack_o
);
wbc_mem_generic #(.ADDR_WIDTH(13)) m(.*);
endmodule

// 16K words
module wbc_mem_32k
(
   input          wb_clk_i,
   input  [15:0]  wb_adr_i,
   input  [15:0]  wb_dat_i,
   output [15:0]  wb_dat_o,
   input          wb_cyc_i,
   input          wb_we_i,
   input  [1:0]   wb_sel_i,
   input          wb_stb_i,
   output         wb_ack_o
);
wbc_mem_generic #(.ADDR_WIDTH(14)) m(.*);
endmodule
