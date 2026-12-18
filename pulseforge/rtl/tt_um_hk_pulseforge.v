// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// Four independently timed lanes on a single clock. Each lane owns two UIO
// pins and a side output. Mailboxes carry bytes around the ring 0->1->2->3->0.
module tt_um_hk_pulseforge (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire reset = !rst_n || !ena;

    wire cs_n, sck, mosi, miso;
    wire [12:0] pins, previous;

    pf_input_sync inputs (
        .clk(clk),
        .reset(reset),
        .ui_in(ui_in),
        .uio_in(uio_in),
        .cs_n(cs_n),
        .sck(sck),
        .mosi(mosi),
        .pins(pins),
        .previous(previous)
    );

    wire [7:0]  address;
    wire [15:0] write_data;
    wire [63:0] replies;
    wire [3:0]  run, ready, active, fault, filled, side;
    wire        commit, pop_valid;

    pf_host_spi host (
        .clk(clk),
        .reset(reset),
        .cs_n(cs_n),
        .sck(sck),
        .mosi(mosi),
        .miso(miso),
        .ready(ready),
        .fault(fault),
        .filled(filled),
        .replies(replies),
        .address(address),
        .write_data(write_data),
        .commit(commit),
        .pop_valid(pop_valid),
        .run(run)
    );

    // A sender owns its byte and valid flag. Only its successor can take it.
    wire [31:0] links;
    wire [3:0]  full, take;

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : lanes
            localparam integer PREV = (i + 3) % 4;
            localparam integer NEXT = (i + 1) % 4;

            // Program writes use address[6:5]. Register commands use [1:0].
            wire program_write = commit && !address[7] && address[6:5] == i;
            wire selected = commit && address[1:0] == i;

            pf_lane engine (
                .clk(clk),
                .reset(reset),
                .enable(run[i]),
                .pins(pins),
                .previous(previous),

                .prog(program_write),
                .index(address[4:0]),
                .data(write_data),
                .cmd(address[7:2]),
                .selected(selected),
                .pop_valid(pop_valid),
                .reply(replies[16*i +: 16]),
                .ready(ready[i]),
                .active(active[i]),
                .fault(fault[i]),
                .filled(filled[i]),

                .link_in(links[8*PREV +: 8]),
                .valid_in(full[PREV]),
                .take(take[i]),
                .link_out(links[8*i +: 8]),
                .valid_out(full[i]),
                .taken(take[NEXT]),

                .drive(uio_out[2*i +: 2]),
                .oe(uio_oe[2*i +: 2]),
                .side(side[i])
            );
        end
    endgenerate

    assign uo_out = {|active, |fault, |filled, side, miso};

`ifdef FORMAL
    always @(posedge clk) begin
        if (!$initstate && $past(reset)) begin
            assert(run == 0);
            assert(uio_oe == 0);
            assert(uo_out == 0);
        end
        if (!$initstate)
            assert((run & ~ready) == 0);
    end
`endif
endmodule

`default_nettype wire
