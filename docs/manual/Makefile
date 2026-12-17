# The manual: regenerate derived files, build with latexmk, copy the PDF to
# docs/manual.pdf (the committed copy).
#   make          gen + build + copy
#   make gen      only regenerate generated/ (from lua/defaults/cheatsheet.lua)
#   make check    build, then fail on undefined references or bad overfull boxes
#   make clean    remove build/

ROOT := $(abspath ../..)

.PHONY: all gen pdf check clean
all: pdf

gen:
	nvim -l $(ROOT)/scripts/manual-gen.lua

pdf: gen
	latexmk -quiet
	cp build/manual.pdf ../manual.pdf

check: pdf
	@! grep -nE "undefined|Reference .* on page .* undefined|multiply defined" build/manual.log
	@! grep -nE "Overfull \\\\hbox \(([5-9]|[1-9][0-9]+)\." build/manual.log
	@! grep -n "Missing character" build/manual.log
	@echo "manual: no undefined references, no overfull boxes over 5pt, no missing glyphs"

clean:
	latexmk -C
	rm -rf build
