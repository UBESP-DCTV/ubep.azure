# Tell a person they now have access to a project

The second message of a creation, and the one that carries the context
the welcome leaves out on purpose: which project, on which instance,
with which role and group, until when. It carries no secret and no way
in, so it can say all of it. The key travels to the owner in the mail of
the keys
([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md)),
which says none of this.

## Usage

``` r
mail_access_message(row, url = NULL)
```

## Arguments

- row:

  One register row as a list.

- url:

  The address the row's instance opens at, from
  [`mail_instance_url()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_instance_url.md);
  `NULL`, `NA` or empty leaves the line out.

## Value

A list with `subject` and `body`.

## Details

The last day is the register's `expiration`, the day the request wrote,
and not the day REDCap stores. REDCap's expiration is the first day
without access, one day later than the last day the person has it
([`to_redcap_expiration()`](https://ubesp-dctv.github.io/ubep.azure/reference/to_redcap_expiration.md)),
and the value in `applied_as` is that stored one: printed as "last day"
it would promise a day more than the person gets.

The project is named by its number and not by its title. The title is
written by whoever builds the project, the register does not hold it,
and fetching it would add a call to REDCap to a message whose job is to
leave.

The message is in the bilingual form of
[`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md):
the subject is
`[REDCap] Hai accesso al progetto <project> su <server> // You have access to project <project> on <server>`,
which already says all that a TL;DR would, so it has none. It names the
owner as who requested the access and answers for the project; without
one it describes them ("il referente che ha chiesto il tuo accesso"), so
a missing owner costs no message. A `Gruppo:` line goes under the role
when the request has a group, the address line only when there is an
address. When the request has no last day the line says that the access
does not expire, as it always did.

A person whose account has neither a mailbox nor an external address
([`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md))
gets no message:
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
puts the access in the mail of the round of the row's owner instead, for
them to tell the person
([`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md)
with `relay`).
