# Tell a person an account now exists for them, and what stands in the way

It carries no way in, and that is the decision rather than an omission:
`contact_email` is chosen by whoever fills the form and verified by
nobody, so a secret sent there would let anyone who can file a request
have an account born in the tenant and its key delivered to an address
of their own choosing. The referent who asked for the account hands it
over instead; this message says so, and names them as
[`mail_referent()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_referent.md)
does: the owner the log settled, who receives the key, and not
`requested_by`.

## Usage

``` r
mail_welcome_message(row, upn, url = NULL, deadline = NULL)
```

## Arguments

- row:

  One register row as a list.

- upn:

  The account's user principal name, as created.

- url:

  The address the row's instance opens at, from
  [`mail_instance_url()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_instance_url.md);
  `NULL`, `NA` or empty leaves it out.

- deadline:

  The date of the first sign-in, from
  [`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md);
  `NULL`, `NA` or empty leaves the lines out.

## Value

A list with `subject`, `body` and `attachments`: the two files of the
work instruction on the first sign-in, as
[`mail_welcome_attachments()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments.md)
fixes them (`path`, `name`, `type`).

## Details

It does name the instance, as the address REDCap opens at, and that is
the same decision read from the other side. A message without a secret
can carry the context, and of the two messages a creation sends this is
the one that can: the message with the key carries none of it, because
context is what makes a key spendable. It also says that another message
will come when access to the project is ready, normally within four
hours, which is the cadence of the round. Without an address the message
still leaves, without that line and the address: a missing address is no
reason to lose it. It closes by sending the person to the referent first
and to IT second, with
[`mail_first_contact()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_contact.md).

Between the key and the steps of the first sign-in it gives the date the
first sign-in has to happen by: the key is valid for at least 60 days
from the creation of the account, and the date is
[`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md).
Two lines say what happens after it, and to whom to write, in the order
the closing sentence already gives: the key stops working, and an
account nobody signed in to is deactivated, never deleted. No other date
and no other way: one date, one thing to do.

It lists the three things the first sign-in asks. The e-mail address of
the person's own that Entra asks for after Authenticator, to recover the
password, is said in the first item, with the second factor (decided on
2026-11-25): the items stay three, as in the work instruction on the
first sign-in.

After the items, in a sentence of their own and in each language, it
says that the work instruction on the first sign-in (UBEP-WI_004b) is
attached, in Italian and in English (0.31.0): the files are
`attachments` of the result, and the sentence is not one of the steps.
An attachment does not expire and asks for no sign-in, which a link to
the shared drive does not offer a person who has no account yet.
