# Read the ledger of the rule's notices

The keys of the notices sent, each with when it left:
`reset/<id>/<JobId>/<referent>` and
`preavviso/<id>/<createdDateTime>/<referent>`. Like the report's ledger,
a file that does not read is not read as empty: read as empty, it would
send every notice of the window again. A value that is not the minute of
a send makes it unreadable too.

## Usage

``` r
rule_ledger_read(dir, collaudo = FALSE)
```

## Arguments

- dir:

  The job's state directory.

- collaudo:

  Whether to read a redirected run's ledger.

## Value

A list with `ok`, `errors` and `chiavi`, a named character vector, key
to `"%Y-%m-%d %H:%M"` in Rome.
