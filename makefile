DATE := $(shell date +"%Y-%m-%d")
OUTDIR := output/rt_analysis_$(DATE)

all: run_scripts move_output

run_scripts:
	Rscript rt_scripts/01_clean_linelists.R
	Rscript rt_scripts/02_*.R
	Rscript rt_scripts/03_*.R
	Rscript rt_scripts/04_*.R
	Rscript rt_scripts/05_*.R

move_output:
	mkdir -p $(OUTDIR)
	mv output/*.csv $(OUTDIR) 2>/dev/null || true
	mv output/*.rds $(OUTDIR) 2>/dev/null || true
	mv output/*.png $(OUTDIR) 2>/dev/null || true
	cp input/config.yaml $(OUTDIR)/config.yaml

.PHONY: all run_scripts move_output
