# Nowcasting and Rt estimation for measles outbreaks

⚠️ This is a work in progress

## Overview

This repo contains scripts for producing nowcasts of cases and $R_t$ for measles using line list data. Below we provide detailed instructions for running these analyses 1) on example data, 2) as  CDC user on measles line list data, and 3) as an external user on your own line list data.

## Repo organization

- `measlesnowcast`: R package specifying necessary dependencies for nowcasting workflow.
- `scripts/`: R scripts to run full modeling pipeline (see [Getting Started](#getting-started))
- `input/`: Intended directory for case data. The folder contains the main config file specifying model parameters as well as line list data from Germany to run the example workflow.
- `output/`: By default, output results are written here with specific naming schemes required for validation scripts.
- Details on model assumptions and data can be found in [model_notes.md](model_notes.md)

## Getting started

### Installing measlesnowcast

`measlesnowcast` is a custom package that centralizes dependencies and provides helper functions for the analysis pipeline, including wrappers around `EpiNow2` outputs to simplify downstream analysis.

1. Clone this repo (in terminal `git clone <public_repo_url>`) and set your working directory in R to the project root.
2. In R, install `devtools` (once): `install.packages("devtools")`.
3. Install package dependencies: in R, `devtools::install_deps("measlesnowcast", dependencies = TRUE)`.
4. Load the package from source: in R, `devtools::load_all("measlesnowcast")`.

### Running the example using historic outbreak data

The repo includes a lightweight demo reproducing the workflow using data from [an outbreak of measles in Germany in 1861](https://github.com/reconverse/outbreaks). Example data from this outbreak are included in `input/` and represent the ideal file structure for running a nowcasting pipeline.

To run the example:

1. Complete steps above to install `measlesnowcast`.
2. Run `example/workflow.R`
3. Check model output in `output/example_nowcast`
4. (Optional) To regenerate provisional line lists with different dates or model configuration, change `input/example_config.yaml` and then run `scripts/example/get_linelists.R`. It downloads the public dataset, simulates report dates required for EpiNow2, and writes generated line lists. You can also modify final reporting sampling with the `sample_prop` argument in `prepare_example_linelists()`. Then, re-run `scripts/example/workflow.R` to see how nowcast performance varies.

### Running full modeling pipeline as *CDC user*

1. Complete the steps to install `measlesnowcast` above and also install the R package, `cmdstanr`. Follow steps listed [here](https://mc-stan.org/cmdstanr/). Installation may take 10-20 minutes. This sampler was used as the backend for EpiNow2 to generate results for SC.
2. Contact project admin for data and save line lists in `input/`. For SC, run `prep_sc_linelists.R` found on project SharePoint to standardize raw data.
3. Update the configuration file (`input/config.yaml`) with the desired data and model specifications. Typically, this includes the state (`state`), line list date (`date`), start date (`start_date`), and the line list file name (`linelist_file_name`). The config contains brief descriptions of input values. Dates need to be formatted as `yyyy-mm-dd`. If needed, change delay settings (`fit_type`) and the date of the line list used to calculate delays from (`delay_dataset`). See `model_notes.md` for more information on delay settings and specifications.
4. Run `make` from the project root to execute the pipeline in `scripts/` with the specifications from `input/config.yaml`. If running for SC, this will produce an HTML report that can be viewed in an internet browser. This report contains validation tables and figures which are informative after running the pipeline on several successive provisional datasets. For SC, TX, and NM, figures and tables will be saved with the model output.

Notes:
- Outputs are written to a dated directory using this naming convention:
`output/rt_analysis_$DATE_$FIT_TYPE_$STATE`. *Folders will be overwritten each time that date, state, fit_type combination is run. If users wish to maintain information, change the folder name manually or change the string variable OUTDIR in the makefile for successive runs.*
- If `make` is unavailable on your machine, run `scripts/00_run_scripts.R` instead. You can also run scripts individually for targeted outputs. Every time a new line list is received, update config values and re-run.
- If running the model on multiple dates, run the pipeline on the earliest date first to build up validation tables and figures.

### Running full modeling pipeline as external user

External partners can run a similar workflow with their own line list data by placing line list files in `input/` and modifying `input/config.yaml` and  `01_clean_linelists.R` to read in their line list data. We recommend a standardized naming scheme for line lists (e.g., `<state abbreviation> measles LL_<date>.xlsx`). We also recommend a line list structure for incorporating into the pipeline:

| Case Number | Rash Onset Date | Event Date |
|---|---|---|
| 1 | 2026-01-10 | 2026-01-14 |
| 2 | 2026-01-12 | 2026-01-18 |

These are variable names expected by the current scripts, which should help external users repurpose existing code.

Notes:
- Some jurisdictions may require preprocessing before pipeline execution. We included `prep_linelists.R` to facilitate external users reading, cleaning, and saving line lists with standardized names and variables. Preprocessed line lists should be saved to `input/`
- Some testing and iterating will be required to integrate a new state into the pipeline. It may be helpful to overwrite the existing pipeline for NM, TX, and SC to the state of interest to users.
- Each outbreak has unique considerations that may need additional pipeline development. This pipeline could be adapted to model another pathogen by changing parameters corresponding to the generation interval and incubatio period (in the `config.yaml`). See [model_notes.md](model_notes.md)
- The validation workflow depends on the folder naming conventions created by `make` or `scripts/00_run_scripts.R`.

### Running alternate nowcasting packages

`EpiNow2` is one option among multiple nowcasting approaches. This repo also includes an alternate workflow using `diseasenowcasting` (https://rodrigozepeda.github.io/diseasenowcasting/). This approach requires less information about the epidemiological parameters but does not estimate Rt directly. These scripts are exploratory and may require additional configuration.

To run the alternate nowcast workflow, run the EpiNow2 workflow first to set up the folder structure and ensure line lists are formatted:
1. In terminal, `make run_alt_nowcast`, or
2. in R, source `scripts/run_alt_nowcast_render_report.R`

These produce alternate nowcast outputs and a supplemental PDF report in the same analysis output folder.


## Project admins

- Paige Miller, PhD, yub1@cdc.gov (CDC/IOD/ORR/CFA)
- Isobel Routledge, PhD, as83@cdc.gov (CDC/IOD/ORR/CFA)
- Emily Pollock, PhD, ruu7@cdc.gov (CDC/IOD/ORR/CFA)

## Disclaimers

### General Disclaimer

This repository was created for use by CDC programs to collaborate on public health related projects in support of the [CDC mission](https://www.cdc.gov/about/cdc/index.html). GitHub is not hosted by the CDC, but is a third party website used by CDC and its partners to share information and collaborate on software. CDC use of GitHub does not imply an endorsement of any one particular service, product, or enterprise.

### Public Domain Standard Notice

This repository constitutes a work of the United States Government and is not
subject to domestic copyright protection under 17 USC § 105. This repository is in
the public domain within the United States, and copyright and related rights in
the work worldwide are waived through the [CC0 1.0 Universal public domain dedication](https://creativecommons.org/publicdomain/zero/1.0/).
All contributions to this repository will be released under the CC0 dedication. By
submitting a pull request you are agreeing to comply with this waiver of
copyright interest.

### License Standard Notice

This repository is licensed under ASL v2 or later.

This source code in this repository is free: you can redistribute it and/or modify it under
the terms of the Apache Software License version 2, or (at your option) any
later version.

This source code in this repository is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See the Apache Software License for more details.

You should have received a copy of the Apache Software License along with this
program. If not, see http://www.apache.org/licenses/LICENSE-2.0.html

The source code forked from other open source projects will inherit its license.

### Privacy Standard Notice

This repository contains only non-sensitive, publicly available data and
information. All material and community participation is covered by the
[Disclaimer](https://github.com/CDCgov/template/blob/master/DISCLAIMER.md)
and [Code of Conduct](https://github.com/CDCgov/template/blob/master/code-of-conduct.md).
For more information about CDC's privacy policy, please visit [http://www.cdc.gov/other/privacy.html](https://www.cdc.gov/other/privacy.html).

### Contributing Standard Notice

Anyone is encouraged to contribute to the repository by [forking](https://help.github.com/articles/fork-a-repo)
and submitting a pull request. (If you are new to GitHub, you might start with a
[basic tutorial](https://help.github.com/articles/set-up-git).) By contributing
to this project, you grant a world-wide, royalty-free, perpetual, irrevocable,
non-exclusive, transferable license to all users under the terms of the
[Apache Software License v2](http://www.apache.org/licenses/LICENSE-2.0.html) or
later.

All comments, messages, pull requests, and other submissions received through
CDC including this GitHub page may be subject to applicable federal law, including but not limited to the Federal Records Act, and may be archived. Learn more at [http://www.cdc.gov/other/privacy.html](http://www.cdc.gov/other/privacy.html).

### Records Management Standard Notice

This repository is not a source of government records but is a copy to increase
collaboration and collaborative potential. All government records will be
published through the [CDC web site](http://www.cdc.gov).
