`timescale 1ns/1ps

// Formal verification wrapper for Code_Converter.
// Uses observation ports guarded by `ifdef FORMAL in code_converter.v so that
// normal lint, simulation, and synthesis leave the RTL untouched.
module code_converter_formal(
    input       clk,
    input       rst,
    input       Start,
    input       Convert,
    input [7:0] Data_in
);

    localparam [3:0] IDLE     = 4'd0,
                     LOAD_R1  = 4'd1,
                     MSB_XFER = 4'd2,
                     R3_B2G   = 4'd3,
                     R3_G2B   = 4'd4,
                     DEC      = 4'd5,
                     R4_XFER  = 4'd6,
                     XOR_XFER = 4'd7,
                     DONE_ST  = 4'd8;

    localparam [5:0] EXPECTED_LATENCY = 6'd31;

    wire [7:0] Data_out;
    wire       Done;
    wire [3:0] f_state;
    wire [2:0] f_count_shadow;
    wire [2:0] f_count;
    wire [7:0] f_r2;

    Code_Converter dut (
        .clk(clk),
        .rst(rst),
        .Start(Start),
        .Convert(Convert),
        .Data_in(Data_in),
        .Data_out(Data_out),
        .Done(Done),
        .f_state(f_state),
        .f_count_shadow(f_count_shadow),
        .f_count(f_count),
        .f_r2(f_r2)
    );

    // Independent reference functions
    function [7:0] ref_bin_to_gray;
        input [7:0] bin;
        begin
            ref_bin_to_gray = bin ^ (bin >> 1);
        end
    endfunction

    function [7:0] ref_gray_to_bin;
        input [7:0] g;
        reg [7:0] b;
        begin
            b[7] = g[7];
            b[6] = b[7] ^ g[6];
            b[5] = b[6] ^ g[5];
            b[4] = b[5] ^ g[4];
            b[3] = b[4] ^ g[3];
            b[2] = b[3] ^ g[2];
            b[1] = b[2] ^ g[1];
            b[0] = b[1] ^ g[0];
            ref_gray_to_bin = b;
        end
    endfunction

    function [7:0] ref_convert;
        input [7:0] din;
        input       mode;
        begin
            ref_convert = mode ? ref_gray_to_bin(din) : ref_bin_to_gray(din);
        end
    endfunction

    // Reset handling: hold rst=1 on cycle 0, then rst=0 thereafter.
    reg f_past_valid;
    initial f_past_valid = 1'b0;

    // Scoreboard tracking active conversion
    reg       active;
    reg [7:0] cap_in;
    reg       cap_conv;
    reg [5:0] cyc;
    reg       saw_start_drop;

    initial begin
        active         = 1'b0;
        cap_in         = 8'h00;
        cap_conv       = 1'b0;
        cyc            = 6'd0;
        saw_start_drop = 1'b0;
    end

    always @(posedge clk) begin
        f_past_valid <= 1'b1;

        if (!f_past_valid) begin
            assume (rst);
        end else begin
            assume (!rst);
        end

        if (rst) begin
            active         <= 1'b0;
            cap_in         <= 8'h00;
            cap_conv       <= 1'b0;
            cyc            <= 6'd0;
            saw_start_drop <= 1'b0;
        end else begin
            // Track conversion start from IDLE (latency measured from here)
            if (f_state == IDLE && Start) begin
                active         <= 1'b1;
                cyc            <= 6'd1;
                saw_start_drop <= 1'b0;
            end else if (active) begin
                if (f_state == DONE_ST) begin
                    if (!Start) begin
                        active         <= 1'b0;
                        cyc            <= 6'd0;
                        saw_start_drop <= 1'b0;
                    end
                end else begin
                    cyc <= cyc + 6'd1;
                    if (!Start) begin
                        saw_start_drop <= 1'b1;
                    end
                end
            end

            // Match RTL sampling instants:
            // - Data_in is latched into R1 in LOAD_R1
            // - Convert is first sampled in MSB_XFER (and held until DONE_ST)
            if (f_state == LOAD_R1) begin
                cap_in <= Data_in;
            end
            if (f_state == MSB_XFER) begin
                cap_conv <= Convert;
            end
        end
    end

    // Environment assumption: Convert is held stable from the cycle after
    // MSB_XFER until DONE_ST (RTL samples Convert at MSB_XFER and XOR_XFER).
    always @(posedge clk) begin
        if (f_past_valid && !rst && active &&
            f_state != IDLE && f_state != LOAD_R1 &&
            f_state != MSB_XFER && f_state != DONE_ST) begin
            assume (Convert == cap_conv);
        end
    end

    // Safety, functional, bounded-liveness, and cover properties
    always @(posedge clk) begin
        if (f_past_valid && !rst) begin
            // (2) FSM safety: state is always one of the 9 legal values
            assert (f_state <= DONE_ST);

            // (3) Counter mirror: count_shadow matches Data_Path count
            assert (f_count_shadow == f_count);

            // (4) Done is high only in DONE_ST (and always high in DONE_ST)
            assert (Done == (f_state == DONE_ST));

            // (5) Data_out is 0 whenever Start is low
            if (!Start) begin
                assert (Data_out == 8'h00);
            end

            // (6) Bounded liveness: after Start in IDLE with no reset, Done is
            // reached in exactly 31 cycles (and never stalls past 31 cycles).
            if (active) begin
                assert (cyc <= EXPECTED_LATENCY);
                if (cyc == EXPECTED_LATENCY) begin
                    assert (Done == 1'b1);
                end
            end

            // (1) Functional correctness whenever Done is high
            if (Done) begin
                assert (active);
                assert (cyc == EXPECTED_LATENCY);
                assert (f_r2 == ref_convert(cap_in, cap_conv));
                if (Start) begin
                    assert (Data_out == ref_convert(cap_in, cap_conv));
                end else begin
                    assert (Data_out == 8'h00);
                end
            end

            // Cover properties: both modes reach Done with non-trivial data,
            // and a mid-conversion Start drop also reaches Done.
            cover (Done && Start && !cap_conv && (cap_in == 8'h5A) && (Data_out == 8'h77));
            cover (Done && Start &&  cap_conv && (cap_in == 8'h77) && (Data_out == 8'h5A));
            cover (Done && !Start && saw_start_drop);
        end
    end

endmodule
