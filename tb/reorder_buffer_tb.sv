`timescale 1ns/1ps
module reorder_buffer_tb;
    bit clk, rst, issue_valid, wb_valid, retire_ready;
    logic [4:0] issue_rd;
    logic [1:0] wb_tag;
    logic [31:0] wb_data;
    wire [4:0] retire_rd;
    wire [1:0] issue_tag;
    wire [31:0] retire_data;
    wire [2:0] occupancy;
    wire issue_ready, retire_valid;
    reorder_buffer dut (.*);
    always #5 clk = ~clk;

    // Reference queue is ordered by age. No wraparound pointers or live mask.
    integer n, issued, retired, cycles, blocked, held, simultaneous, wraps;
    logic [4:0] rd [0:3];
    logic [1:0] tag [0:3];
    logic [31:0] result [0:3];
    bit ready [0:3];
    task automatic step(input bit push, input [4:0] dst, input bit writeback,
                        input [1:0] slot, input [31:0] value, input bit accept);
        integer i;
        bit take, give;
        begin
            @(negedge clk);
            rst = 0;
            issue_valid = push;
            issue_rd = dst;
            wb_valid = writeback;
            wb_tag = slot;
            wb_data = value;
            retire_ready = accept;
            #1;
            cycles = cycles + 1;
            if (occupancy !== n[2:0] || issue_ready !== (n < 4))
                $fatal(1, "Capacity mismatch at step %0d", cycles);
            if (retire_valid !== (n != 0 && ready[0]))
                $fatal(1, "Unexpected retire_valid at step %0d", cycles);
            if (retire_valid && (retire_data !== result[0] || retire_rd !== rd[0]))
                $fatal(1, "Wrong retirement at step %0d", cycles);
            take = issue_ready && push;
            give = retire_valid && accept;
            if (take && issue_tag !== issued[1:0]) $fatal(1, "Unexpected issue tag");
            if (n == 4 && push) blocked = blocked + 1;
            if (retire_valid && !accept) held = held + 1;
            if (take && give) simultaneous = simultaneous + 1;
            if (writeback)
                for (i = 0; i < n; i = i + 1)
                    if (tag[i] == slot && !ready[i]) begin
                        ready[i] = 1;
                        result[i] = value;
                    end
            if (give) begin
                if (cycles <= 10) $display("step %0d retire x%0d = %0d", cycles, rd[0], result[0]);
                for (i = 1; i < n; i = i + 1) begin
                    tag[i-1] = tag[i];
                    rd[i-1] = rd[i];
                    ready[i-1] = ready[i];
                    result[i-1] = result[i];
                end
                n = n - 1;
                retired = retired + 1;
            end
            if (take) begin
                if (issue_tag == 0 && issued > 0) wraps = wraps + 1;
                rd[n] = dst;
                tag[n] = issue_tag;
                ready[n] = 0;
                n = n + 1;
                issued = issued + 1;
            end
            @(posedge clk);
            #1;
            if (occupancy !== n[2:0]) $fatal(1, "Post-edge occupancy mismatch");
        end
    endtask

    integer j;
    // A fixed stimulus sequence makes failures reproducible across reruns.
    reg [31:0] stimulus;
    initial begin
        if ($test$plusargs("trace")) begin
            $dumpfile("rob.vcd");
            $dumpvars(0, reorder_buffer_tb);
        end
        rst = 1;
        n = 0; issued = 0; retired = 0; cycles = 0;
        blocked = 0; held = 0; simultaneous = 0; wraps = 0;
        repeat (2) @(posedge clk);
        // Allocate older x5 and younger x6. Complete x6 first.
        step(1,5, 0,0,0,  1);
        step(1,6, 0,0,0,  1);
        step(1,7, 1,1,22, 1);
        step(1,8, 1,0,11, 1);
        step(1,9, 1,0,99, 0); // full, stalled, duplicate completion
        step(1,9, 1,3,44, 1); // x5 retires, new issue still blocked
        step(1,9, 1,2,33, 1); // x6 retires, reuse slot 0
        step(0,0, 1,0,55, 1);
        step(0,0, 0,0,0,  1);
        step(0,0, 0,0,0,  1);
        step(0,0, 1,2,99, 1); // write to empty slot
        stimulus = 32'h13579bdf;
        for (j = 0; j < 1000; j = j + 1) begin
            stimulus = stimulus * 1664525 + 1013904223;
            step(stimulus[31],stimulus[20:16],stimulus[30],
                 stimulus[29:28],stimulus,stimulus[27]);
        end
        // Service the head and drain even if all four slots are pending.
        for (j = 0; j < 9; j = j + 1)
            step(0,0,n != 0,tag[0],j,1);
        if (n != 0 || issued != retired || !blocked || !held || !simultaneous || !wraps)
            $fatal(1, "Drain or coverage failure");
        $display("PASS steps=%0d issued=%0d retired=%0d", cycles, issued, retired);
        $display("full_blocks=%0d stalls=%0d simultaneous=%0d wraps=%0d",
                 blocked, held, simultaneous, wraps);
        $finish;
    end
endmodule
