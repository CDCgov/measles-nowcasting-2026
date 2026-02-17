DATE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"date")")
DELAY_TYPE := $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"reporting_delay_type")")
STATE:= $(shell Rscript -e "cfg <- yaml::read_yaml('input/config.yaml'); cat(cfg$$"state")")
OUTDIR := output/rt_analysis_$(DATE)_$(DELAY_TYPE)_$(STATE)
LOGFILE := $(OUTDIR)/build.log


all: prepare_outdir
	@echo "Logging all output to $(LOGFILE)"
	@$(MAKE) run_scripts run_state_scripts 2>&1 | tee -a $(LOGFILE)
	@echo "Build complete. Log saved to $(LOGFILE)"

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

run_alt_nowcast:
	@echo "Running alternative disease-agnostic nowcast..."
	OUTDIR=$(OUTDIR) Rscript scripts/run_alt_nowcast_render_report.R

run_state_scripts:
ifeq ($(STATE),SC)
	@echo "Rendering SC report..."
	OUTDIR=$(OUTDIR) Rscript scripts/render_sc_report.R

else
    @echo "Skipping state-specific scripts for $(STATE)"
endif


.PHONY: all prepare_outdir run_scripts run_state_scripts
