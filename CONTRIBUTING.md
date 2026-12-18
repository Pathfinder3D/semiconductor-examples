# Contributing a circuit

Use a branch and open a pull request that describes the behavior you expect and how you verified it.

- Put each digital example in its own directory. Keep synthesizable modules in `rtl/` and decimal CSV test cases in `vectors/`. Document the clock, reset behavior and any undefined outputs.
- For a new bench, add a self-checking SystemVerilog file under `tests/` or register its CSV ports and widths in [test_rtl.py](tests/test_rtl.py). Include a failure message that identifies the signal, address or cycle. If you extend a vector set, review the expected comparison counts.
- Put each analog deck in its own directory. Include named measurements and an independent expected value with a justified tolerance in [test_spice.py](tests/test_spice.py).
- Run `python3 -m unittest discover -s tests -v` and include any example-specific commands in the README.

Only contribute material you can share under the [Apache License 2.0](LICENSE). Use SPDX identifiers in source files. Keep proprietary process files, application code, generated build products and credentials out of the repository.
