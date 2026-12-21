# The entry of an executed row

A revocation says the access was removed. A row whose last day passed
with the person gone from the project says so, and so does one whose
person is still on the project but whom REDCap no longer lets in: the
text of today asks nothing of the referent in either case, so both are
done. A grant says it was granted; when the round found the account
already there on a row never worked before, it adds that no key comes.
Only then: the round after a creation says `existing` of the account the
channel made, and the row worked before (a creation, a transport error)
may have had its key already. With the strict rule the sentence is
missing in some true case, and never appears in a false one. The same
for an account the register already had as created: a birth round whose
round mail failed left no outcome behind, but the key went out. A row
with no `outcome_before` or no `identity_before` at all is taken as
worked, so that a caller that does not pass them cannot make the line
say something false.

## Usage

``` r
mail_round_applied(row, url, relay)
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

## Details

An access the person cannot be told by mail goes to `intervento`, with
the address of REDCap and the last day, which the referent passes on.
The last day is the register's `expiration`, written as the access
message writes it. This case comes before every other: the round granted
the access and counts it as delivered through this entry, so the entry
says it even when the read-back already shows the last day past.

A change that handed the row over (`passed`) adds, to whatever happened,
that the request is the reader's now and that other referents' changes
wait for the reader's approval: the mail is where the new owner learns
it.
