# Nowcasting and $R_t$ estimation for measles outbreaks

⚠️ This is a work in progress

## Overview

This repo contains scripts for producing nowcasts of cases and $R_t$ for measles using line list data. Below we provide detailed instructions for running these analyses 1) on example data and 2) as an external user on your own line list data.

## Repo organization

- [`measlesnowcast`](measlesnowcast/): R package specifying necessary dependencies for nowcasting workflow.
- [`scripts/`](scripts/): R scripts to run full modeling pipeline (see [Getting Started](#getting-started))
- [`input/`](input): Intended directory for case data. The folder contains the main config file specifying model parameters as well as line list data from Germany to run the example workflow.
- [`output/`](output/): By default, output results are written here with specific naming schemes required for validation scripts.
- [model_notes.md](model_notes.md): Model description

## Getting started

### Installing `measlesnowcast`

[`measlesnowcast`](measlesnowcast) is a custom package that centralizes dependencies and provides helper functions for the analysis pipeline, including wrappers around `EpiNow2`[^1] outputs to simplify downstream analysis.

1. Clone this repo (in terminal, `git clone https://github.com/CDCgov/measles-nowcasting-2026.git`) and set your working directory in R to the project root.
2. In R, install `devtools` (once): `install.packages("devtools")`.
3. Install package dependencies: in R, `devtools::install_deps("measlesnowcast", dependencies = TRUE)`.
4. Load the package from source: in R, `devtools::load_all("measlesnowcast")`.

### Running the example using historic outbreak data

The repo includes a lightweight demo reproducing the workflow using data from [an outbreak of measles in Germany in 1861](https://github.com/reconverse/outbreaks). Data from this outbreak are included in `input/` and represent the ideal file structure for running a nowcasting pipeline.

To run the example:

1. Complete steps above to install [`measlesnowcast`](measlesnowcast).
2. In R, source [`example/workflow.R`](scripts/example/workflow.R)
3. Check model output which will be saved in [`output/example_nowcast`](output/)
4. (Optional) To regenerate provisional line lists with different dates or model configuration, change [`input/example_config.yaml`](input/example_config.yaml) and then run [`scripts/example/get_linelists.R`](scripts/example/get_linelists.R). It downloads the public dataset, simulates report dates required for EpiNow2, and writes generated line lists. You can also modify final reporting sampling with the `sample_prop` argument in `prepare_example_linelists()`. Then, re-run [`scripts/example/workflow.R`](scripts/example/workflow.R) to see how nowcast performance varies.

### Running full modeling pipeline as an external user

External partners can run a similar workflow with their own line list data. This section walks through each file that needs to be modified and what changes are required. We assume a workflow where preliminary line lists are received and updated on a regular basis. Each time a new line list is received, this pipeline can be run on the updated line list to generate a new nowcast.

#### Prerequisites

1. Complete the steps above to [install measlesnowcast](#installing-measlesnowcast)
2. Install the R package, `cmdstanr` and `CmdStan`. Follow instructions [here](https://mc-stan.org/cmdstanr/articles/cmdstanr.html). Installation may take 10-20 minutes. This sampler is used as the backend for `EpiNow2` models used in the pipeline.

#### Step 1: Prepare line list data

Place line list files in [`input/`](input). We recommend a standardized naming scheme for line lists (e.g., <state abbreviation> measles LL_<date>.xlsx). Each line list should contain a primary and secondary event date for each case in line list format:

| Rash Onset Date | Event Date |
|---|---|
| 2026-01-10 | 2026-01-14 |
| 2026-01-12 | 2026-01-18 |

For these analyses, rash onset date should serve as the primary event date and public health report date (i.e., date a case is notified to public health authorities) or CDC report date (i.e., date a case is entered into a CDC database) should serve as the secondary event date. Public health report date is typically more consistent than CDC report date so should be used when possible. The variable names in the table above are included in the current scripts but can be edited to reflect users’ datasets.

*Tip for users:* If raw line list data contain different column names or date formats, we recommend writing a preprocessing script (edit [`scripts/prep_linelist.R`](scripts/prep_linelists.R)) so it reads in raw files, renames/reformats columns, and writes standardized xlsx files to input. If data requires filtering (e.g., for only confirmed cases or only certain cases associated with an outbreak) add those filters here.

#### Step 2: Update input/config.yaml

Edit the configuration file to match your data (see [`input/config.yaml`](input/config.yaml) for a description of each value and [model_details.md](model_details.md) for a description of model parameters).

At a minimum, update these fields:

```yaml
state: <state_abbreviation>
linelist_file_name: "Measles LL_"
date: "2026-03-13"
delay_dataset: "2026-03-13"
start_date: "2026-01-01"

```

Tip for users: "state" is the abbreviation for the jurisdiction used; "linelist_file_name" gives the naming convention for the line lists. "date" is the date the line list was produced, "delay_dataset" is the date of the line list used to estimate reporting delays. "start_date" is when the observation period for the outbreak began.

#### Step 3:  Update pipeline scripts

In the scripts numbered "01-06_" in the [`scripts/`](scripts/) folder, find the existing state blocks (e.g., `if(config$state== "XX") {...})` and add a block with your state abbreviation that creates and saves output for your data in the same format as currently existing blocks. If a script has no state-specific logic, it will work on output created from upstream scripts.

Tip for users: The [`01_clean_linelists.R`](scripts/01_clean_linelists.R) script creates a few csv files that are required for downstream analyses including a `clean_linelist.csv` (which must contain the columns `rash_date` and `event_date`)and `rash_onset_counts`.csv (which must contain the columns `date` and `confirm`) for downstream scripts to work.

#### Step 4: Update the report (and makefile)

The default [makefile](makefile) includes a target for rendering a [report](scripts/report_sc.Rmd). Edit this report to make it specific to your jurisdiction. All the files needed for the report to run will be created earlier in the pipeline (in scripts numbered 01-06). Rename the report and edit the makefile target to your new report name.

#### Step 5: Run the pipeline

To run all scripts in the pipeline, in the terminal (from the project root):

```bash
make
```

If users can’t run makefiles, the script [`00_run_scripts.R`](scripts/00_run_scripts.R) is an alternative. Add blocks of code for state-specific logic and then source this script to run the full pipeline.

*Tip for users:* Each script can be run independently without the makefile and this is helpful for testing and iterating scripts for the pipeline.

#### Step 6: Run on successive line lists

For each successive provisional line list, save the new line list to input, update the [`config.yaml`](input/config.yaml) as in Step 2, and rerun the pipeline as in Step 5.

*Tip for users:* Output will be written to a folder in  `output/rt_analysis_<date>_<delay_type>_<state>/`. If users rerun this `date`, `state`, and `delay_type` combination, this folder will be overwritten. Manually rename it to maintain results.

#### Optional: Re-running the pipeline across multiple line list dates

If the model parameters or pipeline scripts are updated following initial results generation, users can rerun the full pipeline across multiple line list dates. In this situation, users can re-run all nowcasts with a given naming pattern (based on reporting delay type and state) by either sourcing `scripts/rerun_all_nowcasts.R`[scripts/rerun_all_nowcasts.R] or typing `make rerun_nowcasts` into their terminal. This will re-run each nowcast with updated model code while using the same input parameters as the initial model runs.

#### Summary of files to modify

|File | What to change |
|---|---|
|Input/config.yaml| `state`, `linelist_filename`, `date`, `delay_dataset`, `start_date` (at a minimum, see `config.yaml` for additional details on each parameter)|
|scripts/00_ - 06_ | Add an `if(config$state == "XX")` block to read and process your line list data for downstream scripts|
|makefile | Either remove `report_SC.Rmd` in the makefile or edit the report for your state and ensure the makefile target points to the edited report.|

#### Troubleshooting:


|Error | Cause | Fix |
|---|---|---|
|CmdStan path has not been set yet | CmdStan not installed | Follow steps in [Prerequisites](#prerequisites) to install cmdstanr and CmdStan |
|Expected 1 dataset, found 0 | Scripts that load in line list data from input or upstream scripts in the pipeline are not being created or loaded properly in downstream scripts | Ensure data are being created in upstream scripts and loaded properly in downstream scripts within the pipeline |
| Negative delays in output | Event date is before rash onset date for some cases in the line list | Inspect raw data, and add a filter to ensure all delays from rash onset to report date are positive-valued |
| No delay data were processed | State abbreviation in config is not specified correctly for downstream scripts in pipeline | Ensure config and downstream scripts properly account for your new state-specific scripts |

### Running alternate nowcasting packages

`EpiNow2` is one option among multiple nowcasting approaches. This repo also includes an alternate workflow using [`diseasenowcasting`](https://rodrigozepeda.github.io/diseasenowcasting/). This approach requires less information about the epidemiological parameters but does not estimate $R_t$ directly. These scripts are exploratory and may require additional configuration.

To run the alternate nowcast workflow, run the main workflow first to set up the folder structure and ensure line lists are formatted, then:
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

[^1]: References to third party products, goods, or services is for informational purposes only and is not intended to be endorsement of the third party’s products, goods, or services.
