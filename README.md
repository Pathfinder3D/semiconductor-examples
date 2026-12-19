# Pathfinder3D semiconductor examples
https://pathfinder3d.io
Simulate a four-lane protocol engine, exercise a 1 KB RAM and explore smaller digital and analog circuits. The digital examples use Verilog RTL with self-checking SystemVerilog benches or cycle-by-cycle CSV vectors. The analog circuits run in ngspice.

## Run the suite

Use Python 3.9 or newer, Icarus Verilog with `vvp`, and ngspice. On Ubuntu, run the following commands.

~~~sh
sudo apt-get update
sudo apt-get install -y git python3 iverilog ngspice
git clone https://github.com/Pathfinder3D/semiconductor-examples.git
cd semiconductor-examples
python3 -m unittest discover -s tests -v
~~~

The tests run locally and need no Python packages. To run just the digital or analog tests, use `python3 tests/test_rtl.py` or `python3 tests/test_spice.py`.

## Choose a circuit

| Example | What to try | Open online |
| --- | --- | --- |
| [PulseForge](pulseforge) | Program four I/O lanes over SPI, send bytes between lanes and replay 12 protocol vectors | [Protocol engine](https://pathfinder3d.io/start/pulseforge) |
| [1 KB RAM](ram1k) | Read and write 256 32-bit words, including same-address collisions | [RAM](https://pathfinder3d.io/start/ram1k) |
| [Four-bit adder](adder4/rtl/adder4.v) | Follow the carry between four full adders and verify all 512 inputs | [Carry chain](https://pathfinder3d.io/start/adder) |
| [Four-bit counter](counter4/rtl/counter4.v) | Change the enable and reset sequence in the [cycle vectors](counter4/vectors/counter4.csv) | [Verilog guide](https://pathfinder3d.io/guides/verilog-testbench) |
| [RC low-pass filter](rc-filter/filter.cir) | Change the 10 kΩ resistor or 200 fF capacitor and inspect the step response | [RC circuit](https://pathfinder3d.io/start/rc) |
| [Voltage divider](voltage-divider/divider.cir) | Check that two equal resistors give 0.9 V with a 1.8 V supply | [SPICE guide](https://pathfinder3d.io/guides/spice-voltage-sweep) |

## Run a single experiment

Pass a byte through every PulseForge lane. The [test bench](tests/pulseforge_ring_tb.sv) uses the external pins to load the program, start the lanes and read the result.

~~~sh
mkdir -p build
iverilog -g2012 -s pulseforge_ring_tb -o build/ring.vvp pulseforge/rtl/*.v tests/pulseforge_ring_tb.sv
vvp build/ring.vvp
~~~

Expect `PASS PulseForge: 3c -> 99 -> 9a -> 95`. See the [host interface](pulseforge/README.md) and [instruction reference](pulseforge/docs/isa.md) to change the program.

For an analog experiment, run `ngspice -b rc-filter/filter.cir`. With the default values, the time constant is 2 ns. The pulse starts at 4 ns and the output reaches about 1.138 V at 6 ns. The [analog tests](tests/test_spice.py) compare the simulator results with the charging and discharging equations.

## Test vector format

Each CSV header names the ports in the order defined by the [runner](tests/test_rtl.py). Each data row describes one rising clock edge. Inputs and expected outputs are unsigned decimal values. An uppercase `X` in an expected output skips that comparison, which is useful for the first uninitialized RAM read. The runner rejects missing columns or values outside a port's width.

The simulations check circuit behavior. Physical implementation and foundry sign-off require a separate process-specific flow.

[Contributing](CONTRIBUTING.md) · [Apache License 2.0](LICENSE) · [Mechanical examples](https://github.com/Pathfinder3D/mechanical-examples)
