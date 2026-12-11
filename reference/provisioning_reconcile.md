# Run one round of the channel

The only function that holds the register and the instances at the same
time, and the only place a write can start from. Everything it decides
is decided by the pure layer; what lives here is the order of the
questions, and the order is the design:

## Usage

``` r
provisioning_reconcile(
  register_url,
  register_token,
  hosts,
  secrets,
  graph_token,
  graph_url,
  instances = NULL,
  dry_run = TRUE,
  mailer = NULL,
  redirect_to = NULL,
  copy_to = NULL,
  reply_to = NULL,
  approvers = character(),
  channel_account = NULL,
  banchi = character(),
  at = format(Sys.time(), "%Y-%m-%d %H:%M", tz = "UTC")
)
```

## Arguments

- register_url, register_token:

  The register's host and API token.

- hosts:

  Named character vector, instance name to hostname, optionally carrying
  the path REDCap is mounted under. The register names instances
  (`edc10`); only this map knows where they are, and it is also where
  the welcome message takes the address it gives a new account.

- secrets:

  Named character vector, instance name to shared secret. An instance
  whose secret could not be read is named here with `NA` rather than
  left out, so the two failures stay distinguishable.

- graph_token, graph_url:

  The Microsoft Graph access token and endpoint the sweep of step 3 is
  made with. Both are arguments and neither has a default: this
  repository is public, and an endpoint written in is an endpoint
  published. An empty endpoint is not an error here but a sweep that
  could not start, which is what the parameters sheet says a missing
  `UBEP_GRAPH` does — every row takes a transport error instead of a
  verdict, rather than the round dying with a message nobody reads.

- instances:

  The fleet, in the order the register's `server` field carries it, for
  the dictionary comparison. `NULL` compares the other fields and
  declares the substitution.

- dry_run:

  Whether to simulate. Defaults to `TRUE`.

