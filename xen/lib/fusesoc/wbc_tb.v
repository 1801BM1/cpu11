//
// Generic testbench for the wbc_<cpu> Wishbone SoC wrappers (xen/lib/wbc_*.v)
//______________________________________________________________________________
//
// The wrapper module name comes from the CONFIG_WBC_CPU macro. Characters
// written by the test program to the terminal data register are printed,
// the simulation stops on '@' (the test program termination mark).
//______________________________________________________________________________
//
`timescale 1ns / 100ps

`ifndef WBC_TB_TIME_LIMIT
`define WBC_TB_TIME_LIMIT 5000000
`endif

module wbc_tb();

reg         clk;
wire        sys_us, sys_ms, sys_rst, pwr_rst;
wire        uart_txd, uart_rts;
wire        tty_end, tty_stb;
wire  [7:0] tty_dat;
wire  [7:0] seg_hex0, seg_hex1, seg_hex2, seg_hex3, leds;

//
// Speed up the reset button debouncer and DCLO for simulation
//
defparam dut.reset.DCLO_WIDTH = 2;

initial
begin
   #100;
   dut.reset.count_db = `CONFIG_RESET_BUTTON_DEBOUNCE_MS-1;
   dut.reset.key_down = 0;
end

initial
begin
   clk = 0;
   forever #5 clk = ~clk;
end

initial
begin
   #`WBC_TB_TIME_LIMIT;
   $display("Time limit reached");
   $finish;
end

always @(posedge clk)
if (tty_stb)
begin
   $display("tty: %06O (%c)", tty_dat, (tty_dat > 8'o37) ? tty_dat : 8'o52);
   if (tty_dat == 8'o100)
   begin
      $display("@ detected");
      $finish;
   end
end

`CONFIG_WBC_CPU dut
(
   .osc_clk(clk),
   .sys_clk_p(clk),
   .sys_clk_n(~clk),
   .sys_plock(1'b1),
   .sys_us(sys_us),
   .sys_ms(sys_ms),
   .sys_rst(sys_rst),
   .pwr_rst(pwr_rst),

   .ext_reset(1'b1),
   .ext_ready(1'b1),
   .ext_una(`CONFIG_START_ADDR_OPTIONS),
   .ext_halt(1'b0),
   .ena_timer(1'b1),
   .ena_slow(1'b0),

   .uart_rxd(1'b1),
   .uart_txd(uart_txd),
   .uart_cts(1'b0),            // active low transmitter enable
   .uart_rts(uart_rts),

   .tty_end(tty_end),
   .tty_stb(tty_stb),
   .tty_dat(tty_dat),

   .seg_hex0(seg_hex0),
   .seg_hex1(seg_hex1),
   .seg_hex2(seg_hex2),
   .seg_hex3(seg_hex3),
   .leds(leds)
);

endmodule
