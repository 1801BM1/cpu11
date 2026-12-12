//
// Testbench for the T11 replica, Wishbone master version
//______________________________________________________________________________
//
// The same test program and system map as de0_tb1.v, but the CPU is accessed
// via the t11_wb wrapper. The slave acknowledges with one wait state, the
// interrupt vector is provided combinationally via the wbi_* port.
//______________________________________________________________________________
//
`include "config.v"

module tb_t11_wb();

reg         clk;        // processor clock
reg         dclo;       // processor reset
                        //
wire        init;       //
wire [15:0] adr;        //
wire [15:0] dat_o;      //
reg  [15:0] dat_i;      //
wire        cyc, stb, we;
wire [1:0]  sel;        //
reg         ack;        //
wire        istb;       //
                        //
reg [15:0]  mem [0:8191];
                        //
reg         tty_tx_rdy; // terminal transmitter ready
reg         tty_tx_ie;  // terminal transmitter interrupt enable
reg         tty_rx_ie;  // terminal receiver interrupt enable
reg [7:0]   vec;        //
reg [7:0]   req;        //
wire [3:0]  cp;         //
integer     i;          //

wire        ram_sel = ~adr[15] & ~adr[14];
wire        tty_sel = (adr[15:3] == 13'o17756);
wire        vec_sel = (adr[15:3] == 13'o17770);

//_____________________________________________________________________________
//
initial
begin
   forever
   begin
      clk = 0;
      #(`SIM_CONFIG_CLOCK_HPERIOD);
      clk = 1;
      #(`SIM_CONFIG_CLOCK_HPERIOD);
   end
end

initial
begin
   #`SIM_CONFIG_TIME_LIMIT $finish;
end

always @(negedge cpu.cpu.ir_sth)
begin
   if (~init & cpu.cpu.plm_rdy & (cpu.cpu.ir == 16'o000000))
   begin
      $display("HALT detected, PC=%06O", cpu.cpu.r[7]);
      $finish;
   end
end

initial
begin
   for (i=0; i<8192; i = i + 1)
      mem[i] = 16'h0000;
`ifdef SIM_CONFIG_TEST_FILE
   $readmemh(`SIM_CONFIG_TEST_FILE, mem);
`else
   $readmemh("../../../../tst/out/test.mem", mem);
`endif
   dclo = 1;
   dat_i = 16'o000000;
   ack = 0;
      vec = 8'o000;
   req = 8'o000;
   repeat (4) @ (negedge clk);
   dclo = 0;
   repeat (8) @ (negedge clk);
   #1 $display("Processor DCLO deasserted");
end

//_____________________________________________________________________________
//
// Wishbone slave, one wait state
//
always @(posedge clk)
begin
   ack  <= stb & ~ack;
end

always @(posedge clk)
if (stb & ack)
begin
   if (we)
   begin
      if (ram_sel)
      begin
         if (sel[0]) mem[adr[13:1]][7:0]  <= dat_o[7:0];
         if (sel[1]) mem[adr[13:1]][15:8] <= dat_o[15:8];
      end
   end
end

always @(*)
begin
   if (ram_sel)
      dat_i = mem[adr[13:1]];
   else
   if (tty_sel)
   begin
      case (adr[2:1])
         2'b00:   dat_i = 16'o000200 | (tty_rx_ie << 6);
         2'b10:   dat_i = (tty_tx_rdy << 7) | (tty_tx_ie << 6);
         default: dat_i = 16'o000000;
      endcase
   end
   else
      dat_i = 16'o000000;
end

//_____________________________________________________________________________
//
// Serial terminal simulation (Tx only)
//
assign cp = {2'b00, tty_tx_rdy & tty_tx_ie, 1'b0};

always @(*)
begin
   if (init)
   begin
      tty_tx_ie   <= 0;
      tty_rx_ie   <= 0;
      tty_tx_rdy  <= 1;
      vec         <= 8'o000;
      req         <= 8'o000;
   end
end

always @(negedge tty_tx_rdy)
begin
   for (i = 0; i < 256; i = i + 1)
   begin
@ (negedge clk);
@ (posedge clk);
   end
   tty_tx_rdy = 1;
end

always @(posedge clk)
if (stb & ack & we)
begin
   if (tty_sel & sel[0])
   begin
      if (adr == 16'o177560)
         tty_rx_ie <= dat_o[6];
      if (adr == 16'o177564)
         tty_tx_ie <= dat_o[6];
      if (adr == 16'o177566)
      begin
         tty_tx_rdy <= 0;
`ifdef SIM_CONFIG_DEBUG_TTY
         $display("tty: %06O (%c)", dat_o[7:0], (dat_o[7:0] > 8'o37) ? dat_o[7:0] : 8'o52);
`endif
         if (dat_o[7:0] == 8'o100)
         begin
            $display("@ detected, PC=%06O", cpu.cpu.r[7]);
            $finish;
         end
      end
   end
   if (vec_sel & sel[0])
   begin
      if (adr == 16'o177700)
         req <= dat_o[7:0];
      if (adr == 16'o177702)
         vec <= dat_o[7:0];
   end
end

//_____________________________________________________________________________
//
t11_wb cpu
(
   .vm_clk_p(clk),
   .vm_clk_n(~clk),
   .vm_init(init),
   .vm_dclo(dclo),
                                 //
   .t11_halt(req[6]),
   .t11_pf(req[5]),
   .t11_virq(req[4]),
   .t11_cp(req[3:0] | cp),
   .t11_bsel(`MODE_SELECT_START_ADDR),
                                 //
   .wbm_ios_o(),
   .wbm_adr_o(adr),
   .wbm_dat_o(dat_o),
   .wbm_dat_i(dat_i),
   .wbm_cyc_o(cyc),
   .wbm_we_o(we),
   .wbm_sel_o(sel),
   .wbm_stb_o(stb),
   .wbm_ack_i(ack),
                                 //
   .wbi_dat_i({8'o000, vec}),
   .wbi_stb_o(istb)
);

endmodule
