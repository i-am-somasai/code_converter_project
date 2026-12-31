`timescale 1ns/1ps

module Code_Converter(
    input clk,
    input rst,
    input Start,
    input Convert,
    input [7:0] Data_in,
    output [7:0] Data_out,
    output Done
`ifdef FORMAL
    , output [3:0] f_state
    , output [2:0] f_count_shadow
    , output [2:0] f_count
    , output [7:0] f_r2
`endif
);

    wire R1_in, R1_out, R2_in, R2_out, R3_in, R3_out, R4_in, R4_out;
    wire load_count, dec_count;
    
    Control_Unit cu (
        .clk(clk),
        .rst(rst),
        .Start(Start),
        .Convert(Convert),
        .R1_in(R1_in),
        .R1_out(R1_out),
        .R2_in(R2_in),
        .R2_out(R2_out),
        .R3_in(R3_in),
        .R3_out(R3_out),
        .R4_in(R4_in),
        .R4_out(R4_out),
        .Done(Done),
        .load_count(load_count),
        .dec_count(dec_count)
`ifdef FORMAL
        , .f_state(f_state)
        , .f_count_shadow(f_count_shadow)
`endif
    );
    
    Data_Path dp (
        .clk(clk),
        .rst(rst),
        .R1_in(R1_in),
        .R1_out(R1_out),
        .R2_in(R2_in),
        .R2_out(R2_out),
        .R3_in(R3_in),
        .R3_out(R3_out),
        .R4_in(R4_in),
        .R4_out(R4_out),
        .load_count(load_count),
        .dec_count(dec_count),
        .Data_in(Data_in),
        .Start(Start),
        .Data_out(Data_out)
`ifdef FORMAL
        , .f_count(f_count)
        , .f_r2(f_r2)
`endif
    );

endmodule

module Data_Path(
    input clk,
    input rst,
    input R1_in, R1_out, R2_in, R2_out, R3_in, R3_out, R4_in, R4_out,
    input load_count,
    input dec_count,
    input [7:0] Data_in,
    input Start,
    output [7:0] Data_out
`ifdef FORMAL
    , output [2:0] f_count
    , output [7:0] f_r2
`endif
);
    reg [7:0] R1;
    reg [7:0] R2;
    reg R3;
    reg R4;
    reg [2:0] count;
    
    // Priority multiplexer replaces tri-state internal bus (ASIC-friendly)
    wire bus_1bit;
    wire xor_out = R3 ^ R4;
    
    assign bus_1bit = R1_out           ? R1[count] :
                      R2_out           ? R2[count] :
                      (R3_out & R4_out) ? xor_out  :
                      1'b0;
    
    // Count register (moved here from Control Unit – proper DPU methodology)
    always @(posedge clk or posedge rst) begin
        if (rst)
            count <= 3'd7;
        else if (load_count)
            count <= 3'd7;
        else if (dec_count)
            count <= count - 3'd1;
    end
    
    // R1: 8-bit PIPO register
    always @(posedge clk or posedge rst) begin
        if (rst) 
            R1 <= 8'b0;
        else if (R1_in) 
            R1 <= Data_in;
    end
    
    // R2: 8-bit PIPO register (bit-by-bit loading via count index)
    always @(posedge clk or posedge rst) begin
        if (rst) 
            R2 <= 8'b0;
        else if (R2_in) 
            R2[count] <= bus_1bit;
    end
    
    // R3: 1-bit register
    always @(posedge clk or posedge rst) begin
        if (rst) 
            R3 <= 1'b0;
        else if (R3_in) 
            R3 <= bus_1bit;
    end
    
    // R4: 1-bit register
    always @(posedge clk or posedge rst) begin
        if (rst) 
            R4 <= 1'b0;
        else if (R4_in) 
            R4 <= bus_1bit;
    end
    
    // Output driven to 0 when inactive (no tri-state, ASIC-friendly)
    assign Data_out = Start ? R2 : 8'b00000000;

`ifdef FORMAL
    assign f_count = count;
    assign f_r2    = R2;
