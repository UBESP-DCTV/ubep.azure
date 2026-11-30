# The keys the rule replaced, from the lines of its runbook

The actions of
[`rule_done()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_done.md)
on `password`, each saying whether the same run also deactivated the
account, `disabilita` done on the same `id` in the same job.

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
