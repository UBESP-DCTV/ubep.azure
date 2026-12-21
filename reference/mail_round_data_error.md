# The entry of a row stopped on what was filled in

Each data code of the row gives a cause and what to do about it, with
the field named by its label on the form
([`mail_round_data_code()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_data_code.md)).
One code: the first line says the row stopped because of the cause, and
the lines after it what to do. More codes: the causes joined in one
sentence, the actions one per line. A row whose outcome is a data error
with no data code takes the generic line of an unknown code.

## Usage

``` r
mail_round_data_error(row, id, codici, nomi)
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
