// =============================================================================
// EnviroSense - Tile change detector (temporal sparsity)
// Streams one tile (e.g. 16x16 = 256 px) of the current frame together with the
// same tile of the reference frame. Accumulates SAD = sum|cur - ref|.
// On the last pixel: changed = (SAD > thresh). Unchanged tiles skip the CNN.
// =============================================================================
module tile_change_detector (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid,
    input  logic        last,        // last pixel of the tile
    input  logic [7:0]  pix,
    input  logic [7:0]  ref_pix,
    input  logic [15:0] thresh,
    output logic        done,        // 1-cycle pulse after the last pixel
    output logic        changed,
    output logic [15:0] sad
);
    logic [15:0] acc;
    logic [7:0]  ad;
    logic [16:0] sum;

    always_comb begin
        ad  = (pix > ref_pix) ? (pix - ref_pix) : (ref_pix - pix);
        sum = {1'b0, acc} + {9'd0, ad};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc <= '0; done <= 1'b0; changed <= 1'b0; sad <= '0;
        end else begin
            done <= 1'b0;
            if (valid) begin
                if (last) begin
                    sad     <= sum[16] ? 16'hFFFF : sum[15:0];
                    changed <= (sum[16] ? 16'hFFFF : sum[15:0]) > thresh;
                    done    <= 1'b1;
                    acc     <= '0;
                end else begin
                    acc <= sum[16] ? 16'hFFFF : sum[15:0];
                end
            end
        end
    end
endmodule
