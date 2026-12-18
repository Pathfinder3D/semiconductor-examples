// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// Private 32 x 16 instruction bank, one combinational fetch and one host
// write port. The lane only accepts writes while disabled.
module pf_program (
    input  wire        clk,
    input  wire        reset,
    input  wire        write_enable,
    input  wire [4:0]  write_index,
    input  wire [15:0] write_data,
    input  wire [4:0]  pc,
    output wire [15:0] instruction,
    output wire        ready
);
    reg [15:0] bank [0:31];
    reg [31:0] written;

    // Reset the validity mask only. No word may execute until all 32 have
    // been loaded, including padding at the end of a short program.
    always @(posedge clk) begin
        if (write_enable)
            bank[write_index] <= write_data;

        if (reset)
            written <= 32'd0;
        else if (write_enable)
            written[write_index] <= 1'b1;
    end

    assign instruction = bank[pc];
    assign ready = &written;
endmodule

`default_nettype wire
