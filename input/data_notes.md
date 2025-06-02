# Linelist data:

Prior to May 6th, we did not have an individual-level report date. For 60-80% of entries we had `Rash Onset Date` which was used for calculating case counts by date. We excluded those missing this date, due to issues with `Epi Proxy Date`, the other date available.  We attempted to infer changes in reported case counts between surveillance data snapshots, however these were updated with uneven intervals between reports.

From 2025-05-06, we are receiving additional useful dates from the Measles Epi TF. This includes `Date of Report to Public Health` and `Date of Entry to CDC DB`. This means we can look at the delays between rash onset and report entry date at an individual level for the first time. Note that rash onset is not available for all entries.

# Epidist

We use the Epidist package, designed for fitting delay distributions from epidemiological surveillance datasets. There are different models available to account for right-truncation. Here we use the 'marginal' model.

# Generation time

For the generation time distribution `gt`, we use a gamma distribution with the mean 11.7 days and variance 9.0 day (the average of two previously reported estimates).

See: https://pmc.ncbi.nlm.nih.gov/articles/PMC6198657/

# Incubation period

CDC: prodromal symptoms occur usually about 7–10 days, and from exposure to rash onset is usually about 10–14 days (with a range of 7 to 21 days), see https://www.cdc.gov/han/2025/han00522.html

Since the linelists variable is called `rash onset date`, we lean towards the end of exposure to prodromal symptoms delay and the beginning of the exposure to rash delay (assuming situational awareness outbreak, people may notice symptoms at the beginning of rash onset occurance).
