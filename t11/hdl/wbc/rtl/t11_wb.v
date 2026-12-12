//
// T-11 (1807BM1) synchronous model with Wishbone interface
//______________________________________________________________________________
//
// Wraps the pin-level `t11` core into a classic Wishbone B4 master. The
// T-11 multiplexed bus protocol is translated as follows:
//
//  - address phase (RAS asserted, CAS negated): the address is latched from
//    the multiplexed A/D output
//  - data phase (RAS, CAS and PI asserted): one Wishbone cycle is run,
//      * read/fetch  (WB_N = 11) - wbm_we_o = 0, wbm_sel_o = 11
//      * write       (WB_N != 11) - wbm_we_o = 1, wbm_sel_o = {WB1, WB0},
//                                   wbm_dat_o is the A/D output
//    the core READY input is held low until wbm_ack_i, then the read data
//    is registered and presented to the core
//  - interrupt acknowledge (SEL = 10): the core runs this cycle with fixed
//    timing (RAS is asserted for a single clock and READY is not sampled),
//    so the cycle cannot be stalled. The vector is passed to the core
//    combinationally from wbi_dat_i[7:0]. wbi_stb_o is asserted for the whole
//    time SEL = 10, i.e. one clock before RAS and during it, so a vector
//    source with one clock latency (like the wbc_vic) has the vector ready
//    when the core takes it
//  - refresh and DMA grant (SEL = 01 / 11) are ignored
//
// Interrupt inputs are the T-11 native ones (all active high):
//    t11_halt    - supervisor exception (HLT)
//    t11_pf      - power fail (PF)
//    t11_virq    - vectored interrupt request (VEC), vector read by wbi_*
//    t11_cp      - coded interrupt priority/vector request (CP3-CP0)
//    t11_bsel    - start address selector (sampled during DCLO)
//
// The wbm_ios_o output is set for addresses in the upper 8K I/O page
// (adr[15:13] = 111).
//______________________________________________________________________________
//
module t11_wb
(
   input          vm_clk_p,      // positive edge clock
   input          vm_clk_n,      // negative edge clock
                                 //
   output         vm_init,       // peripheral reset output
   input          vm_dclo,       // processor reset
                                 //
   input          t11_halt,      // halt mode interrupt
   input          t11_pf,        // power fail notification
   input          t11_virq,      // vectored interrupt request
   input  [3:0]   t11_cp,        // coded interrupt priority
   input  [2:0]   t11_bsel,      // start address selector
                                 //
   output         wbm_ios_o,     // master wishbone I/O select
   output [15:0]  wbm_adr_o,     // master wishbone address
   output [15:0]  wbm_dat_o,     // master wishbone data output
   input  [15:0]  wbm_dat_i,     // master wishbone data input
   output         wbm_cyc_o,     // master wishbone cycle
   output         wbm_we_o,      // master wishbone direction
   output [1:0]   wbm_sel_o,     // master wishbone byte selection
   output         wbm_stb_o,     // master wishbone strobe
   input          wbm_ack_i,     // master wishbone acknowledgement
                                 //
   input  [15:0]  wbi_dat_i,     // interrupt vector input (bits 7:0 used)
   output         wbi_stb_o      // interrupt vector strobe (SEL = 10)
);

//______________________________________________________________________________
//
wire           bclr_n;
wire  [15:0]   ad_out;
wire  [1:0]    sel;
wire  [1:0]    wb_n;
wire           ras_n, cas_n, pi;
wire  [15:0]   ad_in;
wire           ready;

reg   [15:0]   adr;                    // latched address
reg   [15:0]   dat;                    // read data register
reg            done;                   // data phase completed

wire           addr_ph, data_ph, int_ph;
wire           wbm_ack;

//______________________________________________________________________________
//
assign addr_ph = ~ras_n & cas_n;
assign data_ph = ~ras_n & ~cas_n & pi & ~sel[1];
assign int_ph  = addr_ph & sel[1] & ~sel[0];

assign wbm_cyc_o = data_ph & ~done;
assign wbm_stb_o = wbm_cyc_o;
assign wbm_ack   = wbm_stb_o & wbm_ack_i;
assign wbm_we_o  = ~(wb_n[0] & wb_n[1]);
assign wbm_sel_o = wbm_we_o ? ~wb_n : 2'b11;
assign wbm_adr_o = adr;
assign wbm_dat_o = ad_out;
assign wbm_ios_o = &adr[15:13];

assign wbi_stb_o = sel[1] & ~sel[0];     // starts one clock before RAS

assign vm_init   = ~bclr_n;

//
// The core samples READY on the non-T4 phases, the cycle is
// stalled until the slave acknowledges it
//
assign ready     = ~wbm_stb_o;
assign ad_in     = sel[1] ? {8'h00, wbi_dat_i[7:0]} : dat;

//______________________________________________________________________________
//
always @(posedge vm_clk_p)
begin
   //
   // Address is valid at A/D output until CAS is asserted
   //
   if (addr_ph)
      adr <= ad_out;

   if (~data_ph)
      done <= 1'b0;
   else
      if (wbm_ack)
         done <= 1'b1;

   if (wbm_ack)
      dat <= wbm_dat_i;

end

//______________________________________________________________________________
//
t11 cpu
(
   .pin_clk_p(vm_clk_p),         // processor clock, positive
   .pin_clk_n(vm_clk_n),         // processor clock, negative
   .pin_dclo(vm_dclo),           // processor power-up
   .pin_bclr_n(bclr_n),          // bus clear
                                 //
   .pin_ad_in(ad_in),            // bus input
   .pin_ad_out(ad_out),          // bus output
   .pin_sel(sel),                // select output flag
   .pin_wb_n(wb_n),              // read/write low/high byte
   .pin_ready(ready),            // bus ready
                                 //
   .pin_ras_n(ras_n),            //
   .pin_cas_n(cas_n),            //
   .pin_pi(pi),                  // priority input strobe
                                 //
   .pin_hlt_n(~t11_halt),        // supervisor exception requests
   .pin_pf_n(~t11_pf),           // power fail notification
   .pin_vec_n(~t11_virq),        // vectored interrupt request
   .pin_cp_n(~t11_cp),           // coded interrupt priority
   .pin_bsel(t11_bsel)           // start address selector
);

endmodule
