// SPDX-License-Identifier: Apache-2.0
`timescale 1ns/1ps
`default_nettype none

// Program each of the four lanes through the external SPI pins only.
// A byte written to lane 0 travels through three mailboxes to lane 3.
module pulseforge_ring_tb;
    logic clk = 0;
    logic rst_n = 0;
    logic ena = 1;
    logic [7:0] ui_in = 8'h01;
    logic [7:0] uio_in = 0;
    wire [7:0] uo_out, uio_out, uio_oe;

    tt_um_hk_pulseforge dut (.*);
    always #5 clk = !clk;

    // Mode 0. Hold each half cycle for five board clocks so synchronized
    // host edges reach the state machine before sampling the next bit.
    task automatic transfer(
        input logic [7:0] address,
        input logic [15:0] data,
        output logic [15:0] reply
    );
        logic [23:0] frame;
        frame = {address, data};
        ui_in[0] = 0;
        for (int i = 23; i >= 0; i--) begin
            ui_in[2] = frame[i];
            repeat (5) @(negedge clk);
            ui_in[1] = 1;
            if (i < 16)
                reply[i] = uo_out[0];
            repeat (5) @(negedge clk);
            ui_in[1] = 0;
        end
        ui_in[0] = 1;
        repeat (5) @(negedge clk);
    endtask

    localparam [15:0] PULL = 16'h4000, PUSH = 16'h4400, SEND = 16'h4800,
                      RECV = 16'h4c00, HALT = 16'h7800;

    function automatic [15:0] instruction(input integer lane, input integer pc);
        case (pc)
            0: instruction = (lane == 0) ? PULL : RECV;
            1: case (lane)
                   0: instruction = 16'h30a5; // XOR 0xa5
                   1: instruction = 16'h2c01; // ADD 1
                   2: instruction = 16'h300f; // XOR 0x0f
                   3: instruction = PUSH;
               endcase
            2: instruction = (lane == 3) ? HALT : SEND;
            default: instruction = HALT;
        endcase
    endfunction

    logic [15:0] reply;
    initial begin
        repeat (5) @(negedge clk);
        rst_n = 1;
        repeat (5) @(negedge clk);

        // Padding is mandatory. Each bank becomes ready only after 32 writes.
        for (int lane = 0; lane < 4; lane++)
            for (int pc = 0; pc < 32; pc++)
                transfer(32 * lane + pc, instruction(lane, pc), reply);

        transfer(8'ha0, 16'h003c, reply); // TX on lane 0
        transfer(8'h80, 16'h000f, reply); // Enable all four lanes
        if (reply[11:8] !== 4'hf)
            $fatal(1, "Some lanes were not ready: %h", reply);

        repeat (32) @(negedge clk);
        if (uo_out[7:5] !== 3'b001)
            $fatal(1, "Expected halted lanes, no fault and RX data: %b", uo_out[7:5]);

        transfer(8'hb3, 0, reply); // RX on lane 3
        if (reply !== 16'h8095)
            $fatal(1, "Expected a valid byte 0x95, got %h", reply);
        transfer(8'hb3, 0, reply);
        if (reply !== 0)
            $fatal(1, "RX should be empty after the first read");
        $display("PASS PulseForge: 3c -> 99 -> 9a -> 95");
        $finish;
    end
endmodule

`default_nettype wire
