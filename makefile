DATE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"date")")
DELAY_TYPE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"reporting_delay_type")")
STATE:= $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"state")")
OUTDIR := output/rt_analysis_$(DATE)_$(DELAY_TYPE)_$(STATE)

all: prepare_outdir run_scripts run_state_scripts move_output

prepare_outdir:
	mkdir -p $(OUTDIR)
	cp input/config.yaml $(OUTDIR)/config.yaml

run_scripts:
	OUTDIR=$(OUTDIR) Rscript scripts/01_clean_linelists.R
	OUTDIR=$(OUTDIR) Rscript scripts/02_*.R
	OUTDIR=$(OUTDIR) Rscript scripts/03_*.R
	OUTDIR=$(OUTDIR) Rscript scripts/04_*.R
	OUTDIR=$(OUTDIR) Rscript scripts/05_*.R
	OUTDIR=$(OUTDIR) Rscript scripts/06_*.R

run_state_scripts:
ifeq ($(STATE),SC)
	@echo "Running South Carolina specific script..."
	OUTDIR=$(OUTDIR) Rscript scripts/epiestim_SC.R
else
    @echo "Skipping state-specific scripts for $(STATE)"
endif

move_output:
	mv output/*.csv $(OUTDIR) 2>/dev/null || true
	mv output/*.rds $(OUTDIR) 2>/dev/null || true
	mv output/*.png $(OUTDIR) 2>/dev/null || true
	mv output/*.txt $(OUTDIR) 2>/dev/null || true

.PHONY: all prepare_outdir run_scripts run_state_scripts move_output
