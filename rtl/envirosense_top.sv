// =============================================================================
// EnviroSense - Multi-hazard edge-AI accelerator (top level)
//
//  seismic samples --> [STA/LTA trigger] --+--> EQ score (hardware fast path)
//                                          +--> scheduler req[0] (preempts)
//  camera tile + ref -> [tile change detector] --> skip / run CNN tile
//  CNN tiles --------> [8x8 INT8 systolic array] -> [requantizer] -> INT8 out
//  model scores (CPU) + EQ --> [cascade risk engine] --> levels, alert, IRQ
//
// Configuration / status through a simple 32-bit register port (CPU / AXI-Lite
// bridge side). Register map (byte addresses):
//   0x04 W  [3:0] sta_shift [7:4] lta_shift [15:8] ratio_q4
//   0x08 W  [15:0] tile threshold
//   0x0C W  [4:0] requant shift  [8] relu
//   0x10 W  requant bias (signed 32)
//   0x14 W  [7:0] watch [15:8] warning [23:16] critical thresholds
//   0x18 W  hazard scores 0..3 (byte each)   0x1C W hazard scores 4..5
//   0x20..0x30 W  cascade weights (144 bits, 4 bits each, LSB first)
//   0x34 W  [3:1] scheduler task requests (bit 0 = EQ, also set by trigger)
//   0x40 R  status   0x44 R eq_wait cycles   0x48 R last tile SAD
// =============================================================================
module envirosense_top (
    input  logic               clk,
    input  logic               rst_n,
    // register port
    input  logic               cfg_we,
    input  logic [7:0]         cfg_addr,
    input  logic [31:0]        cfg_wdata,
    output logic [31:0]        cfg_rdata,
    // seismic stream
    input  logic               seis_valid,
    input  logic signed [15:0] seis_sample,
    // camera tile stream
    input  logic               pix_valid,
    input  logic               pix_last,
    input  logic [7:0]         pix,
    input  logic [7:0]         ref_pix,
    // CNN compute
    input  logic               sa_clr,
    input  logic               sa_en,
    input  logic [63:0]        sa_a,
    input  logic [63:0]        sa_b,
    input  logic [2:0]         rd_row,
    input  logic [2:0]         rd_col,
    output logic signed [7:0]  sa_out,
    // scheduler handshake
    input  logic               task_boundary,
    input  logic               task_done,
    // outputs
    output logic               irq,
    output logic               alert,
    output logic [1:0]         max_level,
    output logic [2:0]         max_hazard
);
    // ---------------- configuration registers
    logic [15:0]  r_seis;      // sta/lta/ratio
    logic [15:0]  r_tile_th;
    logic [8:0]   r_rq;
    logic [31:0]  r_bias;
    logic [23:0]  r_th;
    logic [47:0]  r_score;
    logic [159:0] r_w;
    logic [3:0]   r_req;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_seis <= {8'h40, 4'd8, 4'd3}; r_tile_th <= 16'd512; r_rq <= 9'd0; r_bias <= '0;
            r_th <= {8'd192, 8'd128, 8'd64}; r_score <= '0; r_w <= '0; r_req <= '0;
        end else if (cfg_we) begin
            case (cfg_addr)
                8'h04: r_seis          <= cfg_wdata[15:0];
                8'h08: r_tile_th       <= cfg_wdata[15:0];
                8'h0C: r_rq            <= cfg_wdata[8:0];
                8'h10: r_bias          <= cfg_wdata;
                8'h14: r_th            <= cfg_wdata[23:0];
                8'h18: r_score[31:0]   <= cfg_wdata;
                8'h1C: r_score[47:32]  <= cfg_wdata[15:0];
                8'h20: r_w[31:0]       <= cfg_wdata;
                8'h24: r_w[63:32]      <= cfg_wdata;
                8'h28: r_w[95:64]      <= cfg_wdata;
                8'h2C: r_w[127:96]     <= cfg_wdata;
                8'h30: r_w[159:128]    <= cfg_wdata;
                8'h34: r_req           <= cfg_wdata[3:0];
                default: ;
            endcase
        end
    end

    // ---------------- seismic fast path
    logic        eq_trig;
    logic [23:0] sta, lta;
    sta_lta_trigger u_trig (
        .clk(clk), .rst_n(rst_n), .valid(seis_valid), .sample(seis_sample),
        .sta_shift(r_seis[3:0]), .lta_shift(r_seis[7:4]), .ratio_q4(r_seis[15:8]),
        .trigger(eq_trig), .sta(sta), .lta(lta));

    // ---------------- temporal sparsity
    logic        tile_done, tile_changed;
    logic [15:0] tile_sad;
    tile_change_detector u_tcd (
        .clk(clk), .rst_n(rst_n), .valid(pix_valid), .last(pix_last),
        .pix(pix), .ref_pix(ref_pix), .thresh(r_tile_th),
        .done(tile_done), .changed(tile_changed), .sad(tile_sad));

    // ---------------- CNN engine
    logic signed [31:0] sa_acc;
    systolic_array #(.N(8)) u_sa (
        .clk(clk), .rst_n(rst_n), .clr(sa_clr), .en(sa_en),
        .a_col(sa_a), .b_row(sa_b), .rd_row(rd_row), .rd_col(rd_col), .rd_data(sa_acc));
    requant u_rq (
        .acc(sa_acc), .bias(r_bias), .shift(r_rq[4:0]), .relu_en(r_rq[8]), .y(sa_out));

    // ---------------- scheduler
    logic       busy, preempt, grant_new;
    logic [1:0] grant_id;
    logic [15:0] eq_wait;
    hazard_scheduler #(.H(4)) u_sched (
        .clk(clk), .rst_n(rst_n), .req({r_req[3:1], r_req[0] | eq_trig}),
        .boundary(task_boundary), .done(task_done),
        .busy(busy), .grant_id(grant_id), .preempt(preempt), .grant_new(grant_new),
        .eq_wait(eq_wait));

    // ---------------- cascade fusion (EQ score forced to 255 by trigger)
    logic [47:0] fused_score;
    logic [47:0] boosted;
    logic [11:0] level;
    assign fused_score = {r_score[47:8], (eq_trig ? 8'd255 : r_score[7:0])};

    cascade_risk_engine #(.H(6)) u_risk (
        .clk(clk), .rst_n(rst_n), .score(fused_score), .weight(r_w[143:0]),
        .th_watch(r_th[7:0]), .th_warn(r_th[15:8]), .th_crit(r_th[23:16]),
        .boosted(boosted), .level(level), .max_level(max_level),
        .max_hazard(max_hazard), .alert(alert));

    assign irq = alert | preempt;

    // ---------------- status read-back
    always_comb begin
        case (cfg_addr)
            8'h40:   cfg_rdata = {4'd0, level, max_hazard, max_level, eq_trig,
                                  tile_changed, busy, grant_id, preempt, alert, irq, 3'd0};
            8'h44:   cfg_rdata = {16'd0, eq_wait};
            8'h48:   cfg_rdata = {16'd0, tile_sad};
            8'h4C:   cfg_rdata = boosted[31:0];
            8'h50:   cfg_rdata = {16'd0, boosted[47:32]};
            default: cfg_rdata = 32'd0;
        endcase
    end
endmodule
