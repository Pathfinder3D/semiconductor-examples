// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// Mode 0, MSB first. SCK is a sampled input, never a clock for the logic.
// Each transaction contains eight address bits followed by sixteen data bits.
module pf_host_spi (
    input  wire        clk,
    input  wire        reset,
    input  wire        cs_n,
    input  wire        sck,
    input  wire        mosi,
    output wire        miso,

    input  wire [3:0]  ready,
    input  wire [3:0]  fault,
    input  wire [3:0]  filled,
    input  wire [63:0] replies,
    output reg  [7:0]  address,
    output reg  [15:0] write_data,
    output reg         commit,
    output reg         pop_valid,
    output wire [3:0]  run
);
    localparam [7:0] RUN_ADDRESS = 8'h80;
    localparam [4:0] ADDRESS_BITS = 5'd8;
    localparam [4:0] FRAME_BITS = 5'd24;

    reg        previous_sck;
    reg [4:0]  bit_count;
    reg [15:0] read_data;

    wire rising  =  sck && !previous_sck;
    wire falling = !sck &&  previous_sck;
    wire [1:0] lane = address[1:0];
    wire [15:0] snapshot = (address == RUN_ADDRESS)
                           ? {fault, ready, filled, run}
                           : replies[16*lane +: 16];

    assign miso = read_data[15];

    always @(posedge clk) begin
        if (reset) begin
            previous_sck <= 1'b0;
            bit_count    <= 5'd0;
            address      <= 8'd0;
            write_data   <= 16'd0;
            read_data    <= 16'd0;
            commit       <= 1'b0;
            pop_valid    <= 1'b0;
        end else begin
            previous_sck <= sck;
            commit       <= 1'b0;

            if (cs_n) begin
                bit_count <= 5'd0;
                read_data <= 16'd0;
            end else if (rising && bit_count < FRAME_BITS) begin
                bit_count <= bit_count + 1'b1;
                if (bit_count < ADDRESS_BITS)
                    address <= {address[6:0], mosi};
                else
                    write_data <= {write_data[14:0], mosi};

                // A truncated frame never writes or consumes an RX byte.
                if (bit_count == FRAME_BITS - 1'b1)
                    commit <= 1'b1;
            end else if (falling) begin
                if (bit_count == ADDRESS_BITS) begin
                    // Save validity with the reply. A byte arriving during an
                    // empty read must remain available for the next transaction.
                    read_data <= snapshot;
                    pop_valid <= filled[lane];
                end else begin
                    read_data <= {read_data[14:0], 1'b0};
                end
            end
        end
    end

    // Sample reset separately from the RUN decoder. On the first reset edge
    // the address, commit and program banks can all still be unknown.
    reg        reset_sampled;
    reg [3:0]  run_mask;
    wire       write_run = commit && address == RUN_ADDRESS;

    // Feed back the cleared enables so releasing reset cannot restore a mask.
    assign run = reset_sampled ? 4'd0 : run_mask;

    always @(posedge clk) begin
        reset_sampled <= reset;
        run_mask <= write_run ? (write_data[3:0] & ready) : run;
    end

`ifdef FORMAL
    always @(posedge clk) begin
        if (!$initstate && commit)
            assert(bit_count == FRAME_BITS);
    end
`endif
endmodule

`default_nettype wire