`endif
    
endmodule

module Control_Unit(
    input clk,
    input rst,
    input Start,
    input Convert,
    output reg R1_in,
    output reg R1_out,
    output reg R2_in,
    output reg R2_out,
    output reg R3_in,
    output reg R3_out,
    output reg R4_in,
    output reg R4_out,
    output reg Done,
    output reg load_count,
    output reg dec_count
`ifdef FORMAL
    , output [3:0] f_state
    , output [2:0] f_count_shadow
`endif
);

    // localparam prevents accidental override from instantiation
    localparam IDLE     = 4'd0,
               LOAD_R1  = 4'd1,
               MSB_XFER = 4'd2,
               R3_B2G   = 4'd3,
               R3_G2B   = 4'd4,
               DEC      = 4'd5,
               R4_XFER  = 4'd6,
               XOR_XFER = 4'd7,
               DONE_ST  = 4'd8;
               
    reg [3:0] state, next_state;

    // Internal count mirror for next-state logic (count == 0 check)
    // The actual count lives in Data_Path; here we track it for FSM decisions
    reg [2:0] count_shadow;

    // State register
    always @(posedge clk or posedge rst) begin
        if (rst) state <= IDLE;
        else state <= next_state;
    end

    // Shadow count register (mirrors data path count for FSM decisions)
    always @(posedge clk or posedge rst) begin
        if (rst) count_shadow <= 3'd7;
        else if (state == LOAD_R1) count_shadow <= 3'd7;
        else if (state == DEC) count_shadow <= count_shadow - 3'd1;
    end

    // Moore Next State Logic
    always @(*) begin
        next_state = state;
        case (state)
            IDLE: begin
                if (Start) next_state = LOAD_R1;
            end
            LOAD_R1: next_state = MSB_XFER;
            MSB_XFER: begin
                if (Convert == 1'b0) next_state = R3_B2G;
                else next_state = R3_G2B;
            end
            R3_B2G: next_state = DEC;
            R3_G2B: next_state = DEC;
            DEC: next_state = R4_XFER;
            R4_XFER: next_state = XOR_XFER;
            XOR_XFER: begin
                if (count_shadow == 3'd0) next_state = DONE_ST;
                else if (Convert == 1'b0) next_state = R3_B2G;
                else next_state = R3_G2B;
            end
            DONE_ST: begin
                if (!Start) next_state = IDLE;
            end
            default: next_state = IDLE;
        endcase
    end

    // Moore Outputs
    always @(*) begin
        // default all control signals to 0
        R1_in = 1'b0; R1_out = 1'b0;
        R2_in = 1'b0; R2_out = 1'b0;
        R3_in = 1'b0; R3_out = 1'b0;
        R4_in = 1'b0; R4_out = 1'b0;
        Done = 1'b0;
        load_count = 1'b0;
        dec_count  = 1'b0;
        
        case (state)
            LOAD_R1: begin
                R1_in = 1'b1;
                load_count = 1'b1;
            end
            MSB_XFER: begin
                R1_out = 1'b1;
                R2_in = 1'b1;
            end
            R3_B2G: begin
                R1_out = 1'b1;
                R3_in = 1'b1;
            end
            R3_G2B: begin
                R2_out = 1'b1;
                R3_in = 1'b1;
            end
            DEC: begin
                dec_count = 1'b1;
            end
            R4_XFER: begin
                R1_out = 1'b1;
                R4_in = 1'b1;
            end
            XOR_XFER: begin
                R3_out = 1'b1;
                R4_out = 1'b1;
                R2_in  = 1'b1;
            end
            DONE_ST: begin
                Done = 1'b1;
            end
            default: begin
                // All control outputs already default to 0 above.
            end
        endcase
    end

`ifdef FORMAL
    assign f_state        = state;
    assign f_count_shadow = count_shadow;
`endif

endmodule
