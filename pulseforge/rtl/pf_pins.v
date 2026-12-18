// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// All external drivers are registered. SET updates both pins and the side
// output together. OUT and shifts can emit one bit on the same clock as the ALU.
module pf_pins (
    input  wire       clk,
    input  wire       clear,
    input  wire       set_pair,
    input  wire [5:0] pin_modes,
    input  wire       emit,
    input  wire       to_side,
    input  wire       pin_index,
    input  wire       open_drain,
    input  wire       value,
    output reg  [1:0] drive,
    output reg  [1:0] oe,
    output reg        side
);
    // SET uses two bits per pin. Mode 1 drives low.
    localparam [1:0] KEEP    = 2'd0;
    localparam [1:0] HIGH    = 2'd2;
    localparam [1:0] RELEASE = 2'd3;

    wire [1:0] mode_a = pin_modes[1:0];
    wire [1:0] mode_b = pin_modes[3:2];
    wire [1:0] mode_side = pin_modes[5:4];

    always @(posedge clk) begin
        if (clear) begin
            drive <= 2'b00;
            oe    <= 2'b00;
            side  <= 1'b0;
        end else if (set_pair) begin
            if (mode_a != KEEP) begin
                oe[0]    <= mode_a != RELEASE;
                drive[0] <= mode_a == HIGH;
            end
            if (mode_b != KEEP) begin
                oe[1]    <= mode_b != RELEASE;
                drive[1] <= mode_b == HIGH;
            end
            if (mode_side != KEEP)
                side <= mode_side[1];
        end else if (emit) begin
            if (to_side)
                side <= value;
            else begin
                // An open-drain one releases the pin. Never drive it high.
                oe[pin_index]    <= !(open_drain && value);
                drive[pin_index] <= !open_drain && value;
            end
        end
    end
endmodule

`default_nettype wire
