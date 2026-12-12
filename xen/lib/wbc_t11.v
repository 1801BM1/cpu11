//
// Copyright (c) 2025 by 1801BM1@gmail.com
//
// T-11 base Wishbone SoC, universal wrapper for all boards
//______________________________________________________________________________
//
// synopsys translate_off
`include "../../lib/config.v"
// synopsys translate_on
//______________________________________________________________________________
//
// The T-11 CPU wrapper
//
module wbc_t11
(
   input          osc_clk,             // external oscillator clock
   input          sys_clk_p,           // system clock positive phase
   input          sys_clk_n,           // system clock negative phase
   input          sys_plock,           // PLL is locked
   output         sys_us,              //
   output         sys_ms,              //
   output         sys_rst,             // system reset
   output         pwr_rst,             // power reset
                                       //
   input          ext_reset,           // external reset button
   input          ext_ready,           // external system ready
   input   [15:0] ext_una,             // config word/start address
   input          ext_halt,            // external halt request
   input          ena_timer,           // enable system timer
   input          ena_slow,            // enable slow clock
                                       //
   input          uart_rxd,            // serial data input
   output         uart_txd,            // serial data output
   input          uart_cts,            // enable local transmitter
   output         uart_rts,            // enable remote transmitter
                                       //
   output         tty_end,             // debug stop
   output         tty_stb,             // debug data strobe
   output   [7:0] tty_dat,             // debug data value
                                       //
   output   [7:0] seg_hex0,            // seven segment digit 0
   output   [7:0] seg_hex1,            // seven segment digit 1
   output   [7:0] seg_hex2,            // seven segment digit 2
   output   [7:0] seg_hex3,            // seven segment digit 3
   output   [7:0] leds                 // output LEDs
);

//______________________________________________________________________________
//
// The T-11 is a standalone CPU, it has no system timer and no bus timeout:
//  - an access to a nonexistent address is not trapped (no trap to 4), it
//    would just wait for READY forever, so the unmapped addresses are
//    acknowledged here (reads return zero)
//  - interrupts are requested by the coded priority CP3-CP0, either with
//    the internal (implied) vector (VEC negated, e.g. 100 for priority 6),
//    or with the external one (VEC asserted, the vector is read from the bus
//    in the interrupt acknowledge cycle). The UART interrupts use the external
//    vectors, the vector interrupt controller selects the highest priority
//    request, its priority level is converted to the coded priority.
//    The 50 Hz system timer (KW11-L like line clock, no CSR) uses the
//    internal vector: priority 6, CP = 1011, VEC negated, vector 100. There
//    is no acknowledge cycle for the internal vector, so the request is
//    cleared when the CPU fetches the vector (read of 000100).
//    The IREQ/IVEC test registers can drive the CPU interrupt pins directly.
//
// Memory space is 64KB with no separate I/O bank, the I/O page starts at
// 160000, the same peripherals address map as in the other SoCs.
//______________________________________________________________________________
//
wire        sys_init;                  // peripheral reset
wire        ena_us, ena_ms;            //
wire        clk_slow, i50Hz;           //
                                       //
wire        wb_clk;                    //
wire        wb_ios;                    // master address I/O select
wire [15:0] wb_adr;                    // master address out bus
wire [15:0] wb_out;                    // master data out bus
wire [15:0] wb_mux;                    // master data in bus
wire        wb_cyc;                    // master wishbone cycle
wire        wb_we;                     // master wishbone direction
wire [1:0]  wb_sel;                    // master wishbone byte selection
wire        wb_stb;                    // master wishbone strobe
wire        wb_ack;                    // master wishbone acknowledgement
                                       //
wire        vm_istb;                   //
wire [15:0] vm_ivec;                   //
wire [3:0]  mx_stb;                    //
wire [3:0]  mx_ack;                    // system wishbone data mux
wire [15:0] mx_dat[3:0];               //
                                       //
reg  [15:0] vm_reg0, vm_reg1;          //
                                       //
wire        vm_init_out;               //
wire        vm_dclo_in;                //
wire        vm_aclo_in;                //
wire [7:4]  vm_virq;                   //
wire        vm_halt;                   //
reg  [3:0]  vm_cp;                     // coded priority to the CPU
reg         vm_vec;                    // external vector flag to the CPU
reg  [6:0]  ti_req;                    // test interrupt requests (IREQ)
reg  [7:0]  ti_vec;                    // test interrupt vector (IVEC)
                                       //
reg         tm_irq;                    // system timer interrupt request
reg         tm_pre;                    // system timer tick, for the edge detector
wire        tm_ack = wb_stb & wb_cyc & wb_ack & ~wb_we & (wb_adr == 16'o000100);
                                       //
wire [31:0] baud;                      //
wire        tx_irq, tx_ack;            //
wire        rx_irq, rx_ack;            //
//______________________________________________________________________________
//
assign   wb_clk = sys_clk_p;
assign   sys_init = vm_init_out;
assign   baud = 921600/`CONFIG_BAUD_RATE-1;

assign   vm_halt = ext_halt;

