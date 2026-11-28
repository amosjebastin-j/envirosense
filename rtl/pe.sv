// =============================================================================
// EnviroSense - Processing Element (PE)
// INT8 x INT8 multiply, INT32 accumulate. Output-stationary systolic PE.
// Activations (a) flow left->right, weights (b) flow top->bottom.
// =============================================================================
module pe (
    input  logic               clk,
    input  logic               rst_n,
    input  logic               clr,      // clear accumulator (start of a new tile)
    input  logic               en,       // advance one step
    input  logic signed [7:0]  a_in,
    input  logic signed [7:0]  b_in,
    output logic signed [7:0]  a_out,
    output logic signed [7:0]  b_out,
    output logic signed [31:0] acc
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_out <= '0;
            b_out <= '0;
            acc   <= '0;
        end else if (clr) begin
            a_out <= '0;
            b_out <= '0;
            acc   <= '0;
        end else if (en) begin
            a_out <= a_in;
            b_out <= b_in;
            acc   <= acc + (a_in * b_in);
        end
    end
endmodule
