// =============================================================================
// EnviroSense - system-level self-checking testbench (scenario based)
//  T1 noise only            -> no false earthquake trigger
//  T2 cascade (rain->slide) -> landslide raised to WATCH by flood score
//  T3 earthquake burst      -> trigger, EQ=255, landslide boosted to CRITICAL
//  T4 preemption            -> running flood task preempted by EQ task
//  T5 tile detector         -> static tile skipped, changed tile flagged
// Works in Cadence Incisive (irun) and Icarus (-g2012).
// =============================================================================
`timescale 1ns/1ps
module tb_envirosense_top;
    logic clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    logic        cfg_we = 0;  logic [7:0] cfg_addr = 0; logic [31:0] cfg_wdata = 0;
    logic [31:0] cfg_rdata;
    logic        seis_valid = 0; logic signed [15:0] seis_sample = 0;
    logic        pix_valid = 0, pix_last = 0; logic [7:0] pix = 0, ref_pix = 0;
    logic        sa_clr = 0, sa_en = 0; logic [63:0] sa_a = 0, sa_b = 0;
    logic [2:0]  rd_row = 0, rd_col = 0; logic signed [7:0] sa_out;
    logic        task_boundary = 0, task_done = 0;
    logic        irq, alert; logic [1:0] max_level; logic [2:0] max_hazard;

    envirosense_top dut (.*);

    int errors = 0;
    int trig_seen, trig_latency, preempt_seen;

    task automatic wr(input logic [7:0] a, input logic [31:0] d);
        @(negedge clk); cfg_we = 1; cfg_addr = a; cfg_wdata = d;
        @(negedge clk); cfg_we = 0;
    endtask

    function automatic logic [7:0] boosted_of(input int h);
        return dut.boosted[h*8 +: 8];
    endfunction
    function automatic logic [1:0] level_of(input int h);
        return dut.level[h*2 +: 2];
    endfunction

    task automatic check(input bit cond, input string msg);
        if (!cond) begin errors++; $display("  FAIL: %s", msg); end
        else       $display("  ok  : %s", msg);
    endtask

    // weights: w[i][j] at bit (i*6+j)*4.  hazards: 0 EQ 1 flood 2 slide 3 fire 4 cyclone 5 heat
    logic [159:0] W;
    task automatic set_w(input int i, input int j, input int v);
        W[(i*6+j)*4 +: 4] = v[3:0];
    endtask

    initial begin
        W = '0;
        repeat (3) @(negedge clk); rst_n = 1;

        set_w(2, 0, 8);   // earthquake -> landslide (0.5)
        set_w(2, 1, 4);   // rain/flood -> landslide (0.25)
        set_w(1, 4, 8);   // cyclone    -> flood     (0.5)
        set_w(3, 5, 8);   // heatwave   -> fire      (0.5)
        wr(8'h20, W[31:0]); wr(8'h24, W[63:32]); wr(8'h28, W[95:64]);
        wr(8'h2C, W[127:96]); wr(8'h30, W[159:128]);
        wr(8'h04, {16'd0, 8'h40, 4'd8, 4'd3});      // STA 1/8, LTA 1/256, ratio 4.0
        wr(8'h14, {8'd0, 8'd192, 8'd128, 8'd64});   // watch/warn/crit

        // ---------------------------------------------------------------- T1
        $display("T1: 800 samples of background noise");
        trig_seen = 0;
        for (int n = 0; n < 800; n++) begin
            @(negedge clk); seis_valid = 1; seis_sample = $urandom_range(0, 100) - 50;
            @(posedge clk); #1 if (dut.eq_trig) trig_seen++;
        end
        seis_valid = 0;
        check(trig_seen == 0, "no false earthquake trigger on noise");

        // ---------------------------------------------------------------- T2
        $display("T2: heavy rain -> flood score 100, landslide score 60");
        wr(8'h18, {8'd0, 8'd60, 8'd100, 8'd0});     // EQ 0, flood 100, slide 60, fire 0
        repeat (2) @(negedge clk);
        $display("  landslide boosted = %0d (expect 85)", boosted_of(2));
        check(boosted_of(2) == 85,  "landslide boosted by rain: 60 + 100*4/16 = 85");
        check(level_of(2)   == 2'd1, "landslide level = WATCH");
        check(alert == 0,            "no alert yet");

        // start a flood-analysis CNN task (scheduler channel 1)
        wr(8'h34, 32'h2);
        repeat (2) @(negedge clk);
        check(dut.busy && dut.grant_id == 1, "flood task running on accelerator");

        // ---------------------------------------------------------------- T3/T4
        $display("T3/T4: earthquake P-wave arrives during flood task");
        trig_seen = 0; trig_latency = -1; preempt_seen = 0;
        for (int n = 0; n < 60; n++) begin
            @(negedge clk); seis_valid = 1;
            seis_sample = (n % 2) ? 16'sd3000 : -16'sd3000;
            task_boundary = (n % 4 == 3);            // tile boundary every 4 cycles
            @(posedge clk); #1;
            if (dut.eq_trig && trig_latency < 0) trig_latency = n + 1;
            if (dut.eq_trig) trig_seen++;
            if (dut.preempt) preempt_seen++;
        end
        seis_valid = 0; task_boundary = 0;
        repeat (2) @(negedge clk);
        $display("  trigger after %0d samples, landslide boosted = %0d, EQ wait = %0d cycles",
                 trig_latency, boosted_of(2), dut.eq_wait);
        check(trig_seen > 0,            "earthquake trigger fired");
        check(trig_latency <= 4,        "trigger within 4 samples of P-wave onset");
        check(preempt_seen == 1,        "flood task preempted exactly once");
        check(dut.grant_id == 0,        "earthquake task now owns the accelerator");
        check(dut.eq_wait <= 4,         "EQ task waited <= 4 cycles (one tile)");
        check(boosted_of(0) == 255,     "EQ score forced to 255 by hardware path");
        check(level_of(2) == 2'd3,      "landslide escalated to CRITICAL (cascade)");
        check(alert && irq,             "alert + IRQ raised");

        // ---------------------------------------------------------------- T5
        $display("T5: tile change detector (16x16 tiles)");
        wr(8'h08, 32'd512);
        for (int t = 0; t < 2; t++) begin
            for (int p = 0; p < 256; p++) begin
                @(negedge clk); pix_valid = 1; pix_last = (p == 255);
                ref_pix = p[7:0];
                pix     = (t == 0) ? p[7:0] + ($urandom_range(0,2) - 1) : 8'd200; // t0 ~static
            end
            @(negedge clk); pix_valid = 0; pix_last = 0;
            @(negedge clk);
            $display("  tile %0d SAD = %0d changed = %0d", t, dut.tile_sad, dut.tile_changed);
            if (t == 0) check(!dut.tile_changed, "static tile skipped (CNN not run)");
            else        check( dut.tile_changed, "changed tile sent to CNN");
        end

        if (errors == 0) $display("*** PASS: EnviroSense system test (5 scenarios) ***");
        else             $display("*** FAIL: %0d errors ***", errors);
        $finish;
    end
endmodule
