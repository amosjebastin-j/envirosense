// =============================================================================
// EnviroSense - Cascade risk engine (multi-hazard fusion)
// H hazards: 0 EQ, 1 flood, 2 landslide, 3 fire, 4 cyclone, 5 heat.
// boosted[i] = sat255( score[i] + sum_j ( w[i][j] * score[j] ) >> 4 ),  j != i
// w[i][j] (4-bit, programmable) = how strongly hazard j raises hazard i,
// e.g. w[landslide][EQ], w[flood][cyclone], w[fire][heat].
// level: 0 Normal, 1 Watch, 2 Warning, 3 Critical (programmable thresholds).
// =============================================================================
module cascade_risk_engine #(
    parameter int H = 6
) (
    input  logic              clk,
    input  logic              rst_n,
    input  logic [H*8-1:0]    score,      // score[i] = score[i*8 +: 8]
    input  logic [H*H*4-1:0]  weight,     // w[i][j]  = weight[(i*H+j)*4 +: 4]
    input  logic [7:0]        th_watch,
    input  logic [7:0]        th_warn,
    input  logic [7:0]        th_crit,
    output logic [H*8-1:0]    boosted,
    output logic [H*2-1:0]    level,
    output logic [1:0]        max_level,
    output logic [2:0]        max_hazard,
    output logic              alert       // any hazard at Warning or above
);
    logic [H*8-1:0] b_c;
    logic [H*2-1:0] l_c;
    logic [1:0]     ml_c;
    logic [2:0]     mh_c;
    logic [7:0]     mb_c;

    logic [15:0] s;
    logic [7:0]  b;
    logic [1:0]  l;

    always_comb begin
        s = '0; b = '0; l = '0;
        b_c = '0; l_c = '0; ml_c = 2'd0; mh_c = 3'd0; mb_c = 8'd0;
        for (int i = 0; i < H; i++) begin
            s = '0;
            for (int j = 0; j < H; j++)
                if (j != i)
                    s = s + score[j*8 +: 8] * weight[(i*H+j)*4 +: 4];
            s = {8'd0, score[i*8 +: 8]} + (s >> 4);
            b = (s > 16'd255) ? 8'd255 : s[7:0];
            if      (b >= th_crit)  l = 2'd3;
            else if (b >= th_warn)  l = 2'd2;
            else if (b >= th_watch) l = 2'd1;
            else                    l = 2'd0;
            b_c[i*8 +: 8] = b;
            l_c[i*2 +: 2] = l;
            if (b > mb_c) begin mb_c = b; mh_c = i[2:0]; ml_c = l; end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boosted <= '0; level <= '0; max_level <= '0; max_hazard <= '0; alert <= 1'b0;
        end else begin
            boosted    <= b_c;
            level      <= l_c;
            max_level  <= ml_c;
            max_hazard <= mh_c;
            alert      <= (ml_c >= 2'd2);
        end
    end
endmodule