assign   sys_us = ena_us;
assign   sys_ms = ena_ms;

defparam reset.OSCCLK      = `CONFIG_OSC_CLOCK;
defparam reset.REFCLK      = `CONFIG_SYS_CLOCK;
defparam reset.PWR_WIDTH   = `CONFIG_RESET_PULSE_WIDTH_CLK;
defparam reset.DEBOUNCE    = `CONFIG_RESET_BUTTON_DEBOUNCE_MS;
defparam reset.DCLO_WIDTH  = `CONFIG_DCLO_WIDTH_CLK;
defparam reset.ACLO_DELAY  = `CONFIG_ACLO_DELAY_CLK;
defparam reset.SYSTICK     = `CONFIG_TIMER_TICK;
defparam reset.SLOW_DIV    = `CONFIG_SLOW_DIV;

wbc_rst reset
(
   .osc_clk(osc_clk),
   .sys_clk(wb_clk),
   .pll_lock(sys_plock),
   .button(ext_reset),
   .sys_ready(ext_ready),

   .pwr_rst(pwr_rst),
   .sys_rst(sys_rst),
   .sys_dclo(vm_dclo_in),
   .sys_aclo(vm_aclo_in),
   .sys_us(ena_us),
   .sys_ms(ena_ms),
   .sys_slow(clk_slow),
   .sys_irq(i50Hz)
);

