# Send this round's messages, and say which rows may now be written

The order is the decision: send first, write after. A row whose message
did not leave stays as the register has it, so the next round finds it
changed again and retries – the queue is the register, and no second
state exists to keep aligned. The cost accepted in exchange is a
duplicate, never a loss.

## Usage

``` r
mail_round(
  changed,
  register,
  born,
  mailer,
  dry_run,
  redirect_to = NULL,
  copy_to = NULL,
  reply_to = NULL,
  identified = NULL,
  hosts = NULL,
  granted = character(),
  at = NULL
)
```

## Arguments

- changed:

  The rows this round would write, from
  [`round_changed()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_changed.md).

- register:

  The register as read, carrying every field the messages name; its
  `outcome` is what each entry compares with this round's one.

- born:

  The accounts created this round: lists with `record_id`, `upn`,
  `credential`, `created_at`, the moment the account was born, from
  which the welcome and the key count the first sign-in (without it the
  two leave without the date), and `shared`, the `record_id`s of the
  rows that share the creation.

- mailer:

  `function(to, cc, subject, body, attachments = NULL)` returning `ok`
  and `errors`. `attachments` is passed only with the welcome, as the
  message carries it, and is left out of every other call (a mailer that
  does not take it still serves every other message); it goes also when
  the post is redirected.

- dry_run:

  When `TRUE` nothing is sent and every row comes back writable – the
  round behaves as it did before this file existed.

- redirect_to:

  One address replacing every recipient, for a field test.

- copy_to:

  Address in copy on the mails of the round, and the one address the
  mail of the rows with no established owner goes to.

- reply_to:

  Kept for the caller's symmetry with
  [`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md);
  the mailer closure is what carries it to the transport.

- identified:

  What this round settled about each row, as a frame with `record_id`
  and the fields it settled: the identity; `composed`, the name the
  round composed, which a collision's entry names; `owner`, who the log
  says the row belongs to, where the mail of the round and the keys go
  ([`mail_referent()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_referent.md));
  `passed`, whether the change applied this round handed the row over;
  `edited_by`, who changed a held row since it was applied, as the row's
  log says; `mailbox` and `external`, where the account the row resolved
  to reads mail
  ([`directory_mailboxes()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_mailboxes.md)),
  which the access message of an internal contact goes to. `register` is
  the register as read, on purpose; this is how the mail names what the
  round has just established rather than what the referent typed.

- hosts:

  Named character vector, instance name to host, as
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  receives it from the inventory. The welcome, the access message and
  the entry of an access to relay read it, to say where the row's
  instance opens; a row whose instance it does not name gets its message
  without that address.

- granted:

  The `record_id`s of the rows whose right this round created and the
  read-back confirmed: each gets the access message, or an entry to
  relay.

- at:

  The time of the round, UTC, `"%Y-%m-%d %H:%M"`, which the mails of the
  round and of the keys name. `NULL` takes the first `outcome_at` of
  `changed` that is not empty; without one the mails leave without the
  time.

## Value

A list with `recapitate`, the rows of `changed` that may be written;
`errori`, the codes of what did not leave; `contatori`, `posta_partite`
and `posta_fallite` (rows of `changed` announced and not),
`credenziali_*` (keys), `benvenuti_*` (welcomes), `accessi_*` (accesses,
relays included) and `posta_dirottata`.

## Details

From the 0.32.0 the round sends, in this order:

1.  **One mail of the round per owner**
    ([`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md)),
    with an entry
    ([`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md))
    for each of the owner's rows in `changed` and for each access of
    theirs to relay (below), and `copy_to` in copy. The owner is
    [`mail_referent()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_referent.md),
    the `owner` `identified` carries, and two spellings of one address
    that differ only in case or surrounding space are one owner: one
    mail, to the spelling met first. The rows with no owner go in one
    mail to `copy_to` alone, nobody in copy, which says so in its
    subject and its TL;DR. The mails leave in the order of their first
    entry: the rows of `changed` in their order, then the accesses to
    relay that `changed` does not hold.

2.  **The welcome**, one per account born, to the person
    ([`mail_welcome_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_message.md)),
    nobody in copy.

3.  **One mail of the keys per owner**
    ([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md)),
    with the keys of all the accounts born in the round from the owner's
    rows, nobody in copy, not even IT. The owner is grouped as for the
    mail of the round, and the mail goes to the spelling of the owner's
    first valid birth in `born` (one with a key, a user name and a row),
    which may differ from the one the mail of the round went to. A key
    whose row has no owner goes nowhere.

4.  **The access message**, one per right granted, to the person
    ([`mail_access_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_message.md)),
    nobody in copy.

The rule per owner is the rule per row of before, one level up: the rows
of an owner may be written if and only if their mail of the round left.
A mail that did not leave holds back all its rows and only those, each
counted in `posta_fallite` and each adding the mail's `errors` to
`errori`, so the record keeps the scale of the rows. A mail that has
only accesses to relay holds back no row.

The keys, the welcomes and the accesses are the asymmetry. The account
is already born, the round does not create it twice, and the right
exists whether the message leaves or not: nothing in the next round
sends them again, so their failure is not a retry but a person's job,
and holds no row back. Each is counted apart and goes out under its own
code: `POSTA_BENVENUTO_PERSO` per welcome, `POSTA_CREDENZIALE_PERSA` per
key, `POSTA_ACCESSO_PERSA` per access. A mail of the keys that does not
leave loses every key it carries, each counted in `credenziali_perse`
with its code; a key without an owner, or a birth whose row the register
does not hold, is lost the same way (the birth without a row loses its
welcome too). The welcomes leave before the keys and the accesses after
both, so a person created and granted in the same round reads first that
the account exists, and the owner gets the keys after the people have
the welcome that names the owner.

The access message goes to `contact_email` when it is outside the
tenant's domain. An internal contact is the UPN, and the message goes
instead to the account's mailbox and its first external address
([`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md)),
in one message. A message to the two that the mail service refuses
(`TRASPORTO_POSTA_RIFIUTATA`) is tried once more to the mailbox alone,
the recipient it reached before; the two tries count as one message,
delivered or lost. Not on a transport that failed, which may have failed
after the service took the message, and not under `redirect_to`, where
the one recipient was the test address. A row whose `mailbox` and
`external` `identified` does not carry loses the message, as a row
without an address does: the round did not read where the account reads
mail.

An account that reads mail nowhere is an access to relay: no message to
the person, and an entry in the mail of the round of the row's owner (or
in the one to IT, when the row has none) that asks the reader to tell
the person, with the address of REDCap and the last day. A row that is
not among `changed` enters the mail all the same, composed from the
register as read, and is not counted in `posta_partite`. The access
counts in `accessi_recapitati` when that mail leaves, in `accessi_persi`
with `POSTA_ACCESSO_PERSA` when it does not.

A row of `changed` the register does not hold is counted in
`posta_fallite` under `POSTA_RIGA_NON_TROVATA`, and no mail names it.

A row that shares the creation of another
([`creation_shares()`](https://ubesp-dctv.github.io/ubep.azure/reference/creation_shares.md):
the same person asked for on another project in the same round) says in
its entry which request made the account, whose owner gets the key. The
rows sharing a creation are those the birth carries in `shared`; a
namesake that waits for the same name is not one of them.

With `dry_run` nothing is sent and every row comes back writable. With
`redirect_to` every message goes to that one address, with nobody in
copy and the recipients it would have had declared on top of the body
([`mail_redirect_note()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_redirect_note.md)).
