// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// A lane has two independent time bases. The periodic timer schedules
// instructions. MARK measures active board clocks, including stalled clocks.
module pf_timer (
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire        active,
    input  wire [15:0] period,
    input  wire        restart,
    input  wire [1:0]  phase,
    input  wire        mark,
    output wire        tick,
    output reg  [15:0] span
);
    localparam [1:0] HALF = 2'd1;
    localparam [1:0] ONE_AND_HALF = 2'd3;

    // Round a half period up. 65535 + ceil(65535 / 2) needs 17 bits.
    wire [16:0] full_period = {1'b0, period};
    wire [16:0] half_period = {2'b00, period[15:1]} + {16'd0, period[0]};
    reg [16:0] remaining;
    reg [15:0] elapsed;

    assign tick = remaining <= 17'd1;

    always @(posedge clk) begin
        if (reset)
            remaining <= 17'd1;
        else if (!enable)
            remaining <= full_period;
        else if (restart) begin
            // A matched WAIT or explicit PHASE wins over the usual reload.
            case (phase)
                HALF:         remaining <= half_period;
                ONE_AND_HALF: remaining <= full_period + half_period;
                default:      remaining <= full_period;
            endcase
        end else if (active)
            remaining <= tick ? full_period : remaining - 1'b1;
    end

    always @(posedge clk) begin
        if (reset || !enable) begin
            elapsed <= 16'd0;
            span    <= 16'd0;
        end else if (mark) begin
            span    <= elapsed + 1'b1;
            elapsed <= 16'd0;
        end else if (active)
            elapsed <= elapsed + 1'b1;
    end
endmodule

`default_nettype wire
