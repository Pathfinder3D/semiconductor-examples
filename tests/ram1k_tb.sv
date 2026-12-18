// SPDX-License-Identifier: Apache-2.0
`timescale 1ns/1ps
`default_nettype none

module ram1k_tb;
    logic clk = 0;
    logic we;
    logic [7:0] wa, ra;
    logic [31:0] d;
    wire [31:0] q;

    ram1k dut (.*);

    function automatic [31:0] pattern(input logic [7:0] addr);
        pattern = {addr, ~addr, addr ^ 8'ha5, addr ^ 8'h5a};
    endfunction

    task automatic cycle(input logic write_enable, input logic [7:0] addr,
                         input logic [31:0] value);
        we = write_enable;
        wa = addr;
        ra = addr;
        d = value;
        #5 clk = 1;
        #5 clk = 0;
    endtask

    initial begin
        // Ignore the first read of each uninitialized word.
        for (int i = 0; i < 256; i++)
            cycle(1, i, pattern(i));

        // Read and overwrite every word. The registered result is the old data.
        for (int i = 0; i < 256; i++) begin
            cycle(1, i, ~pattern(i));
            if (q !== pattern(i))
                $fatal(1, "Read before write failed at address %d: %h", i, q);
        end

        // A disabled write must leave the new contents intact.
        for (int pass = 0; pass < 2; pass++)
            for (int i = 255; i >= 0; i--) begin
                cycle(0, i, 0);
                if (q !== ~pattern(i))
                    $fatal(1, "Readback failed at address %d: %h", i, q);
            end
        $display("PASS ram1k: all 256 addresses");
    end
endmodule

`default_nettype wire