- mailer:

  `function(to, cc, subject, body, attachments = NULL)` returning `ok`
  and `errors`, or `NULL` for no post. `attachments`, the files of a
  message that carries any, comes with the welcome only. With no post
  the round writes what changed and sends nothing, as it did before the
  post existed, and it **creates nobody**, even when it writes: the key
  an account is born with leaves by the post and by no other road, so a
  creation without it would leave an account whose key nobody holds. The
  row waits, and the round's errors carry
  `TRASPORTO_CREAZIONE_SENZA_POSTA`. The same holds for a mailer that
  takes neither `attachments` nor `...` (a runner older than the
  package), and for a welcome whose attachments are missing or not the
  approved ones
  ([`mail_welcome_attachments_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments_check.md)):
  the welcome would fail after the account was born, and with it the
  key.

- redirect_to:

  One address replacing every recipient, for a field test.

- copy_to:

  Address in copy, on the outcome message only; and the one address the
  outcome goes to when the row has no established owner.

- reply_to:

  Kept for the caller's symmetry with
  [`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md);
  the mailer closure is what carries it to the transport.

- approvers:

  The IT accounts whose approval of a change counts on any row, as
  REDCap usernames. Read by the runner from the machine and empty by
  default, so a runner that does not pass it leaves the owner as the
  only one who approves.

- channel_account:

  The REDCap username that holds the register's token, the account the
  round writes with, or more than one while the token changes hands.
  Only their writes of `owned_by` are believed; with `NULL`, the
  default, none is, every row belongs to its creator, and the round
  writes no `owned_by`. The runner reads it from `UBEP_CANALE_UTENTE`, a
  list separated by commas, which it requires.

- banchi:

  The instances of `hosts` that are benches, which step 3b never asks.
  Empty by default, so every instance counts as a production: in doubt
  an instance is asked, as the observer watches it. The runner reads
  them from the inventory, `"banco": true`.

- at:

  When the round ran, as `YYYY-MM-DD HH:MM` in UTC. It gives the round
  its one day: the date REDCap judges expirations on, the one in Rome,
  is taken from it once
  ([`redcap_today()`](https://ubesp-dctv.github.io/ubep.azure/reference/redcap_today.md))
  and passed to the last day of each row, the choice of the rows lapsed
  and the gate on the referent's permission, as the messages read it
  from the outcome. It has to be the instant the round starts: before it
  writes to an instance and before it creates a person the round reads
  the clock again, and a day in Rome other than the one of `at` (a round
  that passes Rome's midnight, or an `at` that is not now) keeps it from
  acting, with `TRASPORTO_GIORNO_CAMBIATO` on the rows it would have
  acted on and in `errori`. A value that does not read as an instant
  stops the round.

## Value

A list with `at`, `fermato`, `schema`, `istanze`, `esiti`,
`credenziali`, `scritte` and `errori`. `scritte` counts the outcomes
REDCap took and not the identities: they are two writes into two field
families, and one counter for both would be a number nobody could read
back into either. `credenziali` carries what the accounts created this
round were born with, and it is the only road those take. `errori`
carries the codes of every write and log that failed, and
`TRASPORTO_PASSAGGIO_NON_REGISTRATO` when a passage could not be written
into the log, whether it takes two writes (the field already showed the
new owner) or one that was refused or ran out of time, and
`TRASPORTO_SIGILLO_NON_REGISTRATO` when an applied row's field already
held the seal the round writes and the channel's last seal in the log is
another, and `TRASPORTO_ENTRA_ID_NON_REGISTRATO` when an Entra account
could not be written into the log, whether it takes two writes (the
field already showed it) or one that was refused or ran out of time. A
round that finds the register sealed and none of the accounts of
`channel_account` in its log stops, `fermato`, with
`TRASPORTO_REGISTRO_CANALE_ASSENTE`
([`log_channel_absent()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_absent.md)).

## Details

1.  compare the register's dictionary and stop if the drift changes what
    a round reads;

2.  read the register;

3.  resolve **who each row is talking about**, against the tenant read
    whole, and write the verdict back; for the rows that could create an
    account, first ask the production instances which of the names they
    could be created under REDCap still knows (3b), and resolve them
    again;

4.  turn what the gate admits into the desired state, keeping the form
    errors;

5.  per instance, read the state **once** for the grantees and the
    requesters together;

6.  ask the scope gate about the instances that answered, and only
    those, and rehearse there the grant of a person still to be created;

7.  diff against the real rows somebody asked about;

8.  batch by `(server, project_id)`, never across two projects;

9.  read back what a real write did, before calling it applied;

10. **create the accounts the gate allowed and the tenant does not
    hold**;

11. write back the outcome, then the owner, then the Entra account the
    row was carried out for, then the seal, and only what changed.

**The gate's subjects are read from the log, not from the row.**
`requested_by` says who filed a request only because `@USERNAME` filled
it in, and an action tag governs the form REDCap draws rather than the
layer that writes: measured on 2026-09-02, an import writes that field
verbatim, so anyone holding the Data Import Tool could name a colleague
who manages the project and have the gate check that colleague's rights.
`owned_by` is `@READONLY` and written verbatim by an import all the
same. So between step 3 and step 4 the round asks REDCap who was
authenticated when each row was created, one call with
`logtype = "record_add"` and no window, and then who each row belongs to
now, one call with `logtype = "record"` and no window: the newest write
of `owned_by` signed by an account of `channel_account`, or the creator
when none wrote one
([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md)).
Both are asked only when a row is still standing to be judged or has
changed since it was applied, and the second only once the first has
answered.

**A row belongs to its owner, and a change somebody else had a hand in
waits for the owner's approval**, whether the round has applied the row
already or not yet. The owner is the creator until the round passes the
row on to the last referent whose change was approved and carried out.
Who made the change is read from that row's own log, whole, and without
the round's own writes, and only the writes still in the row count; the
rule is
[`change_needs_approval()`](https://ubesp-dctv.github.io/ubep.azure/reference/change_needs_approval.md).
The log is asked once per row that needs it: a row whose seal moved, and
a row not applied yet that the round could act on. Two exceptions, both
decided on 2026-10-15. A revocation and nothing else, made by somebody
who manages the project, does not wait: it is judged at the gate, step
6, because the rights come from the instance. And the IT accounts in
`approvers` approve as the owner does.

**The seal, like the owner, comes from the channel's log** when
`channel_account` is configured (decided on 2026-10-17). Whether a row
moved is the row's seal against the last `applied_seal` the channel
wrote in the row's current life, read from the owners' log
([`log_channel_seal()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_seal.md)),
and not against the field: an import writes the field as any other, and
a referent who changed a row and imported the seal of the changed row
would have it carried out on the owner's rights. A row the channel never
sealed is one never carried out, whatever the field holds. The field
gets the channel's seal back on the row's next execution; a held row
keeps the field as it is, since a seal the channel rewrote there would
read in the log as one more execution. Without the account, or when the
owners' log cannot be read, the field is compared as before; in the
second case no row has an owner, and none is carried out.

**The gate judges whoever wrote what the round carries out**: every
author of the change, and the owner when nobody changed the row. Each of
them must have been able to do it by hand. Whoever approved is not
asked, because approving is not writing and adds no power to the change:
an approved change by a referent who does not manage the project stops
at the gate, and an owner who lost the rights can still let a manager's
change through. The gate asks on every round, so an owner who no longer
manages the project stops the row even when nobody touched it.

Without `channel_account` no write of `owned_by` is believed: every row
belongs to its creator and none passes, which is the safe answer for a
caller that does not configure it. Nor does the round write `owned_by`
then: it would write the creator over a passage a configured round
decided, and the next configured round would read that write as the
channel's newest. Recognizing the channel by what it writes instead
would hand a colleague's new row to a referent who imports `owned_by` on
it before the round has written there.

A row the log cannot name is **held and not refused**, which is the same
distinction step 6 already makes between a permission that does not
grant and one that could not be read. "I could not establish who filed
this" is our failure and not the referent's, and the code that carries
it is a `TRASPORTO_` one so the row comes back next round and the mail
comes to us. The same holds for a changed row whose own log could not be
read, or whose owner the log does not establish, and for a change with
an author the log does not name, approved or not: it takes
`TRASPORTO_AUTORE_NON_LEGGIBILE` and not `held`, because a held message
asks for an approval that nobody could give, from an owner nobody could
name, and the gate would have nobody whose rights to ask.

**A row the channel has carried out does not change its pair**, decided
on 2026-11-09: the instance, the project and the person it was carried
out for: the row as read when its seal did not move, and otherwise the
version the owners' log rebuilds and the channel's last seal verifies
([`log_executed_row()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_row.md),
decided on 2026-11-12), or, where none does, the log read as the 0.25.0
read it
([`log_executed_unverified()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_unverified.md)).
With the version verified, the person is rewritten when the register's
differs from the one carried out. Whoever wrote the change, the owner
included, approved or not, the row stops before the plan
([`pair_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/pair_change.md)):
nothing is written on the instance, nobody is created on Entra, the row
keeps its seal and its owner. `DATO_COPPIA_CAMBIATA` when the referent
moved it, the instance, the project, or the person written so that the
round would serve somebody else; `TRASPORTO_IDENTITA_CAMBIATA` when the
round would serve another account, or create one, and nobody wrote the
person in the row: the account changed on Entra, and it is for IT. Both
come before a held change, since no approval lets them through, and
before the identity's own codes. A row never carried out changes as
before. On a row stopped on either code, on a sealed row whose pair the
round could not judge, and on a sealed row whose resolution names nobody
(a collision nobody answered, `ambiguous`, no verdict; RR1 of the review
of the 0.26.0), the identity door writes neither *Username (UPN)* nor
*Identity resolution* (decided on 2026-11-12): the register keeps the
name carried out, and the channel does not move the seal itself. A
revoked row whose version carried out is certain, on the instance and
the project carried out, revokes the username carried out whatever the
resolution says now
([`revocation_exits()`](https://ubesp-dctv.github.io/ubep.azure/reference/revocation_exits.md),
decided on 2026-11-12): the way out of the register for an account
renamed on Entra.

**The account carried out is its identifier on Entra too**, decided on
2026-11-12 (item 11 of the 0.27.0). The round writes `applied_entra_id`
at a row's first execution, the `id` of the account of the sweep that
holds the name served, through a door of its own, after the owner and
before the seal; it believes the value from the channel's writes in the
owners' log only
([`log_channel_entra_id()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_entra_id.md)).
On every round, on a sealed row whose version carried out is certain and
that does not leave by the item 12, the identifier is checked against
the sweep
([`entra_account_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_account_change.md)):
the name carried out held by another account,
`TRASPORTO_NOME_RIASSEGNATO` (not on a revoked row); nobody holding it
and the account under another name, `TRASPORTO_ACCOUNT_RINOMINATO`. Both
come after `DATO_COPPIA_CAMBIATA` and before
`TRASPORTO_IDENTITA_CAMBIATA`, and stop the row as the rule of the pair
does. A sealed row with no identifier gets it from the sweep, if the
account that holds the name was born before the first seal of the newest
run of executions of that name, across a closure on a person gone from
Entra
([`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md));
born after, `TRASPORTO_NOME_RIASSEGNATO` on a row not revoked. The
identifier only adds stops.

**A closed row is judged on the last name granted** (item 14 of the
limits, 0.29.0). A revocation closed on a person gone from Entra is
sealed under the empty name. Set back to active, such a row is judged on
the newest name the channel granted on it
([`log_granted_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_granted_names.md)),
for the check of the account, the rule of the pair, the claims of the
duplicates and the message, also when the log does not verify the
version of the closure: with `applied_entra_id`, the check; without it,
the guard of the fill, which writes the identifier of an account born
before the first execution of the name in the same round. Where the
guard cannot decide, where the log verifies no name granted on a row
carried out more than once, or does not say who wrote the identifier,
the row stops on `TRASPORTO_IDENTITA_CAMBIATA`, for IT, with a paragraph
of its own in the message. Left revoked with the person rewritten, the
rule of the pair reads the name granted too, and the row stops on
`DATO_COPPIA_CAMBIATA` instead of revoking the person written, whom it
never served. Since the 0.31.0 (C2 of the review of the 0.30.2), a
person written that resolves to the name granted, held now by an account
with another identifier than `applied_entra_id`, stops the row on
`TRASPORTO_ACCOUNT_DIVERSO`, for IT, instead of revoking that account's
name
([`closed_account_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/closed_account_change.md)).

**The oldest row of a pair keeps it whether the round serves it or
not.** A row the round stops (held, blind, on its identity, on a pair
that moved) still holds its pair, the one carried out when it is known,
and a younger row on that pair takes `DATO_COPPIA_DUPLICATA` as it would
beside an older row the round serves. Otherwise the younger one was
carried out on its own authority while the older waited, and the access
followed whichever of the two stood. A revocation closed on a person the
tenant no longer holds holds no pair.

**Step 3 is a step of this round and not a job of its own** — decision 2
of the design — and the reason is latency: resolving and acting have the
same cadence and the second consumes the first, so a resolver on a timer
of its own would make every new row wait one more cycle to be looked at.
It follows that the gate has no window at all: it asks after the verdict
it has just computed, never after the one the register carries, and
writing `identity` back is the minutes of the verdict rather than the
input to the next step.

**A name REDCap still knows counts as taken**, decided on 2026-11-10 and
2026-11-12 (item 4 (b') of the 0.26.0). Whoever were created under a
name a production instance remembers, as an account or as rights on a
project, would find there the projects of the old login. So step 3b
asks, once per production instance and round, about every name a row
could be created under
([`upn_window()`](https://ubesp-dctv.github.io/ubep.azure/reference/upn_window.md),
[`round_known_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_known_names.md)),
and resolves those rows again: a composed name free on Entra and known
to REDCap is a `collision`, and a proposal skips the names REDCap knows.
Asked only when a row could create: verdict `absent` or `collision`, not
revoked, and `applied_seal` empty. The benches, `banchi`, are never
asked. A production instance not read stops every such row on
`TRASPORTO_NOME_NON_VERIFICATO`, with the reason in the round's errors,
and the row keeps in the register the name and the verdict it holds: a
proposal rewritten without that instance would stand above an answer
already given, and
[`log_answer_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_answer_stands.md)
would drop it. And step 10 creates a name only for a row it asked about
and found unknown in this pass, so a row whose `applied_seal` an import
filled, which is not asked, creates nobody. Asked in a simulation too,
and with the post off: a reading, and the verdict the real round would
give.

**Step 10 is last because it needs step 6's answer**, and that is the
whole shape of it. A row whose verdict is `absent` is not a pair — there
is nobody to grant a right to — so it never enters the desired state;
but it does travel as far as the scope question, because whoever could
not have granted that project by hand must not be able to make the
person to grant it to either. An instance that did not answer has
neither allowed nor refused, and the row waits, under the instance's
transport code as a pair on that instance does.

**A collision the referent answered is a person to create too**, decided
on 2026-10-27. The answer is the proposal pasted into
`distinct_username`
([`collision_answered()`](https://ubesp-dctv.github.io/ubep.azure/reference/collision_answered.md)),
and it stands only when written after the round wrote that proposal
([`log_answer_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_answer_stands.md)).
From there the row goes the way of an `absent` one, under the proposal
instead of the composed name: withdrawn when revoked, read in its log as
a row waiting to be created, held when somebody other than its owner
wrote the answer, judged at the gate on the rights of whoever wrote it,
rehearsed on the instance, created with the post on and outside a
simulation, one creation per name. An answer that does not stand leaves
the row stopped on its collision. The field is never the name created,
and no other verdict reads it.

**The person is validated as the pair they will become, before being
made.** Step 4 hands the row to
[`register_to_desired()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_to_desired.md)
under the name the round would create, for the same data errors and the
same rule on repeated pairs a resolved row meets, and keeps only the
errors. And once the scope gate has let the row through, the instance
rehearses the grant as a dry run, which is the only way to learn whether
the role and the group exist in the project. A row that fails either
takes its own code and nobody is born; otherwise the account, its
welcome and its key would precede a refusal that arrives one round later
and that no new round can take back.

**The row it creates stays `absent` for this pass** and becomes
`created` at the next one, which is decision 4 working as written rather
than a delay being tolerated: `created` is the row whose previous
verdict was `absent` and that now matches, and that memory lives in the
register. An answered collision stays `collision` the same way, and
becomes `created` when the account it finds is the one its answer named.
A round that wrote `created` on the strength of having just made the
account would be keeping a second source of truth beside the sweep,
which is the thing decision 4 of the channel's design forbids.

**One creation per name in a round**,
[`creation_shares()`](https://ubesp-dctv.github.io/ubep.azure/reference/creation_shares.md):
the oldest row that waits for a name makes it. Another row of the same
person shares that account, its key and its welcome, and becomes
`created` with it; a row of somebody with the same name waits, and next
round meets a namesake.

Idempotent by construction: a round interrupted between applying and
writing the outcome leaves the row as still to do, and the next round
applies it again. That is harmless because the diff finds it already
conforming and classifies it `noop` — and it is the reason the job can
be killed at any moment without repair.

A `project_id` the register accepted but that is not a number is named
here with `DATO_PROGETTO_INESISTENTE` right after the pure layer runs,
and before the scope gate ever sees the row.
[`validate_request()`](https://ubesp-dctv.github.io/ubep.azure/reference/validate_request.md)
catches the ones that will not coerce; this catches the ones that coerce
to something else, since `as.integer("9003.7")` is `9003L` and not `NA`,
while
[`scope_pairs()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_pairs.md)
admits the row on `requested_by` alone. Left to the gate it would come
back as a scope refusal, "you may not ask for that project", when the
truth is "that is not a project number" — a data error the referent can
act on, not a permission they are sent to go ask for when they already
hold it.
