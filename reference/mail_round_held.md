# The entry of a row held for the owner's approval

Who changed the row, the seal to paste if the change is right, and what
to do if it is not. The validity of the seal and the check on Full
Access are in the work instruction, not here. `seal_now` is the seal
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
computes on the row; without it the referent is sent to IT for one,
rather than given an empty value to paste. A row closed and set back to
active is held the same way: today's text says nothing else for it.

## Usage

``` r
mail_round_held(row)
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

## Value

A list with `group`, `it` and `en`.
