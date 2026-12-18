# SPDX-License-Identifier: Apache-2.0
"""Run self-checking benches and replay cycle vectors with Icarus Verilog."""

import csv
from dataclasses import dataclass
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


@dataclass(frozen=True)
class Bench:
    module: str
    inputs: dict[str, int]
    outputs: dict[str, int]


HOST = Bench(
    "tt_um_hk_pulseforge",
    dict(ui_in=8, uio_in=8, ena=1, rst_n=1),
    dict(uo_out=8, uio_out=8, uio_oe=8),
)
LANE = Bench(
    "pf_lane",
    dict(reset=1, enable=1, pins=13, previous=13, prog=1, selected=1,
         pop_valid=1, index=5, cmd=6, data=16, link_in=8, valid_in=1, taken=1),
    dict(reply=16, ready=1, active=1, filled=1, fault=1, take=1,
         link_out=8, valid_out=1, drive=2, oe=2, side=1),
)
RAM = Bench("ram1k", dict(we=1, wa=8, ra=8, d=32), dict(q=32))
COUNTER = Bench("counter4", dict(reset=1, enable=1), dict(count=4))


def stimulus(path: Path, bench: Bench) -> tuple[str, int]:
    """Validate the CSV before converting its integers into sized Verilog literals."""
    ports = {**bench.inputs, **bench.outputs}
    lines = ["`timescale 1ns/1ps", "module replay;", "reg clk = 0;"]
    for name, width in ports.items():
        kind = "reg" if name in bench.inputs else "wire"
        lines.append(f"{kind} [{width - 1}:0] {name};")
    lines.extend([f"{bench.module} dut (.*);", "initial begin"])
    checked = 0
    with path.open(newline="", encoding="utf-8") as source:
        rows = csv.reader(source)
        if next(rows, None) != list(ports):
            raise ValueError(f"{path.name}: incorrect header for {bench.module}")
        for cycle, row in enumerate(rows, 1):
            if len(row) != len(ports):
                raise ValueError(f"{path.name}: wrong field count at cycle {cycle}")
            comparisons = []
            for (name, width), raw in zip(ports.items(), row):
                if raw == "X" and name in bench.outputs:
                    continue
                if not raw.isdecimal() or int(raw) >= (1 << width):
                    raise ValueError(f"{path.name}: invalid {name} at cycle {cycle}")
                value = f"{width}'d{int(raw)}"
                if name in bench.inputs:
                    lines.append(f"{name} = {value};")
                else:
                    # Case inequality also catches unknown or floating outputs.
                    comparisons.append(
                        f'if ({name} !== {value}) $fatal(1, '
                        f'"Cycle {cycle}, {name}: expected {int(raw)}, got %h", {name});'
                    )
            lines.append("#5 clk = 1; #1;")
            lines.extend(comparisons)
            checked += len(comparisons)
            lines.append("#4 clk = 0;")
    if not checked:
        raise ValueError(f"{path.name}: no expected outputs")
    lines.extend(['$display("PASS");', "end", "endmodule"])
    return "\n".join(lines), checked


def simulate(design: str, top: str, testbench: str) -> None:
    sources = sorted((ROOT / design / "rtl").glob("*.v"))
    with tempfile.TemporaryDirectory() as work:
        Path(work, "bench.sv").write_text(testbench, encoding="utf-8")
        subprocess.run(
            ["iverilog", "-g2012", "-s", top, "-o", "bench.vvp", *sources, "bench.sv"],
            check=True, cwd=work, timeout=60,
        )
        result = subprocess.run(
            ["vvp", "bench.vvp"], cwd=work, text=True, stdout=subprocess.PIPE, timeout=30,
        )
        if result.returncode or "PASS" not in result.stdout:
            raise AssertionError(result.stdout)


class DigitalExamples(unittest.TestCase):
    def replay(self, design: str, filename: str, bench: Bench) -> int:
        code, checked = stimulus(ROOT / design / "vectors" / filename, bench)
        simulate(design, "replay", code)
        return checked

    def test_pulseforge(self):
        vectors = sorted((ROOT / "pulseforge" / "vectors").glob("*.csv"))
        self.assertEqual(len(vectors), 12)
        checked = 0
        for path in vectors:
            with self.subTest(vector=path.name):
                bench = HOST if path.name == "pulseforge-host.csv" else LANE
                checked += self.replay("pulseforge", path.name, bench)
        self.assertEqual(checked, 33348)

    def test_ram(self):
        self.assertEqual(self.replay("ram1k", "ram1k-bench.csv", RAM), 33)

    def test_counter(self):
        self.assertEqual(self.replay("counter4", "counter4.csv", COUNTER), 6)

    def run_bench(self, design: str, top: str) -> None:
        bench = Path(__file__).with_name(top + ".sv")
        simulate(design, top, bench.read_text(encoding="utf-8"))

    def test_carry_chain(self):
        self.run_bench("adder4", "adder4_tb")

    def test_memory_read_before_write(self):
        self.run_bench("ram1k", "ram1k_tb")

    def test_pulseforge_ring(self):
        self.run_bench("pulseforge", "pulseforge_ring_tb")


if __name__ == "__main__":
    unittest.main(verbosity=2)
