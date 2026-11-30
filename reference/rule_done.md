# The actions the rule carried out, from the lines of its runbook

What counts as done, decided with the design on 2026-11-30:

## Usage

``` r
rule_done(lines)
```

## Arguments

- lines:

  A data frame of `TimeGenerated` (`POSIXct`), `JobId` and `testo`, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers.

## Value

A data frame of `tempo`, `job`, `id` and `azione`, one row per action,
the earliest time of each, oldest first.

## Details

1.  a line that starts with `D31-AZIONE ` and whose rest is valid JSON;

2.  `tipo` `fatto` and `esito` `fatto`;

3.  a job that has no `D31-ESITO` with `modo` `piano`. A job with no
    `D31-ESITO` counts: a run cut short after the action carried it out.
    A job with a `D31-ESITO` that does not read does not count: nobody
    can say it did not run in plan mode, and a notice saying a key no
    longer works when it still does is the error to avoid.

Everything else is set aside: `D31-PIANO`, `D31-DUBBIO`, an
`intenzione`, an `esito` other than `fatto`, a JSON that does not read,
a line without a job. The same action read twice, in one answer or in
two readings, is one.
