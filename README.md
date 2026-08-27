# Round-Robin Bus Arbiter

Rotating-priority grant logic over `NUM_REQ` (default 4) one-hot requesters,
with a self-checking testbench covering fairness and starvation.

## Layout

- `rtl/rr_arbiter.sv` — the arbiter (mask-based rotating priority, registered
  grant)
- `tb/tb_rr_arbiter.sv` — self-checking testbench: randomized requests
  (structural checks), a saturation phase verifying the exact deterministic
  round-robin sequence, and a realistic hold-until-granted workload phase
  tracking per-master fairness and worst-case wait
- `openlane/` — netlist-only OpenLane config (`--to Yosys.Synthesis`)

## Simulate

```
cd tb && make sim
```

## Synthesize (netlist only, sky130)

```
source ~/.openlane-venv/bin/activate
cd openlane && python -m openlane --docker-no-tty --dockerized --overwrite --to Yosys.Synthesis config.json
```

Result: clean synthesis (~30-40 cells), no lint warnings.
