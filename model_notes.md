# MODEL COMPONENTS

## Delay distributions

Nowcasting models correct provisional data for reporting delays. EpiNow jointly estimates the effective reproduction number $R_t$ over time and requires defining three delay distributions:

* generation time: infection to infection
* incubation period: exposure to rash onset
* reporting delay: rash onset to public health report date or CDC report date

### Generation time

For the generation time distribution `gt`, we use a gamma distribution with the mean 11.7 days and variance 9.0 days (the average of two previously reported estimates).

See: https://pmc.ncbi.nlm.nih.gov/articles/PMC6198657/

Users can change the parameter values for the generation time in the config (`input/config.yaml`).

### Incubation period

Prodromal symptoms occur approximately 7–10 days after exposure, and the delay from exposure to rash onset is usually about 10–14 days (with a range of 7 to 21 days), see https://www.cdc.gov/han/2025/han00522.html

Since the CDC line list variable is called `rash onset date`, we lean towards the end of the exposure to prodromal symptoms delay and the beginning of the exposure to rash delay (assuming situational awareness outbreak, people may notice symptoms at the beginning of rash onset occurrence). Specifically, we use a gamma distribution with a mean of 10 and a variance of 9 days.

Users can change the parameter values for the incubation period in the config (`input/config.yaml`).

### Reporting Delay Distributions (Truncation)

This workflow allows 3 main methods to estimate the reporting delay:

1. Parametric fit to lognormal distribution using epidist
2. Non-parametric fit by calculating the frequency of reporting delays (measured from time between rash onset and report date) in the data
3. "Manual" defined delay distribution based on expert-opinion. This manual delay distribution can force more observations to occur within the period of time following rash onset and may reduce the likelihood nowcasts predict exponential growth.

Toggle between these three methods by changing the config in the input folder `reporting_delay_type` (options: "fit", "data", or "manual").

Data entry errors or changing definitions may lead to negative reporting delays for some cases. We recommend removing these values prior to fitting reporting delay distributions as EpiNow2 does not have a way of fitting negative values.

There is an additional variable in the config called `correct_index_day` which re-indexes reporting delays such that delays of 0 become delays of 1 and then all delays get reduced by 1 day. This is intended to increase proportion of cases that are reported sooner after rash onset. We don't recommend doing this unless there is clear evidence of index day misspecification (no cases reported on day 0 or day 1).


# $R_t$ ASSUMPTIONS

We use the `EpiNow2` package to estimate $R_t$ using the `epinow` function. This function uses the generation time, incubation period, and reporting delay distributions to estimate the $R_t$. It additionally allows for the specification of a prior distribution for $R_t$ and the use of a distribution for observation probability.

If there is data on the ascertainment rate, change the reporting prior and standard deviation in `input/config.yaml`. See EpiNow2 [documentation](https://epiforecasts.io/EpiNow2/articles/prior_choice_guide.html) for more detailed information on setting priors and parameters related to the $R_t$ specification.

## Daily Random Walk (SC)

We use a **daily random walk** approach for $R_t$ estimation in our pipeline. This allows $R_t$ to vary smoothly over time, capturing the temporal dynamics of transmission during the outbreak. The daily random walk specification uses a random walk with daily variation to model changes in $R_t$, which is appropriate for measles outbreaks where transmission dynamics can change rapidly. For SC, we used a prior distribution for $R_t$ with a mean of 1.5 and standard deviation of 0.75.

We recommend exploring different options and prior distributions for other outbreaks.

```r
fit_rw <- epinow(
  data,
  generation_time = epinow2_gt,
  delays = epinow2_delay,
  rt = rt_opts(
    LogNormal(
      mean = rt_prior_mean,
      sd = rt_prior_sd,
    ),
    rw = 1
  ),
  forecast = forecast_opts(horizon = 0),
  gp = NULL,
  obs = obs_opts(scale = Normal(mean = obs_mean, sd = obs_sd)),
  truncation = epinow2_trunc,
  stan = stan_opts(),
  verbose = interactive()
)
```
