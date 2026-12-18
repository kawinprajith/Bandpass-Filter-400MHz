
`timescale 1 ns / 10 ps

module fir_tb ();

localparam CORDIC_CLK_PERIOD = 2.5;
localparam FIR_CLK_PERIOD = 2.5;

localparam signed [15:0] PI_POS = 16'h6488;
localparam signed [15:0] PI_NEG = 16'h9B78;
localparam signed [15:0] DC_OFFSET = 16'sd2000;

// Phase increments for 500 MHz sampling
localparam integer PHASE_INC_50MHz  = 5147;
localparam integer PHASE_INC_110MHz = 11324;
localparam integer PHASE_INC_150MHz = 15442;

reg cordic_clk = 1'b0;
reg fir_clk = 1'b0;

reg phase_tvalid = 1'b0;

reg signed [15:0] phase_50MHz = 0;
reg signed [15:0] phase_110MHz = 0;
reg signed [15:0] phase_150MHz = 0;

wire signed [15:0] sin_50MHz, cos_50MHz;
wire sincos_50MHz_tvalid;

wire signed [15:0] sin_110MHz, cos_110MHz;
wire sincos_110MHz_tvalid;

wire signed [15:0] sin_150MHz, cos_150MHz;
wire sincos_150MHz_tvalid;

reg signed [15:0] noisy_signal = 0;
wire signed [15:0] filtered_signal;


// Synthesize 50MHz sine
cordic_0 cordic_inst_0 (
    .aclk                (cordic_clk),
    .s_axis_phase_tvalid (phase_tvalid),
    .s_axis_phase_tdata  (phase_50MHz),
    .m_axis_dout_tvalid  (sincos_50MHz_tvalid),
    .m_axis_dout_tdata   ({sin_50MHz, cos_50MHz})
);


// Synthesize 110MHz sine
cordic_0 cordic_inst_1 (
    .aclk                (cordic_clk),
    .s_axis_phase_tvalid (phase_tvalid),
    .s_axis_phase_tdata  (phase_110MHz),
    .m_axis_dout_tvalid  (sincos_110MHz_tvalid),
    .m_axis_dout_tdata   ({sin_110MHz, cos_110MHz})
);


// Synthesize 150MHz sine
cordic_0 cordic_inst_2 (
    .aclk                (cordic_clk),
    .s_axis_phase_tvalid (phase_tvalid),
    .s_axis_phase_tdata  (phase_150MHz),
    .m_axis_dout_tvalid  (sincos_150MHz_tvalid),
    .m_axis_dout_tdata   ({sin_150MHz, cos_150MHz})
);


// Phase sweep
always @(posedge cordic_clk)
begin
    phase_tvalid <= 1'b1;

    // 50MHz phase sweep
    if (($signed(phase_50MHz) + PHASE_INC_50MHz) <= PI_POS)
        phase_50MHz <= phase_50MHz + PHASE_INC_50MHz;
    else
        phase_50MHz <= PI_NEG +
                       (phase_50MHz + PHASE_INC_50MHz - PI_POS);


    // 110MHz phase sweep
    if (($signed(phase_110MHz) + PHASE_INC_110MHz) <= PI_POS)
        phase_110MHz <= phase_110MHz + PHASE_INC_110MHz;
    else
        phase_110MHz <= PI_NEG +
                        (phase_110MHz + PHASE_INC_110MHz - PI_POS);


    // 150MHz phase sweep
    if (($signed(phase_150MHz) + PHASE_INC_150MHz) <= PI_POS)
        phase_150MHz <= phase_150MHz + PHASE_INC_150MHz;
    else
        phase_150MHz <= PI_NEG +
                        (phase_150MHz + PHASE_INC_150MHz - PI_POS);

end


// Create 500MHz CORDIC clock
always #(CORDIC_CLK_PERIOD/2)
    cordic_clk = ~cordic_clk;


// Create 500MHz FIR clock
always #(FIR_CLK_PERIOD/2)
    fir_clk = ~fir_clk;


// Noisy signal = 50MHz + 110MHz + 150MHz
// Resampled at 500MHz FIR sampling rate
always @(posedge fir_clk)
begin
    noisy_signal <=
        ((sin_50MHz + sin_110MHz + sin_150MHz) / 3 ) + DC_OFFSET ;
end


// Feed noisy signal into FIR bandpass filter
fir fir_inst (
    .clk             (fir_clk),
    .noisy_signal    (noisy_signal),
    .filtered_signal (filtered_signal)
);



integer csv_file;
integer sample_count = 0;

initial begin
    csv_file = $fopen("fir_output_400MHz.csv", "w");

    if (csv_file == 0) begin
        $display("ERROR: CSV FILE COULD NOT BE OPENED");
    end
    else begin
        $display("CSV FILE OPENED SUCCESSFULLY");
        $fdisplay(csv_file, "noisy_signal,filtered_signal");
    end
end

always @(negedge fir_clk)
begin
    if (csv_file != 0 && sample_count < 16384) begin

        $fdisplay(csv_file, "%0d,%0d",
                  $signed(noisy_signal),
                  $signed(filtered_signal));

        sample_count = sample_count + 1;

        if (sample_count == 16384) begin
            $fflush(csv_file);
            $fclose(csv_file);

            $display("CSV EXPORT COMPLETED");
            $display("Total samples written: %0d", sample_count);
        end
    end
end

endmodule
