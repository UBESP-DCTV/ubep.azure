# The query that reads the lines of the rule's runbook

The runbook writes one line per fact on its output stream, each starting
with `D31-`: `D31-PIANO`, `D31-DUBBIO`, `D31-ESITO` and, in the mode
that writes, `D31-AZIONE`. They reach the table `AzureDiagnostics` of
the workspace as `JobStreams` of type `Output`. The name of the runbook
comes from the machine's configuration, and is put in the query only
when it is a name Azure accepts for a runbook: anything else could leave
the string.

## Usage

``` r
rule_query(runbook)
```

## Arguments

- runbook:

  The runbook's name.

## Value

The query, or `NULL` when the name is not one.
