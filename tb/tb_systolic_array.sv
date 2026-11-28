// =============================================================================
// Self-checking testbench: systolic_array + requant
// Random INT8 matrices A[N][K], B[K][N]; compares against a reference matmul.
// Works in Cadence Xcelium and Icarus Verilog (-g2012).
// =============================================================================
`timescale 1ns/1ps
module tb_systolic_array;
    localparam int N = 8;
    localparam int K = 16;
    localparam int TESTS = 20;

    logic clk = 0, rst_n = 0, clr = 0, en = 0;
    logic signed [N*8-1:0] a_col, b_row;
    logic [$clog2(N)-1:0] rd_row, rd_col;
    logic signed [31:0] rd_data;

    logic signed [7:0]  A [N][K];
    logic signed [7:0]  B [K][N];
    logic signed [31:0] C [N][N];

    int errors = 0;

    always #5 clk = ~clk;   // 100 MHz

    systolic_array #(.N(N)) dut (.*);

    // requant spot-check signals
    logic signed [31:0] rq_acc, rq_bias;
    logic [4:0] rq_shift;
    logic rq_relu;
    logic signed [7:0] rq_y;
    requant u_rq (.acc(rq_acc), .bias(rq_bias), .shift(rq_shift), .relu_en(rq_relu), .y(rq_y));

    function automatic logic signed [7:0] ref_requant(input logic signed [31:0] acc, bias,
                                                      input int sh, input bit relu);
        longint s;
        s = longint'(acc) + longint'(bias);
        if (sh > 0) s = s + (longint'(1) << (sh - 1));
        s = s >>> sh;
        if (relu && s < 0) return 0;
        if (s > 127)  return 127;
        if (s < -128) return -128;
        return s[7:0];
    endfunction

    task automatic run_matmul();
        // clear
        @(negedge clk); clr = 1; en = 0;
        @(negedge clk); clr = 0; en = 1;
        // feed K steps + drain 2N-2 steps
        for (int k = 0; k < K + 2*N - 2; k++) begin
            for (int i = 0; i < N; i++) a_col[i*8 +: 8] = (k < K) ? A[i][k] : 8'sd0;
            for (int j = 0; j < N; j++) b_row[j*8 +: 8] = (k < K) ? B[k][j] : 8'sd0;
            @(negedge clk);
        end
        en = 0;
    endtask

    initial begin
        a_col = '0; b_row = '0; rd_row = '0; rd_col = '0;
        repeat (3) @(negedge clk);
        rst_n = 1;

        for (int t = 0; t < TESTS; t++) begin
            // random stimulus, including extreme values on some tests
            for (int i = 0; i < N; i++)
                for (int k = 0; k < K; k++)
                    A[i][k] = (t == 0) ? 8'sh80 : (t == 1) ? 8'sh7f : $urandom_range(0, 255);
            for (int k = 0; k < K; k++)
                for (int j = 0; j < N; j++)
                    B[k][j] = (t == 0) ? 8'sh80 : (t == 1) ? 8'sh81 : $urandom_range(0, 255);

            // reference
            for (int i = 0; i < N; i++)
                for (int j = 0; j < N; j++) begin
                    C[i][j] = 0;
                    for (int k = 0; k < K; k++) C[i][j] += int'(A[i][k]) * int'(B[k][j]);
                end

            run_matmul();

            for (int i = 0; i < N; i++)
                for (int j = 0; j < N; j++) begin
                    rd_row = i; rd_col = j; #1;
                    if (rd_data !== C[i][j]) begin
                        errors++;
                        if (errors < 10)
                            $display("MISMATCH test %0d C[%0d][%0d]: got %0d exp %0d", t, i, j, rd_data, C[i][j]);
                    end
                    // requant check on the same value
                    rq_acc = C[i][j]; rq_bias = $urandom_range(0, 2000) - 1000;
                    rq_shift = $urandom_range(0, 12); rq_relu = $urandom_range(0, 1); #1;
                    if (rq_y !== ref_requant(rq_acc, rq_bias, rq_shift, rq_relu)) begin
                        errors++;
                        if (errors < 10)
                            $display("REQUANT MISMATCH acc=%0d bias=%0d sh=%0d relu=%0d got %0d exp %0d",
                                     rq_acc, rq_bias, rq_shift, rq_relu, rq_y,
                                     ref_requant(rq_acc, rq_bias, rq_shift, rq_relu));
                    end
                end
        end

        if (errors == 0) $display("*** PASS: %0d matmuls (%0dx%0dx%0d) + requant checks ***", TESTS, N, K, N);
        else             $display("*** FAIL: %0d errors ***", errors);
        $finish;
    end
endmodule
