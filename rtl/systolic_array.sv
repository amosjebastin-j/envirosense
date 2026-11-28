// =============================================================================
// EnviroSense - N x N output-stationary systolic array (default 8x8)
// Computes C[N][N] = A[N][K] * B[K][N] (INT8 in, INT32 out).
//
// Each enabled cycle the caller presents one column of A (a_col[i] = A[i][k])
// and one row of B (b_row[j] = B[k][j]), k = 0..K-1, then N-1+N-1 cycles of
// zeros to drain. Input skew is done inside, so the caller does NOT skew.
// Results are read one at a time through (rd_row, rd_col) -> rd_data,
// keeping the pin count small for place-and-route.
// =============================================================================
module systolic_array #(
    parameter int N = 8
) (
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    clr,
    input  logic                    en,
    input  logic signed [N*8-1:0]   a_col,   // a_col[i*8 +: 8] = A[i][k]
    input  logic signed [N*8-1:0]   b_row,   // b_row[j*8 +: 8] = B[k][j]
    input  logic [$clog2(N)-1:0]    rd_row,
    input  logic [$clog2(N)-1:0]    rd_col,
    output logic signed [31:0]      rd_data
);
    // ---------------- input skew: row i delayed by i, column j delayed by j
    logic signed [7:0] a_skew [N];
    logic signed [7:0] b_skew [N];

    genvar i, j, d;
    generate
        for (i = 0; i < N; i++) begin : g_skew
            if (i == 0) begin : g_nodelay
                assign a_skew[i] = a_col[i*8 +: 8];
                assign b_skew[i] = b_row[i*8 +: 8];
            end else begin : g_delay
                logic signed [7:0] a_sr [i];
                logic signed [7:0] b_sr [i];
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        for (int k = 0; k < i; k++) begin a_sr[k] <= '0; b_sr[k] <= '0; end
                    end else if (clr) begin
                        for (int k = 0; k < i; k++) begin a_sr[k] <= '0; b_sr[k] <= '0; end
                    end else if (en) begin
                        a_sr[0] <= a_col[i*8 +: 8];
                        b_sr[0] <= b_row[i*8 +: 8];
                        for (int k = 1; k < i; k++) begin a_sr[k] <= a_sr[k-1]; b_sr[k] <= b_sr[k-1]; end
                    end
                end
                assign a_skew[i] = a_sr[i-1];
                assign b_skew[i] = b_sr[i-1];
            end
        end
    endgenerate

    // ---------------- PE grid
    logic signed [7:0]  a_wire [N][N+1];
    logic signed [7:0]  b_wire [N+1][N];
    logic signed [31:0] acc    [N][N];

    generate
        for (i = 0; i < N; i++) begin : g_row
            assign a_wire[i][0] = a_skew[i];
            assign b_wire[0][i] = b_skew[i];
            for (j = 0; j < N; j++) begin : g_col
                pe u_pe (
                    .clk  (clk),
                    .rst_n(rst_n),
                    .clr  (clr),
                    .en   (en),
                    .a_in (a_wire[i][j]),
                    .b_in (b_wire[i][j]),
                    .a_out(a_wire[i][j+1]),
                    .b_out(b_wire[i+1][j]),
                    .acc  (acc[i][j])
                );
            end
        end
    endgenerate

    // ---------------- result read-out mux
    assign rd_data = acc[rd_row][rd_col];
endmodule
