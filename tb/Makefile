TOP := tb_rr_arbiter
RTL := ../rtl/rr_arbiter.sv
TB  := tb_rr_arbiter.sv
OUT := sim.vvp
LOG := sim.log

.PHONY: sim clean

sim: $(RTL) $(TB)
	iverilog -g2012 -o $(OUT) $(RTL) $(TB)
	vvp $(OUT) | tee $(LOG)
	@grep -q "TEST PASSED" $(LOG) && echo "==> PASS" || (echo "==> FAIL"; exit 1)

clean:
	rm -f $(OUT) $(LOG) *.vcd
