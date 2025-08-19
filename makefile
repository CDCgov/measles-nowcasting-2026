TX_DATE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"tx_date")")
DELAY_TYPE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"reporting_delay_type")")
OUTDIR := output/rt_analysis_$(TX_DATE)_$(DELAY_TYPE)

all: prepare_outdir run_scripts move_output

prepare_outdir:
	mkdir -p $(OUTDIR)
	cp input/config.yaml $(OUTDIR)/config.yaml

run_scripts:
	Rscript rt_scripts/01_clean_linelists.R
	Rscript rt_scripts/02_*.R
	Rscript rt_scripts/03_*.R
	Rscript rt_scripts/04_*.R
	Rscript rt_scripts/05_*.R

move_output:
	mv output/*.csv $(OUTDIR) 2>/dev/null || true
	mv output/*.rds $(OUTDIR) 2>/dev/null || true
	mv output/*.png $(OUTDIR) 2>/dev/null || true
	mv output/*.txt $(OUTDIR) 2>/dev/null || true

.PHONY: all prepare_outdir run_scripts move_output
