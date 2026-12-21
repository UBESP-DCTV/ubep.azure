# The mail of a round, for one owner or for the rows with none

Assembles the entries of
[`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md)
in one mail: what needs the referent's action first, then what is in
progress, then what is done, each group a section with a title and the
number of its entries. Within a group the entries are sorted by server,
project (as a number, so 57 comes before 812), last name and first name,
whatever the case. The entries of the first group span several lines and
are separated by a blank line; the others are one line each and are not.

## Usage

``` r
mail_round_message(lines, at = NULL, owner = TRUE, keys = 0L)
```

## Arguments

- lines:

  A list of results of
  [`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md):
  the requests of one owner, or the ones with no owner.

- at:

  The time of the round, UTC, `"%Y-%m-%d %H:%M"`. The mail reads it in
  Italian time; `NULL`, `NA` or unparseable leaves the round clause out.

- owner:

  `FALSE` for the mail to IT of the rows with no owner.

- keys:

  How many keys reach this owner in the mail of the keys.

## Value

A list with `subject` and `body`.

## Details

The subject follows the highest group present: action needed, then in
progress, then done. The TL;DR says how many requests the round brought
and how many ask for an action; when some entries wait on IT
(`waits_on_it`) it says how many, in a line of its own right after that
one (the subject does not change); and with `keys` it says that the keys
of the new accounts come in a separate mail. The mail to IT for the rows
with no owner opens its TL;DR with that fact, has `Senza proprietario,`
in its subject, and carries neither the keys line nor the line for
questions. The subtitle of the in-progress section says that nothing is
asked of the reader: the channel or IT takes care of it.
