# The time of a round, in the date and the hour a person in Rome reads

The round clause of the mails of a round
([`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md),
[`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md))
is written from this, so the two say the same moment the same way.

## Usage

``` r
mail_round_moment(at)
```

## Arguments

- at:

  The time of the round, UTC, `"%Y-%m-%d %H:%M"`.

## Value

`NULL` when `at` is `NULL`, `NA`, not one string or unparseable (a wrong
hour is worse than a missing one, as in
[`mail_local_time()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_local_time.md));
otherwise a named character vector with `date` (`YYYY-MM-DD`) and `time`
(`HH:MM`), in Italian time.
