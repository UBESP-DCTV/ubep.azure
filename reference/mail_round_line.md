# One request as an entry of the mail of a round

From the 0.32.0 the channel sends each owner one mail per round, with
one entry per request, instead of one outcome mail per request. This
function writes the entry of one request, in Italian and in English, and
says in which of the three groups of the mail it goes: what needs the
referent's action, what the channel or IT carries on by itself, what is
done. The rule that assigns a case to a group is the design's: an action
asked of the referent puts the row in `intervento`, an action of the
channel or of IT in `in_corso`, a finished one in `fatto`.

## Usage

``` r
mail_round_line(row, url = NULL, relay = FALSE, born_with = "")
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

- born_with:

  Empty when no account was born for the row in the round; the row's own
  `record_id` when its creation made the account; another row's
  `record_id` when it shares that row's creation.

## Value

A list with `group` (`"intervento"`, `"in_corso"` or `"fatto"`), `it`
and `en` (the lines of the entry), `waits_on_it` and `order`, a list
with `server`, `project_id` (an integer, `NA` when not one), `last_name`
and `first_name`, the key the entries are sorted by within a group.
`waits_on_it` is a single logical, `FALSE` unless the entry is in
progress and its action is IT's: an account changed on Entra that IT is
checking. The mail of the round counts them in its TL;DR.

## Details

The first line names the request, the person, the instance, the project
and the role, and says what happened. In `intervento` the lines after it
say what to do, indented by two spaces, with the value to paste, if any,
on a line of its own indented by six spaces between two blank lines: the
layout of the approved drafts. No code of the register, no raw outcome
word and no `field=value` reaches the text: they stay in the register
and in the work instruction. A part of the first line the row leaves
empty is left out, with its comma, rather than written as a gap.

Every outcome the package writes has its own entry. An outcome it never
writes falls on a last-resort line that asks the referent to reply
naming the request, in `intervento`, and does not say the row stopped:
the line cannot know.
