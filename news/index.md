# Changelog

## ubep.azure 0.32.1

The welcome carries the first access instructions at version 01.01,
which quote the subjects of the 0.32.0; and the minor points left by the
review of the 0.32.0: one sentence of the monthly report, one line of
the mail of the round, the order and the dates of the mail of the keys,
and the documentation of the mails.

- **The welcome attaches UBEP-WI_004b 01.01** (“Istruzioni primo accesso
  REDCap (UBEP-WI_004b 01.01).pdf” and “REDCap first access instructions
  (UBEP-WI_004b 01.01).pdf”), in place of the 01.00. The new version
  quotes the subjects of the welcome and of the access mail as they are
  since the 0.32.0 (“\[REDCap\] Il tuo account UBEP // Your UBEP
  account: …” and “\[REDCap\] Hai accesso al progetto … // You have
  access to project …”), and the attachments by their new names.
  [`mail_welcome_attachments()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments.md)
  fixes the new files and their SHA-256; as before, a round does not
  start if the installed files are not those.

- **The monthly report sends to the keys e-mail.** For a person whose
  date of the first sign-in has passed, the report says to reply to the
  mail of the keys for a new key, without quoting the keys (“rispondi
  alla mail delle chiavi, senza le chiavi” // “reply to the keys e-mail,
  without the keys”), the mail the key comes in since the 0.32.0, and no
  longer to “the mail of the key”.

- **A collision among more causes names the username to look up.** In
  the mail of the round, a request stopped on a username taken and on
  another field says “Cerca in rubrica il nome utente …” // “Look up the
  username … in the directory” instead of “Cercalo in rubrica” // “Look
  it up in the directory”, whose pronoun had nothing right above it.
  With the collision as the only cause the line is as before.

- **The mail of the keys sorts namesakes by username** and takes as the
  nearest date only a real day written `YYYY-MM-DD`: a date in another
  form counts as not known instead of being compared as text.

- **Lost keys are counted in one place** in
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md);
  the counters and the codes are the same.
  [`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md)
  stops with the number of a TL;DR entry that lacks `it` or `en`,
  instead of “subscript out of bounds”.

