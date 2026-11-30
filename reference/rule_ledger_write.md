# Write the ledger of the rule's notices whole

The keys older than
[`rule_ledger_days()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_ledger_days.md)
are pruned on the way.

## Usage

``` r
rule_ledger_write(dir, chiavi, collaudo = FALSE, now = Sys.time())
```

## Arguments

- dir:

  The job's state directory.

- chiavi:

  A named character vector, key to `"%Y-%m-%d %H:%M"`.

- collaudo:

  Whether to read a redirected run's ledger.

- now:

  When the run reads; the pruning counts from here.

## Value

A list with `ok`, `errors` and `chiavi`, as written.
