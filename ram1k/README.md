# 1 KB synchronous RAM

[ram1k](rtl/ram1k.v) holds 256 words of 32 bits each. The 8-bit read address `ra` and write address `wa` are independent. On a rising `clk` edge, the output register `q` captures the word at `ra`. If `we` is high, the same edge stores `d` at `wa`.

When the addresses match, the read returns the old word. There is no reset or implicit initialization. The first read of an unwritten location has an unknown result.

| Rising edge | we | wa | ra | d | q after the edge |
| --- | --- | --- | --- | --- | --- |
| 1 | 1 | 7 | 7 | 42 | X |
| 2 | 1 | 7 | 7 | 99 | 42 |
| 3 | 0 | 7 | 7 | 0 | 99 |

Run both checks from the repository root.

~~~sh
python3 tests/test_rtl.py DigitalExamples.test_ram DigitalExamples.test_memory_read_before_write
~~~

The [CSV](vectors/ram1k-bench.csv) exercises registered reads and writes. The [SystemVerilog bench](../tests/ram1k_tb.sv) writes a distinct pattern to each address, overwrites it with the complement, then verifies the contents with writes disabled.
