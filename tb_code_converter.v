`timescale 1ns/1ps

module tb_code_converter;

    reg clk;
    reg rst;
    reg Start;
    reg Convert;
    reg [7:0] Data_in;
    
    wire [7:0] Data_out;
    wire Done;
    
    Code_Converter uut (
        .clk(clk),
        .rst(rst),
        .Start(Start),
        .Convert(Convert),
        .Data_in(Data_in),
        .Data_out(Data_out),
        .Done(Done)
    );
    
    // Helper function for expected binary to gray
    function [7:0] bin_to_gray;
        input [7:0] bin;
        integer i;
        begin
            bin_to_gray[7] = bin[7];
            for (i = 6; i >= 0; i = i - 1) begin
                bin_to_gray[i] = bin[i] ^ bin[i+1];
            end
        end
    endfunction
    
    // Helper function for expected gray to binary
    function [7:0] gray_to_bin;
        input [7:0] gray;
        integer i;
        begin
            gray_to_bin[7] = gray[7];
            for (i = 6; i >= 0; i = i - 1) begin
                gray_to_bin[i] = gray[i] ^ gray_to_bin[i+1];
            end
        end
    endfunction

    reg [7:0] expected_gray;
    reg [7:0] expected_bin;
    integer test_idx;
    integer b2g_pass, b2g_fail;
    integer g2b_pass, g2b_fail;
        
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    initial begin
        // Initialize Inputs
        rst = 1;
        Start = 0;
        Convert = 0;
        Data_in = 8'h00;
        b2g_pass = 0; b2g_fail = 0;
        g2b_pass = 0; g2b_fail = 0;
        
        #20;
        rst = 0;
        #20;
        
        $display("==================================================");
        $display("   STARTING EXHAUSTIVE CODE CONVERTER TESTS");
        $display("   256 Binary-to-Gray + 256 Gray-to-Binary");
        $display("==================================================");

        // ---------------------------------------------------------
        // Exhaustive Tests: Binary to Gray (Convert = 0)
        // All 256 possible 8-bit values
        // ---------------------------------------------------------
        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            expected_gray = bin_to_gray(test_idx[7:0]);
            
            Data_in = test_idx[7:0];
            Convert = 0;
            Start = 1;
            
            wait(Done == 1);
            #1;
            
            if (Data_out === expected_gray) begin
                b2g_pass = b2g_pass + 1;
            end else begin
                b2g_fail = b2g_fail + 1;
                $display("[B2G] FAIL: Bin %b (%02h) -> Expected %b (%02h), Got %b (%02h)",
                    test_idx[7:0], test_idx[7:0], expected_gray, expected_gray, Data_out, Data_out);
            end
                
            Start = 0;
            #20;
        end
        
        $display("--------------------------------------------------");
        $display("[B2G] Results: %0d PASSED, %0d FAILED out of 256", b2g_pass, b2g_fail);
        $display("--------------------------------------------------");

        // ---------------------------------------------------------
        // Exhaustive Tests: Gray to Binary (Convert = 1)
        // All 256 possible 8-bit values
        // ---------------------------------------------------------
        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            expected_bin = gray_to_bin(test_idx[7:0]);
            
            Data_in = test_idx[7:0];
            Convert = 1;
            Start = 1;
            
            wait(Done == 1);
            #1;
            
            if (Data_out === expected_bin) begin
                g2b_pass = g2b_pass + 1;
            end else begin
                g2b_fail = g2b_fail + 1;
                $display("[G2B] FAIL: Gray %b (%02h) -> Expected %b (%02h), Got %b (%02h)",
                    test_idx[7:0], test_idx[7:0], expected_bin, expected_bin, Data_out, Data_out);
            end
                
            Start = 0;
            #20;
        end
        
        $display("--------------------------------------------------");
        $display("[G2B] Results: %0d PASSED, %0d FAILED out of 256", g2b_pass, g2b_fail);
        $display("==================================================");
        $display("   TOTAL: %0d PASSED, %0d FAILED out of 512",
            b2g_pass + g2b_pass, b2g_fail + g2b_fail);
        $display("==================================================");
        $finish;
    end
    
    // Dump waves
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_code_converter);
    end

endmodule
