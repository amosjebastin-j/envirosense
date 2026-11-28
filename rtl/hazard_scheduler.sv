// =============================================================================
// EnviroSense - Hazard-priority preemptive scheduler
// H task channels; channel 0 has the highest priority (0 = earthquake,
// 1 = flood, 2 = landslide, 3 = fire). A pending higher-priority task preempts
// the running one at the next tile boundary. The preempted task stays pending
// and resumes later. eq_wait = cycles channel 0 waited for its grant
// (the worst-case alert latency reported in the paper).
// =============================================================================
module hazard_scheduler #(
    parameter int H = 4
) (
    input  logic                  clk,
    input  logic                  rst_n,
    input  logic [H-1:0]          req,        // pending requests (level)
    input  logic                  boundary,   // running task is at a tile boundary
    input  logic                  done,       // running task finished
    output logic                  busy,
    output logic [$clog2(H)-1:0]  grant_id,
    output logic                  preempt,    // 1-cycle pulse
    output logic                  grant_new,  // 1-cycle pulse on every new grant
    output logic [15:0]           eq_wait
);
    logic                 any_req;
    logic [$clog2(H)-1:0] top_id;
    logic [15:0]          wait_cnt;

    // fixed-priority encoder: lowest index wins
    always_comb begin
        any_req = |req;
        top_id  = '0;
        for (int k = H - 1; k >= 0; k--)
            if (req[k]) top_id = k[$clog2(H)-1:0];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0; grant_id <= '0; preempt <= 1'b0; grant_new <= 1'b0;
            wait_cnt <= '0; eq_wait <= '0;
        end else begin
            preempt   <= 1'b0;
            grant_new <= 1'b0;

            if (!busy) begin
                if (any_req) begin
                    busy <= 1'b1; grant_id <= top_id; grant_new <= 1'b1;
                end
            end else if (done) begin
                busy <= 1'b0;
            end else if (boundary && any_req && (top_id < grant_id)) begin
                grant_id <= top_id; preempt <= 1'b1; grant_new <= 1'b1;
            end

            // earthquake wait-time measurement
            if (req[0] && !(busy && grant_id == '0)) begin
                wait_cnt <= wait_cnt + 16'd1;
            end else if (req[0] && busy && grant_id == '0 && wait_cnt != 0) begin
                eq_wait  <= wait_cnt;
                wait_cnt <= '0;
            end
        end
    end
endmodule
