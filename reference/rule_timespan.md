# The span of time the report asks the rule's log for

One reading serves both readers: the notices, which look back
[`rule_window_days()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_window_days.md),
and the line of the mail to IT, which counts the month the report
covers, from its first day at midnight in Rome. The span starts at the
earlier of the two and ends now.

## Usage

``` r
rule_timespan(now, month)
```

## Arguments

- now:

  When the run reads.

- month:

  The month the report covers, `"AAAA-MM"`.

## Value

An ISO 8601 interval in UTC, `start/end`.
