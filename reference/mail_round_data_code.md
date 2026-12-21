# One data code as a cause and what to do about it

The meaning of each code and the field it points at are those of the
work instruction (WI_004a, "I codici di Outcome detail"); the field is
named by its label on the form. A code the package does not know gives a
generic cause, without the code, and sends the referent to the fields
and, failing that, to IT. A contact that does not identify the person on
a row closed and revoked is the one case whose answer is not a
correction: changing the contact could revoke a namesake's own access,
so the line says not to and sends the referent to IT.

## Usage

``` r
mail_round_data_code(row, id, codice, nome, solo = TRUE)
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

- codice:

  The code as `outcome_detail` carries it.

- nome:

  The code's name, without what follows a colon.

- solo:

  `TRUE` when the code is the row's only data code, so that the lines of
  what to do come right after its cause; with `FALSE` the lines of a
  collision name the username they are about.

## Value

A list with `cause_it`, `cause_en` (a clause, no final stop) and
`do_it`, `do_en` (whole lines).
