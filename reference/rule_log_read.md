# Read the lines of the rule's runbook from the log

A query in the context of the resource, the Automation account the
runbook lives in: `https://api.loganalytics.io/v1<resource>/query`, with
a token of the machine's identity for `https://api.loganalytics.io`. The
query is a KQL reading, sent in the body of a POST as the API wants it;
nothing it can say writes. The resource and the runbook come from the
machine's configuration, never from this repository, which is public.

## Usage

``` r
rule_log_read(token, resource, runbook, timespan = "P7D")
```

## Arguments

- token:

  A token of the machine's identity for the Log Analytics API.

- resource:

  The resource id, `/subscriptions/.../automationAccounts/...`.

- runbook:

  The runbook's name.

- timespan:

  The span asked for, an ISO 8601 duration or interval.

## Value

A list with `ok`, `errors` and `righe`, a data frame of `TimeGenerated`
(`POSIXct` in UTC), `JobId` and `testo`; `NULL` when the reading failed.

## Details

Whatever goes wrong is one code, `REGOLA_NON_LEGGIBILE`: a refusal (403
before the permission is granted), a network that does not answer, an
answer that is not the table asked for, or one that says it is partial.
A partial answer is not a reading: the notices it misses would wait for
tomorrow's anyway, and the month's counts would be wrong.