//______________________________________________________________________________
//
// CPU instantiation
//
t11_wb cpu
(
   .vm_clk_p(sys_clk_p),               // positive processor clock
   .vm_clk_n(sys_clk_n),               // negative processor clock
                                       //
   .vm_init(vm_init_out),              // peripheral reset
   .vm_dclo(vm_dclo_in),               // processor reset
                                       //
   .t11_halt(vm_halt | ti_req[6]),     // halt mode interrupt request
   .t11_pf(ti_req[5]),                 // power fail notification
   .t11_virq(vm_vec),                  // vectored interrupt request
   .t11_cp(vm_cp),                     // coded interrupt priority
   .t11_bsel(`CONFIG_T11_START_SEL),   // start address selector
                                       //
   .wbm_ios_o(wb_ios),                 // master wishbone I/O select
   .wbm_adr_o(wb_adr),                 // master wishbone address
   .wbm_dat_o(wb_out),                 // master wishbone data output
   .wbm_dat_i(wb_mux),                 // master wishbone data input
   .wbm_cyc_o(wb_cyc),                 // master wishbone cycle
   .wbm_we_o(wb_we),                   // master wishbone direction
   .wbm_sel_o(wb_sel),                 // master wishbone byte selection
   .wbm_stb_o(wb_stb),                 // master wishbone strobe
   .wbm_ack_i(wb_ack),                 // master wishbone acknowledgement
                                       //
   .wbi_dat_i(ti_req[4] ? {8'o000, ti_vec} : vm_ivec),   // interrupt vector input
   .wbi_stb_o(vm_istb)                 // interrupt vector strobe
);

//
// Interrupt request selection, the highest priority wins:
//  - test registers (IREQ), if any request is set there, drive the pins as is
//  - external vector requests from the VIC, priority level to the coded priority
//  - system timer, internal vector, priority 6 (VEC negated)
//
always @(*)
begin
   if (|ti_req[4:0])
   begin
      vm_cp  = ti_req[3:0];
      vm_vec = ti_req[4];
   end
   else
   if (vm_virq[7])
   begin
      vm_cp  = 4'b1111;                // prio 7
      vm_vec = 1'b1;
   end
   else
   if (vm_virq[6])
   begin
      vm_cp  = 4'b1011;                // prio 6
      vm_vec = 1'b1;
   end
   else
   if (tm_irq)
   begin
      vm_cp  = 4'b1011;                // prio 6, vector 100
      vm_vec = 1'b0;
   end
   else
   if (vm_virq[5])
   begin
      vm_cp  = 4'b0111;                // prio 5
      vm_vec = 1'b1;
   end
   else
   if (vm_virq[4])
   begin
      vm_cp  = 4'b0011;                // prio 4
      vm_vec = 1'b1;
   end
   else
   begin
      vm_cp  = 4'b0000;
      vm_vec = 1'b0;
   end
end

//______________________________________________________________________________
//
wbc_mem mem(
   .wb_clk_i(wb_clk),
   .wb_adr_i(wb_adr[15:0]),
   .wb_dat_i(wb_out),
   .wb_dat_o(mx_dat[1]),
   .wb_cyc_i(wb_cyc),
   .wb_we_i(wb_we),
   .wb_sel_i(wb_sel),
   .wb_stb_i(mx_stb[1]),
   .wb_ack_o(mx_ack[1])
);

//______________________________________________________________________________
//
defparam uart.REFCLK = `CONFIG_SYS_CLOCK;

wbc_uart uart
(
   .wb_clk_i(wb_clk),
   .wb_rst_i(sys_init),
   .wb_adr_i(wb_adr[2:0]),
   .wb_dat_i(wb_out),
   .wb_dat_o(mx_dat[2]),
   .wb_cyc_i(wb_cyc),
   .wb_we_i(wb_we),
   .wb_stb_i(mx_stb[2]),
   .wb_ack_o(mx_ack[2]),

   .tx_dat_o(uart_txd),
   .tx_cts_i(uart_cts),
   .rx_dat_i(uart_rxd),
   .rx_dtr_o(uart_rts),

   .tx_irq_o(tx_irq),
   .tx_ack_i(tx_ack),
   .rx_irq_o(rx_irq),
   .rx_ack_i(rx_ack),

   .cfg_bdiv(baud[15:0]),
   .cfg_nbit(2'b11),
   .cfg_nstp(1'b1),
   .cfg_pena(1'b0),
   .cfg_podd(1'b0)
);

//
// System timer request, cleared by the interrupt vector (000100) fetch
//
always @(posedge wb_clk)
begin
   tm_pre <= i50Hz;
   if (sys_init)
      tm_irq <= 1'b0;
   else
      if (tm_ack)
         tm_irq <= 1'b0;
      else
         if (i50Hz & ~tm_pre & ena_timer)       // rising edge of the tick
            tm_irq <= 1'b1;
end

wbc_vic #(.N(2)) vic
(
   .wb_clk_i(wb_clk),
   .wb_rst_i(vm_dclo_in),
   .wb_irq_o(vm_virq),
   .wb_dat_o(vm_ivec),
   .wb_stb_i(vm_istb),
   .wb_ack_o(),
   .wb_una_i(1'b0),
   .rsel(ext_una),
   .ivec({16'o070064, 16'o070060}),
   .ireq({tx_irq, rx_irq}),
   .iack({tx_ack, rx_ack})
);

//______________________________________________________________________________
//
assign mx_stb[0]  = wb_stb & wb_cyc &  wb_ios & (wb_adr[12:4] == (13'o17700 >> 4));
assign mx_stb[1]  = wb_stb & wb_cyc & ~wb_ios & (wb_adr[15:14] == 2'o0);
assign mx_stb[2]  = wb_stb & wb_cyc &  wb_ios & (wb_adr[12:3] == (13'o17560 >> 3));

assign mx_stb[3]  = wb_stb & wb_cyc & ~(mx_stb[0] | mx_stb[1] | mx_stb[2]);
assign mx_dat[3]  = 16'o000000;
assign mx_ack[3]  = mx_stb[3];

assign wb_ack     = mx_ack[0] | mx_ack[1] | mx_ack[2] | mx_ack[3];
assign wb_mux     = (mx_stb[0] ? mx_dat[0] : 16'o000000)
                  | (mx_stb[1] ? mx_dat[1] : 16'o000000)
                  | (mx_stb[2] ? mx_dat[2] : 16'o000000);

//______________________________________________________________________________
//
// Simulation stop flag and console
//
assign tty_end    = wb_stb & wb_cyc & (wb_adr[15:0] == 16'o000172);
assign tty_dat    = wb_out[7:0];
assign tty_stb    = wb_ios & (wb_adr[12:0] == 13'o17566) & wb_stb & wb_we & wb_ack;

//______________________________________________________________________________
//
// 7-segment display registers and switches
//
assign seg_hex0   = vm_reg0[7:0];
assign seg_hex1   = vm_reg0[15:8];
assign seg_hex2   = vm_reg1[7:0];
assign seg_hex3   = vm_reg1[15:8];

always @(posedge wb_clk)
begin
   if (sys_init)
   begin
      vm_reg0 <= 16'o000000;
      vm_reg1 <= 16'o000000;
   end
   else
   begin
      if (mx_stb[0] &  wb_adr[3] & ~wb_adr[0] & wb_we) vm_reg0 <= wb_out;
      if (mx_stb[0] &  wb_adr[3] &  wb_adr[0] & wb_we) vm_reg1 <= wb_out;
   end
end

//
// Interrupt test registers (the T-11 test program uses them):
//    177700 IREQ  - [6] HLT, [5] PF, [4] VEC, [3:0] CP3-CP0 pin levels
//    177702 IVEC  - interrupt vector, used when VEC is requested via IREQ
//
always @(posedge wb_clk)
begin
   if (sys_init)
   begin
      ti_req <= 7'o000;
      ti_vec <= 8'o000;
   end
   else
      if (mx_stb[0] & ~wb_adr[3] & wb_we & ~wb_adr[0])
      begin
         if (~wb_adr[1]) ti_req <= wb_out[6:0];
         else            ti_vec <= wb_out[7:0];
      end
end

assign mx_dat[0]  = 16'o000000;
assign mx_ack[0]  = mx_stb[0];

assign leds[0]    = ena_timer;
assign leds[1]    = ena_slow;
assign leds[2]    = ext_halt;
assign leds[3]    = vm_aclo_in;
assign leds[4]    = vm_dclo_in;
assign leds[5]    = sys_rst;
assign leds[6]    = pwr_rst;
assign leds[7]    = |vm_virq;

//______________________________________________________________________________
//
endmodule

