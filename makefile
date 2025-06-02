DATE := $(shell date +"%Y-%m-%d_%H-%M-%S")
OUTDIR := output/$(DATE)

all: run_scripts move_output

run_scripts:
    Rscript scripts/01_clean_linelists.R
    Rscript scripts/02_*.R
    Rscript scripts/03_*.R
    Rscript scripts/04_*.R
    Rscript scripts/05_*.R

move_output:
    mkdir -p $(OUTDIR)
    mv output/*.csv $(OUTDIR) 2>/dev/null || true
    mv output/*.rds $(OUTDIR) 2>/dev/null || true
    mv output/*.png $(OUTDIR) 2>/dev/null || true

.PHONY: all run_scripts move_output
