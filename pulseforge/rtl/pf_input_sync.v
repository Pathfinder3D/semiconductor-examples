// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// Sample asynchronous board inputs twice. Edge waits compare the two most
// recent synchronized samples, regardless of whether the lane issued an opcode.
module pf_input_sync (
    input  wire        clk,
    input  wire        reset,
    input  wire [7:0]  ui_in,
    input  wire [7:0]  uio_in,
    output wire        cs_n,
    output wire        sck,
    output wire        mosi,
    output wire [12:0] pins,
    output reg  [12:0] previous
);
    // UI0 is active-low host chip select. Keep it deasserted during reset.
    localparam [15:0] IDLE = 16'h0100;
    reg [15:0] meta, clean;

    always @(posedge clk) begin
        if (reset) begin
            meta     <= IDLE;
            clean    <= IDLE;
            previous <= 13'd0;
        end else begin
            meta     <= {ui_in, uio_in};
            clean    <= meta;
            previous <= pins;
        end
    end

    assign {mosi, sck, cs_n} = clean[10:8];
    assign pins = {clean[15:11], clean[7:0]};
endmodule

`default_nettype wire
