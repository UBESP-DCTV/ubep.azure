# What an executed row says, before the hand-over

What an executed row says, before the hand-over

## Usage

``` r
mail_round_applied_case(row, url, relay)
```

## Arguments

- row:

  One register row as a list, as
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  composes it: the register as read, the fields of `identified`, those
  of `changed` and `seal_now`; plus `outcome_before`, the row's outcome
  in the register read at the start of the round, empty or `NA` when
  there was none. A row with no `outcome_before` at all counts as worked
  before. `identity_before` is the row's identity in the same register
  read: `"created"` there means the channel made the account in an
  earlier round, and a row with none counts as created.

- url:

  The address the row's instance opens at, from
  [`mail_instance_url()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_instance_url.md),
  for the access to relay; `NULL`, `NA` or empty leaves it out.

- relay:

  `TRUE` when the account has neither a mailbox nor an external address,
  and whoever receives the mail has to tell the person.

## Value

A list with `group`, `it` and `en`.
