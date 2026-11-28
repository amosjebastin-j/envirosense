// =============================================================================
// EnviroSense - Requantizer
// INT32 accumulator (+ INT32 bias) -> INT8 using power-of-two scaling:
//   y = sat8( round( (acc + bias) >>> shift ) ), optional ReLU.
// Matches the Python golden model exactly (round-half-up, saturate to int8).
// =============================================================================
module requant (
    input  logic signed [31:0] acc,
    input  logic signed [31:0] bias,
    input  logic        [4:0]  shift,    // 0..31
    input  logic               relu_en,
    output logic signed [7:0]  y
);
    logic signed [32:0] sum;
    logic signed [32:0] rounded;
    logic signed [32:0] shifted;

    always_comb begin
        sum     = $signed({acc[31], acc}) + $signed({bias[31], bias});
        rounded = (shift == 0) ? sum : sum + (33'sd1 <<< (shift - 1));
        shifted = rounded >>> shift;
        if (relu_en && shifted < 0)  y = 8'sd0;
        else if (shifted > 127)      y = 8'sd127;
        else if (shifted < -128)     y = -8'sd128;
        else                         y = 8'(shifted);
    end
endmodule
