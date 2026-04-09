# Model Description

## Delay distributions

Nowcasting models can be used to adjust provisional data for reporting delays. EpiNow2 (Abbott et al. 2026) jointly estimates the effective reproduction number $R_t$ over time and requires defining three delay distributions:

* generation time: infection to infection
* incubation period: exposure to rash onset
* reporting delay: rash onset to public health report date or CDC report date

### Generation time

For the generation time distribution, we use a gamma distribution with a mean of 11.7 and variance of 9 days (Akhmetzhanov et al. 2018, Klinkenberg & Nishiura 2011).

Users can change the parameter values for the generation time in the config (`input/config.yaml`).

### Incubation period

The config specifies a gamma distributed incubation period with a mean of 10 and a variance of 9 days, based on CDC's measles pages, HAN, and Klinkenberg & Nishiura 2011.

Users can change the parameter values for the incubation period in the config (`input/config.yaml`).

### Reporting delay (Truncation)

This workflow allows 3 main methods to estimate the reporting delay:

1. Parametric fit to lognormal distribution using epidist
2. Non-parametric fit by calculating the frequency of reporting delays (measured from time between rash onset and report date) in the data
3. "Manual" defined delay distribution based on expert-opinion. This manual delay distribution can force more observations to occur within the period of time following rash onset and may reduce the likelihood nowcasts predict exponential growth.

Toggle between these three methods by changing the config in the input folder `reporting_delay_type` (options: "fit", "data", or "manual").

Data entry errors or changing definitions may lead to negative reporting delays for some cases. We recommend removing these values prior to fitting reporting delay distributions as EpiNow2 does not have a way of fitting negative values.

There is an additional variable in the config called `correct_index_day` which re-indexes reporting delays such that delays of 0 become delays of 1 and then all delays get reduced by 1 day. This is intended to increase proportion of cases that are reported sooner after rash onset. We don't recommend doing this unless there is clear evidence of index day misspecification (no cases reported on day 0 or day 1).


# $R_t$ Assumptions

We use the `EpiNow2` package to estimate $R_t$ using the `epinow` function. This function uses the generation time, incubation period, and reporting delay distributions to estimate $R_t$. It additionally allows for the specification of a prior distribution for $R_t$.

## Daily Random Walk

We use a **daily random walk approach** for $R_t$ estimation in our pipeline. The daily random walk specification uses a random walk with daily variation to model changes in $R_t$, which is appropriate for measles outbreaks where transmission dynamics can change rapidly. The config specifies a prior distribution for $R_t$ with a mean of 1.5 and standard deviation of 0.75.

We recommend exploring different options and prior distributions for other outbreaks. See the EpiNow2 prior choice [reference](https://epiforecasts.io/EpiNow2/articles/prior_choice_guide.html) guide for more information on setting priors and parameters related to the $R_t$ specification.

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

## Observation model

EpiNow2's observation model converts latent infection time series into expected reports by convolving them with delay distributions. Reports are modeled using a Negative Binomial likelihood by default, incorporating an overdispersion parameter to handle excess variance common in surveillance data, along with an optional scaling factor to correct for under-reporting. If there is data on the ascertainment rate, change the reporting prior and standard deviation in input/config.yaml. See EpiNow2 [documentation](https://epiforecasts.io/EpiNow2/reference/obs_opts.html) for details on the observation model function.

### References

Abbott S, Hellewell J, Sherratt K, Gostic K, Hickson J, Badr H, DeWitt M, Azam J, Lison A, Funk S (2026). EpiNow2: Estimate and Forecast Real-Time Infection Dynamics. R package version 1.8.0. https://epiforecasts.io/EpiNow2/.

Akhmetzhanov, A. R., Lee, H., Jung, S. M., Kinoshita, R., Shimizu, K., Yoshii, K., & Nishiura, H. (2018). Real time forecasting of measles using generation-dependent mathematical model in Japan, 2018. PloS Currents, 10, ecurrents-outbreaks. https://pmc.ncbi.nlm.nih.gov/articles/PMC6198657/

Centers for Disease Control and Prevention. (2025, March 7). Expanding Measles Outbreak in the United States and Guidance for the Upcoming Travel Season. CDC Health Alert Network. https://www.cdc.gov/han/php/notices/han00522.html?CDC_AA_refVal=https%3A%2F%2Fwww.cdc.gov%2Fhan%2F2025%2Fhan00522.html

Klinkenberg, D., & Nishiura, H. (2011). The correlation between infectivity and incubation period of measles, estimated from households with two cases. Journal of theoretical biology, 284(1), 52-60. https://pubmed.ncbi.nlm.nih.gov/21704640/
