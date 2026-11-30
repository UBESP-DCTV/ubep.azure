# Where the ledger of the rule's notices lives

One file for the whole job, beside the monthly ledgers of the report; a
redirected run keeps one of its own, as the report does.

## Usage

``` r
rule_ledger_path(dir, collaudo = FALSE)
```

## Arguments

- dir:

  The job's state directory.

- collaudo:

  Whether the ledger is a redirected run's.

## Value

A path.
