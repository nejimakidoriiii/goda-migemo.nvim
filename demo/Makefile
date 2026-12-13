ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST)))/..)
VHS ?= vhs

.PHONY: all search jump
all: search jump

search jump:
	cd "$(ROOT)" && python3 demo/render.py "demo/$@.tape" "$(VHS)"
