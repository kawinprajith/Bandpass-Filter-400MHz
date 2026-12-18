`timescale 1 ns / 10 ps

// -----------------------------------------------------------------------------
// 129-tap linear-phase FIR, symmetric systolic architecture for DSP58 (Versal)
//
// Target: 400 MHz.
//
// The coefficients are symmetric (h[k] == h[128-k]), so only 65 multipliers
// are needed: tap k (0..63) computes h[k] * (x[n-k] + x[n-128+k]) using the
// DSP58 pre-adder, and tap 64 (center) computes h[64] * x[n-64].
//
// Each tap maps onto exactly one DSP58:
//   A1/A2 regs : forward sample chain (cascaded tap to tap via ACOUT->ACIN)
//   DREG       : reverse sample (broadcast from the end of a fabric delay line)
//   ADREG      : pre-adder output (A + D)
//   MREG       : multiplier output
//   PREG       : running sum (cascaded tap to tap via PCOUT->PCIN)
// Every timing path is a single register-to-register hop inside or between
// DSPs, so there is no long combinational adder tree.
//
// Latency: filtered_signal(n) corresponds to the original direct-form
// FIR output 69 clock cycles later than in the old (single-cycle) version.
// Numeric result (Q1.17 coefficients, output = sum[32:17]) is unchanged.
// -----------------------------------------------------------------------------

module fir (
    input                    clk,
    input  signed [15:0]     noisy_signal,
    output reg signed [15:0] filtered_signal
);

localparam NTAPS       = 129;
localparam NUNIQ       = (NTAPS + 1) / 2;   // 65 unique coefficients
localparam CENTER      = NUNIQ - 1;         // 64
localparam COEFF_WIDTH = 18;
localparam ACC_WIDTH   = 48;
localparam DLY_LEN     = 128;               // reverse-path fabric delay line
localparam NREP        = 8;                 // copies of the broadcast register
localparam REP_GROUP   = (CENTER + NREP - 1) / NREP;  // DSPs per copy (8)

integer i;

// -----------------------------------------------------------------------------
// Coefficients (constant, loaded at elaboration)
// -----------------------------------------------------------------------------
reg signed [COEFF_WIDTH-1:0] coeff [0:NTAPS-1];

initial begin
    $readmemh("fir_coeffs.mem", coeff);
end

// -----------------------------------------------------------------------------
// Input register
// -----------------------------------------------------------------------------
reg signed [15:0] x_r = 16'sd0;

always @(posedge clk)
    x_r <= noisy_signal;

// -----------------------------------------------------------------------------
// Reverse-path delay line (fabric, maps to SRLs).
// Output is x_r delayed by DLY_LEN cycles, then replicated into NREP
// registers to keep the fan-out to the DSP D inputs low at 400 MHz.
// -----------------------------------------------------------------------------
reg signed [15:0] rev_dly [0:DLY_LEN-1];

initial begin
    for (i = 0; i < DLY_LEN; i = i + 1)
        rev_dly[i] = 16'sd0;
end

always @(posedge clk) begin
    rev_dly[0] <= x_r;
    for (i = 1; i < DLY_LEN; i = i + 1)
        rev_dly[i] <= rev_dly[i-1];
end

(* keep = "true", max_fanout = 8 *)
reg signed [15:0] rev_rep [0:NREP-1];

initial begin
    for (i = 0; i < NREP; i = i + 1)
        rev_rep[i] = 16'sd0;
end

always @(posedge clk) begin
    for (i = 0; i < NREP; i = i + 1)
        rev_rep[i] <= rev_dly[DLY_LEN-1];
end

// -----------------------------------------------------------------------------
// Systolic DSP chain
// -----------------------------------------------------------------------------
// shreg_extract = "no": keep these as real registers so Vivado packs them
// into the DSP58 (A1/A2/D/AD/M/P) instead of collapsing the forward chain
// into SRLs (SRL -> FF paths caused the hold failures).
(* shreg_extract = "no" *) reg signed [15:0]             a1  [0:NUNIQ-1];  // A1 reg
(* shreg_extract = "no" *) reg signed [15:0]             a2  [0:NUNIQ-1];  // A2 reg
(* shreg_extract = "no" *) reg signed [15:0]             d_r [0:NUNIQ-1];  // D reg
(* shreg_extract = "no" *) reg signed [16:0]             ad  [0:NUNIQ-1];  // pre-adder reg
(* shreg_extract = "no" *) reg signed [16+COEFF_WIDTH:0] m   [0:NUNIQ-1];  // multiplier reg (35 b)
(* shreg_extract = "no" *) reg signed [ACC_WIDTH-1:0]    p   [0:NUNIQ-1];  // P reg

initial begin
    for (i = 0; i < NUNIQ; i = i + 1) begin
        a1[i]  = 0;
        a2[i]  = 0;
        d_r[i] = 0;
        ad[i]  = 0;
        m[i]   = 0;
        p[i]   = 0;
    end
end

genvar k;
generate
    for (k = 0; k < NUNIQ; k = k + 1) begin : TAP

        // Forward sample chain: 2 registers per tap
        always @(posedge clk) begin
            if (k == 0)
                a1[k] <= x_r;
            else
                a1[k] <= a2[k-1];
            a2[k] <= a1[k];
        end

        // Reverse sample (center tap has no partner)
        always @(posedge clk) begin
            if (k == CENTER)
                d_r[k] <= 16'sd0;
            else
                d_r[k] <= rev_rep[k / REP_GROUP];
        end

        // Pre-adder, multiplier, post-adder (accumulate chain)
        always @(posedge clk) begin
            ad[k] <= a2[k] + d_r[k];
            m[k]  <= ad[k] * coeff[k];
            if (k == 0)
                p[k] <= m[k];
            else
                p[k] <= p[k-1] + m[k];
        end

    end
endgenerate

// -----------------------------------------------------------------------------
// FIR output register
// Coefficients use Q1.17 scaling.
// Input and output use the same fractional scaling.
// -----------------------------------------------------------------------------
initial filtered_signal = 16'sd0;

always @(posedge clk)
    filtered_signal <= p[CENTER][32:17];

endmodule
