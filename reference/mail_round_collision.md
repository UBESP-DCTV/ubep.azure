# A collision as a cause and what to do about it

The name taken is the one the round composed (`composed`); the proposal
is the one the code carries, or the row's username when the code carries
none. A name Entra no longer holds and REDCap remembers
(`known_to_redcap`) has nobody to look up in the directory, so the entry
asks only for the proposal, and keeps one warning: the person who had
that name does not find the old login's projects under the new one. With
no proposal at all IT gives the name, rather than an empty value to
paste. A row the channel has already carried out takes no such answer: a
name pasted there creates nothing, and the referent is sent to IT.

## Usage

``` r
mail_round_collision(row, id, codice, solo = TRUE)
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

- solo:

  `TRUE` when the code is the row's only data code, so that the lines of
  what to do come right after its cause; with `FALSE` the lines of a
  collision name the username they are about.

## Value

As
[`mail_round_data_code()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_data_code.md).

## Details

The line that asks to look the name up in the directory says "Cercalo"
("Look it up") when the collision is the row's one cause, right above
it; among more causes it names the username again.
