# The entry of a row whose account changed on Entra

Four transport codes say that the account a row was carried out for is
not the one Entra shows now: the person matches another account
(`TRASPORTO_IDENTITA_CAMBIATA`), the username belongs to another account
(`TRASPORTO_NOME_RIASSEGNATO`), the account carries another username
(`TRASPORTO_ACCOUNT_RINOMINATO`), or a closed row revoked names another
account with the same username (`TRASPORTO_ACCOUNT_DIVERSO`). None
clears by itself, and nothing changed on the instance.

## Usage

``` r
mail_round_account_changed(row, nomi)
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

A list with `group`, `it` and `en`, or `NULL` when the row carries none
of the four codes.

## Details

Where the referent has nothing to do but leave the row alone while IT,
in copy, checks the account, the entry is `in_corso`, waits on IT
(`waits_on_it`) and says that IT is checking and the row stays stopped
until then: a changed identity on a row never closed, and another
account under the name of a closed row. The second carries a
prohibition, not to change the contact, since that could revoke a
namesake's own access, in its second sentence: a prohibition, not an
action, so the entry stays in progress. Where the referent has something
to do, the entry is `intervento` with that action: a revocation, and a
new request if the access is still needed, for a username given again; a
revocation and a new request if the new name of a renamed account stays;
on a closed row set back to active (`closed_reopened`), a revocation and
a new request if IT concludes the account is not the one of then, and IT
takes off the old login; on one whose account the round could not judge
(`reopened_undecided`), a revocation and a new request.

A revocation is a field and a value, never "leave the request alone":
when it is to be done now the line says to change no other field and to
set Requested state to revoked; when it comes only after IT's check, the
line opens with "for now, don't change the request" and the later
instruction sets Requested state to revoked. Where the revoked row keeps
the pair against the new request until IT deletes it (a closed row set
back to active with the account found, whether the round could judge it
or not, and a renamed account on a closed row), the line adds that the
new request starts once IT has deleted the old one and stays stopped
until then. Not on a username given again: there the old row keeps the
pair only when the new holder of the name is the person of then, with
the account made again by hand, and the round cannot tell that case from
a name given to somebody else, whose new request no pair stops.