- **Documentation.** The help pages of the mails describe what the code
  does, without referring to drafts or to the text of earlier versions;
  the greeting of
  [`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md)
  no longer renders as HTML tags;
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  says which spelling of the owner’s address the mail of the keys goes
  to. The article on the maintenance of the channel calls the mail of
  the keys by its name.

## ubep.azure 0.32.0

Fewer and shorter mails for the owner of a request: one mail per round
with all the requests, one mail with all the keys, and no more codes or
raw words in the text.

- **One mail per round and per owner**
  ([`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md),
  [`mail_round_line()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_line.md)),
  in place of one outcome mail per request. It lists all the requests of
  the owner that changed in the round, in three groups: “Serve un tuo
  intervento” (what the owner has to do, with the value to paste when
  there is one), “In corso” (nothing to do now) and “Fatto”. The subject
  takes one of three forms, from the groups: “\[REDCap\] Serve un tuo
  intervento: 2 richieste su 91 // Action needed: 2 requests of 91”,
  “\[REDCap\] In corso: …” and “\[REDCap\] Fatto: …”. IT stays in copy.
  The rows without an owner go in one mail to IT alone, with “Senza
  proprietario,” at the start of the subject. Two spellings of one
  address, differing only in case or surrounding space, make one owner.
  The rows of an owner are written to the register if and only if their
  mail left; a mail that did not leave holds back all its rows and only
  those, each counted in `posta_fallite`.
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  takes `at` (`NULL` by default), the time of the round, passed by
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md):
  the TL;DR and the mail of the keys show it also when no row changed.
  The TL;DR adds a line when some request waits for a check by IT (“1
  richiesta aspetta un controllo di IT.”), and the subtitle of “In
  corso” says that nothing is asked of the reader: “Non serve fare
  niente da parte tua: ci pensano il canale o IT.” The lines that ask
  for a revocation name the field and its value (set Requested state to
  revoked), and those whose old row keeps the pair against the new
  request say that the new request starts once IT has deleted the old
  one.

- **One mail of the keys per owner**
  ([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md)),
  in place of one key mail per person. It carries, for every account
  born in the round from the owner’s rows, name, username, key and date
  of the first sign-in, and nothing else: no server, project, role or
  request number. Nobody in copy, not even IT. Up to three people, a
  ready text already compiled for each; from four, one ready text with
  two placeholders (the name of the person and the key) and a list
  below, one person per line. The mail leaves after the mail of the
  round and the welcomes. As before, it holds back no row, and a key
  whose row has no owner goes nowhere and is counted.

- **Welcome and access to the person**
  ([`mail_welcome_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_message.md),
  [`mail_access_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_message.md))
  in the new bilingual form: greeting “Ciao // Hi (English below)”, the
  Italian text, the English between `=== ENGLISH START ===` and
  `=== ENGLISH END ===`, and a closing line; the welcome also has a
  TL;DR, the access message has none. The subjects are “\[REDCap\] Il
  tuo account UBEP // Your UBEP account: …” and “\[REDCap\] Hai accesso
  al progetto … // You have access to project …”. The welcome keeps its
  two attachments. An access the person cannot receive (the account has
  no mailbox and no external address) is no longer a separate mail to
  the owner or to IT: it is a line of the “Serve un tuo intervento”
  group of the round mail, with the address of REDCap and the last day
  of access, for the owner to pass on.

- **The mails of the report job** (the monthly report, the late alert
  and the two rules on the first sign-in) have a “\[REDCap\]” subject
  and the same separator between the languages. Only the subjects and
  the separator change; the content does not.

- **What leaves the mail to the owner.** The `DATO_`, `TRASPORTO_`,
  `POSTA_` and `SIGILLO_` codes, the raw outcome words in brackets (for
  example `(pending)`), the lines “Letto sull’istanza”, “Nome utente
  risolto” and “Stato richiesto”, the “Account” line of 0.31.1 (its
  information is now a sentence of the row: the account was created, or
  it was already there) and the paragraph on the prefixes. The details
  stay in the register, in `outcome_detail`, and in the work
  instruction. The sentence “the account was already there, so no key”
  appears only for a row never worked before (identity `existing` and no
  outcome in the register read at the start of the round).

- **Counters, telemetry record and register do not change.**
  `posta_partite` and `posta_fallite` still count the rows announced and
  not announced; `credenziali_*`, `benvenuti_*`, `accessi_*` and
  `posta_dirottata` keep their meaning; the record of the round takes no
  new column; `redirect_to`, `dry_run` and the `text/plain` format stay
  as they are.

- **Removed internal functions.** `mail_outcome_message()` and
  `mail_credential_message()`, replaced by
  [`mail_round_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round_message.md)
  and
  [`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md);
  `mail_status_words()` goes with them.

## ubep.azure 0.31.1

The outcome message says whether the account was there before the run.

- **A line “Account” after the resolved user name**
  (`mail_outcome_message()`), from the `identity` of the register row,
  in both languages. It answers the referent who waits for a key that
  never comes for an account that was there. The verdict belongs to one
  run: `created` means “absent at the previous run, found now”, and the
  run after turns it into `existing` even for an account the channel
  made. So each sentence says only what holds whenever that verdict is
  given. `existing`: “it already existed before this run; no sign-in key
  is sent with this outcome”. `created`: “it did not exist at the
  previous run and exists now; if the channel created it, the sign-in
  key goes in a separate mail to the owner of the oldest request for
  this person”, without the clause on the key for a row with no owner,
  where the key is lost. No line when the account under the name changed
  (`TRASPORTO_IDENTITA_CAMBIATA`, `TRASPORTO_NOME_RIASSEGNATO`,
  `TRASPORTO_ACCOUNT_RINOMINATO`, `TRASPORTO_ACCOUNT_DIVERSO`), nor for
  any other verdict: the detail explains those cases.

## ubep.azure 0.31.0

The welcome message carries the work instruction on the first sign-in
(UBEP-WI_004b, version 01.00) as an attachment, in Italian and in
English.

- **The welcome attaches the two PDFs.** Since 2026-12-10 the “anyone”
  links of SharePoint and OneDrive expire after at most 180 days, and a
  person who has just received the welcome has no account yet to open an
  internal link; an attachment does not expire and asks for no sign-in.
  The welcome now has `attachments`
  ([`mail_welcome_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_message.md)):
  “Istruzioni primo accesso REDCap (UBEP-WI_004b 01.00).pdf” and “REDCap
  first access instructions (UBEP-WI_004b 01.00).pdf”,
  `application/pdf`. The files are in `inst/extdata/benvenuto/`, and the
  approved version is fixed in the code
  ([`mail_welcome_attachments()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments.md):
  file, name in the message, type and SHA-256). A sentence per language,
  apart from the steps of the first sign-in (which stay three), says
  they are attached: “In allegato trovi le istruzioni del primo accesso
  (UBEP-WI_004b), in italiano e in inglese.” and “Attached you’ll find
  the first access instructions (UBEP-WI_004b), in Italian and English.”
  The other messages carry nothing.

- **[`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md)
  takes `attachments`.** A list of `path`, `name` and `type`; each file
  is read as bytes and sent as base64 with `disposition: "attachment"`.
  A file that is missing, or is there and cannot be read, stops the send
  with an error that names the attachment
  ([`mail_attachment_json()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_attachment_json.md)).
  Without attachments the JSON body for the mail service is the one of
  before, with no key `attachments`. The contract of the mailer becomes
  `function(to, cc, subject, body, attachments = NULL)`:
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  passes `attachments` only with the welcome, also when the post is
  redirected, and leaves it out of every other call. The runner of the
  channel (`dev/runner-canale.R`) takes it in its closure and forwards
  it to
  [`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md);
  the one of the report (`dev/runner-rapporto.R`) sends no attachment
  and stays as it was.

- **The round of the channel checks the attachments before it starts.**
  With the post on, `dev/runner-canale.R` calls
  [`mail_welcome_attachments_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments_check.md)
  before reading any secret, creating any account or writing the record
  of the round: the two files have to be in the installed package with
  the approved SHA-256, or the runner stops and names the file, also one
  that is there and cannot be read. A welcome that is lost is not sent
  again, and an account born without its instructions costs more than a
  round that did not run, which the alarm on absence reports.

- **The round does not create anybody with a mailer that cannot carry
  the welcome.** Before the first creation
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  asks that the mailer take `attachments` (or `...`) and that the two
  files be the approved ones. If not, it creates nobody and the round’s
  errors carry `TRASPORTO_CREAZIONE_SENZA_POSTA`, the code of a post
  that is off: the outcomes and the access messages leave, the rows wait
  for the next round, and the runner exits with status 1 as it does for
  that code. Without it a package of this version with the runner of the
  previous one created the accounts and then died on the first welcome
  (`unused argument`), losing welcome and key.

- **An attachment that goes away during the round loses the welcome, not
  the round.** When a file is missing or cannot be read as the welcome
  leaves, after the check before the first creation (a package
  reinstalled while the round runs),
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  counts that welcome lost, `POSTA_BENVENUTO_PERSO`, and writes the
  error, with the file’s name, to the journal; the key and the messages
  after it leave, and the round writes its record. Before, the round
  stopped in the mail step, after the accounts were born, with their
  keys unsent.
  [`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md)
  called on its own still stops.

- **The order of installation.** Package and runner are installed
  together, with the timer stopped. If not: the new package with the old
  runner creates nobody (code `TRASPORTO_CREAZIONE_SENZA_POSTA`), and
  the rows wait; the new runner with the old package stops at the start,
  on the check that the old package does not have, and the alarm on
  absence rings. In neither case does an account exist without its
  welcome.

- **A closed row revoked no longer revokes a namesake’s username, when
  it carries the identifier of its account.** A row revoked and closed
  when its person was gone from Entra, left revoked, with the contact
  rewritten (by the referent, after the stop on
  `DATO_RECAPITO_NON_IDENTIFICA`, or by an import) so that the person
  resolves to the name granted, held now by another account: up to the
  0.30.2 the round revoked that name, taking off the project also an
  access the new holder had there by a request of his own (C2 of the
  review of the 0.30.2). The round now compares the account that holds
  the name with `applied_entra_id`
  ([`closed_account_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/closed_account_change.md)):
  another identifier stops the row on `TRASPORTO_ACCOUNT_DIVERSO`,
  `transport_error`, before the instances are asked, and the message
  sends the owner and IT, in copy, to IT’s procedure: do not edit the
  row nor change the contact again; IT takes the old login off the
  project by hand and deletes the row. The account of the identifier, a
  correction of the same person, revokes as before; another name is
  still `DATO_COPPIA_CAMBIATA`; a closed row left as it was, and one
  that never granted a name, are judged as before. Without an identifier
  believed (a row the channel never wrote one for, as one closed before
  the 0.27.0, or a log that cannot say it) the round cannot tell the two
  accounts apart, and the row revokes as before.

## ubep.azure 0.30.2

The ready text in the message with the key now says what the work
instruction on the first sign-in 00.08 says about the second factor, and
what to do when the code for the recovery address does not arrive. The
monthly report says what follows the deadline of the first sign-in.

- **The ready text tells the person to use Microsoft Authenticator, and
  no longer says “only”.** Step 4 closed with “The second factor is
  registered only with the app.” Since 2026-11-25 Entra also accepts
  passkeys and software OATH tokens for everyone, so the app is no
  longer the one way. The step now closes with “Use the Microsoft
  Authenticator app for the second factor.”, and so does the Italian
  text; the steps still describe only the app.

- **The ready text says what to do when the code for the recovery
  address does not arrive.** Step 5 now ends with “If the code does not
  arrive, not even in your junk folder, close the private window, open a
  new one with the REDCap address, sign in again with the password you
  chose and enter another address of yours, even a personal one: the
  codes to reset your password will arrive there.”, and so does the
  Italian text. A new private window, as in step 1, because the normal
  browser may already be signed in to another Microsoft account. A
  mailbox can hold back the mail of Microsoft, as one of a hospital did
  on 2026-12-02; Entra asks for the registration again at every sign-in
  until it is complete, so closing the window loses nothing.

- **The monthly report no longer says that the account is deactivated
  right after the deadline of the first sign-in.** The line on a person
  who never signed in said “must sign in by , then the account is
  deactivated”. On that date the rule on the accounts never used
  replaces the key, and the deactivation comes later: the line now says
  “must sign in by ; after that, the key that was handed over may no
  longer be valid and, later, the account is deactivated”, and so does
  the Italian text.

- **A closed row revoked, stopped because its contact does not identify
  the person, sends the referent to IT.** It is a row revoked and closed
  when the person was no longer on Entra, and revoked again: usually the
  row set back to active and revoked again whose username went to a
  namesake, but also a row left revoked and then edited. It stops on
  `DATO_RECAPITO_NON_IDENTIFICA` when Entra holds another account with
  the same first and last name and another contact, or when the contact
  is on more than one account. Its message said the plain thing of a
  data error, correct the register; with the namesake’s contact, the
  next round could take that username off the project, an access of the
  namesake’s own included (measured in this version). The message now
  says not to change the contact and to write to IT, which takes the old
  login off by hand and deletes the row. The other data errors, and the
  same code on any other row, keep their message.

## ubep.azure 0.30.1

- **A key replaced when the rule deactivates is a reset too.** The
  rule’s runbook replaces the password of an account before it
  deactivates it, and writes one `D31-AZIONE` for both, with `azione`
  `disabilita`. The 0.30.0 counted only `password`, so the referents of
  the accounts the rule deactivated never received the notice. Now a
  `disabilita` done is a reset with the account deactivated, and the
  notice says so; a `disabilita` that failed with the step
  `disabilita, password gia' cambiata` is a reset with the account still
  on
  ([`rule_keys_replaced()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_keys_replaced.md),
  [`rule_resets()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_resets.md)).
  The same account in one run is one reset, whatever the lines and the
  case of its id. At the first run of the report after the installation
  the window of seven days recovers the deactivations of the week
  before, which the 0.30.0 did not count: those notices leave late,
  once.

- **The month’s line for IT counts the deactivated accounts among the
  keys replaced**
  ([`rule_month_counts()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_month_counts.md)),
  since their password was replaced too.

## ubep.azure 0.30.0

The report’s job warns the referents about the first sign-in of their
people: before the deadline, and when the external rule on accounts
never used has replaced the key. The mail to IT says what the rule did
in the month.

- **A warning before the deadline of the first sign-in.** Every day, for
  an account tied to a row of the register, enabled, between 45 and 58
  days old on the calendar of Rome, with its key still the one of the
  creation and no first visit on a server that was read, the owner of
  the row is told the date of the mail with the key
  ([`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md)),
  once. One mail per referent, listing the people, with no copy to IT.
  It needs no configuration.

- **A notice when the rule replaced the key.** With
  `UBEP_REGOLA_RISORSA` and `UBEP_REGOLA_RUNBOOK` in the environment of
  the report’s service, the job reads the lines of the rule’s runbook
  from the log, in the context of the Automation resource, over the last
  seven days
  ([`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)).
  An action `fatto` on the `password`, in a run that is not in plan
  mode, sends the owner of the rows tied to the account a notice that
  the key no longer works, saying when the same run deactivated the
  account
  ([`rule_resets()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_resets.md),
  [`rule_notices()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_notices.md)).
  A key reset by IT leaves no line and no notice. A ledger in the state
  directory, `avvisi-regola.json`, keeps a key for each notice and each
  referent, so that a mail that failed to one referent is tried again
  without telling the other twice, and keeps every notice from leaving
  twice across the overlapping windows; a ledger with a value that is
  not a date is `REGOLA_AVVISI_ILLEGGIBILI` and nothing is sent. A
  forced month sends none. The notices, the warning included, go only to
  a referent the directory says is active, as the monthly report does.
  An error the notices did not foresee is `REGOLA_AVVISI_IMPREVISTO`,
  and the report goes on to leave its record. Without the two variables
  the reading is off; a reading that fails is `REGOLA_NON_LEGGIBILE`,
  and the rest of the report goes on. The guard of the report admits the
  new reading and nothing else: a body sent by any other reader is now a
  write.

- **The mail to IT counts the rule’s actions of the month.** When it
  leaves and the source is configured, a line says how many keys the
  rule replaced, accounts it deactivated and licenses it removed in the
  month, and how many of the first two are accounts requested through
  the channel, or that the log did not read. It is information, and does
  not make the mail due on its own.

## ubep.azure 0.29.1

Three texts of the outcome message, on a name given again and on a row
closed on a person gone from Entra and set back to active, now say what
the documents 00.07 say.

- **The message of a name given again on the reactivated row says that
  the revocation may not take the access off.** The paragraph of
  `TRASPORTO_NOME_RIASSEGNATO` said on every row that the revocation
  takes the access away from the name carried out. On the reactivated
  row it may not: revoked, the row is judged again on the empty name of
  the closure, by the person it names, and when the name went to
  somebody else the revocation asks the instance nothing. There the
  message says so, and that IT removes the access left on the project.
  The column `closed_reopened` now holds on this code too; on every
  other row the sentence is the one of before.

- **The message of a name given again says that the revoked row may hold
  the pair against the new request.** When the new holder is the person
  of then, with the account made again by hand, the new request resolves
  the same name, and the revoked row holds the pair against it,
  reactivated or never closed, until IT deletes it once the revocation
  is applied. The message says so on both rows; a name given to somebody
  else makes the new request a collision under another name, which no
  pair stops.

- **The message of the reactivated row the channel cannot judge says
  what IT looks at when the account was born after the first
  execution.** With an account found, the paragraph of
  `reopened_undecided` sent IT to the date of creation of the account
  holding the name, and said nothing of what follows from it. Born after
  the first execution of the row, the account holds a name given again,
  and IT looks at the rights of the login on the instances as for a
  username given again: the code stays out of the sentence, as in the
  rest of the message.

## ubep.azure 0.29.0

A row closed on a person gone from Entra and set back to active is
judged on the last name the channel granted on it, also without its
account `id`. The observer counts expired pairs on the date in Rome, and
a round takes its day once, from `at`, and acts on nothing where the
date in Rome has turned before it acts. The ready text closes the two
methods as Entra does, says what to do when the welcome is lost and
opens step 4 with the ban on `Skip for now`; the welcome names the
recovery address, and every greeting stays one line. The round folds the
directory once instead of once for every row.

- **A row closed on a person gone from Entra and set back to active is
  judged on the last name the channel granted on it, also without
  `applied_entra_id`.** Item 14 of the limits, the part the 0.28.0 left
  out. The last seal of such a row is the closure’s, under the empty
  name: without the identifier the round granted the name given again to
  another account, and at the next round wrote that account’s
  identifier; a person written in the row passed the rule of the pair;
  the message said “unknown”. On a row that is not revoked the name
  carried out is now the newest of
  [`log_granted_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_granted_names.md),
  for the check of the account, the rule of the pair, the claims of the
  duplicates and the message, also when the log does not verify the
  version of the closure. With `applied_entra_id` the account is checked
  as on any row carried out. Without it the guard of
  [`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md)
  decides, dating the account from the first execution of the name
  across the closure (`report_person_since(across_closures = TRUE)`, on
  every row filled): born before, the row is granted and the identifier
  written in the same round; born after, `TRASPORTO_NOME_RIASSEGNATO`.
  Where the guard cannot decide
  ([`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md)
  now answers `undecided`), or the log does not verify the name granted
  on a row carried out more than once, or does not say who wrote the
  identifier, the row stops on `TRASPORTO_IDENTITA_CAMBIATA`, with IT in
  copy and a paragraph of its own in the message (column
  `reopened_undecided`). A person written in a closed row with a name
  the channel granted on it stops it on `DATO_COPPIA_CAMBIATA`, revoked
  or not: revoked with the fields not set back, the round revoked the
  person written, whom the row never served, and the message now says
  that such a revocation stays stopped. A closed row that never granted
  a name does not stop there: revoked with the person rewritten, it
  revokes the person written, as in the 0.28.0, as a request of the
  referent to revoke. The message of every stop of a closed row, also
  one left revoked, names the name granted on it instead of “unknown”.
  Revoked with an account found, a closed row is closed again on the
  name found now and keeps the pair against the new request: the
  messages of its stops on the account (column `closed_reopened`) say
  that IT takes the old login off by hand and deletes the old row once
  the revocation is applied. With nobody found it closes and holds no
  pair, and the message of the undecided stop says so.

- **The observer counts expired pairs on REDCap’s date, the one in
  Rome.** Item D1 of the review of the 0.28.0.
  `dev/runner-osservatore.R` passed the machine’s date, in UTC, to
  [`observe_instance()`](https://ubesp-dctv.github.io/ubep.azure/reference/observe_instance.md):
  between 22:00 and 24:00 UTC (23:00 in winter) a pair expiring on
  Rome’s date, which REDCap already refuses, was left out of
  `coppie_scadute`. The runner and the default of `today` read
  [`redcap_today()`](https://ubesp-dctv.github.io/ubep.azure/reference/redcap_today.md).
  The runs of the timer, at 03:00 UTC, do not change; the runner
  installed in `/opt` does.

- **A round judges every row on one day.** Item D4 of the review of the
  0.28.0. The round took Rome’s date at each gate, reading the clock
  again, while its outcomes and messages carry `at`: a round that passed
  Rome’s midnight judged a row on one day and dated its outcome on the
  other. The date is now taken once from `at` and passed to
  [`validate_request()`](https://ubesp-dctv.github.io/ubep.azure/reference/validate_request.md),
  the choice of the rows lapsed and the gate on the referent’s
  permission, withdrawals included, through a new `today` argument that
  defaults to
  [`redcap_today()`](https://ubesp-dctv.github.io/ubep.azure/reference/redcap_today.md).
  Before it writes to an instance and before it creates a person the
  round reads the clock again: if Rome’s date is no longer the one of
  `at`, as in a round that passes Rome’s midnight, it acts on nothing
  there and the rows wait under `TRASPORTO_GIORNO_CAMBIATO`, which the
  round’s `errori` carry too. Each of those rows gets a message, which
  says that the round stopped before writing, and another when the next
  round acts on it. An `at` that does not read as `YYYY-MM-DD HH:MM`
  stops the round.

- **A closed row revoked waits for the instance like the others.** F1 of
  the final review of the interactions. On a row closed on a person gone
  from Entra and then revoked by its owner, the identity door wrote the
  name the round resolved before the round asked the instance. A round
  that then did not act there, on an instance that did not answer or,
  from this release, after Rome’s date changed, left the row differing
  from its seal by the channel’s hand alone: the next round held it
  (`SIGILLO_DIVERSO`, with no author) and asked the owner to approve the
  channel’s own write, and the old login stayed on the project. On such
  a row the door now writes the name once the round has carried the
  revocation out, before its outcome and its seal, or once the row is
  held; a round that does not act leaves the row as it was, and the next
  one revokes. A name that does not reach the register leaves the row
  unsealed, and the next round does it again. Every other row gets its
  name before the instance is asked, as before. The name still reached a
  closed row by other ways: a round on the row set back to active that
  wrote it and did not seal the row (stopped, or held because somebody
  else reopened it), then the owner put it back to revoked; a round of
  the 0.28.0 that did not act; a write whose answer was lost. So a
  closed row that asks for its revocation, where nobody has a hand in
  the change and the only intent field away from the closure is the name
  the log says the channel wrote, is no longer held: its revocation goes
  on, and its owner is not asked to approve the channel’s own write.
  Rows the 0.28.0 left in that state are revoked at the first round. A
  row that asks for an access, any other difference from the closure, or
  a name written by another account is held, or stopped on its pair, as
  before.

- **The ready text closes the two methods as Entra does.** Seen on a
  test account on 2026-11-24: Authenticator, method 1 of 2, closes with
  `Done`, then method 2 of 2, the recovery address, with `Next`. The
  ready text said “Next and Done” at the end of the recovery address.
  The Italian text gives the Italian labels with the English one in
  brackets where that test or the work instruction 00.06 shows them
  (`Avanti (Next)`, also on the user name page, `Fine (Done)`,
  `"Metodo 2 di 2" ("Method 2 of 2")`), the others in English alone.
  White space inside the first name, a line break included, becomes one
  space in the greeting, which stays one line
  ([`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md)).

- **The ready text says what to do when the welcome is lost, and the
  welcome names the recovery address.** Decided on 2026-11-25. The
  sentence of the ready text that says where the welcome is, under the
  key, adds “if you cannot find it, write to me” after the junk folder:
  the welcome may be lost, in the junk folder or never arrived, and the
  person is sent to the referent. The ban on `Skip for now` opens step
  4, before the instructions of the step, instead of closing it. The
  first item of the welcome adds the e-mail address of the person’s own
  that Entra asks for after Authenticator, to recover the password; the
  items stay three, and the third says that the address confirmed by a
  link is REDCap’s, since Entra confirms the recovery address with a
  code
  ([`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md),
  [`mail_welcome_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_message.md)).

- **The welcome and the access e-mail greet the person as the ready text
  does.** They printed the first name as the row holds it: a missing
  name gave “Ciao NA,”, a line break inside it broke the greeting, and
  repeated spaces stayed in it. A name that is missing, empty or only
  white space now leaves “Ciao,” and “Hello,”, and white space inside it
  becomes one space. The three messages share
  [`mail_greeting()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_greeting.md).

- **The round folds the directory once, not once for every row.** Each
  resolution folded the surnames, the given names and the contacts of
  the whole directory again, and the check of the Entra account
  normalized its usernames and ids again, so a round cost about a
  quarter of a second for each row of the register on a directory of
  thousands of accounts.
  [`directory_folds()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_folds.md)
  computes those values once, from the same functions, when they are
  first read, and the round hands them to every resolution and every
  check. On a synthetic register a quiet round is about three times
  faster, with the same outcomes, writes, questions to the instances and
  messages, tested against the fold for every row.

- **Shape of the release.** No dictionary, module or record changes.
  First the package, then the observer’s job
  (`dev/runner-osservatore.R`) in `/opt`: the old job with the new
  package passes `today` itself, the new one needs
  [`redcap_today()`](https://ubesp-dctv.github.io/ubep.azure/reference/redcap_today.md),
  there since the 0.28.0. Back, the job first. Back on the 0.28.0, rows
  the 0.29.0 stops on `TRASPORTO_NOME_RIASSEGNATO`,
  `TRASPORTO_IDENTITA_CAMBIATA` or `DATO_COPPIA_CAMBIATA` may be granted
  at the next round.

## ubep.azure 0.28.0

The e-mail that brings the key to the referent closes with a text to
copy for the person. The message on a username given again asks for the
revocation in any case. Expirations are judged on the date in Rome, the
one REDCap uses. A row set back to active after a closure on a person
gone from Entra no longer grants a name given again to another account,
when its account `id` is known. Two messages of the pair rule say what
the round does.

- **The key e-mail brings a ready text for the person.** Proposed by the
  coordinator of the referents on 2026-11-19 and decided the same day.
  Each half of the e-mail to the referent closes with a text in its
  language, between two delimiter lines, to copy into a new e-mail to
  the person: the first name, the key, the date of the first sign-in
  when there is one, and eight steps from the work instruction on the
  first sign-in (a private window always; the second factor only with
  Microsoft Authenticator, through `Verified IDs` and `Scan QR code`; an
  e-mail address of the person’s own, confirmed with a code, which the
  self-service password reset asks for next to Authenticator since
  2026-11-24; `Yes` to `Stay signed in?`; the access e-mail to wait for
  if the project is not yet in My Projects). It carries no instance
  address, no project and no user name: the text says that the welcome
  has them. The sentence on handing the key over asks for a new e-mail
  with that text rather than with the key alone
  ([`mail_credential_ready_text()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_credential_ready_text.md)).

- **The message on a username given again asks for the revocation in any
  case.** Decided on 2026-11-15 with the documents 00.05. On
  `TRASPORTO_NOME_RIASSEGNATO` the owner revokes the row whatever the
  person needs, because the username carried out, with the access,
  belongs now to another account; a person who still needs the access
  gets a new request. The message asked for the revocation only if the
  access was no longer needed.

- **A row closed on a person gone from Entra and set back to active
  stops on a name given again.** Item 14 of the limits. The last seal of
  such a row is the revocation’s, under the empty name, and the round
  skipped the check of the account: the name, given again to another
  account, was granted. On a row that is not revoked and has
  `applied_entra_id` believed, the check now uses the last name the
  channel granted on the row, and a name given again stops it on
  `TRASPORTO_NOME_RIASSEGNATO`. A row without a believed `id` behaves as
  before; it is left to the next version.

- **Expirations are judged on REDCap’s date, the one in Rome.** Item 8
  of the limits. The machine of the round runs UTC and the instances
  judge `expiration <= TODAY` in `Europe/Rome`: between 22:00 and 24:00
  UTC (23:00 in winter) the gate on the referent’s permission accepted a
  permission REDCap had already closed, and a request whose last day had
  passed in Rome was accepted.
  [`scope_errors()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_errors.md),
  [`validate_request()`](https://ubesp-dctv.github.io/ubep.azure/reference/validate_request.md)
  and
  [`mail_expiration_reached()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_expiration_reached.md)
  read the date of
  [`redcap_today()`](https://ubesp-dctv.github.io/ubep.azure/reference/redcap_today.md).
  On edc03, which runs UTC, the gate refuses a few hours before REDCap
  in that stretch. The rounds of the timer do not fall in it.

- **A surname written on the new name of the account carried out stops
  the row on the renaming.** Item 10 of the limits. When the account
  carried out is renamed on Entra and the referent writes the new
  surname in the row, the resolution names the account of
  `applied_entra_id` under its new username: the row stopped on
  `DATO_COPPIA_CAMBIATA`, whose message asked to set the surname back to
  a value Entra no longer holds. It now stops on
  `TRASPORTO_ACCOUNT_RINOMINATO`, with IT in copy and the way out of the
  renaming.

- **The message of `DATO_COPPIA_CAMBIATA` says that a revocation stays
  stopped only when it does.** Item 39 of the limits. “Revoked without
  setting the fields back, the row stays stopped here” is written only
  when the revocation would stay stopped, which the round asks of
  [`revocation_exits()`](https://ubesp-dctv.github.io/ubep.azure/reference/revocation_exits.md)
  and hands to the message as `revocation_stays`: the instance or the
  project moved, or the person written would be created. On a person who
  has an account the revocation takes the access away from the username
  carried out.

## ubep.azure 0.27.0

A row the channel carried out is tied to the id of its account on Entra,
and the round stops on a username given again to another account or on
an account renamed. Connecting to an instance takes at most ten seconds,
and the register, Graph and the mail service have a time limit of their
own. The round no longer cleans the whole directory once for every row
of the register. The identity door leaves alone a sealed row that names
nobody.

- **A row the channel carried out is tied to the id of its account on
  Entra.** Decided on 2026-11-12 (item 11). The register has a field
  more, `applied_entra_id`, `@READONLY` and outside the seal. The round
  writes in it the `id` of the account it served at a row’s first
  execution, through a door of its own
  ([`register_entra_id_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_entra_id_import.md)),
  after the owner and before the seal, and believes the value only from
  its own writes in the log
  ([`log_channel_entra_id()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_entra_id.md)),
  as it does `owned_by`. The door is not called on a simulated round,
  nor without the channel’s account or the owners’ log. A value the
  field shows and the log does not hold is written twice, empty and then
  the value. A write of the `id`, the only one or either of the two,
  that is refused or runs out of time gives
  `TRASPORTO_ENTRA_ID_NON_REGISTRATO` in the round’s `errori`, which
  stops nothing, and the next round writes it again. A value a referent
  imports is not believed, and the round writes its own back. The rows
  carried out before the field existed get the `id` from the sweep, if
  the account that holds the name was born before the first seal of the
  newest run of executions of that name
  ([`entra_fill()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_fill.md)).
  The owners’ log is read also when the only rows are sealed ones.

- **Two codes for IT when the account is not the one carried out.**
  Decided on 2026-11-12; decided on 2026-11-14 that the check is made
  only on a row whose version carried out is certain, as for the
  revocation. After `DATO_COPPIA_CAMBIATA` and before
  `TRASPORTO_IDENTITA_CAMBIATA` the rule of the pair stops such a row on
  `TRASPORTO_NOME_RIASSEGNATO`, when the username carried out belongs
  now to another account (deleted and given again, or made again by
  hand), which the resolution may not see at all when the name and the
  contact are the same and the row stayed `applied`; or on
  `TRASPORTO_ACCOUNT_RINOMINATO`, when nobody holds the name carried out
  and the account of the `id` has another username, which the message
  names (it was `TRASPORTO_IDENTITA_CAMBIATA` with an external contact
  and `DATO_RECAPITO_INTERNO_INESISTENTE` with an internal one). A
  revoked row never takes the first, and a row that leaves through the
  revocation
  ([`revocation_exits()`](https://ubesp-dctv.github.io/ubep.azure/reference/revocation_exits.md))
  takes neither. A name given again to an account born after the first
  seal gets the first code at the fill too; two holders of the name, or
  an `id` that is not in the sweep, stop nothing. The `id` only adds
  stops. The owner gets the outcome with IT in copy, in two new
  paragraphs of the message, and the row is not to be changed; the way
  out is the owner revoking the row and, for an account renamed, filing
  a new request. The monthly report lists a row stopped on a name given
  again without the name carried out, which is somebody else’s now.

- **The identity door does not write on a sealed row that names
  nobody.** A collision nobody answered, `ambiguous`, or no verdict at
  all (`DATO_NOME_DIVERGENTE`, `DATO_RECAPITO_INTERNO_INESISTENTE`): the
  door wrote the proposal or the empty name over the one carried out,
  and the channel moved the seal itself (RR1 of the review of the
  0.26.0). A revocation closed on a person the tenant no longer holds is
  written as before. Such a row asks for the seal of the name carried
  out, which is the row the register keeps, so that the approval of its
  owner passes (RE1); its message says that name on the line of the
  resolved username instead of “not yet established” or the proposal. On
  a row moved that names nobody, `TRASPORTO_IDENTITA_CAMBIATA` says
  “Account found now: none” and no longer gives the proposal as the
  account found.

- **A row carried out whose seal field was emptied, with its person gone
  from Entra, stops on `TRASPORTO_IDENTITA_CAMBIATA` again.** Decided on
  2026-11-14 (RN2 of the review of the 0.26.0). Step 3b picked it by the
  field, and a composed name known to REDCap made it a collision that
  the rule of the pair let through: for that rule a person to create on
  a row carried out is somebody else. The row keeps asking the
  productions about the name at every round while it is there.

- **Connecting to an instance takes at most ten seconds, benches and
  productions alike**
  ([`module_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_timeouts.md)).
  Decided on 2026-11-14. With 0.26.0 it was thirty, and a bench that is
  switched off cost the observer the whole limit for each. Ten seconds
  is what the `curl` R package set by itself up to 0.25.0, and a whole
  call to a production that is on takes a fraction of that. The call
  keeps its five minutes.

- **The register, Graph and the mail service have a time limit too.**
  Decided on 2026-11-14 (RT1 of the review of the 0.26.0). Their calls
  waited without limit, and a service that took the connection and never
  answered held the round until systemd stopped it, with no record and
  the losses of that round uncounted. One minute for a call and ten
  seconds to connect
  ([`register_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_timeouts.md),
  [`directory_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_timeouts.md),
  [`mail_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_timeouts.md)),
  put on the request by one helper,
  [`req_limits()`](https://ubesp-dctv.github.io/ubep.azure/reference/req_limits.md),
  in the order `httr2` needs: `req_timeout()` sets the connection limit
  back to the default of `libcurl`. A call that runs out of time has the
  code a network that is down already had:
  `TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE`,
  `TRASPORTO_DIRECTORY_NON_RAGGIUNGIBILE` (a page of the sweep: the
  round asks no instance), `TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE`
  (unconfirmed, the key counted lost) and
  `TRASPORTO_POSTA_NON_RAGGIUNGIBILE`. The reading of the suppressions
  keeps its thirty seconds in all. A write to the register that runs out
  of time puts its code in `errori` and sounds the alarm on outcomes not
  written, whether or not it had arrived; if it had not, the next round
  also sends the outcome message again. The next round computes the
  register from the instances and grants nothing twice.

- **A passage of a row to a new owner written once, that does not
  arrive, is reported.** Decided on 2026-11-14 (review of the time
  limits). A passage written in one write, with the owner’s field
  already holding the old owner, that was refused or ran out of time
  gave only the code of the door: it gives now also
  `TRASPORTO_PASSAGGIO_NON_REGISTRATO`, as the double write did. The
  passage is lost as before, and IT warns the new owner.

- **The round no longer cleans the whole directory once for every row.**
  Decided on 2026-11-14.
  [`directory_named()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_named.md)
  and the check of an unreadable surname applied `clean_string()` to the
  surname and the given name of every account of the directory, one
  account at a time, in every resolution, that is once for each row of
  the register; the transliteration it calls builds its tables on every
  call. They now clean the directory in one call on the vector, and
  [`directory_contacts()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_contacts.md)
  normalizes the contacts in one pass. The result is the same, tested
  against the element-by-element rule on names with accents,
  apostrophes, capitals, other alphabets, empty and `NA`.
  [`directory_contacts()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_contacts.md)
  stops on a frame it cannot line up, which
  [`directory_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_frame.md)
  never builds.

- **Shape of the release.** The dictionary gains a field,
  `applied_entra_id`: import it before the package. The 0.26.0 meets it
  as `DIZIONARIO_CAMPO_IN_PIU` and goes on; the 0.27.0 on the old
  dictionary stops on `DIZIONARIO_CAMPO_ASSENTE`. No module change, no
  change to the jobs in `/opt`, no new column in the records: install
  the package alone. Back, the package first, and the dictionary may
  stay. At the first round the sealed rows whose name carried out is
  held by an account born before their first seal get their `id` through
  the fill, with no message, and the second round writes none. On a
  register where every row is sealed with its seal unmoved, none is
  revoked and none waits for an account, no outcome changes. The alarm
  rule on writes not registered (`ubep-canale-scrittura-non-registrata`)
  is to carry `TRASPORTO_ENTRA_ID_NON_REGISTRATO` in its query.

## ubep.azure 0.26.0

The pair a row carried out is rebuilt from the log and verified by the
seal, and a revoked row takes off the name it was carried out on, also
when the account was renamed on Entra. Before it creates an account the
round asks the production instances whether REDCap still knows the name.
Every call to the REDCap module has a time limit. The report’s job reads
the suppression lists of the mail service every day. A grant goes under
the name the instance holds, as a revocation does.

- **The version a row carried out is rebuilt from the log and verified
  by the seal.** Decided on 2026-11-12. For a row whose seal moved, the
  round reads the instance, the project, the username and the person
  carried out from the version
  [`log_executed_row()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_row.md)
  rebuilds: the state of the owners’ log at the first cut below the
  channel’s last seal whose
  [`request_seal()`](https://ubesp-dctv.github.io/ubep.azure/reference/request_seal.md)
  is that seal. A write made before the round read the row is carried
  out whoever made it, approved or not; one made while the round ran is
  not, the owner’s included. Three cases the 0.25.0 read wrong are now
  read right: a change carried out with no approval above it is the pair
  carried out; the owner moving the instance while the round ran stops
  on `DATO_COPPIA_CAMBIATA`, also with an approval; the person written
  while the round ran stops on `DATO_COPPIA_CAMBIATA` and not on
  `TRASPORTO_IDENTITA_CAMBIATA`. Where no cut gives the seal, the rule
  of the pair reads the log as the 0.25.0 did
  ([`log_executed_unverified()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_executed_unverified.md)).
  The monthly report reads the name and the state executed of a stopped
  row from the same version
  ([`report_executed_register()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_executed_register.md)),
  and asks no server where it is not verified; it no longer needs the IT
  approvers, and the mail to IT no longer says that the job does not
  pass them. `log_executed_values()` is gone. A revocation written while
  a round ran stays among the stopped rows.

- **The log is read only where a field starts.** Measured on 2026-11-12:
  the channel’s *Read back as*,
  `role_name=...; dag_name=...; expiration=...`, read as a write of
  those three fields on every row of the register. A field is now a
  write only at the start of the event’s details or after a comma,
  followed by `=` and a quote
  ([`log_field_at()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_field_at.md)).
  On the live register the reading changed no decision.

- **The identity door does not write on a row stopped on its pair.** On
  a row stopped on `DATO_COPPIA_CAMBIATA` or
  `TRASPORTO_IDENTITA_CAMBIATA`, and on a sealed row whose pair the
  round could not judge, the round writes neither *Username (UPN)* nor
  *Identity resolution*: the register keeps the name carried out, and
  the seal does not move by the channel’s hand. The door now writes
  after the round has read the owners’ log, so
  [`log_channel_absent()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_absent.md)
  counts only the seals written in the form of the channel’s seal door
  ([`log_seals_door()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_seals_door.md)):
  a referent’s import carrying a row and its seal no longer stops every
  round on a register the channel never wrote. A seal imported alone, in
  that form, still does.

- **A revoked row revokes the name carried out.** Decided on 2026-11-12.
  A row the channel carried out, revoked, whose version carried out is
  certain (the seal did not move, or the rebuilt version is verified)
  and whose instance and project did not move, revokes the username
  carried out whatever the resolution says now: an account renamed on
  Entra, an internal contact the tenant no longer holds, `ambiguous`, a
  collision nobody answered
  ([`revocation_exits()`](https://ubesp-dctv.github.io/ubep.azure/reference/revocation_exits.md)).
  Only a name the channel carried out on the row in a version not
  revoked counts
  ([`log_granted_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_granted_names.md)):
  a request withdrawn before its person was created was sealed under the
  name the round would have created, which may later be somebody else’s.
  For the whole round the row’s name is the one carried out, seal
  included; where the register holds another name, the identity door
  writes the one carried out back, and if the register refuses that
  write the row stops on the register’s code, unsealed, until a round
  writes it. The way out for a renamed account: the owner revokes the
  old row and files a new one; IT does not touch the instance, and
  grants nothing by hand on a pair a revoked row governs, since the
  round revokes it. A person the tenant no longer holds closes as
  before, without asking any instance. A row the log does not verify, a
  row born revoked, or a round without the channel’s account configured,
  stays where the rule of the pair puts it.

- **A name REDCap still knows counts as taken.** Decided on 2026-11-10
  and 2026-11-12. Before a verdict that can make an account (`absent` or
  `collision`, not revoked, `applied_seal` empty) the round asks every
  production instance, once per round, which of the names it could
  create REDCap knows: as an account (`accounts`, contract 4) or as
  rights on a project (the whole-instance read of `state`). Measured on
  2026-11-12, most productions hold names with rights and no account:
  people added to a project before their first sign-in. A composed name
  free on Entra and known to REDCap is a `collision`, and every proposal
  skips the names REDCap knows: whoever got such a name would find the
  old login’s projects. The code is
  `DATO_IDENTITA_IN_COLLISIONE:<proposal>` as before; the message says
  there is nobody in the directory to look at, and that a person who
  comes back gets a new name. The names asked are the composed one and
  the first five suffixes free on Entra
  ([`upn_window()`](https://ubesp-dctv.github.io/ubep.azure/reference/upn_window.md),
  [`round_known_names()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_known_names.md));
  a window REDCap knows whole stops the row. The benches are never asked
  (`banchi`, read by the runner from the inventory). A production
  instance that does not answer, is at contract 3, or reads no pair at
  all (`TRASPORTO_STATO_VUOTO`) stops every such row on
  `TRASPORTO_NOME_NON_VERIFICATO`, with the instance’s reason in the
  round’s `errori`; the row keeps its name and verdict in the register,
  so an answer already given still holds when the instance is back. A
  name is created only when the round asked about it and found it
  unknown in that pass, so a row whose `applied_seal` an import filled,
  never sealed by the channel, creates nobody. Asked in a simulation and
  with the post off too. A round whose only rows are such candidates
  reads the owners’ log as well, so their messages reach the owner and
  not IT alone. The runner of the channel changes: install it after the
  package.

- **Every call to the REDCap module has a time limit.**
  [`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md)
  waited without limit, and the units of the round, the observer and the
  report have none either: a production that took the connection and
  never answered held the round for good, and since a name REDCap knows
  counts as taken the round asks every production, those without rows
  too. Five minutes for the whole call and thirty seconds to connect
  ([`module_timeouts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_timeouts.md));
  the observer reads the whole fleet well within five minutes. A call
  that runs out of time is `TRASPORTO_NON_RAGGIUNGIBILE`, as before. On
  a write it does not mean that nothing was written: the row stays
  unsealed and the next round decides from the instance’s state, so
  nothing is granted twice; as with a write the read-back does not
  confirm, the access message of that row is not sent. The register,
  Graph and the mail service are still called without a limit.

- **The suppression lists of the mail service are read every day.**
  Decided on 2026-11-12. SendGrid answers 202 to a send to an address on
  its Bounces, Spam Reports, Invalid Emails or Global Unsubscribes, and
  drops it: the channel counted as delivered a message nobody received,
  and a bounce of October was found by hand weeks later. The report’s
  job now reads the five lists whole, with a read-only key of its own
  ([`suppression_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_read.md),
  `GET` only, thirty seconds per request, a list read to its first empty
  page), and crosses them with the channel’s recipients
  ([`suppression_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_recipients.md),
  [`suppression_match()`](https://ubesp-dctv.github.io/ubep.azure/reference/suppression_match.md)):
  IT’s address, the referents of the active rows, and the person’s
  recipients as the round computes them
  ([`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md),
  plus the contact of an account the channel created). Blocks are
  counted as an event and suppress nothing; an entry on a person’s
  recipient is new in the 24 hours before the last 06:30 UTC, the
  timer’s hour, so each counts one day only. A reading that fails stops
  nothing: `TRASPORTO_SOPPRESSIONI_NON_LEGGIBILI` or
  `TRASPORTO_SOPPRESSIONI_INCOMPLETE` in `errori`, null columns, and the
  job exits 1 as for any other code.

- **Six columns of counts in `UbepRapporto_CL`, never an address:**
  `soppressioni_lette`, `soppressa_casella_it`, `soppressi_referenti`,
  `soppressi_recapiti`, `soppressi_recapiti_nuovi`, `bloccati_nuovi`.
  Four alert rules watch them. The addresses go to the journal of the
  unit, after the line `soppressioni:`. The monthly mail to IT has two
  more sections, “Recapiti in soppressione presso il servizio di posta”
  and “Referenti in soppressione presso il servizio di posta”, written
  with the reading of the day: they make the mail to IT due on their own
  only on the first full reading of the month, and never send one in mid
  month. The referents’ reports do not change. `dev/runner-rapporto.R`
  reads the name of the key’s secret from
  `registro.segreto_soppressioni` in the inventory; without it the
  report runs as before and says the lists were not read.
  [`provisioning_report()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_report.md)
  takes `suppressions`: install the package before the job.

- **A grant goes under the name the instance holds, as a revocation
  does.** REDCap compares usernames without regard to case, and the
  module keys a request on the name as written. A grant under
  `Name.Surname@` on a project where the instance holds `name.surname@`,
  the username having changed on Entra in its capitals alone, was
  planned as a creation REDCap refuses or stores twice, and the row
  stayed on `TRASPORTO_SCRITTURA_NON_CONFERMATA` or an internal error at
  every round, with a message to the owner. The round now sends it under
  the name the instance holds, which the module finds: nothing is
  written when the instance already says what the row asks, an update
  otherwise, and the register keeps the username of Entra. A person
  absent under every capitalization is created under the register’s name
  as before; if the instance holds two names that differ in capitals,
  the one written as in the register goes first. For the same reason an
  expired row whose person is still on the project under other capitals
  is no longer refused with `DATO_SCADENZA_NON_VALIDA` on its last day:
  it is compared with the instance as with the same capitals, `applied`
  with nothing written if it already says what the row asks.

- **A last day that has passed, on a person put back.** A row the
  channel closed `applied` with *Read back as* `absent` because its last
  day had passed and the person was gone, whose person somebody puts
  back by hand, used to get the message “the access has been granted”,
  with the same expiration or with another that the round writes back to
  the row’s, and the person cannot get in. The outcome message now says
  that the person is on the project but the last day of access of the
  request has passed and REDCap does not let them in
  (`mail_status_words()`), whether or not the channel wrote. The day is
  that of the round, UTC; a row without a readable expiration says what
  it said.

- **Shape of the release.** No dictionary or module changes. First the
  six columns in `UbepRapporto_CL` and in the report’s collection rule,
  and the read-only key of the mail service in the Key Vault, named in
  the inventory; then the package; then the channel’s job
  (`dev/runner-canale.R`, which passes `banchi`) and the report’s job
  (`dev/runner-rapporto.R`, which passes `suppressions`) in `/opt`. A
  new job with the old package stops on the unknown argument and leaves
  no record; the old channel job with the new package treats every bench
  as a production not read, and a round with a row to create stops it on
  `TRASPORTO_NOME_NON_VERIFICATO` for that round, with no harm. The four
  new alert rules, and `record-incompleto` of the report with
  `soppressioni_lette`, come after the first record that carries the
  columns. Back, the reverse: the jobs first, then the package. On a
  register whose rows are all sealed with their seal unmoved, with none
  waiting for an account and none revoked, the first round changes no
  outcome: no row is rebuilt from the log, no revocation takes the name
  carried out by the new way, and no name is asked of the productions.

## ubep.azure 0.25.0

A row the channel has carried out stays in view when it stops, and two
of the things that stopped it for nothing no longer do: the last day of
access passing, also when the person is taken off the project
afterwards, and the revocation of a pair the instance no longer holds.
The monthly report counts the rows executed and then stopped, and the
round settles by itself what asks nothing of anybody. The access e-mail
of a person whose contact is their UBEP address goes to their mailbox
and external address, or to the owner.

- **The monthly report sees the rows executed and then stopped.**
  Decided on 2026-11-10. Until 0.24.0 the report counted only the rows
  `active` and `applied`: a row the channel had executed and that then
  stopped, `held`, a `data_error` such as `DATO_AMBITO_NON_AUTORIZZATO`
  after its owner lost *User Rights*, a `transport_error` such as
  `TRASPORTO_IDENTITA_CAMBIATA`, left the report the month after, while
  the access executed stayed on the instance. Now every active row the
  channel has sealed counts, whatever its outcome
  ([`report_scope()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_scope.md)),
  and the report says the outcome beside it wherever an item lists it.
  The servers are asked about the account executed: the register’s when
  the seal did not move, otherwise the values `log_executed_values()`
  reads below the channel’s last seal
  ([`report_executed_register()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_executed_register.md));
  where the log does not say, the row counts without being judged on its
  access. The mail to IT has a sixth section, “Richieste ferme con un
  accesso eseguito”, with every sealed row that is not `applied`: the
  active ones, and the revoked ones whose revocation was not carried
  out, stopped at the gate, `held`, or on `DATO_COPPIA_CAMBIATA` or
  `TRASPORTO_IDENTITA_CAMBIATA`. Each comes with its outcome, whether
  the person has entered the server under the name executed, and the
  owner. A revocation the log says was carried out and then touched is
  not in it: the access is gone. Rows stopped on
  `TRASPORTO_ACCOUNT_DISATTIVATO` stay in their own section and out of
  the referents’ reports. The rows of an owner who left UBEP come back
  in “Richieste senza un referente”; a row listed in two sections of the
  mail to IT counts once in its subject and its first line. More
  referents can receive a report, and N and the all-clear can change.

- **An expired row nobody revoked stays in the count while it stands.**
  It is in force on the instance, and it is not judged on its first
  sign-in or on its year without access. To leave it out from the month
  after its expiration, the place is the `keep` line of
  [`report_rows()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_rows.md).

- **The report’s job passes the IT approvers.** `dev/runner-rapporto.R`
  reads `UBEP_APPROVATORI_IT` as the round’s runner does and passes it
  to `provisioning_report(approvers = )`: an approval decides which
  writes an execution covered. The job in `/opt` is replaced, after the
  package. A runner of 0.24.0 with this package reports those rows
  without the name executed, and the mail to IT says why; this runner
  with a package of 0.24.0 stops on the unknown argument.
  `UbepRapporto_CL` keeps its columns.

- **The person’s date survives a name written back.**
  [`report_person_since()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_person_since.md)
  dates the person from the newest run of executions carried out for
  that name, not from the newest write of `username`: a name the
  identity door or a referent wrote and then wrote back, with no new
  seal, no longer leaves the person undated and out of the first
  sign-in.
  [`log_written_value()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_written_value.md)
  is the one reader of a field’s value in the log, for the report and
  for the round.

- **The natural expiration of a row carried out is not an error.**
  Decided on 2026-11-10. Until 0.24.0 every round refused an active row
  whose *Last day of access* had passed, `DATO_SCADENZA_NON_VALIDA`,
  with a message to the owner and IT in copy, although the row had been
  carried out with that day and REDCap was already applying it on the
  access; the work instruction then asked for a date not yet passed, or
  none, and either reopened the access. The check now applies only to a
  row that would write a last day anew: never carried out, or changed
  after its seal. A row the channel carried out and nobody changed since
  (`validate_request(executed = TRUE)`,
  `register_to_desired(executed = )`) is compared with the instance as
  on every round: the same expiration is `applied` with nothing written
  and no message, and an expiration extended by hand on the project is
  written back to the row’s, which closes the access. On a pair the
  instance no longer holds under any capitalization of the username,
  somebody having removed the person after the last day, the row closes
  `applied` with *Read back as* `absent`, as a revocation already
  carried out does: nothing is written on the instance, no access is
  created and the person is told nothing, and at every round after it is
  the same row, with nothing written and no message. The owner gets one
  outcome message when the row settles so, which says that the person is
  no longer on the project and that the channel wrote nothing, not that
  an access was granted (`mail_status_words()`); for a row 0.24.0 had
  stopped on `DATO_SCADENZA_NON_VALIDA` it is the message that replaces
  the error. If somebody puts the person back by hand, the round
  compares the pair with the row: the same expiration is `noop`, another
  one is written back to the row’s, and the access closes. A row changed
  after its seal, or never carried out, is refused on a last day that
  has passed as before, whether or not the person is on the project. A
  date that is not a date is refused on every row. A person still on the
  project under a username that differs only in capitals, because it
  changed on Entra, is not a person removed: that row is refused on its
  last day as before. The monthly report keeps counting the row, as any
  expired row nobody revoked, until it is revoked.

- **A revocation on a pair already gone closes without the gate.**
  Decided on 2026-11-10. A revocation the gate refused with
  `DATO_AMBITO_NON_AUTORIZZATO`, the owner having lost User Rights on
  the project or its access to it having expired, stayed there for good,
  also once the person was no longer on the project. It now closes
  `applied` with *Read back as* `absent`, with no call to the instance,
  when the state the instance gave before the gate does not hold the
  pair and the row is one the channel carried out whose revocation is
  all that changed since: its seal, with `request_status` back to
  `active` or as it is, is the channel’s
  ([`seal_holds_but_revocation()`](https://ubesp-dctv.github.io/ubep.azure/reference/seal_holds_but_revocation.md)),
  the channel sealed the row while it was active
  ([`log_channel_seals()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_channel_seals.md)),
  and the username the round resolved is the one the register holds. The
  seal is the channel’s own in the owners’ log, with the channel’s
  account configured: the field alone, which an import writes, closes
  nothing. A request withdrawn before its person was created was sealed
  without ever granting an access, and stays at the gate. A pair still
  on the instance, a row never carried out, a revocation that also
  changes another field, or a username resolved differently stay as
  before; so does a revocation by another referent who does not manage
  the project, which waits for the owner, and once approved closes the
  same way. A revocation closed so does not pass the row to anybody. IT
  removes by hand a person still on the project, and the round after
  closes the row.

- **A revocation looks for the person whatever the capitals of the
  username.** REDCap compares usernames without regard to case, and the
  module’s state read answers with the name it stored. Matched as
  written, a person whose username changed on Entra in its capitals
  alone read as gone, and the revocation closed `applied` with the
  person still on the project. Whether the pair is there, and whether a
  revoke’s read-back still shows it, are now asked in any case
  ([`round_present()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_present.md)),
  and the revoke is sent under the name the instance holds, which the
  module plans on as written; if the instance holds two names that
  differ in capitals, the one written as in the register goes first. A
  revoke whose read-back still shows the person takes
  `TRASPORTO_SCRITTURA_NON_CONFERMATA`. Grants are compared as before.

- **The collision mail of a row already carried out sends to IT.** The
  mail no longer asks the owner to paste the username proposed into
  `distinct_username`: on a row the channel has carried out the round
  would stop on `TRASPORTO_IDENTITA_CAMBIATA` without creating the
  account. It says that the request is carried out, that another name
  written in the row changes nothing, and to write to IT, who checks the
  account on Entra. The seal read for it is the one the round believes
  (`seal_carried`). Rows never carried out get the mail of before.

- **`@READONLY-SURVEY` is not `@READONLY`.**
  [`dictionary_readonly()`](https://ubesp-dctv.github.io/ubep.azure/reference/dictionary_readonly.md)
  counts only the bare tag: on the form a field with `@READONLY-SURVEY`
  stays writable, and the comparison took it for locked. The dictionary
  of the package gives the same nine read-only fields as before.

- **The access e-mail of an internal contact goes where the account
  reads mail.** Decided on 2026-11-10. A *Contact e-mail* in the
  tenant’s domain is the UPN (decision 12), and for most accounts the
  UPN has no mailbox: Exchange Online refused the access e-mail with
  “550 5.4.1 Recipient address rejected: Access denied”, and from then
  on the mail service suppressed the address and dropped every later
  e-mail to it in silence, also after the person got a mailbox, while it
  answered 202 and `accessi_recapitati` counted it. The access e-mail of
  such a row now goes to the account’s `mail`, when it is not empty, and
  to its first address outside the domain: the first of `otherMails`,
  otherwise `officeLocation`, each read with
  [`directory_address()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_address.md):
  spaces, brackets, a `mailto:` in front, a trailing comma, semicolon or
  full stop, and quotes in pairs around the whole value are taken off,
  and what is left counts only when it has the strict form of an
  address, in lower case; nothing is taken off that could turn the value
  into another address
  ([`directory_mailboxes()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_mailboxes.md),
  [`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md)).
  Both come from the sweep the round already makes, with no new call to
  Graph; one message, both recipients, the same address once. With
  neither, it goes to the owner of the row, with a first line in each
  language asking them to tell the person, and to `UBEP_POSTA_COPIA`
  when the row has no owner, saying so. Either counts in
  `accessi_recapitati`. A message to the two recipients that the mail
  service refuses (`TRASPORTO_POSTA_RIFIUTATA`) is tried once more to
  the mailbox alone, the recipient it reached before; the two tries
  count as one message. Not on a transport that failed, which may have
  failed after the service took the message, and not under `redirect_to`
  (`UBEP_POSTA_A`). A row whose addresses the round did not read loses
  the message, counted as `accessi_persi` with `POSTA_ACCESSO_PERSA`,
  rather than tell the owner the account has nowhere to receive it.
  [`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md)
  takes more than one recipient. The access e-mail of an external
  contact, the welcome, the key and the outcomes are unchanged, and so
  are `redirect_to` and `dry_run`.

- **Shape of the release.** No dictionary, module or rule changes.
  Package first, then the report’s job in `/opt`; the reverse order
  stops the job on the unknown argument `approvers`. On the first round,
  an active row carried out whose last day has passed and that is in
  `data_error` with `DATO_SCADENZA_NON_VALIDA` goes back to `applied`,
  read back as `absent` when the person is no longer on the project, and
  a revoked row carried out that is in `data_error` with
  `DATO_AMBITO_NON_AUTORIZZATO` on a pair already gone closes `applied`
  with `absent`, each with one outcome message to its owner. From the
  first round, the access e-mail of a row whose *Contact e-mail* is the
  person’s UBEP address goes to the account’s mailbox and external
  address, or to the owner when the account has neither; access e-mails
  already sent are not sent again. The first monthly report after the
  installation can list rows the one before did not: the rows executed
  and then stopped.

## ubep.azure 0.24.0

A request the channel has carried out keeps the pair it was carried out
on: the instance, the project and the person.

- **A row carried out does not change its pair.** Decided on 2026-11-09.
  Until 0.23.0 a change made by the owner alone was carried out on the
  next round with nobody asked, and so was an approved one: a row whose
  instance, project or person changed after its execution was carried
  out on the new pair, and the old one stayed on the instance with no
  row to govern it, out of the monthly report and of the yearly review,
  since the round revokes only what a row asks to revoke. A revoked row
  moved to another pair took away an access it had never governed. Now
  every row the channel has sealed in its current life is compared,
  before the plan, with the pair its last execution carried out: the row
  as read when its seal did not move, since the channel’s seal covers
  it, and otherwise the values the owners’ log holds below the channel’s
  last seal (`log_executed_values()`). When `server` or `project_id`
  differ, or when somebody wrote the first name, the last name or the
  contact address and the round would now serve another account or
  create a person, the row takes `data_error` with
  `DATO_COPPIA_CAMBIATA`
  ([`pair_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/pair_change.md)):
  nothing is written on the instance, nobody is created, the row is not
  sealed again and its owner does not change. It holds whoever wrote the
  change, the owner included, and with an approval too: the code comes
  before `held`, since no approval can let the change through, and
  before the codes of the identity. Setting the fields back to the
  values carried out brings the row back as it was, a field brought back
  being no change; another person or another project is a new request,
  and this one is revoked once its fields are back. A corrected name or
  address that still resolves to the same username goes through as
  before. Rows never carried out are not concerned.

- **An account changed on Entra stops a row carried out, for IT.** On a
  row the channel has sealed, the round would serve another account than
  the one carried out, or create one, while nobody wrote the person in
  the row. The account was renamed: until 0.23.0 the round carried out
  the new name at once, with no `held` and no message, and the old login
  stayed on the instance. Or deleted: the round created it again under
  the same name, and on REDCap the new account found every right of the
  old one, those given by hand included, while Entra kept refusing the
  creation for as long as it held the deleted one. Or its first or last
  name was corrected so that the row no longer matched it: the round
  composed a free name and created a second account for the same person,
  key to the owner and welcome to the person. The row now takes
  `transport_error` with `TRASPORTO_IDENTITA_CAMBIATA`, with nothing
  written on the instance and nobody created. A revoked row that
  resolves to another account that exists takes it too: revoking that
  account would take away an access the row never gave. A revoked row
  whose person the tenant no longer holds, with nobody having written
  the person, closes as before, `applied` with `absent`, before any
  instance is asked: there is nobody to take the access from and nobody
  to create. The row goes on by itself when the round finds the account
  carried out again, a deleted account restored for instance; a rename
  that stays has no way out through the register in this version. A row
  whose resolution names nobody, `ambiguous` or a collision nobody
  answered, keeps the code of its identity as before.

- **The outcome messages of the two codes.** Both go to the owner with
  IT in copy, in Italian and in English. `DATO_COPPIA_CAMBIATA` says
  what the row asks for now (another instance, project or person), what
  was carried out (instance, project and username), who changed the row,
  that nothing moved on the instance, the two ways out, and that an
  approval is not one of them. `TRASPORTO_IDENTITA_CAMBIATA` says that
  the person of the request no longer matches, on Entra, the account the
  access was given to, that nothing changed on the instance, which
  account was carried out and which the round finds now, that IT checks
  the account and that the row needs no edit; it does not say that the
  row comes back by itself.

- **The oldest row of a pair keeps it, served or not.** The rows filed
  after the oldest on the same pair took `DATO_COPPIA_DUPLICATA` only
  among the rows the round was serving: with the oldest held, blind or
  stopped on its identity, a younger row on its pair was the oldest the
  round saw and was carried out on its own authority, and when the
  oldest came back the access followed whichever of the two stood. The
  rows the round does not serve now hold their pair too, the one carried
  out when it is known, otherwise the one they name under the username
  the round resolved; a row stopped because its pair moved holds the one
  it was carried out on. A revocation closed on a person the tenant no
  longer holds holds no pair: a request filed for that person when they
  come back creates them, as before.

- **`server` and `project_id` are read-only on the form once a row is
  applied.** The dictionary gives both
  `@IF([applied_seal] <> "", @READONLY, "")`. The Data Import Tool is
  not locked by it, and there the round’s rule acts. The comparison of
  the dictionary counts only a `@READONLY` that holds on every row,
  outside any `@IF`
  ([`dictionary_readonly()`](https://ubesp-dctv.github.io/ubep.azure/reference/dictionary_readonly.md)):
  the two fields stay intent fields, inside the seal, and no seal moves.
  A `@READONLY` of an outcome field wrapped in an `@IF` now reads as
  `DIZIONARIO_READONLY_CADUTO`.

- **A revoked row whose last day of access has passed is revoked.** The
  expiration of a revocation is no longer validated, since the
  revocation does not write it:
  [`register_to_desired()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_to_desired.md)
  drops `expiration` from a revoked row before validating it. Until
  0.23.0 the row took `DATO_SCADENZA_NON_VALIDA` at every round and the
  access stayed. An active row whose last day has passed is refused as
  before.

- **The monthly report is late from day 2 also when the month never had
  a whole reading.** For instance, when the log of an active row can
  never be read. Until 0.23.0 `referenti` was 0, the month read as
  complete and no alarm said otherwise. Now `dovuti_sconosciuti` holds
  when today’s reading is not whole and the file of the month’s dues is
  missing or does not read, and
  [`report_late()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_late.md)
  applies it from day 2 of the month, in Rome’s calendar. The record
  does not change.

- **The scope gate takes a User Rights whose expiration on the project
  has been reached as no rights.** REDCap’s expiration is the first day
  without access, so a permission expiring today or earlier is refused
  with `DATO_AMBITO_NON_AUTORIZZATO`: a referent whose access to the
  project expired cannot authorize requests through the channel,
  revocations of somebody else’s row included, as they could not by
  hand.
  [`round_rights()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_rights.md)
  carries `expiration` from the module’s `state`, of the current
  contract; an empty one is no expiration, and one that does not read as
  a date, on a permission that would grant, is
  `TRASPORTO_PERMESSO_NON_LEGGIBILE`.

- **Shape of the release.** Package and dictionary go in either order:
  the conditional tag is not compared, so 0.24.0 with the dictionary of
  0.23.0, and 0.23.0 with the dictionary of 0.24.0, both conform. Until
  the dictionary is imported the two fields stay writable on the form,
  and the round refuses the change all the same. The module and the
  contract do not change. On the first round after the installation a
  row changes its outcome only where the register already holds one of
  these cases: an active row carried out whose account was deleted or no
  longer matches the row, a younger row on the pair of an older one the
  round stops, a revoked row whose last day of access has passed
  (revoked now), a row whose author or owner has an expired access to
  the project (`DATO_AMBITO_NON_AUTORIZZATO`). An account renamed before
  0.24.0 was already carried out under its new name, and its row is not
  concerned. A row whose last execution carried out a change with no
  approval above it in the log, as before 2026-10-14 or by a correction
  of IT, is not concerned either while its seal does not move.

## ubep.azure 0.23.0

Phase 2 of the monthly report to the referents. It closes the two limits
phase 1 declared: the first sign-in was read from Entra, which says “has
signed in with the UBEP account” and not “has signed in on that server”,
and the third item, people with no access in more than a year, was not
checked. Both are now read from the server itself.

- **A new operation of the module, `accounts`, and contract 4.** It
  answers with the local account of each name asked: whether it exists,
  and the five dates `user_creation`, `user_firstvisit`,
  `user_lastlogin`, `user_firstactivity` and `user_lastactivity`, raw,
  with no verdict. It **only reads**, and only the names it is asked
  about: an empty list gives no rows, never the people of the server.
  Every name asked has an entry, absent ones too, so that “not in the
  answer” never has to mean “never signed in”. Names are compared
  without capitals and without spaces at the ends, since the register
  may carry `Carla.Inventata@...` where REDCap holds it in lower case.
  The times are written in the clock of the PHP that wrote them (Rome’s
  clock or UTC, depending on the instance), so the module converts them
  to UTC and answers in ISO 8601 with `Z`; an empty time and MySQL’s
  zero date are `null`, and a time that cannot be read makes the whole
  read a failure. **A failed read is an error, never an empty list**: it
  answers 500 with `INTERNO`, because an empty list would read as
  “nobody has signed in”. A call takes at most 500 names; above that the
  module answers 400 with `INTERNO` and the client splits. The surface
  fingerprint does not move, so the conformance is not to be redone.

- **The client accepts contract 4, and
  [`module_accounts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_accounts.md)
  only contract 4.**
  [`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md)
  accepts `1`, `2`, `3` and `4` on a read and `2`, `3` and `4` on a
  write, so a channel with modules at 3 and at 4 mixed keeps applying.
  This is the first thing that goes up in production, and it has to go
  before the modules: a module at 4 answers 4 to the state and to the
  writes too, and a 0.22.0 client would refuse them all.
  [`module_accounts()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_accounts.md)
  accepts only 4: a module still at 3 answers 501 with
  `contract_version` 3, and the answer is
  `TRASPORTO_CONTRATTO_DISALLINEATO` (“module not updated”) and not the
  `INTERNO` the old lists would have given. It splits the names in
  pieces of 500, drops the doubles, and asks nothing for an empty list.
  The guard of the report allows it as the only door to the instances:
  [`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md),
  [`module_state()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_state.md),
  [`module_apply()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_apply.md)
  and
  [`module_revoke()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_revoke.md)
  stay out of reach of
  [`provisioning_report()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_report.md),
  and a test follows every function it reaches.

- **The item “no first sign-in” is read per server, with Entra as a
  fallback.** One line per person and server, and not per person: a
  person asked for on two servers can have entered one and not the
  other. A pair enters when the row is active, applied, not expired,
  activated 30 days ago or more (the rules of phase 1), and the server
  says the person has never entered: no row, or no `user_firstvisit`. On
  a server that was read the server decides and Entra no longer counts:
  the server’s signal says exactly “on that server”, and a key reset by
  IT does not hide the person. On a server that was not read (off,
  module at 3, secret unreadable, error) the pair falls back on the rule
  of phase 1, and the line says so
  (`letto da Entra: il server non ha risposto`). An answer that leaves
  out a name asked, or has no usable `accounts`, is a server not read,
  never an absent person. **The line gives a date when the key is still
  the one of the creation** (the two dates of Entra coincide within 60
  seconds): the person must sign in by the last day the key is valid,
  from
  [`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md),
  after which the account is deactivated. The key is valid at least 60
  days from the creation or from the last reset by IT. When the dates
  differ the line says only that on that server the person has never
  entered, with no date and without saying whether they use the UBEP
  account: they differ for a person who has entered, for a key reset by
  IT, and for a key replaced when its time ran out, and Entra does not
  tell the three apart. A date already past is not written as a
  deadline: the line says that the date for the first sign-in has
  passed, that the key handed over may no longer be valid, and that a
  new one comes by replying to the mail of the key. The item still
  repeats every month until the person enters, with
  `segnalata anche il`, and keeps the “since N months”.

- **A new item, “no access in more than a year”, read from the server.**
  One line per person and server. A pair enters when the row is active,
  applied, not expired, activated more than 365 days ago, the server was
  read, the person is there with a `user_firstvisit`, and the most
  recent of `user_lastlogin` and `user_lastactivity` is more than 365
  days old, in the calendar of Rome. With both missing the last access
  is `user_firstvisit`. A person who has never entered is not here: that
  is the other item. The pairs are spelled out the month they pass the
  threshold; the months after, a line counts those already reported and
  still without access. A server not read leaves its pairs “not
  checked”, the line says so, and IT hears of it: an all-clear that
  covered an item nobody measured would say something false. The year
  counts from the channel’s first execution of the row, or from the
  birth of the account if later: since the channel writes from 15 August
  2026, no pair can appear before the second half of August 2027. The
  item has a subtitle and a “what to do”, like the first.

- **A new item, “expiring this month”, for information.** The active
  applied rows whose `expiration` falls after the day of the reading and
  by the last day of the month the report is sent in (Rome’s calendar),
  one line each: person, server, project, date. Read from the register,
  with no module. It does not count in the number of the subject.

- **The subject and the first line say how many.**
  `Tutto in ordine: accessi REDCap, <month> / All clear: REDCap access, <month>`
  or `Da guardare (N): accessi REDCap, <month> / To review (N): ...`,
  and the first line of the body `TUTTO IN ORDINE`, `DA GUARDARE: N`,
  `ALL CLEAR` or `TO REVIEW: N`. The number goes in brackets in the
  subject so that the first word tells the two forms apart in the list
  of the mail, and after the colon in the body so that it is not read as
  the first point of the list that follows. N counts the distinct people
  spelled out in the first two items. The order of the items is: no
  first sign-in, no access in a year, expiring, then the accesses
  granted. In the all-clear form the first says “none”; the second says
  “none” too or, with nobody spelled out, carries only the line of those
  already reported or that of the servers not checked; the expiring
  items show up when there is something, the accesses granted always,
  with “none” when there are none. The mail to IT has the same subject
  and first line (`Da guardare (N): rapporto REDCap per IT`).

- **A server not read does not stop anything, and goes to IT.** It is
  not in `errori`, does not touch `letture_complete`, and the report
  leaves anyway. The reads of the register, the logs, the directory and
  the ledger of the sends stay blocking, as they were. The mail to IT
  lists every server asked and not read, even when all that was asked of
  it was a stopped row, with the reason in words (module not updated,
  not reachable, secret unreadable or refused, error), how many pairs
  fell back on Entra and how many were left not checked. Without this a
  switched-off bench with rows on it, or the first step of the
  installation, would make every daily run fail. The runner reads the
  inventory of the instances with the module and their secrets as the
  round’s does: an unreadable secret is a server not read and the others
  are served anyway, and it stops if the inventory lists no instance
  with the module, which is a configuration to fix.

- **The mail to IT lists the rows stopped on a deactivated account,
  which closes the commitment of 0.22.0, “Until 0.23.0 the monthly
  report leaves out the rows stopped on a deactivated account”.** The
  report looks for the active rows whose outcome is `transport_error`
  with `TRASPORTO_ACCOUNT_DISATTIVATO` in the detail, wherever it stands
  among several codes. Since 0.22.0 every active row on a deactivated
  account ends here, so the section is also that of the accounts
  deactivated because a first sign-in never came. Each row says whether
  the person has ever entered that server, when the server was read. It
  is one section and not a count of “deactivated for no first sign-in”
  on its own: telling them apart needs `forceChangePasswordNextSignIn`,
  whose least privileged permission is one of write, and the two dates
  of Entra are not enough, since the replacement of the key comes before
  the deactivation. Why an account was deactivated is known to IT, who
  does it.

- **A month the report missed is sent late.** Until 0.22.0 a month that
  did not leave in full stayed `RAPPORTO_MESE_PRECEDENTE_INCOMPLETO` for
  good. Now the first run that manages to send goes through the months
  lost, oldest first, then does the current one. Only true runs recover:
  a forced month or a redirected run would write, in the real ledger of
  a lost month, a report sent to the test address, and the referent
  would never get it. Nor does it go before October 2026, the first
  month the report covers, nor before the oldest month with a file in
  the state directory: a state directory lost or made again would
  otherwise send a burst of late reports to every referent. A recovered
  report is
  `In ritardo, <month>: accessi REDCap / Late, <month>: REDCap access`,
  first line `IN RITARDO, <MONTH>`, and carries only the accesses
  granted in that month, read from the log as always: the other items
  depend on today’s state and would be the same in every mail, so they
  are only in the report of the current month, to which it points. The
  recipients are those due saved for that month, or else those computed
  today for it; it goes only to those not already in that month’s
  ledger, and is written there with the real date, as if it had left in
  time. A ledger or a set of due that cannot be read excludes that month
  and raises `RAPPORTO_INVII_ILLEGGIBILI` or
  `RAPPORTO_DOVUTI_ILLEGGIBILI`. A month still lost after the run is
  `RAPPORTO_MESE_PRECEDENTE_INCOMPLETO`.

- **The ledger of the sends remembers the person and the server.** For
  each report it keeps the pairs named in each of the two items, not the
  persons: `segnalata anche il` is per pair, and the count of those
  already reported in the second item needs it. The ledgers already
  written, with the persons alone, stay valid for **all** the servers of
  the person: the cost is a `segnalata anche il` that is true of the
  person and perhaps not of that server, never a loss. Of the second
  item it keeps the pairs spelled out and those already reported, not
  those not checked, which were not told. A list of persons of a shape
  the reader does not know makes the month’s ledger unreadable,
  `RAPPORTO_INVII_ILLEGGIBILI`, and does not read as empty: a ledger
  read wrong would send doubles or lose `segnalata anche il`. That code
  can now come from the ledger of a month before the covered one too,
  read to recover it: that month is left out, and the send of the
  covered month goes on.

- **The record keeps its columns and changes some values.** No new
  column, since one would need the collection rule updated before the
  installation. `istanze_non_lette` counts the servers asked and not
  read, and `voci_senza_accessi` the pairs of the second item spelled
  out, both fixed at 0 until now. `mese_completo` is computed on the
  **current month only**: the reports recovered count in `mandati` and
  `falliti`, but a run that recovers two months and sends one of the
  three due of the month would otherwise look whole. `in_ritardo` is
  true when the current month is not complete from day 2, or while a
  lost month is still missing a report. `giorno_di_invio` stays “today
  the report of the current month is due”: a run of recoveries alone has
  `mandati` above zero and `giorno_di_invio` false.

- **A 5xx of Graph with a JSON body is an uncertain creation.**
  [`directory_create_user()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_create_user.md)
  treated it as a refusal, `unconfirmed = FALSE`, and the next round
  could have created the account again. After a 5xx nobody knows whether
  the account was born: it is now
  `TRASPORTO_CREAZIONE_RISPOSTA_INATTESA` with `unconfirmed = TRUE`, as
  a 5xx without JSON already was, and the next round looks for it before
  creating it. A 429 and the other 4xx are as they were.

- **The module refuses in the same way a right secret and a wrong one
  from an address that is not allowed.** Until now the module checked
  the secret before the address and answered the two refusals with two
  messages (`secret rejected`, `address not allowed`), so from any
  address one could tell whether a secret tried was right. Now both
  checks are made and the answer is one: 403,
  `TRASPORTO_SEGRETO_RIFIUTATO`, message `not authorised`, whichever
  check failed. A caller that reads the message to tell the two cases
  apart has to stop; the code and the status are as they were, so the
  client does not change. The comparison of the secret is still
  `hash_equals`.

- **Shape of the release.** No dictionary to import, and the round and
  the observer are called as before. The order is what costs most to get
  wrong: first the package, then the module, then the rest. The package
  goes on the machine first, together with the job of the report in
  `/opt`: the new job reads the inventory and the secrets, and the old
  one with the new package would pass an empty list of servers, so that
  every server would be reported to IT as missing from the inventory.
  With the modules still at 3 the channel and the observer work as
  before, and the report sees every server as “module not updated”
  without failing, so a report sent in between already has the new form,
  with the pairs of the first item read from Entra and said so, the
  second item not checked, and the list of the servers for IT. Then the
  module of this version on the instances that are on, from the Control
  Center with *Change Version*, one first, checking that the shared
  secret stays, then the others. The benches that are off stay at 3.
  Last, a run by hand with a forced month and the post redirected, to
  read the record and the mails. A module at 4 before the package would
  have every answer refused by the 0.22.0 client, and the channel would
  stop applying.

## ubep.azure 0.22.0

- **The welcome and the message with the key give the date of the first
  sign-in.** A key handed over is valid for at least 60 days from the
  creation of the account, or from the last reset by IT, and an account
  nobody signs in to is eventually deactivated, never deleted. The
  welcome says by when to sign in for the first time, that after that
  date the key no longer works, and that an account without a first
  sign-in is deactivated and how to have it reactivated: through the
  referent first, then by replying to the welcome. The message with the
  key tells the referent to hand it over at once, by the same date, and
  to reply to it for a new key. The date is the day the account was born
  in the calendar of Rome plus 59 days, written `YYYY-MM-DD` like every
  other date in the messages
  ([`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md)).
  It is counted from the account’s own birth and not from the round:
  [`directory_create_user()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_create_user.md)
  now returns `created_at`, Graph’s `createdDateTime` when the answer to
  the creation carries it, otherwise the moment read just before the
  request left, which brings the date earlier if anything: a day late
  only across midnight, with the machine’s clock ahead of Graph’s, an
  accepted case. Whether the answer carries it is to be seen on the
  first real creation.

- **A new identity verdict, `disabled`.** One match on an account whose
  `accountEnabled` is false was `existing`, and the round granted the
  right and mailed the person an access they could not use. Now it is
  `disabled`, with the account’s UPN beside it: the row stops at the
  gate with `TRASPORTO_ACCOUNT_DISATTIVATO`, stays in the queue, and its
  outcome goes to the row’s owner with IT in copy. When the round has no
  owner to give, as when no row is admitted, waiting for its account or
  changed and the log is not read, it goes to IT alone, like every
  outcome without an owner. A held row stays held: its `identity` reads
  `disabled`, but its outcome is still the one that asks the owner to
  approve the change, and it stops on the account once the owner has
  approved. When IT has enabled the account again the next round finds
  it `existing` and goes on. A revocation is the exception and still
  reaches the instance, since taking a right away needs nobody to sign
  in. The channel never enables an account and asks for no new
  permission: `accountEnabled` was already in the sweep.

- **The outcome of a row stopped on `TRASPORTO_ACCOUNT_DISATTIVATO` no
  longer says it returns to the queue by itself.** It does not: the
  account has to be enabled again. The message says the account is
  deactivated, usually because the person never signed in, and that a
  reply to it gets the account reactivated by IT and a new key. The line
  on `TRASPORTO_` in general is unchanged for every other code.

- **A new person asked for on several rows in the same round is created
  once.** The name the resolution finds free is taken as soon as the
  first POST has made the account, and until now a second row waiting
  for the same name sent a second POST, on a name already taken. Now the
  round sends each name once, for the oldest row that waits for it by
  `record_id`, as for a repeated pair
  ([`creation_shares()`](https://ubesp-dctv.github.io/ubep.azure/reference/creation_shares.md)).
  Another row of the same person, with the same first name, last name
  and contact address, shares that account, its key, which goes to the
  referent of the oldest row, and its welcome; it takes the error of the
  creation if there is one, and next round finds the account and becomes
  `created` like the first. A row of somebody else with the same name,
  or of the same person with another address, waits: next round it meets
  the new account as a namesake, `ambiguous`, as before. Taking the next
  free name at once would make a second account for a person who may
  already have one.

- **A referent answers a collision from the register.** On `collision`
  the composed username belongs to an account with a different first or
  last name, and until now the answer went to IT by mail. The register
  gains the field `distinct_username`, *Another person: create this
  username*: when the account is not the person the row is for, the
  referent pastes into it the proposal the row carries in `username`,
  and the next round creates the account under that proposal as it
  creates an `absent` one, with the key to the owner and the welcome to
  the person; the round after, the row becomes `created` and the access
  message leaves. For the same person the field stays blank, and the row
  is corrected, or IT corrects the account. The answer holds only when
  it equals the proposal of that round, folded as addresses are
  ([`collision_answered()`](https://ubesp-dctv.github.io/ubep.azure/reference/collision_answered.md)),
  and only when written after the round wrote the proposal
  ([`log_answer_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_answer_stands.md)):
  an answer filled in when the row was filed, or imported already
  filled, does not, and the message and the field’s note say to empty
  it, save, and paste it again. It is an intent field, so whoever writes
  it is an author of the row: an answer by somebody other than the owner
  waits for the owner or IT, and the gate judges the rights of whoever
  wrote it. The field is read on `collision` alone and is never the name
  created: the channel never ties a row to an existing account on the
  referent’s word. Namesakes, `ambiguous`, still go to IT by mail.

- **The code of a collision carries the proposal**,
  `DATO_IDENTITA_IN_COLLISIONE:<proposal>`, as `SIGILLO_DIVERSO:<seal>`
  carries its seal. When the proposal moves, because the name was
  corrected or the suffix was taken meanwhile, the outcome changes and
  the message leaves again with the new one; with the bare code nobody
  would be told. The message names the username that is taken, writes
  the proposal on a line of its own, and explains the two answers.

- **An intent field added after the first seals enters the seal only
  when it holds a value**
  ([`register_late_seal_fields()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_late_seal_fields.md)).
  The seal is a hash of the intent fields, and `distinct_username`, even
  empty, would have moved the seal of every row: on the first round
  after the import every row ever carried out would have read as changed
  with nobody on record, been held, and had its owner mailed. Empty, the
  seal is the one written before the field existed, bit for bit; filled,
  the field enters after the others as its name and its value. A test
  fails while an intent field is neither among those sealed from the
  start nor in the list.

- **Tests pin the way out of a row stopped on a stray write of
  `owned_by`.** A write of `owned_by` with no author, or one of the
  channel with another field beside it, leaves the owner unknown, and
  the round writes nothing that would release the row. A write of
  `owned_by` alone with the channel’s token, above the stray one, does:
  it is what IT does by hand, with two imports when the field already
  shows the owner, since REDCap logs no import that leaves a value as it
  was. One rare case stays stopped by design (decided on 2026-10-27): a
  stray write that lands inside a round, between its reading of the log
  and its seal, and ends below the second-to-last seal. The way out is
  to delete the row and have a referent create it again.

- **A test pins how an account is born.** The creation sends
  `forceChangePasswordNextSignIn` true and no license, in a single call
  to Graph; the test fails if either changes.

- **The register’s dictionary changes, so this release touches the
  schema.** The `identity` field gains the choice `disabled`, and
  `distinct_username` follows it: 22 fields. The packaged dictionary and
  the live one have to change together. The new package on the old
  dictionary stops the round on `DIZIONARIO_CAMPO_ASSENTE` and
  `DIZIONARIO_SCELTE_DIVERSE`, the old package on the new one on
  `DIZIONARIO_SCELTE_DIVERSE`, and in either order the round grants
  nothing until both are done. Import of the dictionary and installation
  in the same window, with the round stopped in between. The runners
  call the package as before, and the round record gains no column.

- **The first round after the installation writes to some owners.**
  Every active row whose account is deactivated, `applied` ones included
  and held ones excepted, becomes `disabled` with
  `TRASPORTO_ACCOUNT_DISATTIVATO`, and its outcome leaves once, to the
  owner with IT in copy: IT should hear of it before the release. Every
  row stopped on a collision changes its detail, which now carries the
  proposal, so its owner receives the message again, with the two
  answers. No seal moves: the new field is empty everywhere.

- **Going back to 0.21.0 is a single act too**, with the old dictionary,
  since the old package stops on the new one. On 0.21.0 a deactivated
  account is `existing` again: the rows waiting on
  `TRASPORTO_ACCOUNT_DISATTIVATO` are granted, and their people mailed
  an access they cannot use. A row created from an answered collision
  was sealed with the answer inside, and 0.21.0 seals without it: the
  row reads as changed with nobody on record, and waits for its owner.
  The old dictionary takes `distinct_username` and the choice `disabled`
  away from the rows that carry them: 0.21.0 writes the verdict again by
  itself on its first round, and an answer to a collision has to be
  given again if 0.22.0 comes back.

- **Until 0.23.0 the monthly report leaves out the rows stopped on a
  deactivated account.** It reads the active rows whose outcome is
  `applied`, and a row that becomes `transport_error` on
  `TRASPORTO_ACCOUNT_DISATTIVATO` is no longer one of them: its owner
  does not find it in the report, and IT does not find its person among
  the accounts disabled on Entra. Until then the outcome in copy to IT
  is what tells.

## ubep.azure 0.21.0

- **[`build_ps1_from_xlsx()`](https://ubesp-dctv.github.io/ubep.azure/reference/build_ps1_from_xlsx.md)
  is defunct.** Every instance is now linked to the authorization
  channel, and `jobTitle` is no longer a channel, so the function stops
  at once with an error that says so instead of building the `.ps1`
  scripts. It stays exported, so that an old call fails with the
  explanation. The internal helpers it called are untouched.

- **The note of `approved_seal` in the register’s dictionary says that
  approving hands the row over.** Whoever approves a change hands the
  row to whoever wrote it last, unless it is only a revocation: the
  change is carried out with the rights of its author, and from then on
  the row is theirs. The approval mail said so already. The note is to
  be updated on the live project together with the one of `seal_state`.

- **A row passes to the last referent whose change was approved and
  carried out.** Until now a row stayed with its creator for good, and a
  creator who lost *User Rights* on the project, or left UBEP, could not
  have a colleague’s change carried out even when they approved it
  (decided on 2026-10-16). Now the referent whose change the round
  carries out becomes the owner of the row, IT accounts included, and
  with the row go the gate on the rights, the approval of later changes,
  the outcome and the key, and the monthly report. A revocation does not
  move the row, free or approved: so a revocation by the owner followed
  by a change approved from another referent passes the row to that
  other, and a revocation alone leaves it where it is. When several
  accounts wrote since the last execution, the writes still in the row
  count (decided on 2026-10-17): the gate judges the rights of every
  author who counts, not those of whoever approves, and the approval
  comes from the last owner or from IT. The way out of a write by
  someone without the rights is for the owner to change the value and
  put it back, since REDCap logs no write that leaves the value as it
  was. The message of a held row says so: once approved, the change is
  carried out only if whoever wrote it holds User Rights with Full
  Access on the project, and approving somebody else’s change hands the
  row over, unless it is only a revocation. The notes of the register’s
  `seal_state` and `approved_seal` fields, which still speak of the
  creator, are to be updated on the live project.

- **`owned_by`, written by the channel and believed only from the log.**
  A new read-only field of the register holds the row’s owner. The
  import right is open to the referents, so the value is never trusted:
  the owner is the value of the newest `owned_by` written by the
  channel’s account in the event log, or the creator when the channel
  has not written one
  ([`log_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_owner.md),
  [`log_next_owner()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_next_owner.md),
  [`register_owner_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_owner_import.md)).
  **The field has to be added to the register before the package is
  installed**: 0.20.1 tolerates it (`DIZIONARIO_CAMPO_IN_PIU`), 0.21.0
  without it stops (`DIZIONARIO_CAMPO_ASSENTE`). At the first round
  every row whose owner is established receives it.

- **The channel’s account is configured.**
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  and
  [`provisioning_report()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_report.md)
  take `channel_account`, and `dev/runner-canale.R` and
  `dev/runner-rapporto.R` read it from `UBEP_CANALE_UTENTE`, which is
  now **required** by both jobs: without it they stop and say so.
  Recognizing the channel by what it writes would make a referent who
  imports `owned_by` on a colleague’s new row the only “channel” of that
  row. With the package default, `NULL`, no write of `owned_by` is
  believed and no row passes. Both job copies in `/opt` are to be
  replaced together with the package. With the account configured, what
  any other account writes in the channel’s fields is ignored (decided
  on 2026-10-17): a referent who imports a CSV carrying the channel’s
  columns neither stops the row nor takes it, and only a write of
  `owned_by` with no author, above the channel’s newest, leaves the
  owner unknown. The seal comes from the log too: whether a row changed
  is judged against the last `applied_seal` the channel wrote, not
  against the field, so a referent who changes a row and imports the
  seal of the changed row has the change held for the owner, and a row
  the channel never sealed is a row never carried out.
  `UBEP_CANALE_UTENTE` (and `channel_account`) takes more than one
  account, separated by commas: when the account that holds the token
  changes, list the new one and the old one, and the old one’s writes,
  its passages of a row among them, stay believed while it is listed.

- **Three new error codes in the round’s record.** All of them say that
  the event log and the register’s fields do not agree, and none grants
  anything. `TRASPORTO_REGISTRO_CANALE_ASSENTE`: the register is sealed
  and none of the listed accounts has written in its log, so the round
  stops before judging any row; the name is typed wrong, or the old
  account was dropped before the new one wrote.
  `TRASPORTO_PASSAGGIO_NON_REGISTRATO`: a passage whose new owner the
  field already showed, written by an import, could not be put in the
  log (the round writes the owner of today first and the new one after,
  so that REDCap logs both), and the log keeps the old owner. And
  `TRASPORTO_SIGILLO_NON_REGISTRATO`: an applied row’s field already
  holds the seal the round writes while the channel’s last seal in the
  log is another, so the row is read and carried out again every round,
  without mail; changing the field’s value by import lets the next round
  write and log the seal.

- **`UBEP_POSTA_COPIA` is required with the mail on in the channel’s
  job**, `dev/runner-canale.R`, not in the report’s. The outcome of a
  row whose owner is not established goes to IT alone, and without the
  address it would not leave.

- **The fallback to `requested_by` is gone.** The outcome of a round
  that has no owner to give (sweep of the tenant failed, creation log or
  owners’ log unreadable, no row to judge, a log that does not name the
  row) goes to IT only, with the sentence
  `referente della riga non stabilito`. The key never reaches anybody
  but the established owner. The round’s mail to the owner, and the
  welcome, name the owner and not the creator.

- **A mail tells the person when they have the access.** When the round
  grants a right (`creato`, confirmed by the read-back) the person
  receives an access message with the instance, the project, the role,
  the group if any, the last day of access and who answers for the
  project. It does not leave for an updated right, a revocation, an
  access already in place (so not when a bench is switched back on) or a
  simulated round, and it goes to `contact_email` with nobody in copy.
  It is not retried: a lost one counts in the new `accessi_persi` (and
  `accessi_recapitati`), with the error `POSTA_ACCESSO_PERSA`. **Release
  order:** the two columns first in the `UbepCanale_CL` table and its
  collection rule, then the package, and last, after a record that
  carries them, the alarm on `accessi_persi > 0` and the
  incomplete-record alarm with the two columns.

- **The welcome sends the questions to the right place.** It no longer
  promises the access itself “within four hours” and then goes silent:
  it says that another e-mail will come when the access is ready,
  normally within four hours (as before, only when the instance’s
  address is known). And it sends the person to the owner first for any
  problem, and to IT second, as the first sign-in instruction does.

- **The monthly report goes to the owner.** Each row is attributed to
  its owner as the month covered ended (the newest `owned_by` of the
  channel up to that moment, or the creator), so the list of who is due
  does not change between two attempts. `senza_creatore` keeps its name
  and now means “without an established owner”.

## ubep.azure 0.20.1

- **The round’s mail to a referent goes to the row’s creator.** The
  outcome of every row, and the key of an account the round has just
  made, went to `requested_by`; only a held row’s message went to the
  creator the log names. On the form the two agree, because `@USERNAME`
  fills the field in; the Data Import Tool writes it as the CSV has it,
  measured on 2026-09-02 and again on 2026-10-16, and the round does not
  write it back. An import that left the field empty lost the key,
  `POSTA_CREDENZIALE_PERSA` on an account nobody could get into, and
  kept the outcome out of the register on `POSTA_SENZA_DESTINATARIO`;
  one that named another address sent the key and the outcomes there, to
  the person themselves if the file said so. Both now go to the creator
  ([`mail_referent()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_referent.md)),
  the referent the gate judged, and the welcome names the creator as the
  one who hands the key over. The round still writes nothing into the
  request’s fields: the creator travels in memory, as it does to the
  gate. The monthly report already went to the creator, and does not
  change.

  `requested_by` remains the fallback for a row without a creator. No
  key reaches it, since a row whose creator the log does not name stops
  on `TRASPORTO_AUTORE_NON_LEGGIBILE` and nobody is made for it. An
  outcome can, on a round with no creator to hand: the sweep of the
  tenant failed, the creation log could not be read or does not name the
  row, or no row needed judging. The 0.16.0 entry kept the notifications
  on `requested_by` because nobody held the import right; that right is
  to be opened to the `referente` role, and this comes first.

## ubep.azure 0.20.0

- **A monthly report to each referent, phase 1.** Decided on 2026-10-15.
  Once a month every referent receives what is new or unexpected about
  the requests they created, and not the list of all their accounts: the
  accesses activated in the month, for information, and the people who
  have not signed in a first time 30 days or more after their access was
  activated. The third item, people with no access in more than a year,
  needs the module and comes with phase 2; until then the mail says it
  was not checked, since an all-clear that covered it would say
  something false.
  [`provisioning_report()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_report.md)
  runs it, and **it reads and sends mail, and nothing else**: it does
  not write in the register and does not touch Entra, and a guard
  follows every function it reaches to keep it so.

  A request belongs to whoever created it, as the creation log says, the
  same person the round asks to approve a change; a person asked for by
  two referents is in both reports, each with their own rows. Only
  active and applied rows count. The date of activation is the channel’s
  first write of the seal in the row’s log, not `outcome_at`, which
  moves at every outcome; a row executed again after a change is listed
  as modified, and a new one says whether its account was new: Entra
  made it no earlier than the minute the row was made. Not from
  `identity`, which the round turns from `created` to `existing` one
  round after the creation, so every account the channel made would have
  read as an old one (measured in production on 2026-10-16). The log is
  filtered by record here too, although `exportLogging` was measured on
  2026-10-16 to honor the parameter, and read from the row’s newest
  creation on, as the round reads it, since the register reuses ids; it
  is in Italian time, measured again the same day, as the month is cut.

  Whether a person has signed in is read from Entra with the permission
  the round already holds: an enabled account whose
  `lastPasswordChangeDateTime` is within 60 seconds of its
  `createdDateTime`
  ([`report_tolerance()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_tolerance.md),
  one constant) has never been entered, since the round creates accounts
  with the change of key forced at first sign-in. The tolerance was
  confirmed on 2026-10-16 over the enabled accounts of the tenant: the
  accounts known never to have been used at 0 seconds, none between 1
  and 30. A key reset by IT hides the person, and phase 2 removes that.
  The 30 days run from the person and not from the row: from the later
  of the channel’s first execution after the newest write of `username`,
  and the birth of the account on Entra
  ([`report_person_since()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_person_since.md)),
  so a username corrected by a modification, or an account made again,
  does not inherit somebody else’s months. The item names the earlier
  reports of the same referent that named the person, and how many
  months it has been.

  Two forms, told apart by the first word of the subject:
  `Tutto in ordine`, or `N da guardare` with N the people listed.
  Italian above, English below, IT in copy at the address of
  `UBEP_POSTA_COPIA`. What has no referent to go to (a creator the log
  does not name, or whose account is disabled or missing; a person whose
  account cannot be judged; a row the log does not date, told apart as
  having no seal by the channel or seals by two accounts) goes in one
  mail to IT, at the same address, only when there is something in it. A
  referent whose people went to IT without being judged is told how many
  in a line of its own, which changes neither the verdict nor the number
  in the subject.

- **The report is a job of its own, run every day.**
  `dev/runner-rapporto.R`, beside the round’s and the observer’s. A log
  alert looks back two days at most, so the job runs daily: it reads,
  computes and leaves a record every day, and from the 1st it sends the
  previous month’s report to whoever has not had it yet. A ledger in the
  unit’s state directory, one file per month, says which reports left
  and which people they named; it is written after a send, so a failed
  write costs a duplicate and never a loss. A day on which anything
  could not be read sends nothing, and judges the month on the reports
  the last whole reading found due, kept beside the ledger; with none on
  record the month is not called late. Only the covered month’s ledger
  stops the post: an earlier one that does not read costs its people the
  sentence on earlier reports, and the record
  `RAPPORTO_STORICO_ILLEGGIBILE`. A report of the month before still
  unsent on the 1st is not sent any more, and the record carries
  `RAPPORTO_MESE_PRECEDENTE_INCOMPLETO` while it is missing.

  The post is off by default (`UBEP_RAPPORTO_POSTA`), and
  `UBEP_RAPPORTO_POSTA_A` redirects it for a field test; they are not
  the round’s two, so a redirect for the report leaves the round’s
  outcomes alone. `--mese AAAA-MM` forces the month for a run by hand;
  it is an argument so that it cannot be left on in the environment the
  jobs share. Neither a redirected run nor one with a forced month
  writes the real ledger: a field test at the end of October would
  otherwise make October read as sent, and nothing would leave on the
  1st of November. A redirected run keeps a ledger of its own, so the
  timer of a field test does not send everything again every day; a run
  with a forced month writes nothing, and with the post on it requires
  the redirect.

  The record goes to its own table, through `UBEP_DCR_RAPPORTO` and
  `UBEP_STREAM_RAPPORTO`, with the columns of the design
  ([`report_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_record.md)).
  `mese_completo` is the design’s `gia_mandati + mandati == referenti`,
  and `in_ritardo` is computed here and not in the query, so a test
  covers it: from the second day of the month, with the month not
  complete.

- **The register’s door refuses a write that was not declared.**
  [`register_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_call.md)
  is the door every reading of the register goes through, and a call
  with `action = "import"` wrote through it all the same, unseen by a
  guard looking for the writers by name. It now refuses `import`,
  `delete` and `rename` unless the caller passes `writes = TRUE`, which
  only
  [`register_field_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_field_import.md)
  does. The round writes as before.

- **The sweep asks for `lastPasswordChangeDateTime` too.** One more
  field in
  [`directory_fields()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_fields.md),
  which builds the select and names the columns, so the round’s sweep
  carries it as well. The resolution does not read it, and it asks for
  no permission beyond `User.Read.All`.

- **Shape of the release.** No dictionary to import, and the round and
  the observer are called as before, so their jobs stay as they are.
  What is new is outside the package and goes in this order: the table
  and its collection rule, before anything emits; the four variables;
  the package, and the new job in `/opt`; its unit and daily timer; a
  run by hand with a forced month and the post redirected; the three
  alarms, after the first record. The post is switched on last.

## ubep.azure 0.19.0

- **A change to a request waits for whoever created it, and only for
  them.** Decided on 2026-10-14. A request belongs to its creator: a
  change the creator made alone is carried out on the next round and
  sealed again, with nobody to ask. A change in which anybody else had a
  hand holds the row until the creator pastes the current seal into
  `approved_seal`, and an approval from anybody else, whoever made the
  change included, does not count. A later edit by the creator does not
  clear somebody else’s change either: it does not say the creator saw
  it, and the approval is the act that does.

  The creator is the account REDCap authenticated when the row was made,
  read from the creation log as the scope gate already reads it, and not
  `requested_by`. The gate checks that account’s rights on the project
  every round, so whoever approves has had their rights checked, and
  nobody else’s rights need to be. Until now any referent other than the
  author could approve, including one with no rights on the project at
  all.

  The rule lives in one function,
  [`change_needs_approval()`](https://ubesp-dctv.github.io/ubep.azure/reference/change_needs_approval.md),
  and has one exception, a revocation by somebody who manages the
  project (below).

  Rows held today change with the release. An approval already pasted by
  somebody other than the creator stops counting, and the row stays held
  until the creator approves.

- **An approval counts once, and only after what it approves.**
  `approved_seal` is never blanked, so an approval the round had already
  carried out approved again any later change that brought the row back
  to the same content: a role set to admin by somebody else and
  approved, set back by the creator, set to admin again, was granted
  with nobody asked; a request the creator revoked came back the same
  way. And a seal pasted before the change it names, which can be
  computed in advance since it is a public hash of the intent fields,
  approved that change as soon as it was made. An approval now counts
  only when it stands above the round’s last execution and above every
  change by somebody other than the creator, in the row’s log
  ([`log_approval_stands()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_approval_stands.md)).

- **A change made while the round runs is not the creator’s.** The round
  seals the row it read at the start and writes the seal last, so an
  edit made while it swept the tenant and talked to the instances landed
  below the seal, dropped out of the authors, and was carried out with
  the creator’s next edit. The round now also reads the stretch between
  the last execution and the one before it: a change by anybody else
  there counts, unless the creator’s approval of the seal that execution
  wrote stands above it
  ([`log_uncovered_authors()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_uncovered_authors.md);
  [`log_pending_authors()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_pending_authors.md)
  is what the rule now judges).

- **A request not applied yet is protected too.** A row with no seal,
  just filed or left in the queue by a transport or data error, could be
  changed by anybody and the round carried it out on its creator’s
  authority, without reading its log. The round now reads the log of
  every row not applied yet that it could act on and whose creator it
  knows, and applies the same rule; a log that names nobody says nobody
  changed it, since there is no seal that moved, and a log that cannot
  be read stops it on a transport code (below). It costs one call per
  waiting row for each round it waits. Setting the fields back does not
  release such a row, since the other change stays in its log: the
  message carries the seal of the restored version for the creator to
  paste.

- **Who made a change is read from the row’s whole log.** The round
  asked for the last 24 hours of the whole register: an edit older than
  that fell out while the approval that followed it stayed in, the
  change had no author, and its author’s own approval passed for
  somebody else’s. It now asks for the changed row alone, all of its
  history, one call per changed row (or row not applied yet) and none on
  the ordinary night. If an instance ignored the `record` parameter the
  answer would be the whole log, and the round would still read only
  that row’s events from it. `log_since()` is gone.

  What counts is the people who wrote an intent field after the round
  last wrote the row’s seal, which is the mark of its last execution.
  The round’s own writes do not count. It writes back the username it
  resolves before it reads the log, and `username` is an intent field,
  so until now the channel became the author of the change and anybody
  else, the real author included, its approver. The channel’s account is
  recognized without configuration, as the one that wrote the fields
  only the channel writes, and by account rather than by event, since
  REDCap logs only the fields an import changed.

  A change whose authors the log cannot establish holds the row: two
  accounts writing what only the channel writes, an intent write with no
  author. A log that does not answer, or a creator it does not name, is
  a different case (below).

- **Only the row that stands now is read.** REDCap reuses the ids of
  deleted records, and a row’s log, asked with no window, also holds the
  earlier lives of its id: the register was emptied on 2026-09-01, and
  the requests filed since take, one after the other, the ids the field
  tests had. Read whole, a change somebody else made to a field test
  after its seal held the new request on its first round, as if another
  referent had changed it. The round now reads a row’s log from its
  newest creation on
  ([`log_current_life()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_current_life.md),
  through
  [`log_of_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_of_record.md),
  so for every question it asks of the log). Only the creation cuts: the
  wording of a deletion was never measured. A log that holds no creation
  is read whole, as before, and the round stops the row anyway, since
  the creation log does not name its creator either.

- **A log that cannot be read reaches the round’s record.** Both log
  questions, the creations and the history of a changed row, left their
  `TRASPORTO_` code behind when they failed: the row was held, and
  nothing said why. The code now goes into `errori`.

- **A held row’s message goes to its creator, and follows a second
  change.** It went to `requested_by`; it now goes to the creator the
  log names, the only referent whose approval counts. A held row always
  has its creator read now. It names who changed the row, and says that
  only the creator, or IT, can approve.

  The outcome detail of a held row now carries the seal to paste,
  `SIGILLO_DIVERSO:<seal>`. A second change to a row already held left
  its outcome as it was, so the round saw nothing to write and the
  creator kept a seal that approved nothing any more; the seal moves
  with the row now, the outcome reads as changed, and the message leaves
  again with the new value. The seal is computed on the row as the round
  leaves it, with the username it has just written, which is the row the
  creator pastes it into. On the first round after the install every row
  held today changes detail, and its creator receives one message.

- **A revocation by somebody who manages the project does not wait.**
  Decided on 2026-10-15. Somebody else’s withdrawal of a request is
  carried out without its creator when everybody other than the creator
  who had a hand in it holds User Rights with Full Access on the
  project: taking an access away grants nothing, and they could have
  done it by hand. Narrow on purpose
  ([`log_revocation_only()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_revocation_only.md)):
  the row asks for `revoked`, and what the others wrote is that and
  nothing else; a withdrawal that also moves the role, the person or the
  project waits for the creator. The rights come from the instance, so
  such a row is not held before the plan: it stands provisionally and
  the gate decides on the rights of whoever touched it
  ([`scope_withdrawal()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_withdrawal.md)).
  One who does not manage the project sends it back to wait for the
  creator, as `held`; a permission that cannot be read keeps it queued
  on `TRASPORTO_PERMESSO_NON_LEGGIBILE`; the creator’s own rights are
  asked only when the creator had a hand in it. Only a row with a person
  to take the access from reaches the gate: a revoked row whose person
  the tenant no longer holds is settled before any instance is asked, so
  it waits for the creator as before.

  A revocation alone is never counted as a change the last execution
  left uncovered
  ([`log_uncovered_authors()`](https://ubesp-dctv.github.io/ubep.azure/reference/log_uncovered_authors.md)):
  it grants nothing, and counted it made the creator approve the
  reactivation of their own request after a manager’s free revocation.

- **IT approves as the creator does.** Decided on 2026-10-15, so that a
  request whose creator has left UBEP does not wait for ever and keeps
  its creator on record.
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  takes `approvers`, the REDCap usernames whose approval counts on any
  row, under the same three conditions as the creator’s; the runner
  reads them from `UBEP_APPROVATORI_IT`, comma separated, on the machine
  and never from this repository. Without the variable only the creator
  approves. An approval by IT also covers, below the execution it led
  to, the change it approved, as the creator’s does; and the list is
  compared without regard to case, so a capital letter typed on the
  machine does not void it. The scope gate still asks the creator’s
  rights, so no approval carries the row of a creator who no longer
  manages the project.

- **A changed row whose log cannot be read is a transport error, not a
  held row.** It took `held`, and its message asked for a seal to paste
  with “Edited by: not established”, sent to `requested_by` when the
  creator was the unreadable part, while saying it went to the creator.
  Nobody could approve it: there was no creator to ask, or no log to
  check the approval against. A changed row whose own log could not be
  read, or whose creator the log does not name, now takes
  `TRASPORTO_AUTORE_NON_LEGGIBILE`, the code the gate already gives a
  row with no author: it is not applied, it comes back next round, and
  the message says the failure is ours. The register’s own code still
  goes into `errori`.

- **A person is validated before their account is created.** The row is
  checked under the name the round would create, so a past expiration
  gives `DATO_SCADENZA_NON_VALIDA` and a second row for the same pair
  gives `DATO_COPPIA_DUPLICATA` on the younger one; and the instance
  rehearses the grant as a dry run, which tells whether the role and the
  group exist. A row that fails takes its `DATO_` code and nobody is
  born. Until now the account was made, the welcome and the key left,
  and the error came one round later.

- **A person to create on an instance that does not answer** now waits
  as a transport error under the instance’s code, as a pair does,
  instead of staying `pending` with no code and no limit.

- **With writing on and the post off, the round creates nobody**: the
  key has no road out. The row waits, and the round’s errors carry
  `TRASPORTO_CREAZIONE_SENZA_POSTA` whenever somebody would have been
  created.

- **A creation whose answer was lost counts as a lost key and a lost
  welcome**, in the same round, so the alarm on the lost key fires: the
  account may have been born with a key that died with the process, and
  the next round would have found it and applied it with nobody holding
  the key. The cost is an alarm for an account never made, when the
  request did not reach Graph.

- **The approval field shows on a held row not applied yet.** Since a
  row not applied yet can be held, `approved_seal` and `seal_state` show
  when the row carries a seal or its outcome is `held`; shown beside a
  seal only, the field to paste the approval into was hidden on exactly
  that row, and it could not be approved from the form. Their notes say
  that IT approves too.

- **Release.** An install, and an import of the dictionary on the
  register: the branching logic and the notes of `seal_state` and
  `approved_seal` changed. The dictionary comparison reads neither, so
  the two can come in either order and nothing drifts meanwhile; but
  until the import a held row not applied yet has no field to paste its
  approval into. No new column in the round’s record, so the collection
  rule stays as it is. The runner passes `approvers` now, so its copy
  under `/opt` has to be replaced, and `UBEP_APPROVATORI_IT` set in the
  unit’s environment; a runner left as it was keeps the creator as the
  only approver. The register’s service account still needs REDCap’s
  **Logging** privilege, as it has since row protection.

  On the first round after the install every request still waiting to be
  applied costs one log call, and one changed by somebody other than its
  creator is held. A row applied before the release whose last execution
  carried a change by somebody else that its creator never approved, for
  instance one another referent approved under the old rule, is held at
  its next change, until its creator approves.

## ubep.azure 0.18.0

- **The welcome message says where REDCap opens.** It carried the user
  name and the steps of the first sign-in, and not the instance: on the
  first real request of the pilot the link had to be added by hand. It
  now names the address of the row’s instance, and says that access to
  the project normally follows within four hours, which is the cadence
  of the round. The address is not composed from `server` and is not
  written in this repository: the round already receives the inventory’s
  map from instance to host, and now passes it on to the post. A row
  whose instance the map does not name gets the welcome without those
  two lines, since a missing address is no reason to lose the message.
  The message with the key still carries no context: no instance, no
  project, no role, nobody in copy.

- **A welcome that did not leave is now counted.**
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  discarded what the send of the welcome returned, so a lost welcome
  reached neither the telemetry nor an alarm. The round record gains
  `benvenuti_recapitati` and `benvenuti_persi`, beside the two counters
  of the key and not added to `posta_fallite`, and a failed send, a
  missing address included, adds `POSTA_BENVENUTO_PERSO` to the errors.
  Like the key, the welcome is not retried: the account is already born
  and the round does not create it twice. Nor does a lost welcome hold
  its row back, which would keep the outcome out of the register without
  sending the welcome again.

- **The message with the key says how to hand it over.** Another channel
  if there is one, otherwise a new message with the key alone, written
  by the referent to the address they know from their own correspondence
  rather than the one copied from the request, and never a forward. If
  the two addresses differ the referent stops and replies, since the
  welcome went to the one in the request, and leaves the key out of the
  reply: a mail client quotes the body by default, and the reply goes to
  the round’s reply address, where a key not yet used would stay
  readable.

- **The collection rule has to learn the two columns before this release
  lands**, because the ingestion API drops in silence a column the rule
  does not know. Then the package; last, once a record has brought the
  two columns with a value, the new alarm on lost welcomes and the rule
  on incomplete records, which names the columns it requires and must
  gain these two. No dictionary change and no change to what the runner
  calls, so the runner copy under `/opt` stays as it is.

## ubep.azure 0.17.0

- **A bench that is switched off no longer keeps the observer’s alarm on
  unreachable instances red.** Benches are instances kept for trials,
  off by default and switched on when needed. Listed among the instances
  with the module, they are unreachable on most runs, and the alarm on
  unreachable instances fires on `irraggiungibili > 0`: it would stay
  red for good, and an alarm that is always red is an alarm nobody
  reads.

  An entry of the inventory’s `con_modulo` may now carry
  `"banco": true`, and the observer’s run record gains two fields.
  `irraggiungibili_produzione` counts the unreachable instances not
  marked as benches, and is the field the alarm reads;
  `irraggiungibili_nomi` names every unreachable instance, benches
  included, as an array even when it holds one. `irraggiungibili` is
  unchanged. A missing flag, or any value other than `true`, means
  production: an instance leaves the alarm only when somebody marked it.

  The mark takes a bench out of that alarm and out of nothing else. When
  every instance with the module is a bench and all are off, the run
  reads nothing: `letture_riuscite` is zero and `tutti_collaudati` is
  false, so the alarms on absence and on the gate fire and stay red, as
  measured on 2026-08-20. That is the observer reporting that it sees no
  instance, and the steady red goes only when a production instance with
  the module is listed and answers.

  The order of the release is the one every new column asks for, because
  the ingestion API drops in silence a column the collection rule does
  not know: the two columns go into the observer’s table and its
  collection rule first, then the package and the runner copy under
  `/opt`, and last, in the same window and once a record has brought
  `irraggiungibili_produzione` with a value, the alarm rule and the rule
  on incomplete records. The latter names the columns it requires, and
  must gain this one: moved onto it, the alarm reads a field no other
  rule guards, and should it arrive empty after a rollback or a
  collection rule restored from its earlier definition, a production
  instance switched off would fire nothing. No dictionary change and no
  module change.

## ubep.azure 0.16.0

- **The scope gate no longer takes the requester’s name from the row.**
  The gate decides whether whoever filed a request may manage the
  project they filed it for, and it built that question out of
  `requested_by` — a field filled in by the `@USERNAME` action tag. An
  action tag governs the form REDCap draws, and an import draws no form:
  measured on 2026-09-02 on a live instance, the Data Import Tool writes
  that field verbatim. Anyone holding the import right could therefore
  name a colleague who manages the project and have the gate check that
  colleague’s rights.

  The round now asks REDCap’s event log who was **authenticated** when
  each row was created, and the gate judges that name. It is a fact
  REDCap establishes rather than a value anybody types, so no import can
  move it. The notifications still address the register’s own
  `requested_by`: the two agree on every row filed from the form, and
  the import right that would make them disagree is not granted to
  anybody. The creation events are asked for with `logtype`, which is
  REDCap’s own classification of the event, and the prose of `action` is
  read only as a guard on top of it. REDCap ignores a parameter it does
  not know rather than refusing it, so a filter REDCap silently dropped
  would answer with a complete log that looks valid — and the newest
  event for a row is whoever last edited it, not whoever opened it. The
  guard fails closed: no match, no creator, and the row is held rather
  than judged against the wrong person.

  One call for the whole round, `logtype = "record_add"` and no time
  window: a record is created once, so the answer holds one row per
  record that ever existed rather than one per event, and it is asked
  only when a row is still standing to be judged.

  A row whose author the log cannot name is **held, not refused**, under
  the new `TRASPORTO_AUTORE_NON_LEGGIBILE`. Telling the referent they
  are not authorized would send the one person who cannot fix it to go
  and argue — the same reason `TRASPORTO_PERMESSO_NON_LEGGIBILE` exists.

  No dictionary change: this release is an install and not an import. It
  does require the register’s service account to hold REDCap’s
  **Logging** privilege, which the row-protection release already
  needed.

## ubep.azure 0.15.0

- **An approved row now says so, and keeps saying so.** `seal_state` had
  three values in its vocabulary and the round wrote two: a row cleared
  by an approval was applied and sealed `intact`, indistinguishable from
  one nobody had ever contested. The register forgot, one round after
  the protection fired, and REDCap’s event log was left as the only
  witness.

  The round now writes `approved` on the row it applies because an
  approval cleared it, and carries that value forward while the seal
  holds. It gives way to `modified` if somebody edits the row again, and
  to `approved` again once that edit is cleared in its turn. `intact`
  therefore keeps its own meaning: nobody has ever contested this row.

  No dictionary change — `approved` was already among the field’s
  choices — so this release is an install and not an import.

## ubep.azure 0.14.0

- **A row edited after it was applied is no longer applied again.**
  REDCap has no per-row ownership — rights are per instrument, and the
  only thing that partitions rows are data access groups, which this
  register does not have on purpose — so any referent can edit any other
  referent’s row. Until now the round would carry that edit out, on the
  authority of a pass that ran before the edit existed.

  The round now seals what it applied, compares the seal on the next
  pass, and stops the row where a withdrawn one stops: before the
  desired state is built, so no instance is ever asked about it. The
  outcome vocabulary grows a sixth word, `held`, which is neither a
  state nor a fault — nothing went wrong, and the row is waiting for a
  person.

- **A change is cleared by somebody other than whoever made it.** The
  approval carries the seal it approves, so it covers that change and no
  later one, and the round reads REDCap’s event log to check the two are
  different people. The log names whoever was *authenticated*, which is
  not a value anybody can type — the same reason `requested_by` cannot
  be trusted on its own once the Data Import Tool is granted.

  A log that cannot be read leaves the row held. “I could not ask who
  did this” is not “somebody else approved it”, and of the two ways to
  be wrong that is the one that does not grant.

- Three fields join the register’s dictionary: `applied_seal`,
  `seal_state`, `approved_seal`. They stay hidden until a row has been
  applied, since a fresh request has nothing to protect.

  **The collection rule has to learn `esiti_held` before this release
  lands**, and the dictionary import and the package installation are
  **a single act**: this version also adds `held` to the choices of
  `outcome`, and `DIZIONARIO_SCELTE_DIVERSE` stops the round in **both**
  directions — unlike a field, which stops it only when missing. The
  round is meant to sit on `DIZIONARIO_DERIVATO` between the two
  gestures.

## ubep.azure 0.13.0

- **The round’s record says whether the post was switched on.** Every
  mail counter is zero both when there was nothing to send and when
  sending was off, and `posta_dirottata` is false in both cases too — so
  the two rounds produced the same record and the telemetry could not
  tell a quiet night from a mute channel. The new `posta` field is the
  twin of `scrittura`, and it matters more than that one: under “send
  first, write after” the switch it reports gates every write into the
  register.

  Neither field has a fallback, and for the same reason: a caller that
  forgot to pass one would report the switch as off, which is the single
  reading the field exists to make impossible.

## ubep.azure 0.12.1

- **The outcome message names the identity the round settled**, instead
  of saying it is not established yet. A referent files a row with the
  UPN blank, as the work instruction asks; the round resolves it and
  writes it through the identity door *before* the message leaves. The
  message, though, was composed from the register as read — which is
  deliberately frozen, since it is what the round measures change
  against — so the first notice about any new request told the referent
  less than the register beside it already carried.

  Repaired by telling
  [`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
  what the round settled, rather than by widening the frame that gets
  imported: that frame is the other write door, and the two stay
  separate.

## ubep.azure 0.12.0

- **The round sends the post itself, in Italian and in English.** Three
  messages: the outcome of a request to whoever filed it, first-access
  instructions to the person the request is about, and the way into a
  newly created account to the referent who asked for it. It replaces
  the REDCap alerts, which deliver once per record and cannot be made to
  do otherwise — the trigger that sees writes arriving through the API
  is the one that has no “every time” to offer. A row whose outcome
  changed twice therefore warned once, and the last word a referent was
  left with could be the wrong one.

- **A row enters the register only once its message has left.** The
  round sends first and writes after, so a message that did not go out
  leaves the row as the register has it — the next round finds it
  changed again and retries. The queue is the register itself: no second
  state, no file, nothing to keep aligned. What this buys is that a
  notification cannot be lost; what it costs is that one can arrive
  twice, and that trade was chosen deliberately.

  The message about a new account’s access is the exception, and it says
  so. The account is already created and the round does not create it
  twice, so a failure there is not retried: it is reported under its own
  code, because nobody but a person can repair it.

- **`UBEP_POSTA` and `UBEP_POSTA_A` govern the post.** Without the first
  the round behaves exactly as it did in 0.11.0 — it computes, it
  writes, it sends nothing — so installing this version changes no
  behavior on its own. The second replaces every recipient with one
  address so a field test can run on real data, and the round record
  reports that it is on.

- **A refused message says why, on stderr.** The outcome keeps the
  closed vocabulary the telemetry counts — `TRASPORTO_POSTA_RIFIUTATA` —
  and the service’s own answer now goes to the journal beside the HTTP
  status. Neither half carries the diagnosis alone: on 2026-08-27 a
  single condition returned 403 from one endpoint and 401 from another,
  both saying the requesting address was not on the allowlist, and the
  status by itself would have sent the reader looking for a network
  fault.

- **The round record carries five new columns**: `posta_partite`,
  `posta_fallite`, `credenziali_recapitate`, `credenziali_perse` and
  `posta_dirottata`. The collection rule has to learn them before this
  version ships, or they arrive empty and any alarm watching them is
  watching nothing.

- **A duplicated pair no longer takes the older row’s access out of
  reach.**
  [`register_to_desired()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_to_desired.md)
  marked every row of a repeated pair, and a marked row never reaches
  the plan — so a revocation written on the row that had granted the
  access was not carried out. The access stayed on the instance, its
  mandate read `data_error`, and nothing anybody could write in the
  register would remove it. That is a right standing with its mandate
  marked invalid, which is the failure this register exists to prevent,
  arriving from the side nobody was watching.

  **The oldest row keeps its mandate**, and only the rows filed after it
  carry `DATO_COPPIA_DUPLICATA`. The two were never equals: the older
  one may already have been served, and the newer is the one that did
  what the work instruction says not to do, which is to file a second
  request instead of changing the first. What looked like refusing to
  guess was picking the outcome that leaves no way out — the referent
  could not delete the row, could not revoke it, and could not change
  the three fields the key is made of, because the round rewrites the
  username at every pass.

  **Age is the `record_id`, which REDCap auto-numbers, and not the order
  the rows arrive in.** The API promises no order, and a register read
  newest-first would otherwise reverse who keeps the mandate.
  Non-numeric ids still get a definite order rather than an accidental
  one, and `"10"` sorts after `"9"`.

  **Putting `request_status` in the key would have been the smaller
  change and is unsafe**, which is worth recording because it is the
  obvious one to reach for. It would stop an `active` and a `revoked`
  row for one pair from being duplicates, and then both enter the plan:
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  builds its apply batches before its revoke batches and reads the real
  state before either, so the round would grant the pair and remove it
  in the same pass. And it would be silent —
  [`round_changed()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_changed.md)
  compares outcome, detail and `applied_as`, all three identical from
  one round to the next — so the instance would be written to twice
  every four hours with nothing in the register to show for it. A test
  now states the invariant that no pair lands in both lists.

  **What it does not fix, stated because the next person will ask.** Two
  `active` rows disagreeing about the role still resolve to the older
  one, and whoever filed the newer must change the older instead. The
  alternative is a third `request_status` that retires a row without
  revoking the access it stands for, and that costs a dictionary import
  on the register project — worth it only if the case turns up.

- **A request revoked before it was ever served no longer makes the
  person exist.** `request_status` reached only
  [`register_to_desired()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_to_desired.md),
  so the creation branch hung off the identity verdict alone and
  revoking a row that had not yet been served left the account to be
  born from it anyway. The two are not the same question — a revocation
  speaks about the access and the verdict about who somebody is — but
  nobody who revokes a request that has not been served expects an
  identity to come of it, and the only answer left was to tell people to
  delete the record instead, which contradicts what the form itself
  promises: absence is not a request.

  **The row closes rather than waiting**, under the word this round
  already uses for the same shape: a revocation of a right that is not
  there is settled as `applied`, with the read-back saying `absent`.
  Asking for absence and finding it is a success, and `pending` would
  have left open for ever a row nobody is going to touch again.

- **The round erases the username it wrote itself and keeps the one it
  did not.** This is the writing half of the rule that stopped a
  resolved row from being read as a declaration of its own handwriting,
  and it hangs on the same discriminator, the previous verdict. Read in
  both directions it is a single sentence: an empty `identity` means the
  `username` beside it belongs to whoever filed the row, and a filled
  one means it belongs to the round.

  **Why it must not empty a declaration.** A row that an error of data
  stops carries an empty `identity` by construction, so the earlier rule
  never spoke for it. The round emptied the username; the next pass read
  that emptiness back as a field the referent had left blank, took the
  other branch of the rule on internal contact addresses, filled the
  username in from the contact and found the account’s surname was
  another person’s. One row collected two different diagnoses without
  anybody touching it — and the field it was being asked to correct had
  been blanked, so the mistake was no longer in front of the person who
  made it.

  **Why it must still empty its own.** Emptying nothing at all is the
  wrong fix and the tests now say so: a row that was `existing` carries
  the canonical UPN, in the tenant’s domain, beside a contact address
  that ordinarily is not. Kept past the verdict that backed it, that
  value is read as a declaration on the next pass and the row closes
  against the referent for a word the round wrote. Both branches settle
  in one step.

- **The round makes the accounts that are missing, under a permission
  that can do nothing else.**
  [`directory_create_user()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_create_user.md)
  is the second and last thing this package does on Microsoft Graph, and
  `User.Create` is what it runs under: it cannot modify an account that
  already exists, reset a credential, disable or delete one. So the
  worst a wrong creation can do is leave an account nobody has used,
  with the request that caused it written in the register beside the
  name of whoever filed it.

  **It does not compose the name it creates.** The UPN is an argument,
  and the round takes it from the verdict that found it free. Composing
  it a second time on the way to Graph would be two paths to one answer:
  the day somebody hands a domain to the resolution and not to the
  creation, the round would check that one name is free and create
  another — a UPN nobody has checked for a collision, which is the
  failure this whole sub-project is about.

  **`givenName` and `surname` are in the body because the criterion is
  the surname.** An account created without a surname is one the next
  sweep cannot find, while the UPN it would compose is now taken — so
  the row comes back `collision`, and the round would have created the
  person and then told them for ever that their name is another
  person’s.

  **Neither `jobTitle` nor `officeLocation`.** The authorization has one
  channel and it is the channel; the contact address goes in the field
  that means contact address. The old carrier is read for as long as
  accounts carry it — the sweep counts them, and the day the count is
  zero the fallback is dead — and written never again. A guard arms the
  not-inheriting, because the serialized authorization is a live
  mechanism and not a fossil: accounts created this year still carry it.

  **The row it creates stays `absent` for that pass** and becomes
  `created` at the next one. That is not a delay being tolerated:
  `created` is defined as the row whose previous verdict was `absent`
  and that now matches, and the memory lives in the register. A round
  that wrote `created` on the strength of having just made the account
  would keep a second source of truth beside the sweep.

  **Making somebody exist is bounded by the same gate as granting them a
  right**, and by a guard. An `absent` row is not a pair, so before this
  it stopped at the identity gate and never reached the instance that
  answers the scope question — the round was rearranged so that it does.
  An instance that did not answer has neither allowed nor refused, and
  the row waits. A simulated round creates nobody: a creation is not a
  write on an instance, so nothing else in the round would have stopped
  it.

  **One credential per person, drawn from `openssl` and not from
  [`sample()`](https://rdrr.io/r/base/sample.html).** There is no batch
  to be the password of, which is the property the historical flow
  lacked — one password at the top of a generated `.ps1`, shared by
  fifteen people, in a file that outlived the act. The generator matters
  because the account is created enabled and with no second factor
  enrolled: what a guess buys is the enrollment of another person’s,
  which is the tenant’s whole defense. R seeds its own generator from
  the clock and the process id and this round runs on a timer at six
  known times a day, which is a search space rather than a secret. The
  credential leaves by the return value and by no other road — not the
  register, not the telemetry record, not standard output — and a guard
  forbids the runner from naming it at all.

- **The round resolves who a row is talking about before deciding what
  to do with it.**
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  gains a step between reading the register and building the desired
  state: it sweeps the tenant whole, resolves every row against it,
  writes `username` and `identity` back through the door that takes
  nothing else, and hands on to the desired state only what the gate
  admits. The order of the questions is the design, and the function’s
  own documentation carries the new one.

  **The gate has no window.** It asks after the verdict the round has
  just computed, never after the one the register carries: a round that
  read the stored value would be looking at something up to four hours
  old, and after a failed sweep at something nothing had confirmed this
  pass at all.

  **A sweep that failed is a transport error on every row, and no
  instance is interrogated.** “I could not ask” is not “you are not the
  one”, so the rows go back in the queue instead of closing against
  whoever filed them — and nothing is acted on, because acting would
  mean granting under a verdict nobody produced this round.

  **What the gate stops, and what the register then says.** `ambiguous`
  and `collision` close the row as data errors, so `A-13` mails the
  referent, under codes that name what they can correct rather than what
  the round observed: `DATO_RECAPITO_NON_IDENTIFICA` — give a contact
  address that picks out this person and nobody else — and
  `DATO_IDENTITA_IN_COLLISIONE`, whose proposal travels beside it in
  `username`. `absent` stays `pending`, because the round will create
  the account itself and mailing somebody about a row nobody has to
  touch is how an alert stops being read.

  Guard A ships in the same commit: no function that can write on an
  instance may do so without naming the gate on the identity, the twin
  of the rule that has guarded the gate on scope since 0.10.0. Both now
  read one list of what counts as a write, so a fourth write path cannot
  be added to one rule and missed by the other.

  [`round_changed()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_changed.md)
  takes a `fields` argument so the same “only what changed” filter
  serves both families of field rather than being copied, and the Graph
  token and endpoint are arguments of the round with no defaults — this
  repository is public, and an endpoint written in is an endpoint
  published.

- **The resolution no longer mistakes its own handwriting for a
  declaration.**
  [`resolve_identity()`](https://ubesp-dctv.github.io/ubep.azure/reference/resolve_identity.md)
  treated the register’s `username` as a claim by whoever filed the row,
  every pass. That is right until the round has answered, and wrong from
  then on: the two fields are never written apart, so a row carrying a
  verdict carries a username this package wrote. Read as a declaration
  it is the very shape decision 12 refuses — a UPN in the tenant’s
  domain beside a contact address that ordinarily is not — so a resolved
  row oscillated with period two: `existing`, then closed against the
  referent with `DATO_RECAPITO_INTERNO_DIVERGENTE`, then `existing`
  again, mailing them about it every other round.

  `identity` is what tells the two apart, and it can, because nothing
  writes a username without writing it. Nothing is lost: the declared
  UPN is confirmed on the first resolution, which is the only pass that
  has a declaration to confirm, and re-deriving the account every pass
  afterwards is also what makes a renamed login surface as a changed
  verdict instead of as `DATO_UTENTE_DICHIARATO_DIVERSO` blamed on the
  person who filed the row.

  Invisible to the pure layer’s own tests, which hand the resolution
  rows written by hand: the loop only closes when the round writes back
  and reads again.

- **The resolved identity has a body of its own, and a door that takes
  nothing else.**
  [`identity_payload()`](https://ubesp-dctv.github.io/ubep.azure/reference/identity_payload.md)
  fixes the three columns — `record_id`, `username`, `identity` — and
  [`register_identity_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_identity_import.md)
  refuses at the threshold anything that is not exactly those, the way
  [`register_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_import.md)
  already refuses anything that is not the five outcome fields. The
  register holds three families of field: what a person asked for, what
  the round resolved about who they mean, and what happened. No body may
  carry two of them, and neither door accepts the other’s, so the
  separation is structural rather than a promise kept by whoever
  assembles the body.

  **Neither field is written without the other.** A username written
  without the verdict that authorizes it is the state this sub-project
  exists to close: the channel decides by looking at whether `username`
  is filled, and nothing has ever put a verdict beside it. The invariant
  that follows is **conditional**, and it is the condition the gate will
  check — a username is authoritative if and only if `identity` is
  `existing` or `created`. It is conditional rather than absolute
  because a collision carries its proposal: there is a determined value
  to show, and it is the one a person has to act on, so keeping it out
  of the register would leave it living only inside an e-mail.

  `overwriteBehavior` is `overwrite`, and the reason is not the one it
  is right for the outcomes. The body carries the totality of what the
  round owns on this axis, so overwriting can only blank the round’s own
  two fields — and the blanking is the point: a row that was `existing`
  and becomes `ambiguous`, which is the renamed-login case, has to lose
  the username that became false rather than keep it beside a verdict
  that no longer supports it. The empty verdict is writable for the same
  reason. It is not a missing value: it is “not resolved”, which is what
  a row stopped by a data error carries, and a row that stops has to
  shed the username it earned back when it still resolved.

  The transport the two writers share now has one copy rather than two.
  [`register_field_import()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_field_import.md)
  holds the mechanics — the JSON body, the overwrite, the check that
  REDCap took every row it was sent — while each writer fixes its own
  column list and its own refusal. What keeps the families apart is the
  door, not the call.

- **The package can say who a register row is talking about.**
  [`resolve_identity()`](https://ubesp-dctv.github.io/ubep.azure/reference/resolve_identity.md)
  is pure — a function of the row and of the swept directory, in the
  same shape as
  [`provisioning_diff()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_diff.md)
  and
  [`scope_errors()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_errors.md)
  — and it asks **two questions, not one**. `ambiguous` is read off the
  number of matches on the identity criterion; `collision` off the
  composed UPN being held by somebody else. A resolver asking one
  question could not tell `collision` from `absent`, and would either
  create a duplicate or take a uniqueness refusal from Entra and report
  it as a transport error, that is, as something that will pass by
  itself next round. It will not. Said in one line, because that is how
  the two stop being confused: `ambiguous` is too many people with one
  identity, `collision` is two people with one name.

  **The surname is the criterion and the contact address confirms it.**
  An account carrying the surname — and the given name too, when the
  account carries one — is a candidate for being this person; whether it
  is *the* one is settled by the contact address. Read the other way
  round, the resolution would call an ambiguity what is merely a shared
  address: many addresses in the tenant sit on more than one account,
  and a mailbox shared by a lab says nothing about who anybody is. It
  would also miss the failure that matters most — a person who exists
  under a UPN this package would not have composed, whose contact
  address has since changed, read as “nobody matched” and given a second
  account.

  So one homonym is enough to stop the row. An account with this surname
  whose contact address is not the one given is `ambiguous`: nothing
  here tells “the same person, with an address we did not know” from
  “somebody else with the same name”, and the second reading is the one
  that creates a duplicate. The addresses are read from
  `officeLocation`, where the historical flow put them and where
  thousands of accounts still carry them, from `otherMails`, and from
  the UPN, because an address in the tenant’s domain **is** a UPN. Both
  sides are normalized: some accounts carry the address with spaces at
  the edges, and an exact comparison would report `absent` for people
  who exist. Guests are excluded by invariant, not by measurement.

  `collision` therefore means something narrower than it looks. A
  homonym is caught by the surname rule and never reaches it, so
  reaching it means the UPN this package would compose is held by an
  account that does **not** carry that surname — odd data in the tenant
  rather than two people with one name. The numeric-suffix proposal
  stands, because a free UPN is still needed.

  **Two things stop a row that matched**, and the prefix on each is a
  delivery address rather than a label. An account whose `userType`
  cannot be read, and a contact address sitting on an account with no
  surname at all, are ours: neither is something the filer could fix,
  and telling the one person who cannot reach a directory attribute that
  they are not authorized sends them to go and argue. The unclassified
  account still matches, on purpose — dropped instead, it would become
  “nobody matched” and earn its person a second account.

  The declared username is confirmed as an identity and not as a string.
  An alias, an `@unipd.it` address that is the same institution but not
  the tenant’s domain, a shared mailbox: divergence between the UPN and
  an address the same person writes from is the ordinary case, and a
  string comparison would refuse it. When the account carries the
  declared value among its own identifiers the canonical UPN replaces
  it; when it does not, the row holds two incompatible claims and goes
  back to whoever filed it.

  The internal-address rule holds in both directions, and its third
  branch is the counter-intuitive one: an address in the domain that
  matches nobody is a typo rather than an absence, so the creation
  branch does not open — creating it would fabricate the account the
  typo describes. It is the one place `absent` is suppressed, and it is
  asked before the collision so that the diagnosis names the typo
  instead of a homonym who has nothing to do with it. The symmetric case
  stays ordinary: an external address matching nobody is `absent`, and
  somebody from outside is a row to create rather than one to refuse.

  On a collision the round **proposes** rather than decides:
  `nome.cognome.2`, `.3`, the first free one. Without a proposal the row
  hands a person two questions and no material; with it exactly one is
  left, and it is the one only the referent can close.

- **The package can read the tenant’s directory, and it reads all of
  it.**
  [`directory_users()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_users.md)
  is the only function that speaks to Microsoft Graph, and it does one
  thing: it sweeps. It does not filter, and that is a measurement rather
  than a preference — `officeLocation`, where the historical flow put
  the contact address and where thousands of accounts still carry it, is
  not filterable server-side at all, and `mail`, which would be, is
  `null` on most accounts. The obvious attribute is empty on exactly the
  population to be found. Reading in full costs a handful of pages and a
  few seconds, measured on 2026-08-15, less than the round that will
  consume it, and it yields decision 4 of the channel’s design by
  construction rather than by discipline: no local copy of the state,
  the real one re-read every round. It also buys a property a
  server-side filter could not have given — the comparison is ours, so
  it can normalize, and it has to, because some accounts carry the
  address with spaces at the edges and an `eq` would have missed them in
  silence.

  It answers in the shape the other adapters answer in — `ok`, `errors`,
  `payload` — plus `users`, the frame, and the shape is what keeps “I
  could not ask” apart from “nobody is there”: the first is `ok = FALSE`
  with no frame at all, the second is a clean read of zero rows. **A
  failure at any page returns no rows whatsoever.** A half-read
  directory is not a small directory: every account on a page that did
  not arrive is missing, a missing account resolves to `absent`, and
  `absent` is the verdict that opens the creation branch — so partial
  rows escaping would turn a transport failure into duplicate people.

  Two bounds beyond what the plan asked for, both on the continuation
  Graph hands back. The sweep stops after 100 pages rather than
  following a continuation that never ends: the measured shape is a
  handful of pages, and the failure avoided is the one this project can
  least afford, a round that never returns and so leaves no record, with
  the severity-1 alarm reporting that the channel is not running while
  it runs very hard. And a continuation is followed only when it is
  https on the host the caller named, compared on the parsed host rather
  than on a prefix, because `https://graph.example.org@elsewhere.test/`
  starts with the right text and resolves to the wrong machine.
  Following it blindly would hand an application credential to whatever
  host the other end names.

  The token travels as a redacted bearer header, so it is a weak
  reference inside the request object and cannot be spilled by printing
  it while diagnosing a round; it never reaches a URL, on the first page
  or on any continuation; and it is scrubbed out of a refusal’s message
  before that message is kept. Graph does not echo it today, and relying
  on that would be trusting the other end to keep our credential. The
  refusal keeps Graph’s `code` as well as its prose, because
  `Authorization_RequestDenied` and `Request_UnsupportedQuery` send
  whoever reads them to different places — the consent and the query —
  and a 403 on every row is precisely the shape a missing consent takes.

- **The `identity` field gains a fifth choice, `absent`, and the
  register’s packaged dictionary changes with it.** The four approved on
  2026-08-07 are not exhaustive over what the identity resolution can
  observe: they assume resolving a person and creating them are a single
  act, so “nobody matches and the composed UPN is free” becomes
  `created` at once. It does not — a creation can fail, and a person can
  be looking at the row in between — and a state that lasts needs a
  name. `absent` is a verdict rather than an instruction, the way
  `outcome` reports what happened rather than what to do.
  [`identity_vocabulary()`](https://ubesp-dctv.github.io/ubep.azure/reference/identity_vocabulary.md)
  holds the five words, next to
  [`outcome_vocabulary()`](https://ubesp-dctv.github.io/ubep.azure/reference/outcome_vocabulary.md)
  and for the same reason: more than one reader needs them, and a second
  copy drifts. A test binds every field whose vocabulary this package
  owns to the choices the packaged dictionary offers, in order — order
  included, because
  [`compare_dictionary()`](https://ubesp-dctv.github.io/ubep.azure/reference/compare_dictionary.md)
  matches the whole choices string, so a reordering reads as drift
  against the live project. Without that binding, a word added on one
  side only is silent in both directions: one the package never emits,
  the other one the project refuses to store.

  **This changes a schema, so it stops the channel until the live
  project is re-imported**, in either order: `DIZIONARIO_SCELTE_DIVERSE`
  blocks a round, and the comparison is symmetric. The halt is safe — it
  happens before the register is read, writes nothing, and raises a
  severity-1 alarm — but it is not silent, and the two acts belong to
  one maintenance window.

- **The channel’s round leaves a record, and it goes in a table of its
  own.** A round left no trace but the outcomes it wrote into the
  register, and those say nothing about the round itself.
  [`round_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/round_record.md)
  builds that trace and `dev/runner-canale.R` emits it. It carries
  `registro_letto` — the channel’s counterpart of the observer’s
  `letture_riuscite` — because an alarm firing on the absence of a
  record would be satisfied by a round that started, stopped on a
  drifted dictionary and exited; and because an empty register and an
  unreachable one both give `righe = 0`, while only one of them needs
  somebody. One counter per word of the closed outcome vocabulary rather
  than a single total, since a night of data errors and a night of
  transport errors go to different people. **A second table rather than
  a column in the observer’s**: the observer’s alarm rules read its
  table without asking who wrote the record, and five of the seven read
  whichever record is the most recent — so a channel record in there
  would have made one of them a standing red and three of them silently
  green, masking the observer’s findings instead of reporting them.

- **The module resolves the names a write would need on every run,
  simulated or not.** A role or a DAG that does not exist was refused
  only by a real write, because the resolutions lived inside the branch
  a dry run skips — so a simulation answered `creato` for a role that
  cannot exist and echoed it back in `after`. Measured on the field on
  2026-08-14. Both resolutions are reads, so a dry run can afford them,
  and a rehearsal that cannot refuse what the performance refuses cannot
  warn about anything — which is the whole purpose of the phase in which
  the channel only simulates. The existence of a *user* remains
  unchecked, there and everywhere: REDCap accepts rights for a login
  that does not exist, which is how orphan rows are born.

## ubep.azure 0.11.0

- **The channel reads the request register with the token API and writes
  back only the outcome.**
  [`provisioning_reconcile()`](https://ubesp-dctv.github.io/ubep.azure/reference/provisioning_reconcile.md)
  is the one function that holds the register and the instances
  together, and the only place a write can start from. A `project_id`
  the register accepted but that is not a number is reported
  `DATO_PROGETTO_INESISTENTE` before the scope gate ever sees the row —
  such a row may not be a pair yet, so nothing upstream validated it,
  and left to the gate it would come back “you may not ask for that
  project” when the truth is “that is not a project number”.
- **The gate on scope is wired in.** A request is applicable only if
  whoever filed it holds REDCap’s `user_rights` permission on the
  project it names, and a guard refuses any package function that can
  write on an instance without naming the gate — with one declared
  exemption, the conformance tool, which does not read the register and
  has no requester to gate on. An instance that did not answer returns
  its own transport code — whatever
  [`module_state()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_state.md)
  reports, or `TRASPORTO_ISTANZA_SENZA_MODULO` /
  `TRASPORTO_SEGRETO_NON_LEGGIBILE` when it was never even asked; one
  that answered but whose module is too old to carry the permission on
  any row returns `TRASPORTO_AMBITO_NON_LEGGIBILE` instead. Either way
  only the rows already resolved into a pair go back to the queue, never
  a declaration of out of scope. The same rule holds one granularity
  down: a single row whose own permission cannot be resolved — a role
  deleted underneath it, on an instance that otherwise answers — returns
  `TRASPORTO_PERMESSO_NON_LEGGIBILE` and queues. It is refused either
  way, because the alternative would be to widen access exactly when the
  channel has stopped being able to see it; what the code decides is who
  is told. Whoever filed that request filed it correctly and may well
  hold the permission — what is broken sits in REDCap’s rights table,
  which IT can reach and they cannot.
- **`applied` is a claim about evidence, not about the absence of an
  error.** A real write is followed by a read-back, and the outcome is
  `applied` only if the re-read confirms it — the pair present after an
  apply, absent after a revoke; otherwise the row is reported
  `TRASPORTO_SCRITTURA_NON_CONFERMATA` and returns to the queue.
  Confirmation is by presence and not by field-by-field equality,
  deliberately: REDCap normalizes what it stores, and a rule demanding
  an exact match could make a row impossible to confirm and retried for
  ever. What the instance actually shows travels in `applied_as`, and
  the next round’s diff is where a real disagreement gets acted on.
- Writes on the instances are grouped by `(server, project_id)`: the
  module refuses a write that touches more than one project, and the
  refusal arrives before touching anything.
- The dictionary comparison finally has a caller: the round stops before
  writing if the register’s schema has drifted in a way that changes
  what it reads.

## ubep.azure 0.10.0

- **A request is bounded by what the person who filed it could already
  do by hand.** The channel applies without anyone reading, so the gate
  on *who may ask* — rights on the request register — said nothing about
  *what they may ask for*: any authorized requester could name any
  project on any instance.
  [`scope_errors()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_errors.md)
  refuses a row whose requester does not hold REDCap’s `user_rights`
  permission on the project the row names, with
  `DATO_AMBITO_NON_AUTORIZZATO`, and
  [`scope_pairs()`](https://ubesp-dctv.github.io/ubep.azure/reference/scope_pairs.md)
  says which pairs the instances have to be asked about. The rule
  automates a power instead of adding one: holding that permission is
  exactly “could have granted this access themselves”.
- **The gate refuses whenever it could not read, and never grants.** A
  module too old to report the permission, a role deleted underneath a
  row, a value that read as empty, a row nobody can be attributed with:
  none of these is a permission. The one that decides the shape is the
  first — a missing column refuses every row loudly, rather than
  granting them all quietly.
- **`StateReader` reports the permission that governs, role first.** A
  user with a role inherits the role’s permissions and the columns on
  their own row do not govern; a user without a role carries their own.
  Reading one table only returns the wrong answer for everybody in the
  other half, silently — the same trap the DAG read already documents.
  The resolution is a pure method so it is tested without a REDCap
  instance, and it reports the raw REDCap value rather than a verdict:
  what counts as “may manage users” is policy, and policy lives with the
  caller.
- **Fixture project identifiers moved to a reserved block, and a guard
  keeps them there.** Two of the values in the fixtures were projects
  that exist. The guard states the rule on the class rather than on a
  list of forbidden values, because a guard naming them would have to
  write them into this public repository; it covers the three syntaxes
  the repository writes an identifier in, refuses to pass when it read
  nothing, and names the offending file rather than the value it found.

## ubep.azure 0.9.1

- **The endpoint imports the class it calls.** `api.php` declares no
  namespace, so the `Allowlist` added in 0.9.0 resolved to the global
  one and every authorized request raised an `Error` that REDCap turned
  into its generic API reply — the channel answered 400 to a valid
  secret and nothing was logged. A new test reads `api.php` as tokens
  and refuses any class it names unqualified that does not resolve once
  the module is loaded, which is the failure `php -l` cannot see. Anyone
  running 0.9.0 must move to this release: the module directory of 0.9.0
  serves no request that authenticates.
- **The module’s `VERSION` tracks the package again.** It had stayed at
  0.7.0 through two releases, so `module_version` in every reply named a
  version the code was not.

## ubep.azure 0.9.0

- **The job runs from a dedicated machine, and observes without
  comparing.**
  [`observe_instance()`](https://ubesp-dctv.github.io/ubep.azure/reference/observe_instance.md)
  turns one instance’s `state` reply into a row — version, major, gate,
  surface fingerprint, reachability, and the pairs whose expiration has
  already passed — and
  [`run_record()`](https://ubesp-dctv.github.io/ubep.azure/reference/run_record.md)
  builds the record a run leaves behind. Neither touches the diff: with
  no register every real pair would be classified as no longer wanted,
  so the danger is not the write call but the comparison feeding it, and
  the comparison is not computed at all.
- **A record states its own scope.** `flotta_a_una_major` is true only
  when every instance was attempted and answered. The clause that
  retires a compatibility branch fires on that flag, so a value computed
  over whichever instances happened to answer would retire a branch
  still in use: a flag that authorizes a destructive decision is false
  when it cannot know.
- **The module reports the fingerprint of its own IP allow list**, never
  its contents. The caller keeps no expected value and alarms on the
  change between two runs, which makes a hand on any instance’s
  perimeter an observed event and avoids storing a digest small enough
  to enumerate. Parsing lives in one place and the address check uses
  it, so the reported fingerprint and the enforced list cannot drift
  apart.
- `contract_version` becomes **3**. Reads tolerate every version; writes
  tolerate 2 and everything after it, rather than 2 alone — pinning to
  one version would refuse an instance the moment its module is updated.

## ubep.azure 0.8.0

- **The request register gains a schema.**
  `inst/extdata/request-register-dictionary.csv` is the data dictionary
  of the REDCap project that carries the desired state, and the pure
  layer can now turn that register into the lists the diff already
  consumes.
  [`register_to_desired()`](https://ubesp-dctv.github.io/ubep.azure/reference/register_to_desired.md)
  splits requested from revoked, refuses a pair that appears twice
  rather than guessing which row wins, and leaves a row whose identity
  is unresolved out of the desired state without calling it an error.
- **A pair that exists in REDCap and appears nowhere in the register
  means nothing.** Removing an access takes an explicit request, never
  an absence. The diff has always classified an unrequested pair as
  `revocato`, which with an empty register would name every right in the
  fleet: the register declares requests, so it never produces a
  revocation nobody asked for.
- The register’s field names are the ones the pure layer already speaks,
  so no map exists between the form and the request, and no key can fall
  into a default without raising. Every coded field uses its label as
  its own code, and a test on the dictionary keeps it that way.
- [`outcome_payload()`](https://ubesp-dctv.github.io/ubep.azure/reference/outcome_payload.md)
  builds the body that writes an outcome back, with the columns fixed in
  the function rather than assembled by the caller. What a person asked
  for is intent and what happened is observation; a transport error
  records itself without taking the row out of the desired state.

## ubep.azure 0.7.0

- **Writing is no longer confined to designated test projects.** The
  `test-project-ids` setting is gone from the module manifest. What
  removed it is not a decision to trust the channel but a recorded fact:
  a conformance run passed against the surface the instance actually
  runs, re-reading every field the channel writes and comparing it to
  what was asserted. A test in this package fails if that date is ever
  present while the manifest still declares the confinement, so the two
  cannot drift apart.
- What still restrains a write: the module refuses anything below its
  version floor, simulates above its tested ceiling, simulates when the
  caller’s declared surfaces do not include its own, refuses a write
  spanning more than one project, and writes at all only on an explicit
  `dry_run: false`. Nothing restrains it per project, by design — a
  permanent project allow list would cost one configuration per server,
  growing with the projects, which is the friction this channel exists
  to stop paying.

## ubep.azure 0.6.0

- Writing now requires the caller to declare which REDCap surfaces it
  has been tested against. The module compares its own runtime
  fingerprint against that declaration and simulates the write when it
  is not among them, on the same branch that already forces a simulation
  above the tested ceiling. The previous release computed the
  fingerprint, reported it, and let every write through regardless — the
  check ran client side, on the answer, after the module had written.
- The endpoint contract moves to version 2. A write is refused against a
  module still on contract 1, which cannot enforce the declaration;
  reads accept either, so a partial deployment does not blind the fleet
  audit on the instances still to be upgraded.
- A passed conformance run is now recorded against the pair (major,
  fingerprint) rather than the major alone. A major can hold more than
  one surface — an upgrade inside it changes the fingerprint and leaves
  the major alone — and the previous behavior stamped every row sharing
  the major.
- Writing is still confined to the projects listed in the module’s
  `test-project-ids` setting. That confinement is removed in the next
  release, and only once a conformance run has been recorded against the
  surface the instance actually runs.

## ubep.azure 0.5.0

- The REDCap authorization channel gained a write path: it can now
  assert project rights (role, DAG, expiration) on a real instance, and
  revoke them. Every operation simulates by default; the instance is
  touched only on an explicit `dry_run: false`.
- Added a conformance check that certifies a channel against an instance
  rather than trusting a write’s own report of success: it applies,
  re-reads what was written, and compares it field by field against what
  was asserted, before revoking and re-reading again to confirm nothing
  was left behind. A passed run is recorded by REDCap major.
- **Writing is confined to the projects listed in the module’s
  `test-project-ids` setting, and an unconfigured or empty list denies
  every write.** No wildcard exists to lift this from the REDCap side.
  The confinement is removed only once a conformance run has been
  recorded against the instance’s REDCap major — which has not happened
  yet for any instance. Anyone installing this version expecting to
  provision production projects will find writes refused, not simulated:
  this is deliberate, not a bug.

## ubep.azure 0.4.0

- Added the REDCap authorization channel, read only in this release. A
  REDCap External Module lives in `inst/redcap-module/` and answers with
  the real state of project rights, the instance version, the version
  gate and a fingerprint of the REDCap surface it depends on. No write
  path exists yet.
- Added
  [`build_redcap_module()`](https://ubesp-dctv.github.io/ubep.azure/reference/build_redcap_module.md),
  the only exported addition: it packs the module into the archive
  REDCap expects. The module and this package share a single version
  number, so the two ends of the endpoint contract cannot drift.
- The client reads a response by its shape rather than by its status
  code. A module that is installed but disabled answers HTTP 200 with
  plain text, so inferring success from the status fails inside the JSON
  parser with an error that does not name the cause.
- The surface fingerprint downgrades an instance to untested when it
  does not match a measured one, even if the version says otherwise. An
  instance can be in the right major and have a changed surface, which
  no version comparison can see.
- Requires R (\>= 4.4).

## ubep.azure 0.3.0

- Fixed `logImportUsers.csv`: each row now records one user with an
  intact UPN-to-person mapping (previously every row repeated the whole
  batch and the column count varied with batch size).
- [`build_ps1_from_xlsx()`](https://ubesp-dctv.github.io/ubep.azure/reference/build_ps1_from_xlsx.md)
  now stops on rows with a missing `Nome`/`Cognome` instead of silently
  emitting a `NA.NA@...` account.
- Input is now restricted to Excel files; the (broken) CSV input path
  was removed.
- The generation no longer leaves a dangling
  [`sink()`](https://rdrr.io/r/base/sink.html) if an error occurs
  mid-run (which used to mute the R session).
- The initial password is no longer the hardcoded `P@ssw0rd`: a strong
  random password is generated per run by default, and can be set via
  the new `pwd` argument. Accounts are still forced to change it at
  first sign-in.
- Added tests covering the generated Microsoft Graph scripts (previously
  the `New-MgUser`/`Remove-MgUser` output had no automated coverage) and
  removed real-looking student e-mail addresses from the test fixtures.

## ubep.azure 0.2.1

- Fix verbosity of `read_cvs`
- Considered `ubep.unipd.it` the default domain, pass it to functions
  explicitly is no more necessary.
- Removed `here()` from project detecting path systems; now the files
  are created in the correct folder depending on their location and not
  on the r script project running the procedures.

## ubep.azure 0.2.0

- exported `build_ps1_from_xlsx` that is currently the main interface
  function to the package utils.
- Setup pkgdown for documentation website

## ubep.azure 0.1.0

- Refactoring functions into dedicated files and coherent naming
- Added (copy-pasted) all the old functions and tests into the project.
- Added standard basic support for package development.
