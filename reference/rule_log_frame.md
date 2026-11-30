# Turn the answer of the Log Analytics API into lines of the rule

Turn the answer of the Log Analytics API into lines of the rule

## Usage

``` r
rule_log_frame(parsed)
```

## Arguments

- parsed:

  The answer's body, as `jsonlite` reads it without simplifying.

## Value

A data frame of `TimeGenerated`, `JobId` and `testo`, or `NULL` when the
answer is not the table asked for, or says it is partial.
