# What an entry of the mail of a round says after the request's name

Picks the case from the outcome and the codes of `outcome_detail`. An
outcome the package never writes falls on the last-resort line, which
asks for a reply and says nothing of how the row went. With `relay` the
row is an access granted in the round whatever outcome it carries (a row
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
composes from the register as read may carry an older one), and the
entry is the relay's.

## Usage

``` r
mail_round_case(row, id, url, relay, born_with)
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

- id:

  The row's `record_id`, as the entry writes it.

- url:

  The address the row's instance opens at, from
  [`mail_instance_url()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_instance_url.md),
  for the access to relay; `NULL`, `NA` or empty leaves it out.

- relay:

  `TRUE` when the account has neither a mailbox nor an external address,
  and whoever receives the mail has to tell the person.

- born_with:

  Empty when no account was born for the row in the round; the row's own
  `record_id` when its creation made the account; another row's
  `record_id` when it shares that row's creation.

## Value

A list with `group`, `it` and `en`: the first element of `it` and `en`
follows the colon of the first line, the others are whole lines.
`waits_on_it` is `TRUE` when the case is in progress on IT's action.
