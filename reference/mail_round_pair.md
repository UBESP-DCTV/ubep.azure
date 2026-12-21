# A changed pair as a cause and what to do about it

A row carried out does not change its instance, project or person. The
entry says what the row asks for now, the values it was carried out on
(the referent sets the fields back to them) and the two ways out. A
revocation with the fields not set back stays stopped when the round
says so (`revocation_stays`); without it, when the instance or the
project moved, as in today's text.

## Usage

``` r
mail_round_pair(row)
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

As
[`mail_round_data_code()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_data_code.md).
