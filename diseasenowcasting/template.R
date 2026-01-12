# Script to run a basic example of the diseasenowcasting package
#Install and load the diseasenowcasting package
remotes::install_github("RodrigoZepeda/diseasenowcasting",
                        dependencies = c("Imports", "Suggests"))
library(diseasenowcasting)
library(dplyr)
#Load example dataset
data(denguedat)
#Use just a subsample of the data for the example
denguedat <- denguedat |>
  filter(report_week <= as.Date("1990/08/01", format = "%Y/%m/%d"))

#Run the nowcast model stratified by gender. Refresh = 0 makes it quiet
ncast <- nowcast(
  denguedat,
  true_date = "onset_week",
  report_date = "report_week",
  strata = "gender",
  refresh = 0
)

#Plot the nowcast results
plot(ncast, datesbrakes = "1 month")
