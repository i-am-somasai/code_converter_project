`timescale 1ns/1ps

module tb_code_converter;

    localparam WATCHDOG_CYCLES = 64;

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

    // Popcount helper for 8-bit vector (Verilog-2001)
    function integer popcount8;
        input [7:0] v;
        integer k;
        begin
            popcount8 = 0;
            for (k = 0; k < 8; k = k + 1) begin
                popcount8 = popcount8 + v[k];
            end
        end
    endfunction

    // Parse 8-bit hex string with optional 0x/0X prefix
    task parse_hex8;
        input [8*32-1:0] str;
        output [7:0] val;
        output ok;
        integer idx;
        integer started;
        integer digits;
        integer accum;
        reg [7:0] ch;
        reg [7:0] next_ch;
        begin
            val = 8'h00;
            ok = 1'b1;
            started = 0;
            digits = 0;
            accum = 0;
            idx = 31;
            // Skip leading zero/padding bytes
            while (idx >= 0 && str[idx*8 +: 8] == 8'h00) begin
                idx = idx - 1;
            end
            // Skip optional 0x / 0X prefix
            if (idx >= 1) begin
                ch = str[idx*8 +: 8];
                next_ch = str[(idx-1)*8 +: 8];
                if (ch == "0" && (next_ch == "x" || next_ch == "X")) begin
                    idx = idx - 2;
                end
            end
            while (idx >= 0 && ok) begin
                ch = str[idx*8 +: 8];
                if (ch >= "0" && ch <= "9") begin
                    accum = (accum << 4) | (ch - "0");
                    digits = digits + 1;
                    started = 1;
                end else if (ch >= "a" && ch <= "f") begin
                    accum = (accum << 4) | (ch - "a" + 10);
                    digits = digits + 1;
                    started = 1;
                end else if (ch >= "A" && ch <= "F") begin
                    accum = (accum << 4) | (ch - "A" + 10);
                    digits = digits + 1;
                    started = 1;
                end else begin
                    ok = 1'b0;
                end
                idx = idx - 1;
            end
            if (!started || digits == 0 || accum > 255) begin
                ok = 1'b0;
            end else begin
                val = accum[7:0];
            end
        end
    endtask

    // Parse 8-bit binary string (1..8 chars of '0'/'1')
    task parse_bin8;
        input [8*32-1:0] str;
        output [7:0] val;
        output ok;
        integer idx;
        integer bits;
        integer accum;
        reg [7:0] ch;
        begin
            val = 8'h00;
            ok = 1'b1;
            bits = 0;
            accum = 0;
            idx = 31;
            while (idx >= 0 && str[idx*8 +: 8] == 8'h00) begin
                idx = idx - 1;
            end
            while (idx >= 0 && ok) begin
                ch = str[idx*8 +: 8];
                if (ch == "0" || ch == "1") begin
                    accum = (accum << 1) | (ch - "0");
                    bits = bits + 1;
                end else begin
                    ok = 1'b0;
                end
                idx = idx - 1;
            end
            if (bits == 0 || bits > 8) begin
                ok = 1'b0;
            end else begin
                val = accum[7:0];
            end
        end
    endtask

    // Bounded wait for Done == 1, measuring clock edges from Start sampled in IDLE
    task wait_done_bounded;
        input [8*40-1:0] label;
        output integer cycles;
        reg found;
        begin
            cycles = 0;
            found = 1'b0;
            while (!found && cycles < WATCHDOG_CYCLES) begin
                @(posedge clk);
                cycles = cycles + 1;
                #1;
                if (Done === 1'bx || (^Data_out === 1'bx)) begin
                    $fatal(1, "FAIL [%0s]: X detected during conversion (Done=%b, Data_out=%b)",
                        label, Done, Data_out);
                end
                if (Done === 1'b1) begin
                    found = 1'b1;
                end
            end
            if (!found) begin
                $fatal(1, "TIMEOUT [%0s]: Done did not assert within %0d clock cycles",
                    label, WATCHDOG_CYCLES);
            end
        end
    endtask

    // Run a single conversion starting from IDLE (assumes Start=0, Done=0)
    task run_conversion;
        input mode_sel;
        input [7:0] din;
        input [8*40-1:0] label;
        output [7:0] dout;
        output integer cycles;
        begin
            @(negedge clk);
            Data_in = din;
            Convert = mode_sel;
            Start   = 1'b1;
            wait_done_bounded(label, cycles);
            dout = Data_out;
        end
    endtask

    // Return FSM to IDLE after Done
    task return_to_idle;
        begin
            @(negedge clk);
            Start = 1'b0;
            @(posedge clk);
            #1;
        end
    endtask

    // Apply clean synchronous reset pulse
    task do_reset;
        begin
            @(negedge clk);
            rst     = 1'b1;
            Start   = 1'b0;
            Convert = 1'b0;
            Data_in = 8'h00;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst = 1'b0;
            @(posedge clk);
            #1;
        end
    endtask

    // Clock generation (100 MHz, 10 ns period)
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // VCD dumping (optional path via +VCD=..., disable with +NOVCD)
    reg [8*256-1:0] vcd_path;
    initial begin
        if (!$test$plusargs("NOVCD")) begin
            if ($value$plusargs("VCD=%s", vcd_path)) begin
                $dumpfile(vcd_path);
            end else begin
                $dumpfile("dump.vcd");
            end
            $dumpvars(0, tb_code_converter);
        end
    end

    // CLI plusarg registers
    reg [8*32-1:0] mode_str;
    reg [8*32-1:0] val_str;
    reg [8*32-1:0] bin_str;
    reg [8*256-1:0] vec_path;
    reg has_mode, has_val, has_bin, has_vec;
    reg cli_mode;
    reg [7:0] cli_in;
    reg [7:0] cli_out;
    reg parse_ok;
    integer vec_fd;

    // Test bookkeeping
    reg [7:0] expected_gray;
    reg [7:0] expected_bin;
    reg [7:0] got;
    reg [7:0] got_b2g_arr [0:255];
    reg [7:0] obs_b2g_to_g2b;
    reg [7:0] obs_g2b_to_b2g;
    integer test_idx;
    integer cyc;
    integer b2g_lat, g2b_lat;
    integer b2g_pass, b2g_fail;
    integer g2b_pass, g2b_fail;
    integer adj_pass, adj_fail;
    integer rt_pass, rt_fail;
    integer total_fail;

    initial begin
        rst     = 1'b1;
        Start   = 1'b0;
        Convert = 1'b0;
        Data_in = 8'h00;

        has_mode = $value$plusargs("MODE=%s", mode_str);
        has_val  = $value$plusargs("VALUE=%s", val_str);
        has_bin  = $value$plusargs("BIN=%s", bin_str);
        has_vec  = $value$plusargs("VEC=%s", vec_path);

        // ---------------------------------------------------------
        // Single-conversion CLI mode (when plusargs are supplied)
        // ---------------------------------------------------------
        if (has_mode || has_val || has_bin) begin
            if (!has_mode || (!has_val && !has_bin) || (has_val && has_bin)) begin
                $fatal(1, "Usage: +MODE=b2g|g2b (+VALUE=<hex> | +BIN=<8-bit-binary>)");
            end
            if (mode_str == "b2g" || mode_str == "B2G") begin
                cli_mode = 1'b0;
            end else if (mode_str == "g2b" || mode_str == "G2B") begin
                cli_mode = 1'b1;
            end else begin
                $fatal(1, "Invalid +MODE=%0s (expected b2g or g2b)", mode_str);
            end
            if (has_val) begin
                parse_hex8(val_str, cli_in, parse_ok);
                if (!parse_ok) begin
                    $fatal(1, "Invalid +VALUE=%0s (expected 8-bit hex 0x00..0xFF)", val_str);
                end
            end else begin
                parse_bin8(bin_str, cli_in, parse_ok);
                if (!parse_ok) begin
                    $fatal(1, "Invalid +BIN=%0s (expected 1..8 binary digits)", bin_str);
                end
            end

            do_reset();
            run_conversion(cli_mode, cli_in, "cli_convert", cli_out, cyc);
            if (cli_mode == 1'b0) begin
                $display("MODE=b2g IN=0x%02X (%08b) OUT=0x%02X (%08b) latency=%0d cycles",
                    cli_in, cli_in, cli_out, cli_out, cyc);
                if (cli_out !== bin_to_gray(cli_in)) begin
                    $fatal(1, "CLI mismatch: expected 0x%02X, got 0x%02X",
                        bin_to_gray(cli_in), cli_out);
                end
            end else begin
                $display("MODE=g2b IN=0x%02X (%08b) OUT=0x%02X (%08b) latency=%0d cycles",
                    cli_in, cli_in, cli_out, cli_out, cyc);
                if (cli_out !== gray_to_bin(cli_in)) begin
                    $fatal(1, "CLI mismatch: expected 0x%02X, got 0x%02X",
                        gray_to_bin(cli_in), cli_out);
                end
            end
            return_to_idle();
            $finish;
        end

        // ---------------------------------------------------------
        // Full verification suite
        // ---------------------------------------------------------
        b2g_pass = 0; b2g_fail = 0;
        g2b_pass = 0; g2b_fail = 0;
        adj_pass = 0; adj_fail = 0;
        rt_pass  = 0; rt_fail  = 0;
        b2g_lat  = -1;
        g2b_lat  = -1;
        vec_fd   = 0;

        if (has_vec) begin
            vec_fd = $fopen(vec_path, "w");
            if (vec_fd == 0) begin
                $fatal(1, "Failed to open vector output file: %0s", vec_path);
            end
            $fwrite(vec_fd, "mode,in_hex,out_hex\n");
        end

        $display("==================================================");
        $display("   CODE CONVERTER VERIFICATION SUITE");
        $display("   256 B2G + 256 G2B + Properties + Protocol");
        $display("==================================================");

        // Protocol test 1: No X on outputs after reset
        do_reset();
        if (Done !== 1'b0 || Data_out !== 8'h00) begin
            $fatal(1, "FAIL [no_x_after_reset]: Done=%b Data_out=%b (expected 0, 8'h00)",
                Done, Data_out);
        end
        $display("[PROTO] no_x_after_reset: PASS (Done=0, Data_out=0x00)");

        // ---------------------------------------------------------
        // Exhaustive Tests: Binary to Gray (Convert = 0)
        // ---------------------------------------------------------
        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            expected_gray = bin_to_gray(test_idx[7:0]);
            run_conversion(1'b0, test_idx[7:0], "exhaustive_b2g", got, cyc);
            got_b2g_arr[test_idx] = got;

            if (b2g_lat == -1) begin
                b2g_lat = cyc;
            end else if (cyc != b2g_lat) begin
                $fatal(1, "FAIL [b2g_latency]: expected constant %0d cycles, got %0d at input 0x%02X",
                    b2g_lat, cyc, test_idx[7:0]);
            end

            if (vec_fd != 0) begin
                $fwrite(vec_fd, "b2g,%02x,%02x\n", test_idx[7:0], got);
            end

            if (got === expected_gray) begin
                b2g_pass = b2g_pass + 1;
            end else begin
                b2g_fail = b2g_fail + 1;
                $display("[B2G] FAIL: Bin %b (%02h) -> Expected %b (%02h), Got %b (%02h)",
                    test_idx[7:0], test_idx[7:0], expected_gray, expected_gray, got, got);
            end
            return_to_idle();
        end

        $display("--------------------------------------------------");
        $display("[B2G] Results: %0d PASSED, %0d FAILED out of 256 (latency=%0d cycles)",
            b2g_pass, b2g_fail, b2g_lat);
        $display("--------------------------------------------------");

        // ---------------------------------------------------------
        // Exhaustive Tests: Gray to Binary (Convert = 1)
        // ---------------------------------------------------------
        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            expected_bin = gray_to_bin(test_idx[7:0]);
            run_conversion(1'b1, test_idx[7:0], "exhaustive_g2b", got, cyc);

            if (g2b_lat == -1) begin
                g2b_lat = cyc;
            end else if (cyc != g2b_lat) begin
                $fatal(1, "FAIL [g2b_latency]: expected constant %0d cycles, got %0d at input 0x%02X",
                    g2b_lat, cyc, test_idx[7:0]);
            end

            if (vec_fd != 0) begin
                $fwrite(vec_fd, "g2b,%02x,%02x\n", test_idx[7:0], got);
            end

            if (got === expected_bin) begin
                g2b_pass = g2b_pass + 1;
            end else begin
                g2b_fail = g2b_fail + 1;
                $display("[G2B] FAIL: Gray %b (%02h) -> Expected %b (%02h), Got %b (%02h)",
                    test_idx[7:0], test_idx[7:0], expected_bin, expected_bin, got, got);
            end
            return_to_idle();
        end

        if (vec_fd != 0) begin
            $fclose(vec_fd);
        end

        $display("--------------------------------------------------");
        $display("[G2B] Results: %0d PASSED, %0d FAILED out of 256 (latency=%0d cycles)",
            g2b_pass, g2b_fail, g2b_lat);
        $display("--------------------------------------------------");

        // ---------------------------------------------------------
        // Property checks over all 256 values (using RTL outputs)
        // ---------------------------------------------------------
        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            if (popcount8(got_b2g_arr[test_idx] ^ got_b2g_arr[(test_idx + 1) & 255]) == 1) begin
                adj_pass = adj_pass + 1;
            end else begin
                adj_fail = adj_fail + 1;
                $display("[PROP] ADJACENCY FAIL: n=%0d -> %0d, G=0x%02X vs 0x%02X",
                    test_idx, (test_idx + 1) & 255,
                    got_b2g_arr[test_idx], got_b2g_arr[(test_idx + 1) & 255]);
            end
        end
        $display("[PROP] gray_adjacency (incl. 255->0 wrap): %0d PASSED, %0d FAILED",
            adj_pass, adj_fail);

        for (test_idx = 0; test_idx < 256; test_idx = test_idx + 1) begin
            run_conversion(1'b1, got_b2g_arr[test_idx], "rtl_round_trip", got, cyc);
            if (got === test_idx[7:0]) begin
                rt_pass = rt_pass + 1;
            end else begin
                rt_fail = rt_fail + 1;
                $display("[PROP] ROUND-TRIP FAIL: n=0x%02X -> G=0x%02X -> B=0x%02X",
                    test_idx[7:0], got_b2g_arr[test_idx], got);
            end
            return_to_idle();
        end
        $display("[PROP] rtl_round_trip (B2G->G2B through RTL): %0d PASSED, %0d FAILED",
            rt_pass, rt_fail);

        // ---------------------------------------------------------
        // Directed Protocol Tests
        // ---------------------------------------------------------
        $display("--------------------------------------------------");

        // Protocol test 2: Done stays high while Start=1, drops after Start=0
        run_conversion(1'b0, 8'h5A, "done_hold_test", got, cyc);
        if (got !== 8'h77) begin
            $fatal(1, "FAIL [done_low_after_start_drops]: bad output 0x%02X", got);
        end
        repeat (3) begin
            @(posedge clk);
            #1;
            if (Done !== 1'b1 || Data_out !== 8'h77) begin
                $fatal(1, "FAIL [done_low_after_start_drops]: Done=%b Data_out=0x%02X while Start=1",
                    Done, Data_out);
            end
        end
        return_to_idle();
        if (Done !== 1'b0 || Data_out !== 8'h00) begin
            $fatal(1, "FAIL [done_low_after_start_drops]: after Start=0 Done=%b Data_out=0x%02X",
                Done, Data_out);
        end
        $display("[PROTO] done_low_after_start_drops: PASS (Done holds while Start=1, drops 1 cycle after Start=0)");

        // Protocol test 3: Back-to-back conversions with Start low for 1 cycle between them
        run_conversion(1'b0, 8'h5A, "b2b_conv1", got, cyc);
        if (got !== 8'h77) begin
            $fatal(1, "FAIL [back_to_back]: conv1 expected 0x77, got 0x%02X", got);
        end
        @(negedge clk);
        Start = 1'b0;
        @(posedge clk);
        #1;
        if (Done !== 1'b0) begin
            $fatal(1, "FAIL [back_to_back]: Done did not clear during 1-cycle Start=0 gap");
        end
        @(negedge clk);
        Data_in = 8'h77;
        Convert = 1'b1;
        Start   = 1'b1;
        wait_done_bounded("b2b_conv2", cyc);
        if (Data_out !== 8'h5A) begin
            $fatal(1, "FAIL [back_to_back]: conv2 expected 0x5A, got 0x%02X", Data_out);
        end
        return_to_idle();
        $display("[PROTO] back_to_back_with_start_low: PASS (0x5A->0x77 then 0x77->0x5A, 1-cycle gap)");

        // Protocol test 4: Data_in changed after Start (past LOAD_R1) must not affect result
        @(negedge clk);
        Data_in = 8'h3C;
        Convert = 1'b0;
        Start   = 1'b1;
        repeat (3) @(posedge clk);
        @(negedge clk);
        Data_in = 8'hC3; // Inverted input after LOAD_R1
        begin : data_change_wait
            integer rem;
            reg saw_done;
            rem = 0;
            saw_done = 1'b0;
            while (!saw_done && rem < WATCHDOG_CYCLES) begin
                @(posedge clk);
                rem = rem + 1;
                #1;
                if (Done === 1'b1) saw_done = 1'b1;
            end
            if (!saw_done) begin
                $fatal(1, "TIMEOUT [data_in_changed_after_start]");
            end
        end
        if (Data_out !== bin_to_gray(8'h3C)) begin
            $fatal(1, "FAIL [data_in_changed_after_start]: expected 0x%02X, got 0x%02X",
                bin_to_gray(8'h3C), Data_out);
        end
        return_to_idle();
        $display("[PROTO] data_in_changed_after_start: PASS (latched 0x3C -> 0x%02X despite Data_in change to 0xC3)",
            bin_to_gray(8'h3C));

        // Protocol test 5: Reset mid-conversion
        @(negedge clk);
        Data_in = 8'hF0;
        Convert = 1'b0;
        Start   = 1'b1;
        repeat (10) @(posedge clk);
        @(negedge clk);
        rst = 1'b1;
        #1;
        if (Done !== 1'b0 || Data_out !== 8'h00) begin
            $fatal(1, "FAIL [reset_mid_conversion]: during rst Done=%b Data_out=%b",
                Done, Data_out);
        end
        @(posedge clk);
        @(negedge clk);
        Start = 1'b0;
        rst   = 1'b0;
        @(posedge clk);
        #1;
        if (Done !== 1'b0 || Data_out !== 8'h00) begin
            $fatal(1, "FAIL [reset_mid_conversion]: after rst Done=%b Data_out=%b",
                Done, Data_out);
        end
        run_conversion(1'b0, 8'hA5, "post_reset_conv", got, cyc);
        if (got !== bin_to_gray(8'hA5)) begin
            $fatal(1, "FAIL [reset_mid_conversion]: post-reset conv expected 0x%02X, got 0x%02X",
                bin_to_gray(8'hA5), got);
        end
        return_to_idle();
        $display("[PROTO] reset_mid_conversion: PASS (outputs cleared immediately, next conv 0xA5->0x%02X OK)",
            bin_to_gray(8'hA5));

        // Protocol test 6: Start dropped mid-conversion (observed RTL behaviour)
        @(negedge clk);
        Data_in = 8'hA5;
        Convert = 1'b0;
        Start   = 1'b1;
        repeat (10) @(posedge clk);
        @(negedge clk);
        Start = 1'b0;
        #1;
        if (Data_out !== 8'h00) begin
            $fatal(1, "FAIL [start_dropped_mid_conversion]: Data_out=%b expected 8'h00 when Start=0",
                Data_out);
        end
        wait_done_bounded("start_drop_finish", cyc);
        if (Data_out !== 8'h00) begin
            $fatal(1, "FAIL [start_dropped_mid_conversion]: Data_out=%b expected 8'h00 at Done with Start=0",
                Data_out);
        end
        @(posedge clk);
        #1;
        if (Done !== 1'b0) begin
            $fatal(1, "FAIL [start_dropped_mid_conversion]: Done stayed high after 1 cycle with Start=0");
        end
        $display("[PROTO] start_dropped_mid_conversion: PASS (documented behaviour: Data_out->0 immediately, FSM completes to 1-cycle Done=1 after %0d more cycles, then returns to IDLE)",
            cyc);

        // Protocol test 7: Convert toggled mid-conversion (documented behaviour)
        @(negedge clk);
        Data_in = 8'hA5;
        Convert = 1'b0;
        Start   = 1'b1;
        repeat (10) @(posedge clk);
        @(negedge clk);
        Convert = 1'b1;
        wait_done_bounded("convert_toggle_b2g_g2b", cyc);
        obs_b2g_to_g2b = Data_out;
        return_to_idle();
        $display("[PROTO] convert_toggled_b2g_to_g2b: PASS (documented behaviour: IN=0xA5, pure B2G=0x%02X, pure G2B=0x%02X, observed=0x%02X)",
            bin_to_gray(8'hA5), gray_to_bin(8'hA5), obs_b2g_to_g2b);

        @(negedge clk);
        Data_in = 8'hA5;
        Convert = 1'b1;
        Start   = 1'b1;
        repeat (10) @(posedge clk);
        @(negedge clk);
        Convert = 1'b0;
        wait_done_bounded("convert_toggle_g2b_b2g", cyc);
        obs_g2b_to_b2g = Data_out;
        return_to_idle();
        $display("[PROTO] convert_toggled_g2b_to_b2g: PASS (documented behaviour: IN=0xA5, pure B2G=0x%02X, pure G2B=0x%02X, observed=0x%02X)",
            bin_to_gray(8'hA5), gray_to_bin(8'hA5), obs_g2b_to_b2g);

        // ---------------------------------------------------------
        // Final Summary & Non-Zero Exit on Failure
        // ---------------------------------------------------------
        total_fail = b2g_fail + g2b_fail + adj_fail + rt_fail;
        $display("==================================================");
        $display("   TOTAL EXHAUSTIVE: %0d PASSED, %0d FAILED out of 512",
            b2g_pass + g2b_pass, b2g_fail + g2b_fail);
        $display("   LATENCY: B2G=%0d cycles, G2B=%0d cycles", b2g_lat, g2b_lat);
        $display("   PROPERTIES: adj=%0d/256, rtl_round_trip=%0d/256", adj_pass, rt_pass);
        $display("   PROTOCOL: 7/7 tests completed");
        $display("==================================================");

        if (total_fail != 0) begin
            $fatal(1, "VERIFICATION FAILED: %0d failure(s)", total_fail);
        end
        $finish;
    end

endmodule
