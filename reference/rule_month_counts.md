# What the rule did in a month, for the mail to IT

The actions done in the month
([`rule_done()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_done.md)),
from its first day at midnight in Rome to the next month's, by kind:
keys replaced
([`rule_keys_replaced()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_keys_replaced.md),
the deactivated accounts included: the runbook replaces their password
first), accounts deactivated, licenses removed. The first two are also
counted on the accounts of the channel, those tied to a row of the
register
([`rule_rows_of()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_rows_of.md)).

## Usage

``` r
rule_month_counts(lines, register, directory, month)
```

## Arguments

- lines:

  A data frame of `TimeGenerated` (`POSIXct`), `JobId` and `testo`, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers.

- register:

  The register as read, or `NULL`.

- directory:

  A directory frame, or `NULL`.

- month:

  The month, `"AAAA-MM"`.

## Value

A list with `password`, `password_canale`, `disabilita`,
`disabilita_canale` and `licenze`; the counts on the channel are `NA`
without the register.
