// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// 256 words x 32 bits. No reset or implicit memory initialization.
// On a same-address collision, q samples the old word on this clock.
module ram1k (
    input  wire        clk,
    input  wire        we,
    input  wire [7:0]  wa,
    input  wire [7:0]  ra,
    input  wire [31:0] d,
    output reg  [31:0] q
);
    reg [31:0] mem [0:255];

    always @(posedge clk) begin
        if (we)
            mem[wa] <= d;
        q <= mem[ra];
    end
endmodule

`default_nettype wire
