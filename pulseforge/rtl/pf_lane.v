// SPDX-License-Identifier: Apache-2.0
`default_nettype none

// One programmable engine. A and X are the data and loop registers described
// in docs/isa.md. The lane owns its bank, timer, queues and outgoing mailbox.
module pf_lane (
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire [12:0] pins,
    input  wire [12:0] previous,

    // Host program port and register access.
    input  wire        prog,
    input  wire        selected,
    input  wire        pop_valid,
    input  wire [4:0]  index,
    input  wire [5:0]  cmd,
    input  wire [15:0] data,
    output reg  [15:0] reply,
    output wire        ready,
    output wire        active,
    output wire        filled,
    output reg         fault,

    // A receiver asserts take for one clock. The sender sees that as taken.
    input  wire [7:0]  link_in,
    input  wire        valid_in,
    input  wire        taken,
    output wire        take,
    output reg  [7:0]  link_out,
    output reg         valid_out,

    output wire [1:0]  drive,
    output wire [1:0]  oe,
    output wire        side
);
    // instruction[14:10], in assembler order.
    localparam [4:0]
        OP_NOP     = 5'd0,  OP_SET     = 5'd1,  OP_OUT     = 5'd2,  OP_SHL     = 5'd3,
        OP_SHR     = 5'd4,  OP_WAIT    = 5'd5,  OP_JMP     = 5'd6,  OP_JPIN    = 5'd7,
        OP_LD      = 5'd8,  OP_X       = 5'd9,  OP_LOOP    = 5'd10, OP_ADD     = 5'd11,
        OP_XOR     = 5'd12, OP_AND     = 5'd13, OP_OR      = 5'd14, OP_CMP     = 5'd15,
        OP_PULL    = 5'd16, OP_PUSH    = 5'd17, OP_SEND    = 5'd18, OP_RECV    = 5'd19,
        OP_CRC     = 5'd20, OP_SEED    = 5'd21, OP_GETCRC  = 5'd22, OP_CALL    = 5'd23,
        OP_RET     = 5'd24, OP_SWAP    = 5'd25, OP_PHASE   = 5'd26, OP_RUN     = 5'd27,
        OP_GETSPAN = 5'd28, OP_MARK    = 5'd29, OP_HALT    = 5'd30, OP_SAMPLE  = 5'd31;

    // Host address[7:2]. Low address bits select the lane.
    localparam [5:0]
        CMD_FLUSH  = 6'h21, CMD_SPAN   = 6'h22, CMD_PINS   = 6'h23,
        CMD_PERIOD = 6'h24, CMD_TX     = 6'h28, CMD_RX     = 6'h2c,
        CMD_STATUS = 6'h30, CMD_REGS   = 6'h34, CMD_POLY   = 6'h38,
        CMD_CRC    = 6'h3c;

    reg [4:0]  pc, ret_pc;
    reg [7:0]  a, x;
    reg        carry, stopped;
    reg [15:0] period, poly, crc;
    reg [3:0]  streak;
    reg        prior;

    // Program and configuration persist while the lane is disabled.
    wire [15:0] instruction;
    wire set_period = selected && cmd == CMD_PERIOD;
    wire set_poly   = selected && cmd == CMD_POLY;

    pf_program program_store (
        .clk(clk),
        .reset(reset),
        .write_enable(prog && !enable),
        .write_index(index),
        .write_data(data),
        .pc(pc),
        .instruction(instruction),
        .ready(ready)
    );

    always @(posedge clk) begin
        if (reset) begin
            period <= 16'd1;
            poly   <= 16'h1021;
        end else if (!enable) begin
            if (set_period)
                period <= (data == 0) ? 16'd1 : data;
            if (set_poly)
                poly <= data;
        end
    end

    // Decode once. Pin sources 0..12 are synchronized board inputs.
    // Sources 13..15 select A[7], A[0] and carry.
    wire        timed  = instruction[15];
    wire [4:0]  op     = instruction[14:10];
    wire [7:0]  imm    = instruction[7:0];
    wire [4:0]  dest   = instruction[4:0];
    wire [3:0]  source = instruction[3:0];
    wire [15:0] sources = {carry, a[0], a[7], pins};
    wire [15:0] history = {carry, a[0], a[7], previous};
    wire        bit_in = sources[source];

    // The timer advances even if a resource is unavailable. A successful
    // WAIT can set a new phase on the very clock that matches the input.
    wire        tick;
    wire [15:0] span;
    wire [1:0]  phase = instruction[7:6];
    wire edge_seen = bit_in != history[source];
    wire wait_match = (bit_in == instruction[4]) && (!instruction[5] || edge_seen);
    wire count_timeout = instruction[8] && tick;
    wire timeout = count_timeout && x <= 8'd1;

    assign active = enable && !stopped;
    wire issue = active && (!timed || tick);
    wire align_wait = op == OP_WAIT && wait_match && phase != 2'd0;

    pf_timer timer (
        .clk(clk),
        .reset(reset),
        .enable(enable),
        .active(active),
        .period(period),
        .restart(issue && (op == OP_PHASE || align_wait)),
        .phase(phase),
        .mark(issue && op == OP_MARK),
        .tick(tick),
        .span(span)
    );

    // Host TX feeds PULL. PUSH feeds host RX. Only a valid SPI snapshot may
    // consume an RX byte, even if the FIFO fills during the data phase.
    wire [7:0] tx_head, rx_head;
    wire tx_valid, tx_space, rx_space;
    wire flush   = selected && cmd == CMD_FLUSH;
    wire enqueue = selected && cmd == CMD_TX;
    wire dequeue = selected && cmd == CMD_RX && pop_valid;
    wire pull    = issue && op == OP_PULL && tx_valid;
    wire push    = issue && op == OP_PUSH && rx_space;

    pf_queue tx (
        .clk(clk),
        .clear(reset || flush),
        .push(enqueue),
        .pop(pull),
        .din(data[7:0]),
        .front(tx_head),
        .valid(tx_valid),
        .space(tx_space)
    );

    pf_queue rx (
        .clk(clk),
        .clear(reset || flush),
        .push(push),
        .pop(dequeue),
        .din(a),
        .front(rx_head),
        .valid(filled),
        .space(rx_space)
    );

    wire tx_overflow = enqueue && !tx_space && !pull;
    wire live_write = enable && (prog || set_period || set_poly);

    always @(posedge clk) begin
        if (reset || flush)
            fault <= 1'b0;
        else if (tx_overflow || live_write)
            fault <= 1'b1;
    end

    // The host samples this bus at the end of the address phase.
    always @* begin
        case (cmd)
            CMD_SPAN:   reply = span;
            CMD_PINS:   reply = {prior, streak, 3'd0, drive, oe, side, 3'd0};
            CMD_PERIOD: reply = period;
            CMD_TX:     reply = {15'd0, tx_space};
            CMD_RX:     reply = {filled, 7'd0, filled ? rx_head : 8'd0};
            CMD_STATUS: reply = {pc, carry, fault, stopped, valid_in, valid_out,
                                 rx_space, filled, tx_space, tx_valid, ready, enable};
            CMD_REGS:   reply = {x, a};
            CMD_POLY:   reply = poly;
            CMD_CRC:    reply = crc;
            default:    reply = 16'd0;
        endcase
    end

    // A full mailbox blocks SEND for the entire clock, even when taken.
    // The receiver may consume a pending byte after the sender has halted.
    wire send = issue && op == OP_SEND && !valid_out;
    assign take = issue && op == OP_RECV && valid_in;

    always @(posedge clk) begin
        if (reset || !enable) begin
            valid_out <= 1'b0;
            link_out  <= 8'd0;
        end else if (send) begin
            link_out  <= a;
            valid_out <= 1'b1;
        end else if (taken)
            valid_out <= 1'b0;
    end

    // OUT selects its data source. A shift emits the bit leaving A before
    // the clock edge and can insert a sampled bit on that same edge.
    wire shift = op == OP_SHL || op == OP_SHR;
    wire shift_in = instruction[4] ? 1'b0 : bit_in;
    wire shift_out = op == OP_SHL ? a[7] : a[0];
    wire out_value = bit_in ^ instruction[7];

    pf_pins outputs (
        .clk(clk),
        .clear(reset || !enable),
        .set_pair(issue && op == OP_SET),
        .pin_modes(instruction[5:0]),
        .emit(issue && (op == OP_OUT || (shift && instruction[8]))),
        .to_side(op == OP_OUT && instruction[6]),
        .pin_index(instruction[5]),
        .open_drain(shift ? instruction[6] : instruction[4]),
        .value(shift ? shift_out : out_value),
        .drive(drive),
        .oe(oe),
        .side(side)
    );

    // JMP condition field. See the branch table in docs/isa.md.
    reg branch;
    always @* begin
        case (instruction[8:5])
            4'd0:    branch = 1'b1;        // always
            4'd1:    branch = a == 0;      // z
            4'd2:    branch = a != 0;      // nz
            4'd3:    branch = carry;       // c
            4'd4:    branch = !carry;      // nc
            4'd5:    branch = tx_valid;    // tx
            4'd6:    branch = rx_space;    // space
            4'd7:    branch = valid_in;    // mail
            4'd8:    branch = !valid_out;  // free
            4'd9:    branch = streak >= 6; // run6
            4'd10:   branch = x == 0;      // xz
            4'd11:   branch = tick;
            4'd12:   branch = a[7];        // msb
            4'd13:   branch = a[0];        // lsb
            4'd14:   branch = crc == 0;    // crc0
            default: branch = fault;
        endcase
    end

    // Blocked instructions retry at the same PC. All other instructions
    // advance by one unless a branch overrides the next address.
    wire blocked = (op == OP_PULL && !tx_valid) ||
                   (op == OP_PUSH && !rx_space) ||
                   (op == OP_SEND && valid_out) ||
                   (op == OP_RECV && !valid_in) ||
                   (op == OP_WAIT && !wait_match && !timeout);

    wire [4:0] next_pc = pc + 1'b1;
    wire [8:0] sum = {1'b0, a} + {1'b0, imm} + {8'd0, instruction[8] && carry};

    wire reflected = instruction[4];
    wire feedback = bit_in ^ (reflected ? crc[0] : crc[15]);
    wire [15:0] shifted_crc = reflected ? {1'b0, crc[15:1]} : {crc[14:0], 1'b0};

    always @(posedge clk) begin
        if (reset || !enable) begin
            pc      <= 5'd0;
            ret_pc  <= 5'd0;
            a       <= 8'd0;
            x       <= 8'd0;
            carry   <= 1'b0;
            stopped <= 1'b0;
            crc     <= 16'd0;
            streak  <= 4'd0;
            prior   <= 1'b0;
        end else if (issue) begin
            if (!blocked && op != OP_HALT)
                pc <= next_pc;

            case (op)
                // These instructions use the pin, timer or queue logic above.
                OP_NOP, OP_SET, OP_OUT, OP_PUSH, OP_SEND, OP_PHASE, OP_MARK: ;

                OP_SHL: {carry, a} <= {a, shift_in};
                OP_SHR: {a, carry} <= {shift_in, a};
                OP_WAIT: begin
                    // A matching sample wins over a simultaneous timeout.
                    if (wait_match)
                        carry <= 1'b0;
                    else if (timeout) begin
                        carry <= 1'b1;
                        x <= 8'd0;
                    end else if (count_timeout)
                        x <= x - 1'b1;
                end

                OP_JMP:  if (branch) pc <= dest;
                OP_JPIN: if (sources[instruction[8:5]] == instruction[9]) pc <= dest;
                OP_LOOP: begin
                    x <= x - 1'b1;
                    if (x != 8'd1)
                        pc <= dest;
                end
                OP_CALL: begin
                    ret_pc <= next_pc;
                    pc <= dest;
                end
                OP_RET:  pc <= ret_pc;
                OP_HALT: stopped <= 1'b1;

                OP_LD:  a <= imm;
                OP_X:   x <= imm;
                OP_ADD: {carry, a} <= sum;
                OP_XOR: a <= a ^ imm;
                OP_AND: a <= a & imm;
                OP_OR:  a <= a | imm;
                OP_CMP: carry <= instruction[8] ? (a >= imm) : (a == imm);
                OP_SWAP: begin
                    a <= x;
                    x <= a;
                end

                OP_PULL:    if (pull) a <= tx_head;
                OP_RECV:    if (take) a <= link_in;
                OP_SAMPLE:  a <= pins[7:0];
                OP_GETSPAN: a <= instruction[0] ? span[15:8] : span[7:0];

                OP_SEED:   crc <= instruction[0] ? 16'hffff : 16'd0;
                OP_CRC:    crc <= shifted_crc ^ (feedback ? poly : 16'd0);
                OP_GETCRC: a <= instruction[0] ? crc[15:8] : crc[7:0];
                OP_RUN: begin
                    prior <= bit_in;
                    if (instruction[4] || bit_in != prior)
                        streak <= 4'd1;
                    else if (streak != 4'd15)
                        streak <= streak + 1'b1;
                end
            endcase
        end
    end

`ifdef FORMAL
    always @(posedge clk) begin
        if (!$initstate && $past(reset || !enable)) begin
            assert(pc == 0);
            assert(oe == 0);
            assert(!valid_out);
        end
        if (!$initstate && $past(!reset && active && timed && !tick)) begin
            assert(pc == $past(pc));
            assert({oe, drive, side} == $past({oe, drive, side}));
        end
        if (!$initstate && $past(!reset && enable && valid_out && !taken))
            assert(valid_out && link_out == $past(link_out));
    end
`endif
endmodule

`default_nettype wire
