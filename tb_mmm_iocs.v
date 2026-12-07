module tb_mmm_iocs;
    parameter K       = 8;
    parameter CHUNK   = 4;
    parameter TESTS   = 500;
    parameter TIMEOUT = 200;
    parameter VERBOSE = 1;      // 1 = print every test case in Tcl console, 0 = print failures & summary only

    localparam W = K + 3;

    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg          reset     = 1'b1;
    reg          input_rdy = 1'b0;
    reg  [K-1:0] A, B, N;
    wire [W-1:0] s;
    wire         done;

    integer seed = 32'h2468ACE1;
    integer t, test_num, wait_count, total_cycles, passes, failures, rv;
    reg [K-1:0] expected, observed;

    mmm_iocs #(.K(K), .CHUNK(CHUNK)) dut (
        .clk(clk), .reset(reset), .input_rdy(input_rdy),
        .A(A), .B(B), .N(N), .s(s), .done(done)
    );

    function [K-1:0] mod_mul;
        input [K-1:0] x, y, mod_n;
        reg [K:0] acc, addend;
        integer idx;
        begin
            acc    = {(K+1){1'b0}};
            addend = {1'b0, x};
            for (idx = 0; idx < K; idx = idx + 1) begin
                if (y[idx]) begin
                    acc = acc + addend;
                    if (acc >= {1'b0, mod_n})
                        acc = acc - {1'b0, mod_n};
                end
                addend = addend << 1;
                if (addend >= {1'b0, mod_n})
                    addend = addend - {1'b0, mod_n};
            end
            mod_mul = acc[K-1:0];
        end
    endfunction

    function [K-1:0] mod_shift_left;
        input [W-1:0] val;
        input [K-1:0] mod_n;
        input integer shifts;
        reg [W:0] acc;
        reg [W:0] mod_ext;
        integer idx;
        begin
            acc     = {1'b0, val};
            mod_ext = {{(W+1-K){1'b0}}, mod_n};
            while (acc >= mod_ext)
                acc = acc - mod_ext;
            for (idx = 0; idx < shifts; idx = idx + 1) begin
                acc = acc << 1;
                if (acc >= mod_ext)
                    acc = acc - mod_ext;
            end
            mod_shift_left = acc[K-1:0];
        end
    endfunction

    task run_case;
        input [K-1:0] a_in, b_in, n_in;
        begin
            test_num = test_num + 1;

            @(negedge clk);
            A = a_in; B = b_in; N = n_in;
            input_rdy = 1'b1;
            @(negedge clk);
            input_rdy = 1'b0;

            wait_count = 0;
            while ((done !== 1'b1) && (wait_count < TIMEOUT)) begin
                @(posedge clk); #1;
                wait_count = wait_count + 1;
            end
            total_cycles = total_cycles + wait_count;

            expected = mod_mul(a_in, b_in, n_in);
            observed = mod_shift_left(s, n_in, K + 2);

            if ((done === 1'b1) && (observed === expected) && (s < ({2'b00, n_in, 1'b0}))) begin
                passes = passes + 1;
                if (VERBOSE) begin
                    $display("Test %3d | A=%3d  B=%3d  N=%3d | raw_s=%5d | obs=%3d  exp=%3d | cycles=%3d | PASS",
                             test_num, a_in, b_in, n_in, s, observed, expected, wait_count);
                end
            end else begin
                failures = failures + 1;
                $display("Test %3d | A=%3d  B=%3d  N=%3d | raw_s=%5d | obs=%3d  exp=%3d | cycles=%3d | FAIL (done=%b)",
                         test_num, a_in, b_in, n_in, s, observed, expected, wait_count, done);
            end
        end
    endtask

    initial begin
        A = 0; B = 0; N = 3;
        test_num = 0; passes = 0; failures = 0; total_cycles = 0;

        repeat (3) @(posedge clk);
        #1 reset = 1'b0;

        $display("=======================================================================================");
        $display(" Starting tb_mmm_iocs (K=%0d, CHUNK=%0d, Total Tests=%0d)", K, CHUNK, TESTS + 4);
        $display(" Note: raw_s is Montgomery output (A*B*2^-(K+2) mod N); obs is normalized (A*B mod N)");
        $display("=======================================================================================");

        // Directed & corner-case tests
        run_case(0, 0, 3);
        run_case(1, 2, 3);
        run_case(7, 9, 13);
        run_case(254, 253, 255);

        // Random tests
        for (t = 0; t < TESTS; t = t + 1) begin
            rv = $random(seed); N = (rv & ((1 << K) - 1)) | 1;
            if (N < 3) N = 3;
            rv = $random(seed); if (rv < 0) rv = -rv; A = rv % N;
            rv = $random(seed); if (rv < 0) rv = -rv; B = rv % N;
            run_case(A, B, N);
        end

        $display("=======================================================================================");
        $display(" Total: %0d | Passed: %0d | Failed: %0d | Avg Cycles: %0d",
                 test_num, passes, failures, total_cycles / test_num);
        if (failures == 0)
            $display(" OVERALL RESULT: PASS");
        else
            $display(" OVERALL RESULT: FAIL");
        $display("=======================================================================================");
        $finish;
    end
endmodule
