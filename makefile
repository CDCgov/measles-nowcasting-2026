DATE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"date")")
DELAY_TYPE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"reporting_delay_type")")
STATE:= $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"state")")
RUN_ALT_NCAST := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"run_alt_nowcast")")
OUTDIR := output/rt_analysis_$(DATE)_$(DELAY_TYPE)_$(STATE)

all: prepare_outdir run_scripts run_state_scripts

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
ifeq ($(RUN_ALT_NCAST),TRUE)
	@echo "Running alternative disease-agnostic nowcast..."
	OUTDIR=$(OUTDIR) Rscript scripts/07_alternate_nowcast.R
	OUTDIR=$(OUTDIR) Rscript scripts/08_alternate_validation.R
else
    @echo "Skipping alternative disease-agnostic nowcast..."
endif

run_state_scripts:
ifeq ($(STATE),SC)
	@echo "Running South Carolina specific script..."
	OUTDIR=$(OUTDIR) Rscript scripts/epiestim_SC.R
	@echo "Rendering SC report..."
	OUTDIR=$(OUTDIR) Rscript scripts/render_sc_report.R

else
    @echo "Skipping state-specific scripts for $(STATE)"
endif


.PHONY: all prepare_outdir run_scripts run_state_scripts
