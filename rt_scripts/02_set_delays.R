library(EpiNow2)
library(tidyverse)
library(yaml)

config <- read_yaml(file.path("input", "config.yaml"))

# generation interval
mode <- config$gt_mode
shape <- config$gt_shape
rate <- (shape - 1) / mode
days <- config$gt_days[1]:config$gt_days[2]

gt <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(gt, file.path("output", "generation_interval.rds"))

png(file.path("output", "generation_interval.png"), width = 800, height = 600)
plot(gt)
dev.off()

# incubation period
mode <- config$inc_mode
shape <- config$inc_shape
rate <- (shape - 1) / mode
days <- config$inc_days[1]:config$inc_days[2]

incubation_period <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(incubation_period, file.path("output", "incubation_period.rds"))

png(file.path("output", "incubation_period.png"), width = 800, height = 600)
plot(incubation_period)
dev.off()
