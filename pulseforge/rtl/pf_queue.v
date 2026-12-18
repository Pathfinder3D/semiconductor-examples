// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// Two-byte FIFO with a registered head. A pop can make room for a push
// on the same edge, including when both slots were occupied.
module pf_queue (
    input  wire       clk,
    input  wire       clear,
    input  wire       push,
    input  wire       pop,
    input  wire [7:0] din,
    output reg  [7:0] front,
    output wire       valid,
    output wire       space
);
    reg [7:0] back;
    reg [1:0] count;

    assign valid = count != 2'd0;
    assign space = count != 2'd2;

    wire remove = pop && valid;
    wire insert = push && (space || remove);

    always @(posedge clk) begin
        if (clear) begin
            count <= 2'd0;
            front <= 8'd0;
            back  <= 8'd0;
        end else begin
            if (insert && !remove)
                count <= count + 1'b1;
            else if (remove && !insert)
                count <= count - 1'b1;

            if (remove && !space)
                front <= back;

            if (insert) begin
                if (!valid || (remove && space))
                    front <= din;
                else
                    back <= din;
            end
        end
    end

`ifdef FORMAL
    always @(posedge clk) begin
        assert(count <= 2'd2);
        if (!$initstate && !$past(clear) && $past(valid && !pop))
            assert(front == $past(front));
    end
`endif
endmodule

`default_nettype wire
