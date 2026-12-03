# The keys the rule replaced, from the lines of its runbook

The keys of
[`rule_keys_replaced()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_keys_replaced.md),
each saying whether the same run also deactivated the account. In 0.30.0
only `password` counted, and an account the rule deactivated, which the
runbook writes as `disabilita` alone, was never a reset.

## Usage

``` r
rule_resets(lines, since = NULL)
```

## Arguments

- lines:

  A data frame of `TimeGenerated` (`POSIXct`), `JobId` and `testo`, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers.

- since:

  Only the resets from this moment on, or `NULL` for all.

## Value

A data frame of `tempo`, `job`, `id` and `disattivato`.
