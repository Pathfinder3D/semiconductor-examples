# PulseForge lane instruction reference

Each [lane](../rtl/pf_lane.v) fetches one 16-bit word from a 32-word [program bank](../rtl/pf_program.v). The 5-bit program counter wraps from 31 to 0. A is the 8-bit accumulator, X is the 8-bit loop and timeout register, and carry holds one bit. There is one return address register.

| Bits | Meaning |
| --- | --- |
| 15 | If set, issue the instruction only on a timer tick |
| 14–10 | Opcode, decimal 0 through 31 |
| 9–0 | Opcode-specific fields. Set unused bits to zero. |

For example, `0x30a5` is `(12 << 10) + 0xa5`. It XORs A with 0xa5. Setting bit 15 produces `0xb0a5`, which performs the same operation on a tick. In the [SPI mode 0 vector](../vectors/pulseforge-spi-mode0.csv), the first programmed word is decimal 1061, or `0x0425`. This SET drives both pins low and the side output high.

## Instructions

Immediate bytes use bits 7–0. Destination addresses use bits 4–0. The usual source selector in bits 3–0 maps 0–7 to the UIO inputs, 8–12 to UI3–UI7, 13 to A[7], 14 to A[0] and 15 to carry. JPIN moves this selector to bits 8–5.

| Code | Mnemonic | Effect |
| --- | --- | --- |
| 0 | NOP | Advance without changing data. |
| 1 | SET | Update pin 0, pin 1 and the side output using bits 1–0, 3–2 and 5–4 respectively. |
| 2 | OUT | Emit the selected bit. Bit 7 inverts it, bit 6 selects the side output, bit 5 selects the pin and bit 4 requests open drain. |
| 3, 4 | SHL, SHR | Shift A left or right. Capture the outgoing bit in carry. Insert the source bit, or zero if bit 4 is set. Bit 8 also emits the outgoing bit on the pin selected by bit 5, with bit 6 selecting open drain. |
| 5 | WAIT | Wait for the source to match bit 4. Bit 5 requires a transition. Bits 7–6 select phase alignment and bit 8 enables an X-counted timeout. |
| 6 | JMP | Branch to the destination if the condition in bits 8–5 holds. |
| 7 | JPIN | Branch if the selected source equals bit 9. |
| 8, 9 | LD, X | Load the immediate byte into A or X respectively. |
| 10 | LOOP | Decrement X. Branch if its value before the decrement was different from 1. |
| 11 | ADD | Add the immediate byte to A. Bit 8 includes carry in the sum. Save the ninth bit as carry. |
| 12, 13, 14 | XOR, AND, OR | Combine A with the immediate byte and store the result in A. |
| 15 | CMP | Set carry on equality, or on A greater than or equal to the immediate when bit 8 is set. |
| 16, 17 | PULL, PUSH | Read a byte from TX into A or write A to RX. Stall on an empty input or full output. |
| 18, 19 | SEND, RECV | Send A to the next lane or receive from the preceding lane into A. Stall until the mailbox permits the transfer. |
| 20 | CRC | Shift one source bit into the CRC calculation. Bit 4 selects reflected operation. |
| 21 | SEED | Set CRC to 0xffff if bit 0 is set, otherwise zero. |
| 22 | GETCRC | Copy the low CRC byte to A, or the high byte if bit 0 is set. |
| 23, 24 | CALL, RET | Save the following address and branch, or return to the saved address. Nested calls overwrite it. |
| 25 | SWAP | Exchange A and X. |
| 26 | PHASE | Restart the timer using bits 7–6. |
| 27 | RUN | Count consecutive identical source bits, saturating at 15. Bit 4 restarts the count at one. |
| 28 | GETSPAN | Read the low measured interval byte into A, or the high byte if bit 0 is set. |
| 29 | MARK | Latch the elapsed active board clocks and restart the measurement. |
| 30 | HALT | Stop execution. Disable and re-enable the lane to restart at word 0. |
| 31 | SAMPLE | Load all eight synchronized UIO inputs into A. |

For the two bidirectional pins, SET mode 0 keeps the state, 1 drives low, 2 drives high and 3 releases the pin. The side output uses 0 for keep, 1 for low and 2 or 3 for high. See [pf_pins](../rtl/pf_pins.v).

## Branch conditions

| Value | Branch when | Value | Branch when |
| --- | --- | --- | --- |
| 0 | Always | 8 | Outgoing mailbox free |
| 1 | A is zero | 9 | Run length at least six |
| 2 | A is nonzero | 10 | X is zero |
| 3 | Carry set | 11 | Timer tick |
| 4 | Carry clear | 12 | A[7] set |
| 5 | TX has data | 13 | A[0] set |
| 6 | RX has space | 14 | CRC is zero |
| 7 | Incoming mailbox full | 15 | Lane fault |

## Timing

The [timer](../rtl/pf_timer.v) advances while the lane is active, even during a stall. A blocked instruction holds the program counter. A matching WAIT clears carry and takes priority over a simultaneous timeout. With timeout enabled, an unmatched tick decrements X or ends the wait with carry set if X is already 0 or 1.

On a successful WAIT, phase 0 leaves the periodic timer running. PHASE with phase 0 restarts a full period. Both instructions use phase 1 for half a period, 2 for a full period and 3 for a period and a half. Half periods round up.
