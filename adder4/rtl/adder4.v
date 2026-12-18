// SPDX-License-Identifier: Apache-2.0
`default_nettype none

module full_adder (
    input  wire a, b, cin,
    output wire sum, cout
);
    wire propagate = a ^ b;
    assign sum = propagate ^ cin;
    assign cout = (a & b) | (propagate & cin);
endmodule

// The carry from bit i drives the carry input of bit i + 1.
module adder4 (
    input  wire [3:0] a, b,
    input  wire       cin,
    output wire [3:0] sum,
    output wire       cout
);
    wire [4:0] carry;
    assign carry[0] = cin;
    assign cout = carry[4];

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : bits
            full_adder stage (
                .a(a[i]), .b(b[i]), .cin(carry[i]),
                .sum(sum[i]), .cout(carry[i+1])
            );
        end
    endgenerate
endmodule

`default_nettype wire
