# The entry of a row stopped on the channel's side

The codes are looked at in this order, and the first that applies writes
the entry. A deactivated account asks the referent for a reply naming
the request, since the mail carries several, and IT reactivates the
account. An account changed on Entra under a row carried out does not
clear by itself either:
[`mail_round_account_changed()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_account_changed.md)
writes the entry, in `intervento` or in `in_corso` as the case asks. A
data code travelling with a transport one asks for its correction, as
[`mail_round_data_error()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_data_error.md)
writes it. An owner the event log does not name leaves the row untouched
until the next round; a round stopped because the date in Rome turned
did nothing, and the next round judges the row on its own day. Any other
transport code is a problem the channel retries by itself, and the entry
asks the referent to write to IT if it lasts a day.

## Usage

``` r
mail_round_transport(row, id, codici, nomi)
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

- codici, nomi:

  The codes of `outcome_detail`, whole and by name.

## Value

A list with `group`, `it` and `en`.
