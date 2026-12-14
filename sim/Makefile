# Icarus Verilog simulation of the INT8 CNN accelerator
#   make single   - 1 filter pass vs golden (tb_int8_pneumonia.v), fixed RTL
#   make multi    - 8 filter passes back-to-back, no reset, fixed RTL
#   make gaps     - same, with bubbles in the input stream
#   make check    - compare all 8 passes against the NumPy model
#   make bug      - 8 passes on the board/ (original) RTL: shows the multi-pass bug
RTL     = ../rtl/v2_cnn_top.v ../rtl/v2_cnn_core.v ../rtl/v2_conv2d.v ../rtl/v2_requant.v ../rtl/v2_pooling.v
BOARD   = ../board/rtl/v2_cnn_top.v ../board/rtl/v2_cnn_core.v ../board/rtl/v2_conv2d.v ../board/rtl/v2_requant.v ../board/rtl/v2_pooling.v
IV      = iverilog -g2005

all: single multi check

single:
	$(IV) -o single.vvp tb_int8_pneumonia.v $(RTL) && vvp -n single.vvp | tail -5

multi:
	$(IV) -o multi.vvp tb_multi2.v $(RTL) && vvp -n multi.vvp

gaps: multi
	vvp -n multi.vvp +gaps

check: multi
	python3 ../model/golden_numpy.py .

bug:
	$(IV) -o bug.vvp tb_multi2.v $(BOARD) && vvp -n bug.vvp
	-python3 ../model/golden_numpy.py .

clean:
	rm -f *.vvp out_*.txt *.vcd
.PHONY: all single multi gaps check bug clean
