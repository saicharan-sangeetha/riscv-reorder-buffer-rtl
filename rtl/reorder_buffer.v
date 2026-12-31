`timescale 1ns/1ps
`default_nettype none
// Single dispatch, one tagged writeback port, one in-order retire port.
// A producer must return a tag exactly once, before it can be reused.
module reorder_buffer (
    input  wire        clk,
    input  wire        rst,
    input  wire        issue_valid,
    output wire        issue_ready,
    input  wire [4:0]  issue_rd,
    output wire [1:0]  issue_tag,
    input  wire        wb_valid,
    input  wire [1:0]  wb_tag,
    input  wire [31:0] wb_data,
    output wire        retire_valid,
    input  wire        retire_ready,
    output wire [4:0]  retire_rd,
    output wire [31:0] retire_data,
    output wire [2:0]  occupancy
);
    reg [1:0] head, tail;
    reg [2:0] count;
    reg [3:0] live, done;
    reg [4:0] dest [0:3];
    reg [31:0] data [0:3];

    // When full, a freed slot becomes available on the following cycle.
    assign issue_ready = !rst && count < 4;
    assign issue_tag = tail;
    assign retire_valid = !rst && live[head] && done[head];
    assign retire_rd = dest[head];
    assign retire_data = data[head];
    assign occupancy = count;
    wire issue = issue_valid && issue_ready;
    wire retire = retire_valid && retire_ready;

    always @(posedge clk) begin
        if (rst) begin
            head <= 0;
            tail <= 0;
            count <= 0;
            live <= 0;
            done <= 0;
        end else begin
            case ({issue, retire})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: count <= count;
            endcase
            if (issue) begin
                dest[tail] <= issue_rd;
                live[tail] <= 1;
                done[tail] <= 0;
                tail <= tail + 1'b1;
            end
            // Ignore writes to empty slots and repeats of completed results.
            if (wb_valid && live[wb_tag] && !done[wb_tag]) begin
                data[wb_tag] <= wb_data;
                done[wb_tag] <= 1;
            end
            if (retire) begin
                live[head] <= 0;
                done[head] <= 0;
                head <= head + 1'b1;
            end
        end
    end
endmodule
`default_nettype wire
