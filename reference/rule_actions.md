# The actions of the runbook outside plan mode, whatever their outcome

The `D31-AZIONE` lines with an `id`, an `azione` and a job, in a job
that
[`rule_done()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_done.md)
does not set aside as a plan, with `tipo`, `esito` and `passo` (this one
without the spaces at its ends); a field missing, or not a single
string, is `""`.

## Usage

``` r
rule_actions(lines)
```

## Arguments

- lines:

  A data frame of `TimeGenerated` (`POSIXct`), `JobId` and `testo`, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers.

## Value

A data frame of `tempo`, `job`, `id`, `azione`, `tipo`, `esito` and
`passo`, oldest first.
