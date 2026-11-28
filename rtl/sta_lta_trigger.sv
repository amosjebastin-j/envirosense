// =============================================================================
// EnviroSense - STA/LTA seismic P-wave trigger (always-on, ultra-low power)
// STA/LTA = short-term / long-term average of |sample| (exponential averages).
// trigger = 1 when  STA * 16 > LTA * ratio_q4   (ratio in Q4.4, e.g. 0x40 = 4.0)
// Averages carry 8 fractional bits:  avg += (|x|<<8 - avg) >>> shift
// Trigger is disarmed for a warm-up of 2*2^lta_shift samples after reset.
// =============================================================================
module sta_lta_trigger (
    input  logic               clk,
    input  logic               rst_n,
    input  logic               valid,
    input  logic signed [15:0] sample,
    input  logic        [3:0]  sta_shift,   // e.g. 3  -> ~8-sample window
    input  logic        [3:0]  lta_shift,   // e.g. 8  -> ~256-sample window
    input  logic        [7:0]  ratio_q4,    // trigger ratio, Q4.4
    output logic               trigger,
    output logic        [23:0] sta,
    output logic        [23:0] lta
);
    logic [15:0] mag;
    logic [23:0] e;
    logic signed [24:0] d_sta, d_lta;
    logic [23:0] lta_floor;
    logic [31:0] lhs, rhs;
    logic [15:0] warm_cnt;      // warm-up: LTA must settle before arming
    logic        armed;

    always_comb begin
        mag   = sample[15] ? ((sample == -16'sd32768) ? 16'd32767 : 16'(-sample)) : 16'(sample);
        e     = {mag, 8'd0};
        d_sta = $signed({1'b0, e}) - $signed({1'b0, sta});
        d_lta = $signed({1'b0, e}) - $signed({1'b0, lta});
        lta_floor = (lta < 24'd256) ? 24'd256 : lta;   // ignore near-silence
        lhs   = {4'd0, sta, 4'd0};                      // STA * 16
        rhs   = lta_floor * ratio_q4;                   // LTA * ratio
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sta <= '0; lta <= '0; trigger <= 1'b0; warm_cnt <= '0; armed <= 1'b0;
        end else if (valid) begin
            sta     <= 24'($signed({1'b0, sta}) + (d_sta >>> sta_shift));
            lta     <= 24'($signed({1'b0, lta}) + (d_lta >>> lta_shift));
            if (!armed) begin
                warm_cnt <= warm_cnt + 16'd1;
                if (warm_cnt == (16'd2 << lta_shift)) armed <= 1'b1;   // ~2 LTA windows
            end
            trigger <= armed && (lhs > rhs);
        end
    end
endmodule
