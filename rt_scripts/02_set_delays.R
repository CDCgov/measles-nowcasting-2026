library(EpiNow2)
library(tidyverse)

# generation interval
mode <- 11.7
shape <- 9
rate <- (shape - 1) / mode
days <- 0:29

gt <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(gt, file.path("output", "generation_interval.rds"))

png(file.path("output", "generation_interval.png"), width = 800, height = 600)
plot(gt)
dev.off()

# incubation period
mode <- 10.0
shape <- 9
rate <- (shape - 1) / mode
days <- 0:29

incubation_period <- EpiNow2::Gamma(shape = shape, rate = rate, max = 30)
write_rds(incubation_period, file.path("output", "incubation_period.rds"))

png(file.path("output", "incubation_period.png"), width = 800, height = 600)
plot(incubation_period)
dev.off()
