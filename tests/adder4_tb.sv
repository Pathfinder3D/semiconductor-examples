// SPDX-License-Identifier: Apache-2.0
`timescale 1ns/1ps
`default_nettype none

module adder4_tb;
    logic [3:0] a, b;
    logic cin;
    wire [3:0] sum;
    wire cout;
    logic [4:0] expected;

    adder4 dut (.*);

    initial begin
        for (int vector = 0; vector < 512; vector++) begin
            {a, b, cin} = vector[8:0];
            expected = a + b + cin;
            #1;
            if ({cout, sum} !== expected)
                $fatal(1, "a=%d b=%d cin=%b expected %d got %b", a, b, cin, expected, {cout, sum});
        end
        $display("PASS adder4: 512 input combinations");
    end
endmodule

`default_nettype wire
