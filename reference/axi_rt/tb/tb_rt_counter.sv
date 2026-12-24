`timescale 1ns/1ps

module tb_rt_counter;

    logic clk;
    logic rst_n;

    logic [7:0] ax_bytes;
    logic ax_happening;
    logic enable;

    logic [7:0] budget;
    logic [7:0] budget_left;
    logic budget_spent;

    logic [7:0] period;
    logic [7:0] period_left;
    logic period_abort;

    int checks = 0;

    ax_rt_unit_counter #(
        .PeriodWidth(8),
        .BudgetWidth(8),
        .ax_bytes_t(logic [7:0])
    ) dut (
        .clk_i(clk),
        .rst_ni(rst_n),
        .ax_bytes_i(ax_bytes),
        .ax_happening_i(ax_happening),
        .enable_i(enable),
        .budget_i(budget),
        .budget_left_o(budget_left),
        .budget_spent_o(budget_spent),
        .period_i(period),
        .period_left_o(period_left),
        .period_abort_i(period_abort)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task automatic step(
        input logic en,
        input logic fire,
        input logic [7:0] bytes,
        input logic abort_period
    );
        @(negedge clk);
        enable       = en;
        ax_happening = fire;
        ax_bytes     = bytes;
        period_abort = abort_period;

        @(posedge clk);
        #1;
    endtask

    task automatic check_state(
        input string name,
        input logic [7:0] expected_budget,
        input logic [7:0] expected_period,
        input logic expected_spent
    );
        if (budget_left !== expected_budget ||
            period_left !== expected_period ||
            budget_spent !== expected_spent) begin

            $display("[FAIL] %s", name);
            $display("Expected budget=%0d period=%0d spent=%0d",
                     expected_budget, expected_period,
                     expected_spent);
            $display("Actual   budget=%0d period=%0d spent=%0d",
                     budget_left, period_left,
                     budget_spent);
            $fatal(1, "Counter mismatch");
        end

        checks++;
        $display("[PASS] %s | budget=%0d period=%0d spent=%0d",
                 name, budget_left, period_left, budget_spent);
    endtask

    initial begin
        $dumpfile("rt_counter.vcd");
        $dumpvars(0, tb_rt_counter);

        rst_n        = 0;
        enable       = 0;
        ax_happening = 0;
        ax_bytes     = 0;
        period_abort = 0;
        budget       = 64;
        period       = 8;

        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1;
        enable = 1;

        @(posedge clk);
        #1;

        check_state("C01 Initial reload", 64, 8, 0);

        step(1, 1, 16, 0);
        check_state("C02 Normal consumption", 48, 7, 0);

        step(1, 0, 16, 0);
        check_state("C03 No handshake", 48, 6, 0);

        step(0, 1, 16, 0);
        check_state("C04 Disabled counter", 48, 6, 0);

        step(1, 0, 0, 1);
        check_state("C05 Period abort", 48, 8, 0);

        step(1, 1, 48, 0);
        check_state("C06 Exact exhaustion", 0, 7, 1);

        repeat (7) step(1, 0, 0, 0);
        check_state("C07a Period reaches zero", 0, 0, 1);

        step(1, 0, 0, 0);
        check_state("C07b Budget reload", 64, 8, 0);

        step(1, 1, 56, 0);
        check_state("C08a Remaining eight bytes", 8, 7, 0);

        step(1, 1, 16, 0);
        check_state("C08b Budget underflow", 248, 6, 1);

        step(1, 1, 16, 0);
        check_state("C09 Exhausted hold", 248, 5, 1);

        repeat (5) step(1, 0, 0, 0);
        step(1, 0, 0, 0);
        check_state("C10a Recover from underflow", 64, 8, 0);

        repeat (8) step(1, 0, 0, 0);
        check_state("C10b Reload boundary", 64, 0, 0);

        step(1, 1, 16, 0);
        check_state("C10c Reload priority", 64, 8, 0);

        $display("------------------------------------");
        $display("ALL %0d CHECKS PASSED", checks);
        $display("------------------------------------");

        @(negedge clk);

        ax_happening = 0;
        ax_bytes = 0;

        repeat (3) @(posedge clk);
        #1;

        $finish;
    end

    initial begin
        #5000;
        $fatal(1, "Simulation timeout");
    end

endmodule
