# The mail with the sign-in keys of the accounts born in a round

One mail to an owner with the keys of all the accounts their requests
brought to life in the round, in place of one mail per person. It
carries no server, project, role or request number, and nobody is in
copy: a mail with ways in must not also hold what makes them spendable.
The date is not that context: it says until when a key is any use.

## Usage

``` r
mail_keys_message(keys, at = NULL)
```

## Arguments

- keys:

  A data frame with one row per person and the columns `first_name`,
  `last_name`, `upn`, `credential` and `deadline`, the last one a
  character `"YYYY-MM-DD"`, or `""` (or `NA`) when it is not known; a
  value that is not a real day in that form counts as not known. Other
  columns are ignored and never reach the mail.

- at:

  The time of the round, UTC, `"%Y-%m-%d %H:%M"`; `NULL`, `NA` or
  unparseable leaves the round clause out.

## Value

A list with `subject` and `body`.

## Details

The people are sorted by last name and first name, whatever the case,
and namesakes by username. A person with neither name is named by the
username. Up to three, the mail holds a ready text already compiled for
each of them, under a line with their name and username. From four on it
holds the ready text once, with `<<NOME>>` and `<<CHIAVE>>` (in English
`<<NAME>>` and `<<KEY>>`) where the referent puts what the list at the
end says, and that list: name, username, key and, when known, the date
by which to sign in. The ready text is
[`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md),
which the owner copies into a new mail.

Where the person has to be named the sentences use the singular for one
person ("la sua chiave", "alla persona"). The date in the sentences, and
in the ready text of the placeholder form, is the nearest one; the
compiled texts and the list carry each person's own. Without any date
the sentences lose the clause with it and the list loses the column. The
round clause ("nel giro del ... alle ...") is read in Italian time with
[`mail_round_moment()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_moment.md),
and is left out when `at` is not known.
