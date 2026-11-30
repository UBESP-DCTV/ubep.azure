# How many days back the notices of the rule look

Seven, every day (decided with the design on 2026-11-30): the window
overlaps on purpose, so a day lost (the machine off, a permission
granted late, a release late) is made up by the next run, and the ledger
of the notices
([`rule_ledger_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_ledger_read.md))
stops the second mail.

## Usage

``` r
rule_window_days()
```

## Value

Days.
