# The keys the rule replaced, in every form the runbook writes them

The runbook replaces the password of whom it deactivates before it
deactivates, and writes one `D31-AZIONE` for both, with `azione`
`disabilita` (answer of update-redcap of 2026-12-03, from
`d31-regola.ps1`). A key was replaced, then, by:

## Usage

``` r
rule_keys_replaced(lines)
```

## Arguments

- lines:

  A data frame of `TimeGenerated` (`POSIXct`), `JobId` and `testo`, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers.

## Value

A data frame of `tempo`, `job`, `id` and `disattivato`, one row per job
and account, the earliest time of each, oldest first.

## Details

1.  `password` done
    ([`rule_done()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_done.md));

2.  `disabilita` done, the account deactivated too;

3.  `disabilita` with `tipo` `fatto`, an `esito` other than `fatto` and
    `passo` `disabilita, password gia' cambiata`: the password changed
    and the deactivation failed, so the account is still on.

One key per job and account, whatever the lines that say it; the account
counts as deactivated when a `disabilita` on it is done in the same job.
