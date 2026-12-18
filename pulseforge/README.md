# PulseForge

Four programmable lanes share a board clock. Each lane has a 32-word instruction bank, two bidirectional pins, a side output, a timer and two two-byte FIFOs. A one-byte mailbox links each lane to its successor in the ring 0 → 1 → 2 → 3 → 0.

## Follow one byte

Run the [ring test](../tests/pulseforge_ring_tb.sv) from the repository root.

~~~sh
mkdir -p build
iverilog -g2012 -s pulseforge_ring_tb -o build/ring.vvp pulseforge/rtl/*.v tests/pulseforge_ring_tb.sv
vvp build/ring.vvp
~~~

| Lane | Instructions before HALT | Result |
| --- | --- | --- |
| 0 | PULL, XOR 0xa5, SEND | Host byte 0x3c becomes 0x99 |
| 1 | RECV, ADD 1, SEND | 0x9a |
| 2 | RECV, XOR 0x0f, SEND | 0x95 |
| 3 | RECV, PUSH | Host reads a valid 0x95 from the RX queue |

Change the first XOR mask in the test and update the expected result. Each instruction is a 16-bit word. See the [instruction reference](docs/isa.md) for the encoding.

## Board interface

The top module is [tt_um_hk_pulseforge](rtl/tt_um_hk_pulseforge.v). Drive `ena` high and hold `rst_n` low for several rising edges of `clk` before starting. Bringing `ena` low also resets the design.

| Port | Function |
| --- | --- |
| `ui_in[0]`, `[1]`, `[2]` | Active-low host chip select, SCK and MOSI |
| `ui_in[7:3]` | Five shared input bits |
| `uo_out[0]` | Host MISO |
| `uo_out[4:1]` | Side outputs, with lane 0 on bit 1 |
| `uo_out[5]`, `[6]`, `[7]` | Any RX queue filled, any fault, any active lane |
| `uio_in`, `uio_out`, `uio_oe` | Lane i owns bits 2i and 2i+1. A high output enable drives the corresponding pin. |

## Host commands

The [host](rtl/pf_host_spi.v) uses SPI mode 0, most significant bit first. Hold chip select low for 8 address bits and 16 data bits, then raise it between frames. The response is sampled at the end of the address phase. Only a complete frame commits a write or consumes an RX byte. The [input synchronizer](rtl/pf_input_sync.v) samples SCK on the board clock. The ring test allows five board cycles per SCK half-period.

Write all 32 words to a disabled lane, including HALT padding. A lane becomes ready only when all words have been written. Set its bit in the run mask at `0x80` to start it. In the table, i is a lane number from 0 to 3.

| Address | Operation |
| --- | --- |
| `32*i + pc` | Write the 16-bit instruction at pc, where pc is 0–31 |
| `0x80` | Write run bits 3–0. The reply contains four nibbles from high to low, fault, ready, filled and run. |
| `0x84 + i` | Clear the lane's TX and RX queues and fault flag |
| `0x88 + i`, `0x8c + i` | Read the last measured span or the pin state |
| `0x90 + i` | Set tick period in board clocks while disabled. Zero selects one clock. |
| `0xa0 + i` | Enqueue the low data byte in TX. The reply's bit 0 indicates space. |
| `0xb0 + i` | Pop RX. Bit 15 indicates a valid byte in bits 7–0. |
| `0xc0 + i`, `0xd0 + i` | Read status or the X and A registers |
| `0xe0 + i`, `0xf0 + i` | Set the CRC polynomial while disabled or read the current CRC |

Writing the program, period or polynomial while the lane is enabled sets its fault flag. The [lane RTL](rtl/pf_lane.v) defines the status fields.

## Protocol examples

[The vectors](vectors) include a top-level host test and eleven lane tests. The lane tests cover all four SPI modes, UART, I²C, Manchester coding, Ethernet encoding, two USB DATA0 examples and a timing measurement. To run just the vectors from the root, use `python3 tests/test_rtl.py DigitalExamples.test_pulseforge`.
