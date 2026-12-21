#' Run one round of the channel
#'
#' The only function that holds the register and the instances at the same
#' time, and the only place a write can start from. Everything it decides is
#' decided by the pure layer; what lives here is the order of the questions,
#' and the order is the design:
#'
#' 1. compare the register's dictionary and stop if the drift changes what a
#'    round reads;
#' 2. read the register;
#' 3. resolve **who each row is talking about**, against the tenant read whole,
#'    and write the verdict back; for the rows that could create an account,
#'    first ask the production instances which of the names they could be
#'    created under REDCap still knows (3b), and resolve them again;
#' 4. turn what the gate admits into the desired state, keeping the form
#'    errors;
#' 5. per instance, read the state **once** for the grantees and the requesters
#'    together;
#' 6. ask the scope gate about the instances that answered, and only those,
#'    and rehearse there the grant of a person still to be created;
#' 7. diff against the real rows somebody asked about;
#' 8. batch by `(server, project_id)`, never across two projects;
#' 9. read back what a real write did, before calling it applied;
#' 10. **create the accounts the gate allowed and the tenant does not hold**;
#' 11. write back the outcome, then the owner, then the Entra account the row
#'    was carried out for, then the seal, and only what changed.
#'
#' **The gate's subjects are read from the log, not from the row.**
#' `requested_by` says who filed a request only because `@USERNAME` filled it
#' in, and an action tag governs the form REDCap draws rather than the layer
#' that writes: measured on 2026-09-02, an import writes that field verbatim,
#' so anyone holding the Data Import Tool could name a colleague who manages
#' the project and have the gate check that colleague's rights. `owned_by` is
#' `@READONLY` and written verbatim by an import all the same. So between step
#' 3 and step 4 the round asks REDCap who was authenticated when each row was
#' created, one call with `logtype = "record_add"` and no window, and then who
#' each row belongs to now, one call with `logtype = "record"` and no window:
#' the newest write of `owned_by` signed by an account of `channel_account`,
#' or the creator when none wrote one (`log_owner()`). Both are asked only when
#' a row is still standing to be judged or has changed since it was applied,
#' and the second only once the first has answered.
#'
#' **A row belongs to its owner, and a change somebody else had a hand in
#' waits for the owner's approval**, whether the round has applied the row
#' already or not yet. The owner is the creator until the round passes the
#' row on to the last referent whose change was approved and carried out.
#' Who made the change is read from that row's own log, whole, and without
#' the round's own writes, and only the writes still in the row count; the
#' rule is `change_needs_approval()`. The log is asked once per row that needs
#' it: a row whose seal moved, and a row not applied yet that the round could
#' act on. Two exceptions, both decided on 2026-10-15. A revocation and
#' nothing else, made by somebody who manages the project, does not wait: it
#' is judged at the gate, step 6, because the rights come from the instance.
#' And the IT accounts in `approvers` approve as the owner does.
#'
#' **The seal, like the owner, comes from the channel's log** when
#' `channel_account` is configured (decided on 2026-10-17). Whether a row
#' moved is the row's seal against the last `applied_seal` the channel wrote
#' in the row's current life, read from the owners' log (`log_channel_seal()`),
#' and not against the field: an import writes the field as any other, and a
#' referent who changed a row and imported the seal of the changed row would
#' have it carried out on the owner's rights. A row the channel never sealed
#' is one never carried out, whatever the field holds. The field gets the
#' channel's seal back on the row's next execution; a held row keeps the
#' field as it is, since a seal the channel rewrote there would read in the
#' log as one more execution. Without the account, or when the owners' log
#' cannot be read, the field is compared as before; in the second case no
#' row has an owner, and none is carried out.
#'
#' **The gate judges whoever wrote what the round carries out**: every author
#' of the change, and the owner when nobody changed the row. Each of them must
#' have been able to do it by hand. Whoever approved is not asked, because
#' approving is not writing and adds no power to the change: an approved
#' change by a referent who does not manage the project stops at the gate,
#' and an owner who lost the rights can still let a manager's change through.
#' The gate asks on every round, so an owner who no longer manages the project
#' stops the row even when nobody touched it.
#'
#' Without `channel_account` no write of `owned_by` is believed: every row
#' belongs to its creator and none passes, which is the safe answer for a
#' caller that does not configure it. Nor does the round write `owned_by`
#' then: it would write the creator over a passage a configured round
#' decided, and the next configured round would read that write as the
#' channel's newest. Recognizing the channel by what it writes instead
#' would hand a colleague's new row to a referent who imports `owned_by` on
#' it before the round has written there.
#'
#' A row the log cannot name is **held and not refused**, which is the same
#' distinction step 6 already makes between a permission that does not grant
#' and one that could not be read. "I could not establish who filed this" is
#' our failure and not the referent's, and the code that carries it is a
#' `TRASPORTO_` one so the row comes back next round and the mail comes to us.
#' The same holds for a changed row whose own log could not be read, or whose
#' owner the log does not establish, and for a change with an author the log
#' does not name, approved or not: it takes `TRASPORTO_AUTORE_NON_LEGGIBILE`
#' and not `held`, because a held message asks for an approval that nobody
#' could give, from an owner nobody could name, and the gate would have
#' nobody whose rights to ask.
#'
#' **A row the channel has carried out does not change its pair**, decided on
#' 2026-11-09: the instance, the project and the person it was carried out
#' for: the row as read when its seal did not move, and otherwise the
#' version the owners' log rebuilds and the channel's last seal verifies
#' (`log_executed_row()`, decided on 2026-11-12), or, where none does, the
#' log read as the 0.25.0 read it (`log_executed_unverified()`). With the
#' version verified, the person is rewritten when the register's differs
#' from the one carried out. Whoever wrote the change, the owner included,
#' approved or not, the row stops before the plan (`pair_change()`): nothing
#' is written on the instance, nobody is created on Entra, the row keeps its
#' seal and its owner. `DATO_COPPIA_CAMBIATA` when the referent moved it, the
#' instance, the project, or the person written so that the round would serve
#' somebody else; `TRASPORTO_IDENTITA_CAMBIATA` when the round would serve
#' another account, or create one, and nobody wrote the person in the row:
#' the account changed on Entra, and it is for IT. Both come before a held
#' change, since no approval lets them through, and before the identity's own
#' codes. A row never carried out changes as before. On a row stopped on
#' either code, on a sealed row whose pair the round could not judge, and on
#' a sealed row whose resolution names nobody (a collision nobody answered,
#' `ambiguous`, no verdict; RR1 of the review of the 0.26.0), the identity
#' door writes neither *Username (UPN)* nor *Identity resolution* (decided on
#' 2026-11-12): the register keeps the name carried out, and the channel does
#' not move the seal itself. A revoked row whose
#' version carried out is certain, on the instance and the project carried
#' out, revokes the username carried out whatever the resolution says now
#' (`revocation_exits()`, decided on 2026-11-12): the way out of the register
#' for an account renamed on Entra.
#'
#' **The account carried out is its identifier on Entra too**, decided on
#' 2026-11-12 (item 11 of the 0.27.0). The round writes `applied_entra_id`
#' at a row's first execution, the `id` of the account of the sweep that
#' holds the name served, through a door of its own, after the owner and
#' before the seal; it believes the value from the channel's writes in the
#' owners' log only (`log_channel_entra_id()`). On every round, on a sealed
#' row whose version carried out is certain and that does not leave by the
#' item 12, the identifier is checked against the sweep
#' (`entra_account_change()`): the name carried out held by another account,
#' `TRASPORTO_NOME_RIASSEGNATO` (not on a revoked row); nobody holding it and
#' the account under another name, `TRASPORTO_ACCOUNT_RINOMINATO`. Both come
#' after `DATO_COPPIA_CAMBIATA` and before `TRASPORTO_IDENTITA_CAMBIATA`, and
#' stop the row as the rule of the pair does. A sealed row with no
#' identifier gets it from the sweep, if the account that holds the name was
#' born before the first seal of the newest run of executions of that name,
#' across a closure on a person gone from Entra (`entra_fill()`); born
#' after, `TRASPORTO_NOME_RIASSEGNATO` on a row not revoked. The identifier
#' only adds stops.
#'
#' **A closed row is judged on the last name granted** (item 14 of the
#' limits, 0.29.0). A revocation closed on a person gone from Entra is
#' sealed under the empty name. Set back to active, such a row is judged on
#' the newest name the channel granted on it (`log_granted_names()`), for the
#' check of the account, the rule of the pair, the claims of the duplicates
#' and the message, also when the log does not verify the version of the
#' closure: with `applied_entra_id`, the check; without it, the guard of the
#' fill, which writes the identifier of an account born before the first
#' execution of the name in the same round. Where the guard cannot decide,
#' where the log verifies no name granted on a row carried out more than
#' once, or does not say who wrote the identifier, the row stops on
#' `TRASPORTO_IDENTITA_CAMBIATA`, for IT, with a paragraph of its own in the
#' message. Left revoked with the person rewritten, the rule of the pair
#' reads the name granted too, and the row stops on `DATO_COPPIA_CAMBIATA`
#' instead of revoking the person written, whom it never served. Since the
#' 0.31.0 (C2 of the review of the 0.30.2), a person written that resolves
#' to the name granted, held now by an account with another identifier than
#' `applied_entra_id`, stops the row on `TRASPORTO_ACCOUNT_DIVERSO`, for IT,
#' instead of revoking that account's name (`closed_account_change()`).
#'
#' **The oldest row of a pair keeps it whether the round serves it or not.**
#' A row the round stops (held, blind, on its identity, on a pair that moved)
#' still holds its pair, the one carried out when it is known, and a
#' younger row on that pair takes `DATO_COPPIA_DUPLICATA` as it would beside
#' an older row the round serves. Otherwise the younger one was carried out
#' on its own authority while the older waited, and the access followed
#' whichever of the two stood. A revocation closed on a person the tenant no
#' longer holds holds no pair.
#'
#' **Step 3 is a step of this round and not a job of its own** — decision 2 of
#' the design — and the reason is latency: resolving and acting have the same
#' cadence and the second consumes the first, so a resolver on a timer of its
#' own would make every new row wait one more cycle to be looked at. It follows
#' that the gate has no window at all: it asks after the verdict it has just
#' computed, never after the one the register carries, and writing `identity`
#' back is the minutes of the verdict rather than the input to the next step.
#'
#' **A name REDCap still knows counts as taken**, decided on 2026-11-10 and
#' 2026-11-12 (item 4 (b') of the 0.26.0). Whoever were created under a name
#' a production instance remembers, as an account or as rights on a project,
#' would find there the projects of the old login. So step 3b asks, once per
#' production instance and round, about every name a row could be created
#' under (`upn_window()`, `round_known_names()`), and resolves those rows
#' again: a composed name free on Entra and known to REDCap is a `collision`,
#' and a proposal skips the names REDCap knows. Asked only when a row could
#' create: verdict `absent` or `collision`, not revoked, and `applied_seal`
#' empty. The benches, `banchi`, are never asked. A production instance not
#' read stops every such row on `TRASPORTO_NOME_NON_VERIFICATO`, with the
#' reason in the round's errors, and the row keeps in the register the name
#' and the verdict it holds: a proposal rewritten without that instance would
#' stand above an answer already given, and `log_answer_stands()` would drop
#' it. And step 10 creates a name only for a row it asked about and found
#' unknown in this pass, so a row whose `applied_seal` an import filled, which
#' is not asked, creates nobody. Asked in a simulation too, and with the post
#' off: a reading, and the verdict the real round would give.
#'
#' **Step 10 is last because it needs step 6's answer**, and that is the whole
#' shape of it. A row whose verdict is `absent` is not a pair — there is nobody
#' to grant a right to — so it never enters the desired state; but it does
#' travel as far as the scope question, because whoever could not have granted
#' that project by hand must not be able to make the person to grant it to
#' either. An instance that did not answer has neither allowed nor refused, and
#' the row waits, under the instance's transport code as a pair on that
#' instance does.
#'
#' **A collision the referent answered is a person to create too**, decided on
#' 2026-10-27. The answer is the proposal pasted into `distinct_username`
#' (`collision_answered()`), and it stands only when written after the round
#' wrote that proposal (`log_answer_stands()`). From there the row goes the
#' way of an `absent` one, under the proposal instead of the composed name:
#' withdrawn when revoked, read in its log as a row waiting to be created,
#' held when somebody other than its owner wrote the answer, judged at the
#' gate on the rights of whoever wrote it, rehearsed on the instance, created
#' with the post on and outside a simulation, one creation per name. An
#' answer that does not stand leaves the row stopped on its collision. The
#' field is never the name created, and no other verdict reads it.
#'
#' **The person is validated as the pair they will become, before being
#' made.** Step 4 hands the row to `register_to_desired()` under the name the
#' round would create, for the same data errors and the same rule on repeated
#' pairs a resolved row meets, and keeps only the errors. And once the scope
#' gate has let the row through, the instance rehearses the grant as a dry
#' run, which is the only way to learn whether the role and the group exist in
#' the project. A row that fails either takes its own code and nobody is born;
#' otherwise the account, its welcome and its key would precede a refusal that
#' arrives one round later and that no new round can take back.
#'
#' **The row it creates stays `absent` for this pass** and becomes `created` at
#' the next one, which is decision 4 working as written rather than a delay
#' being tolerated: `created` is the row whose previous verdict was `absent` and
#' that now matches, and that memory lives in the register. An answered
#' collision stays `collision` the same way, and becomes `created` when the
#' account it finds is the one its answer named. A round that wrote
#' `created` on the strength of having just made the account would be keeping a
#' second source of truth beside the sweep, which is the thing decision 4 of the
#' channel's design forbids.
#'
#' **One creation per name in a round**, `creation_shares()`: the oldest row
#' that waits for a name makes it. Another row of the same person shares that
#' account, its key and its welcome, and becomes `created` with it; a row of
#' somebody with the same name waits, and next round meets a namesake.
#'
#' Idempotent by construction: a round interrupted between applying and writing
#' the outcome leaves the row as still to do, and the next round applies it
#' again. That is harmless because the diff finds it already conforming and
#' classifies it `noop` — and it is the reason the job can be killed at any
#' moment without repair.
#'
#' A `project_id` the register accepted but that is not a number is named here
#' with `DATO_PROGETTO_INESISTENTE` right after the pure layer runs, and before
#' the scope gate ever sees the row. `validate_request()` catches the ones that
#' will not coerce; this catches the ones that coerce to something else, since
#' `as.integer("9003.7")` is `9003L` and not `NA`, while `scope_pairs()` admits
#' the row on `requested_by` alone. Left to the gate it would come back as a
#' scope refusal, "you may not ask for that project", when the truth is "that
#' is not a project number" — a data error the referent can act on, not a
#' permission they are sent to go ask for when they already hold it.
#'
#' @param register_url,register_token The register's host and API token.
#' @param hosts Named character vector, instance name to hostname, optionally
#'   carrying the path REDCap is mounted under. The register names instances
#'   (`edc10`); only this map knows where they are, and it is also where the
#'   welcome message takes the address it gives a new account.
#' @param secrets Named character vector, instance name to shared secret. An
#'   instance whose secret could not be read is named here with `NA` rather
#'   than left out, so the two failures stay distinguishable.
#' @param graph_token,graph_url The Microsoft Graph access token and endpoint
#'   the sweep of step 3 is made with. Both are arguments and neither has a
#'   default: this repository is public, and an endpoint written in is an
#'   endpoint published. An empty endpoint is not an error here but a sweep
#'   that could not start, which is what the parameters sheet says a missing
#'   `UBEP_GRAPH` does — every row takes a transport error instead of a
#'   verdict, rather than the round dying with a message nobody reads.
#' @param instances The fleet, in the order the register's `server` field
#'   carries it, for the dictionary comparison. `NULL` compares the other
#'   fields and declares the substitution.
#' @param dry_run Whether to simulate. Defaults to `TRUE`.
#' @param mailer `function(to, cc, subject, body, attachments = NULL)`
#'   returning `ok` and `errors`, or `NULL` for no post. `attachments`, the
#'   files of a message that carries any, comes with the welcome only. With
#'   no post the round writes what changed and sends nothing, as it did
#'   before the post existed, and it **creates nobody**, even when it
#'   writes: the key an account is born with leaves by the post and by no
#'   other road, so a creation without it would leave an account whose key
#'   nobody holds. The row waits, and the round's errors
#'   carry `TRASPORTO_CREAZIONE_SENZA_POSTA`. The same holds for a mailer
#'   that takes neither `attachments` nor `...` (a runner older than the
#'   package), and for a welcome whose attachments are missing or not the
#'   approved ones (`mail_welcome_attachments_check()`): the welcome would
#'   fail after the account was born, and with it the key.
#' @inheritParams mail_round
#' @param approvers The IT accounts whose approval of a change counts on any
#'   row, as REDCap usernames. Read by the runner from the machine and empty
#'   by default, so a runner that does not pass it leaves the owner as the
#'   only one who approves.
#' @param channel_account The REDCap username that holds the register's
#'   token, the account the round writes with, or more than one while the
#'   token changes hands. Only their writes of `owned_by` are believed; with
#'   `NULL`, the default, none is, every row belongs to its creator, and the
#'   round writes no `owned_by`. The runner reads it from
#'   `UBEP_CANALE_UTENTE`, a list separated by commas, which it requires.
#' @param banchi The instances of `hosts` that are benches, which step 3b
#'   never asks. Empty by default, so every instance counts as a production:
#'   in doubt an instance is asked, as the observer watches it. The runner
#'   reads them from the inventory, `"banco": true`.
#' @param at When the round ran, as `YYYY-MM-DD HH:MM` in UTC. It gives the
#'   round its one day: the date REDCap judges expirations on,
#'   the one in Rome, is taken from it once (`redcap_today()`) and passed to
#'   the last day of each row, the choice of the rows lapsed and the gate on
#'   the referent's permission, as the messages read it from the outcome. It
#'   has to be the instant the round starts: before it writes to an instance
#'   and before it creates a person the round reads the clock again, and a
#'   day in Rome other than the one of `at` (a round that passes Rome's
#'   midnight, or an `at` that is not now) keeps it from acting, with
#'   `TRASPORTO_GIORNO_CAMBIATO` on the rows it would have acted on and in
#'   `errori`. A value that does not read as an instant stops the round.
#'
#' @return A list with `at`, `fermato`, `schema`, `istanze`, `esiti`,
#'   `credenziali`, `scritte` and `errori`. `scritte` counts the outcomes
#'   REDCap took and not the identities: they are two writes into two field
#'   families, and one counter for both would be a number nobody could read
#'   back into either. `credenziali` carries what the accounts created this
#'   round were born with, and it is the only road those take. `errori`
#'   carries the codes of every write and log that failed, and
#'   `TRASPORTO_PASSAGGIO_NON_REGISTRATO` when a passage could not be written
#'   into the log, whether it takes two writes (the field already showed the
#'   new owner) or one that was refused or ran out of time, and
#'   `TRASPORTO_SIGILLO_NON_REGISTRATO` when an applied row's field already
#'   held the seal the round writes and the channel's last seal in the log
#'   is another, and `TRASPORTO_ENTRA_ID_NON_REGISTRATO` when an Entra
#'   account could not be written into the log, whether it takes two writes
#'   (the field already showed it) or one that was refused or ran out of
#'   time.
#'   A round that finds the register sealed and none of the
#'   accounts of `channel_account` in its log stops, `fermato`, with
#'   `TRASPORTO_REGISTRO_CANALE_ASSENTE` (`log_channel_absent()`).
#'
#' @keywords internal
provisioning_reconcile <- function(register_url,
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
                                   at = format(
                                     Sys.time(), "%Y-%m-%d %H:%M", tz = "UTC"
                                   )) {
  stopifnot(
    is.character(hosts), !is.null(names(hosts)),
    is.character(secrets), !is.null(names(secrets)),
    is.character(graph_token), length(graph_token) == 1L,
    is.character(graph_url), length(graph_url) == 1L,
    is.logical(dry_run), length(dry_run) == 1L, !is.na(dry_run),
    is.character(approvers),
    channel_account_valid(channel_account),
    is.character(banchi),
    is.character(at), length(at) == 1L
  )
  # The day of the round, read once: read again at each gate, a round that
  # passes Rome's midnight judged a row on one day and wrote its outcome and
  # its message, which carry `at`, on the other.
  today <- redcap_today(as.POSIXct(at, format = "%Y-%m-%d %H:%M", tz = "UTC"))
  if (is.na(today)) {
    stop("`at` is not an instant `YYYY-MM-DD HH:MM`: ", at, call. = FALSE)
  }
  # And the clock is read again before the round acts on what it judged. A
  # round that starts before Rome's midnight and acts after it would act on
  # the day before, when REDCap judges on the next: a referent's permission
  # closed at midnight would still grant, a person would be created for a
  # last day already passed. The day only moves forward, so a reading just
  # before an act that still gives `today` covers every gate before it; one
  # that gives another day keeps the act from happening, under
  # `TRASPORTO_GIORNO_CAMBIATO`, and the next round judges again on its own
  # day. The direction that does not grant, decided on 2026-11-24. The same
  # reading stops a round whose `at` is not now.
  day_turned <- function() {
    !isTRUE(redcap_today() == today)
  }

  # Send first, write after. A row whose message did not leave stays as the
  # register has it, so the next round finds it changed again and retries --
  # the queue is the register, and no second state exists to keep aligned. The
  # cost accepted in exchange is a duplicate, never a loss.
  #
  # With no mailer the round behaves exactly as it did before the mail existed:
  # everything changed is written, nothing is sent. That is the default on
  # purpose, because installing the package must not start a mail on the next
  # timer. The one thing it does not do is create: this function does not look
  # at the births when there is no mailer, so step 10 makes nobody exist.
  #
  # It is a function and not two call sites because the round writes to the
  # register in two places -- here and on a failed sweep -- and a notification
  # that skipped one of them would be a `transport_error` nobody was told
  # about.
  # `identified` is empty by default because the branch above calls this before
  # the sweep has resolved anybody: a round that could not ask the tenant has
  # no identity to tell, and saying so is the honest message.
  posted <- function(changed,
                     born = list(),
                     identified = NULL,
                     granted = character()) {
    if (is.null(mailer)) {
      return(list(
        recapitate = changed, errori = character(),
        contatori = list(
          posta_partite = 0L, posta_fallite = 0L,
          credenziali_recapitate = 0L, credenziali_perse = 0L,
          benvenuti_recapitati = 0L, benvenuti_persi = 0L,
          accessi_recapitati = 0L, accessi_persi = 0L,
          posta_dirottata = FALSE
        )
      ))
    }
    mail_round(
      changed, register, born, mailer, dry_run,
      redirect_to = redirect_to, copy_to = copy_to, reply_to = reply_to,
      identified = identified, hosts = hosts, granted = granted, at = at
    )
  }

  empty_outcomes <- outcome_payload("", "pending")[0, , drop = FALSE]
  empty_instances <- data.frame(
    server = character(), raggiunta = logical(),
    ambito_leggibile = logical(), errori = character(),
    stringsAsFactors = FALSE
  )

  halted <- function(errors, schema = NULL) {
    list(
      at = at, fermato = TRUE, schema = schema, istanze = empty_instances,
      esiti = empty_outcomes, scritte = 0L, errori = errors
    )
  }

  # 1. the schema, before anything reads a record. A dictionary that drifted is
  # also a dictionary register_to_desired() would meet as a missing column, and
  # a stopifnot() is a worse place to learn it than a gate that says so.
  metadata <- register_metadata(register_url, register_token)
  if (!isTRUE(metadata[["ok"]])) {
    return(halted(metadata[["errors"]]))
  }

  schema <- round_schema_verdict(
    compare_dictionary(metadata[["dictionary"]], instances)[["differences"]]
  )
  if (isTRUE(schema[["blocks"]])) {
    return(halted("DIZIONARIO_DERIVATO", schema = schema))
  }

  # 2. the register
  reading <- register_records(register_url, register_token)
  if (!isTRUE(reading[["ok"]])) {
    return(halted(reading[["errors"]], schema = schema))
  }

  register <- reading[["records"]]
  quiet <- list(
    at = at, fermato = FALSE, schema = schema, istanze = empty_instances,
    esiti = empty_outcomes, scritte = 0L, errori = character()
  )
  if (nrow(register) == 0L) {
    return(quiet)
  }

  outcome_rows <- function(ids, outcome, detail = "", applied_as = "") {
    if (length(ids) == 0L) {
      return(empty_outcomes)
    }
    do.call(rbind, lapply(ids, function(id) {
      outcome_payload(
        as.character(id), outcome,
        detail = paste(detail, collapse = ","), at = at,
        applied_as = applied_as
      )
    }))
  }

  record_ids <- as.character(register[["record_id"]])

  # 3. who each row is talking about. The sweep reads the tenant whole because
  # the contact address is not filterable server-side, which also makes the
  # comparison ours and therefore able to normalize -- some accounts carry the
  # address with spaces at the edges, and an `eq` would have called them all
  # `absent`, which is the verdict that opens the creation branch.
  #
  # An endpoint that is not there is not a crash: the parameters sheet says a
  # missing `UBEP_GRAPH` means the sweep does not start and every row takes a
  # transport error, and a `stopifnot()` here would instead kill the round with
  # a message that reaches nobody, since a round that does not return leaves no
  # record and `ubep-canale-assenza` then says the channel is not running.
  sweep <- if (nzchar(graph_url) && nzchar(graph_token)) {
    directory_users(graph_token, graph_url)
  } else {
    list(
      ok = FALSE, errors = "TRASPORTO_DIRECTORY_SENZA_ENDPOINT", users = NULL
    )
  }

  # A sweep that failed is a transport error on every row, and the round asks
  # no instance anything. "I could not ask" is not "you are not the one", so
  # the rows go back in the queue rather than closing against whoever filed
  # them. And nothing is acted on: the `identity` the register still carries
  # was confirmed by some earlier round and by nothing in this one, so granting
  # under it would be granting under a verdict nobody produced this pass --
  # which is the same reason the gate reads the value it has just computed.
  if (!isTRUE(sweep[["ok"]])) {
    outcomes <- outcome_rows(
      record_ids, "transport_error", detail = sweep[["errors"]]
    )
    # This branch writes into the register too, so it goes through the same
    # door: a notification that skipped it would be a transport error the
    # referent was never told about.
    posta <- posted(round_changed(register, outcomes))
    import <- register_import(
      register_url, register_token, posta[["recapitate"]]
    )
    return(list(
      at = at, fermato = FALSE, schema = schema, istanze = empty_instances,
      esiti = outcomes, scritte = import[["scritte"]],
      posta = posta[["contatori"]],
      errori = c(import[["errors"]], posta[["errori"]])
    ))
  }

  # The sweep folded once for every row (`directory_folds()`, 0.29.0): what
  # the resolution and the check of the Entra account compute from the
  # directory alone, which once a row was most of the round.
  folds <- directory_folds(sweep[["users"]])
  resolutions <- lapply(seq_len(nrow(register)), function(i) {
    resolve_identity(
      as.list(register[i, , drop = FALSE]), sweep[["users"]], folds = folds
    )
  })

  # `carried` is the seal the field holds. Read here, before the owners' log
  # says which seal the round believes, because step 3b asks about a row by
  # its field: a row whose field an import filled is not asked, and step 10
  # creates nobody for it.
  carried <- trimws(as.character(register[["applied_seal"]] %||% ""))
  carried[is.na(carried)] <- ""

  # 3b. A name REDCap still knows counts as taken (item 4 (b') of the
  # 0.26.0). Only for the rows that could create: a verdict that opens the
  # creation, a request not revoked, a field with no seal. One question per
  # production instance with every name of every such row, and none on the
  # ordinary night. The rows are resolved again with the answer; a row whose
  # names could not all be asked, or whose window REDCap knows whole, has no
  # verdict and stops on `TRASPORTO_NOME_NON_VERIFICATO`.
  first_verdicts <- identity_normalize(vapply(
    resolutions, function(answer) as.character(answer[["identity"]]),
    character(1)
  ))
  candidates <- first_verdicts %in% c("absent", "collision") &
    !trimws(as.character(register[["request_status"]])) %in% "revoked" &
    !nzchar(carried)
  name_errors <- character()
  free_names <- character()
  unverified <- logical(nrow(register))
  if (any(candidates)) {
    taken <- identity_normalize(sweep[["users"]][["userPrincipalName"]])
    asked_names <- unique(unlist(lapply(which(candidates), function(i) {
      upn_window(as.character(resolutions[[i]][["composed"]]), taken)
    })))
    known <- round_known_names(
      asked_names, setdiff(names(hosts), banchi), hosts, secrets
    )
    name_errors <- known[["errors"]]
    free_names <- setdiff(
      identity_normalize(known[["asked"]]), known[["known"]]
    )
    for (i in which(candidates)) {
      resolutions[[i]] <- resolve_identity(
        as.list(register[i, , drop = FALSE]), sweep[["users"]],
        redcap = known[c("asked", "known")], folds = folds
      )
    }
    unverified <- candidates & vapply(resolutions, function(answer) {
      "TRASPORTO_NOME_NON_VERIFICATO" %in% answer[["errors"]]
    }, logical(1))
  }

  verdicts <- vapply(
    resolutions, function(answer) as.character(answer[["identity"]]),
    character(1)
  )
  resolved_names <- vapply(
    resolutions, function(answer) as.character(answer[["username"]]),
    character(1)
  )
  # A row step 3b could not verify keeps the name the register holds, for
  # the seal and for every decision below, and the identity door does not
  # write it.
  held_names <- as.character(
    register[["username"]] %||% rep("", nrow(register))
  )
  held_names[is.na(held_names)] <- ""
  resolved_names[unverified] <- held_names[unverified]

  # The minutes of the verdict, written through the door that takes nothing
  # else, and only for the rows it moved. `register` is the register as read
  # and stays that way: it is what the two comparisons below are made against,
  # and a frame already carrying this round's answers would compare a value
  # with itself and report that nothing ever changes.
  #
  # Written once the rule of the pair has judged the rows, decided on
  # 2026-11-12 (L6), and for the rows `open` names: nothing below reads what
  # it writes, so the moment changes no decision of this round, only where
  # the write stands in the log, still below the outcome, the owner and the
  # seal.
  #
  # Nor for a row step 3b could not verify (item 4 (b')): the register keeps
  # the proposal and the verdict it holds, so an answer already given stands
  # for the next round, which asks again.
  write_identities <- function(open, names = resolved_names,
                               verdicts_of = verdicts) {
    open <- open & !unverified
    register_identity_import(
      register_url, register_token,
      round_changed(
        register,
        do.call(rbind, c(
          list(identity_payload("", "", "")[0, , drop = FALSE]),
          lapply(which(open), function(i) {
            identity_payload(record_ids[[i]], names[[i]], verdicts_of[[i]])
          })
        )),
        fields = c("username", "identity")
      )
    )
  }

  # What the gate refuses stops here and enters nothing that follows: not the
  # desired state, not the scope question, not an instance. `ambiguous` and
  # `collision` come back to whoever filed the row, under a code that names
  # what they can correct.
  #
  # `absent` is neither of those and is the reason this is two tests and not
  # one. It is not actionable -- there is nobody to grant a right to -- but it
  # is the one verdict the round closes by itself, by creating. So it stays
  # standing: it goes on to the scope question, because whoever could not have
  # granted that project by hand must not be able to make the person to grant
  # it to either, and that question is answered by an instance.
  admitted <- identity_actionable(verdicts)

  # A revocation on an account that cannot sign in is the one row the gate
  # admits without a confirmed identity of the usual kind. Taking a right away
  # does not need the person to sign in, and stopped here the right would stay
  # in REDCap with nothing in the channel able to remove it -- which is not
  # what happened while a deactivated account still read as `existing`. The
  # UPN is the one the sweep found, so the pair is the right one; everything
  # else about the row is judged as for any other.
  admitted <- admitted | (
    identity_normalize(verdicts) == "disabled" &
      trimws(as.character(register[["request_status"]])) %in% "revoked"
  )
  absent <- !admitted & identity_normalize(verdicts) == "absent"

  # A collision the referent answered, decided on 2026-10-27: the account
  # that holds the composed name is somebody else, and the row asks for a new
  # one under the proposal, the answer being that proposal pasted into
  # `distinct_username` (`collision_answered()`). From here on such a row is
  # what an `absent` one is, a person to create, under one name each:
  # `creation_names`, the composed name for `absent` and the proposal for an
  # answered collision. Both were found free by this sweep, and the field is
  # compared with the proposal and never used as a name.
  answered <- !admitted & identity_normalize(verdicts) == "collision" &
    collision_answered(register, resolutions)
  creating <- absent | answered
  creation_names <- vapply(seq_along(resolutions), function(i) {
    field <- if (absent[[i]]) "composed" else "username"
    if (creating[[i]]) {
      as.character(resolutions[[i]][[field]] %||% "")
    } else {
      ""
    }
  }, character(1))

  # A request revoked before it was ever served. Until now `request_status`
  # reached only `register_to_desired()`, so the creation branch hung off the
  # verdict alone and a row somebody had revoked still made the person exist.
  # The two are not the same question -- a revocation speaks about the access
  # and the verdict about who somebody is -- but nobody who revokes an unserved
  # request expects an account to come of it. The only other answer available
  # was to tell people to delete the record instead, and that contradicts what
  # the form itself promises: absence is not a request.
  withdrawn <- creating &
    trimws(as.character(register[["request_status"]])) == "revoked"

  awaiting <- creating & !withdrawn

  # A row somebody edited after the round applied it. REDCap has no per-row
  # ownership -- rights are per instrument, and the only thing that partitions
  # rows are data access groups, which this project does not have on purpose --
  # so any referent can edit any row, in good faith or by mistake. The seal is
  # what notices: it covers what was asked and not what happened, so it moves
  # only when somebody changed the request itself.
  #
  # `carried` is the seal the field holds, and `sealed` the one the round
  # believes. They are the same until the owners' log is read: with the
  # channel's account configured, the seal the round compares against is the
  # channel's last one in that log, `log_channel_seal()`, and not the field,
  # which an import writes as any other (decided on 2026-10-17). Without the
  # account the field stands. Without the log it stands too, and then no row
  # has an owner this round, so none is carried out.
  sealed <- carried
  tampered <- nzchar(sealed) & sealed != request_seal(register)

  # Who was authenticated when each row was made. It is the row's owner until
  # the round passes the row on, the name the gate judges when nobody changed
  # the row and the one person a change by somebody else waits for, so it is
  # read before the changed rows are judged. `requested_by` cannot be it:
  # `@USERNAME` is an action tag, it governs the form REDCap draws, and an
  # import draws none -- measured on 2026-09-02, an import writes that field
  # verbatim, so anyone with the Data Import Tool could declare themselves
  # somebody who manages the project and have the gate check that somebody's
  # rights.
  #
  # Asked with `logtype = "record_add"` and no window at all, and both halves
  # matter. The classification is REDCap's, so this package never reads the
  # prose of `action` -- one act reads `Create record 7` from the form and
  # `Create record (import) 20` from an import. And a record is created once,
  # so the answer holds one row per record that ever existed: it grows with
  # the register rather than with the traffic, where a window would lose the
  # creation of every row filed before yesterday.
  #
  # Still one call for the whole round, and still only when a row needs it.
  #
  # A log that could not be read holds the rows that needed it, and the rows
  # do not say why: a held row reads the same whether nobody approved it or
  # nobody could ask. So the register's answer goes into the round's own
  # errors, where it reaches whoever reads the record -- us, under the
  # `TRASPORTO_` code the register gave -- instead of being dropped here.
  log_errors <- character()
  creators <- rep("", nrow(register))
  owners_now <- rep("", nrow(register))
  # The owners' log, kept for the pair each row carried out: `NULL` when it
  # was not asked or could not be read.
  owners_log <- NULL
  # The Entra account each row was carried out for, from the same log
  # (`log_channel_entra_id()`, item 11 of the 0.27.0): `""` when the channel
  # never wrote one, `NA` when the log cannot say, or the channel's account
  # is not configured, or the log was not read. `NA` checks nothing and
  # writes nothing.
  entra_believed <- rep(NA_character_, nrow(register))
  # A candidate is read for too: its collision, or its stop on a silent
  # production, is a message whose reader is the owner, and without the log
  # it would go to IT alone. And a row whose field holds a seal (item 11 of
  # the 0.27.0): the account it was carried out for is read from this log,
  # and a register whose only sealed rows stop on their identity would not
  # be read otherwise, and the check would say nothing on them.
  if (any(admitted | awaiting | tampered | candidates | nzchar(carried))) {
    reading_creations <- register_log(
      register_url, register_token, logtype = "record_add"
    )
    if (isTRUE(reading_creations[["ok"]])) {
      creators <- log_creators(reading_creations[["log"]], record_ids)

      # Who each row belongs to now: the newest write of `owned_by` signed by
      # the channel's account, or the creator, `log_owner()`. One call for
      # the whole round, `logtype = "record"` and no window, since a passage
      # can be older than any window and the row would go back to its creator
      # without it. That logtype holds creations, changes and deletions in
      # REDCap's order, so `log_of_record()` cuts the lives as on one row's
      # log; a REDCap that ignored the parameter would answer with the whole
      # log, a superset `log_owner()` filters by row and by field. Asked only
      # once the creators are known, since the owner falls back on them. A
      # row whose owner the log cannot say, or a log that could not be read,
      # has no owner this round: `""`, the direction that does not grant.
      reading_owners <- register_log(
        register_url, register_token, logtype = "record"
      )
      if (isTRUE(reading_owners[["ok"]])) {
        # A configured account the log has never seen, on a register the
        # channel has sealed: a name typed wrong, or the old account dropped
        # too early. Every write of the channel would read as somebody
        # else's, so the round stops here, before it judges or writes
        # anything but the identities of the rows never sealed, which the
        # rule of the pair does not concern; a sealed row waits for a round
        # that judges it (L6).
        if (!is.null(channel_account) &&
              log_channel_absent(reading_owners[["log"]], channel_account)) {
          identity_written <- write_identities(!nzchar(carried))
          return(halted(
            c(identity_written[["errors"]],
              "TRASPORTO_REGISTRO_CANALE_ASSENTE"),
            schema = schema
          ))
        }
        owners_log <- reading_owners[["log"]]
        owners_now <- vapply(seq_along(record_ids), function(i) {
          owner <- log_owner(
            reading_owners[["log"]], record_ids[[i]], creators[[i]],
            channel_account
          )
          if (is.na(owner)) "" else owner
        }, character(1))
        # The seal, from the same log and for the same reason as the owner:
        # a seal another account imported says nothing about what the round
        # carried out. A row the channel never sealed in its current life is
        # one the round never carried out, whatever the field says.
        if (!is.null(channel_account)) {
          sealed <- vapply(record_ids, function(id) {
            log_channel_seal(reading_owners[["log"]], id, channel_account)
          }, character(1), USE.NAMES = FALSE)
          tampered <- nzchar(sealed) & sealed != request_seal(register)
          entra_believed <- vapply(record_ids, function(id) {
            log_channel_entra_id(reading_owners[["log"]], id, channel_account)
          }, character(1), USE.NAMES = FALSE)
        }
      } else {
        log_errors <- c(log_errors, reading_owners[["errors"]])
      }
    } else {
      log_errors <- c(log_errors, reading_creations[["errors"]])
    }
  }

  # A row the round has never applied carries no seal to compare, and is its
  # owner's all the same: changed by somebody else while it waits in the
  # queue, it would be carried out with nobody asking the owner. So its log
  # is read too, whenever the round could act on it: the gate let it through
  # or it waits to be created, and its owner is known. A row whose owner
  # could not be read stops at the gate anyway, on a `TRASPORTO_` code.
  fresh <- !nzchar(sealed) & (admitted | awaiting) & nzchar(owners_now)
  checked <- tampered | fresh

  # The log is read only for a row that needs it, one call per row and with no
  # window: the question is who touched this row since the round last applied
  # it, or since it was filed, and that can be longer ago than any window. A
  # window of a day lost the edit and kept the approval that came after it, so
  # the change had no author and the approval passed for somebody else's. On
  # the ordinary night nothing is tampered with, every row has been applied,
  # and the register is never asked at all; a row waiting to be applied costs
  # one call for each round it waits.
  events <- log_frame(list())
  unread <- logical(length(record_ids))
  for (i in which(checked)) {
    reading_log <- register_log(
      register_url, register_token, record = record_ids[[i]]
    )
    # A log that could not be read leaves the row held. "I could not ask who
    # did this" is not "the owner did it", and between the two ways of being
    # wrong this is the one that does not grant. It has to be said, not left
    # to the empty log: on a row never applied an empty log reads as nobody
    # having changed it.
    if (isTRUE(reading_log[["ok"]])) {
      events <- rbind(events, reading_log[["log"]])
    } else {
      unread[[i]] <- TRUE
      log_errors <- c(log_errors, reading_log[["errors"]])
    }
  }

  # An answer to a collision stands only when it was written after the round
  # asked, `log_answer_stands()`: above the channel's write of the proposal
  # in the row's log, which the round has just read. One that does not, or
  # whose log the round did not read although it knows the owner, goes back
  # where it was: no person to create, and the row stops on its collision as
  # if nobody had answered. A log the round could not read keeps the row
  # where it is, and it stops on the code of that failure; an owner the log
  # does not name stops it at the gate, on the same kind of code.
  heard <- answered & awaiting
  stands <- heard & checked & !unread
  stands[stands] <- vapply(which(stands), function(i) {
    log_answer_stands(
      events, record_ids[[i]], resolved_names[[i]],
      channel_account = channel_account
    )
  }, logical(1))
  unheard <- heard & !stands & !unread & nzchar(owners_now)
  awaiting <- awaiting & !unheard
  checked <- checked & !(unheard & !tampered)

  # The version carried out is read from the owners' log, which the round
  # holds whole, and not from the row's own log: an account renamed on Entra
  # moves no seal, since the register still holds the old name when it is
  # read, so that row is never among the ones whose log is asked for.
  #
  # Rebuilt and verified by the channel's seal, `log_executed_row()`
  # (decided on 2026-11-12): a write made before the round read the row is
  # carried out whoever made it, one made while it ran is not, whoever made
  # it. Where no version of the log gives the seal, the pair is read as the
  # 0.25.0 read it, `log_executed_unverified()`, and the person as well: the
  # rule is never worse than it was.
  person_fields <- c("first_name", "last_name", "contact_email")
  resolvable <- identity_normalize(verdicts) %in%
    c("existing", "created", "disabled")
  # A row whose seal did not move is the version carried out: the channel's
  # seal covers every intent field, and the register as read matches it.
  # Read from the log instead, a version the log cannot rebuild would leave
  # the row unknown with nothing changed. An account renamed on Entra is
  # still seen: the register as read holds the old name.
  from_log <- !is.null(owners_log) & nzchar(sealed) &
    (is.null(channel_account) | tampered)
  executed_row <- lapply(seq_along(record_ids), function(i) {
    if (!from_log[[i]]) {
      return(NULL)
    }
    log_executed_row(owners_log, record_ids[[i]], channel_account)
  })
  pair_fields <- c("server", "project_id", "username")
  executed_pair <- lapply(seq_along(record_ids), function(i) {
    if (is.null(owners_log) || !nzchar(sealed[[i]])) {
      return(NULL)
    }
    if (!from_log[[i]]) {
      at <- function(field) {
        value <- trimws(as.character(register[[field]][[i]]))
        if (length(value) != 1L || is.na(value)) "" else value
      }
      return(vapply(pair_fields, at, character(1)))
    }
    verified <- executed_row[[i]]
    if (!is.null(verified)) {
      return(vapply(pair_fields, function(field) {
        as.character(verified[["row"]][[field]])
      }, character(1)))
    }
    log_executed_unverified(
      owners_log, record_ids[[i]], creators[[i]],
      approvers = approvers, channel_account = channel_account
    )
  })

  # A closed row: the channel's last seal is the closure's, a revocation
  # sealed under the empty name while its person was gone from Entra (item 14
  # of the limits). Set back to active, its last seal names nobody, and the
  # round judged it as carried out for nobody: no check of the account, no
  # rule of the pair on the person, "unknown" in the message. Its name
  # carried out is the last one the channel granted on the row,
  # `log_granted_names()`, verified by its own seal: for the check of the
  # account, the rule of the pair, the claims of the duplicates and the
  # message, also when the version of the closure does not verify. Only on a
  # row that asks for an access, `reopened`: a row left revoked keeps the
  # closure, and its revocation and the identity door are as before. The
  # pair as it was, `executed_plain`, is what a revocation would leave on.
  executed_plain <- executed_pair
  closed <- vapply(seq_along(record_ids), function(i) {
    pair <- executed_pair[[i]]
    !is.null(pair) && !is.null(channel_account) &&
      !is.na(pair[["username"]]) && !nzchar(pair[["username"]])
  }, logical(1))
  granted_closed <- lapply(seq_along(record_ids), function(i) {
    if (!closed[[i]]) {
      return(character())
    }
    log_granted_names(owners_log, record_ids[[i]], channel_account)
  })
  reopened <- closed &
    !(trimws(as.character(register[["request_status"]])) %in% "revoked")
  granted_known <- reopened & lengths(granted_closed) > 0L
  for (i in which(granted_known)) {
    executed_pair[[i]][["username"]] <- granted_closed[[i]][[1L]]
  }
  # A closed row set back to active with no name granted that the log
  # verifies, carried out more than once in its life: the closure and an
  # execution below it, which granted somebody the log cannot name (V4b of
  # the verification of the limits). A row closed at its only execution,
  # revoked before any round served it, granted nothing, and set back to
  # active is a request like the others.
  granted_unknown <- vapply(seq_along(record_ids), function(i) {
    if (!reopened[[i]] || granted_known[[i]]) {
      return(FALSE)
    }
    mine <- log_of_record(owners_log, record_ids[[i]])
    channel <- log_channel_accounts(
      owners_log, record_ids[[i]], channel_account
    )
    length(log_executions(mine, channel, channel_account)) >= 2L
  }, logical(1))

  # The way out of the register for a renamed account, decided on
  # 2026-11-12 (item 12): a revoked row the channel carried out, whose
  # version carried out is certain (the seal did not move, or the log
  # rebuilds it and the seal verifies it), on the instance and the project
  # carried out, revokes the username carried out, whatever the resolution
  # says now: the account renamed, an internal contact the tenant no longer
  # holds, `ambiguous`, a collision nobody answered. `revocation_exits()`.
  # Revoking another name would take away an access the row never gave, and
  # leave the one it gave on the instance with no row to govern it.
  #
  # For such a row the name for the whole round is the one carried out:
  # the plan, the gate, the claims of the duplicates, the mail and the seal,
  # so that the version revoked is sealed under the name carried out. Sealed
  # under the resolved one, the next round would find the row intact, read
  # the pair from the register and revoke every night the new name, the
  # login a new request gives the person. It is admitted at the gate like
  # any other revocation, and leaves the creation branch: a collision nobody
  # answered creates nobody.
  #
  # Outside: a person the tenant no longer holds, whose revocation closes
  # before any instance is asked, as before (decided on 2026-11-12); and an
  # instance or a project moved, which stays a change of pair.
  certain <- vapply(seq_along(record_ids), function(i) {
    !is.null(executed_pair[[i]]) &&
      (!from_log[[i]] || !is.null(executed_row[[i]]))
  }, logical(1))
  # And only on a name the channel gave an access to on this row, sealing it
  # active (`log_granted_names()`, RC1 of the review): a request withdrawn
  # before its person was created is sealed under a name nobody was given.
  # Read on the channel's own seals, so with the channel's account
  # configured only.
  exiting <- vapply(seq_along(record_ids), function(i) {
    ask <- function(granted) {
      revocation_exits(
        executed_pair[[i]], register[i, , drop = FALSE],
        certain = certain[[i]], creating = creating[[i]] && !unheard[[i]],
        granted = granted
      )
    }
    # The log is read again only for a row that would exit on its own name.
    name <- identity_normalize(executed_pair[[i]][["username"]] %||% "")
    ask(name) && !is.null(channel_account) &&
      ask(log_granted_names(owners_log, record_ids[[i]], channel_account))
  }, logical(1))
  resolved_names[exiting] <- vapply(
    executed_pair[exiting], function(pair) pair[["username"]], character(1)
  )
  admitted <- admitted | exiting
  creating <- creating & !exiting
  withdrawn <- withdrawn & !exiting
  awaiting <- awaiting & !exiting

  # The register as this round will have left it, and not as it read it. The
  # round resolves `username` and writes it back in this same pass, so sealing
  # the row as read would seal a version the register is about to stop
  # holding: `username` is inside the seal -- it has to be, since changing it
  # changes who gets the access -- and the next round would find every applied
  # row modified, by the round's own hand. The mechanism would accuse itself
  # on the ordinary path, on every row, one pass after each apply.
  #
  # The seal a held row asks its owner to paste is computed on it for the
  # same reason: the owner reads the row after this round has written the
  # username, and a seal of the row as read would never match it. And the
  # authors of a change are read against it: a field the round is about to
  # bring back to the value carried out is no change, the username included.
  #
  # `resolved_names` is what the register ends up with either way: written when
  # it differs, already there when it does not. Save a closed row revoked that
  # the round does not carry to the instance (`door_later`, below): it keeps
  # the name it holds until the round that carries it out.
  #
  # So a sealed row whose resolution names nobody keeps the name it holds
  # (RE1 of the review of the unit E of the 0.27.0): the identity door does
  # not write it (RR1), and a held row whose seal were computed on the
  # proposal or the empty name would ask its owner for a seal no approval
  # could ever match. The same condition as the door's, below.
  kept_name <- (if (is.null(owners_log)) nzchar(carried) else nzchar(sealed)) &
    !resolvable & !(creating & !unheard) & !exiting
  resolved_names[kept_name] <- held_names[kept_name]
  register_after <- register
  register_after[["username"]] <- resolved_names
  seal_after <- request_seal(register_after)

  # A change made by the owner alone is the owner's to make, and goes on as
  # any other row. Anybody else's hand in it and the row stops here, where a
  # withdrawn one stops, until the owner approves: applying it would grant
  # whatever the edit says on the authority of a round that ran before the
  # edit existed, and of a request that belongs to somebody else. The rule is
  # in `change_needs_approval()` and nowhere else. An edit made while an
  # earlier round ran counts as well: it sits below that round's seal, which
  # covers only what the round had read, and `log_pending_authors()` finds it
  # there.
  #
  # Whether a row carries a seal is the believed seal's to say, not the
  # field's.
  believed <- register_after
  believed[["applied_seal"]] <- sealed
  awaits <- checked
  awaits[checked] <- seal_needs_approval(
    believed[checked, , drop = FALSE], events, creators[checked],
    approvers, channel_account = channel_account
  )
  # Save a closed row revoked whose only change is the name the channel
  # wrote over the closure (RF1 and RF4 of the review of the correction of
  # F1 of the 0.29.0, way (b) restricted, decided on 2026-11-25): a round
  # that wrote it and did not seal the row, on the reopened row or under the
  # 0.28.0, and then the row back to revoked. The change is the channel's
  # own, with nobody to ask, and the row goes on as a revocation: no other
  # field, no author, the name written by the channel alone,
  # `log_closure_named_by_channel()`. A row that asks for an access is
  # never one.
  channel_named <- awaits & closed & !reopened & !unread & nzchar(owners_now)
  channel_named[channel_named] <- vapply(which(channel_named), function(i) {
    authors <- log_pending_authors(
      events, record_ids[[i]], creators[[i]], register_intent_fields(),
      approvers, channel_account = channel_account,
      current = register_after[i, , drop = FALSE]
    )
    !anyNA(authors) && length(authors) == 0L &&
      log_closure_named_by_channel(
        events, record_ids[[i]], register[i, , drop = FALSE], sealed[[i]],
        channel_account
      )
  }, logical(1))
  awaits <- awaits & !channel_named
  cleared <- awaits & seal_approved(
    register, events, creators, approvers, channel_account = channel_account
  )

  # A changed row whose log could not be read, or whose owner the log does
  # not name, is neither approved nor held: there is no change anybody could
  # approve, nor an owner to ask. It stops on the code the gate gives a row
  # with no author, so it comes back next round and the message says the
  # failure is ours, instead of asking the referent for a seal that approves
  # nothing. So a held row always has an owner, and its message never has to
  # say both that it goes to IT alone and that it goes to the owner.
  blind <- (checked & unread) | (tampered & !nzchar(owners_now))

  # A row the channel has carried out does not change its pair, decided on
  # 2026-11-09: not the instance, not the project, not the person. Carried
  # out on another pair it would leave the old one on the instance with no
  # row to govern it, since only an explicit revocation takes anything away;
  # and a revoked row moved elsewhere would take away an access it never
  # governed. The rule is `pair_change()`, and it holds whoever wrote the
  # change, approved or not: the row stops here, before the plan, with
  # nothing written on the instance, nobody created, no new seal and the
  # same owner. Rows never carried out are not concerned.
  #
  # The account carried out is also its identifier on Entra (item 11 of the
  # 0.27.0, decided on 2026-11-12), `applied_entra_id` believed from the
  # owners' log. Only on a row whose version carried out is certain, as for
  # the item 12, and that does not leave by it: a username carried out that
  # the log reads wrong would stop the row on the code that sends IT to take
  # rights away from an account. With an identifier believed, the check
  # (`entra_account_change()`); without one, the fill from the sweep with
  # its guard (`entra_fill()`), whose identifier the round writes.
  #
  # On a closed row set back to active (`reopened`) without an identifier,
  # the guard of the fill decides (V3 of the verification, way (a)): born
  # before the first execution of the name granted, across the closure, the
  # row is granted and the identifier written in the same round; born after,
  # `TRASPORTO_NOME_RIASSEGNATO`; nobody holding the name, the rule of the
  # pair. Where the guard cannot decide, or the log cannot say (no name
  # granted verified, V4b; an identifier written by nobody the log names,
  # V4c), the row stops for IT on `TRASPORTO_IDENTITA_CAMBIATA`, with a
  # paragraph of its own in the message (`undecided`). The fill goes across
  # the closures on every row: a row granted again after a closure by an
  # earlier version is dated from the first execution too (R1b).
  revoked_rows <- trimws(as.character(register[["request_status"]])) %in%
    "revoked"
  entra <- lapply(seq_along(record_ids), function(i) {
    none <- list(code = "", upn = "", id = "", undecided = FALSE)
    undecided <- list(
      code = "TRASPORTO_IDENTITA_CAMBIATA", upn = "", id = "", undecided = TRUE
    )
    # On a closed row set back to active the name carried out is the last
    # one granted (`granted_known`, above), verified by its own seal: it is
    # checked also when the version of the closure is not certain (V4a of
    # the verification of the limits).
    carried_name <- if (certain[[i]] || granted_known[[i]]) {
      executed_pair[[i]][["username"]]
    } else {
      NA_character_
    }
    if (blind[[i]] || exiting[[i]]) {
      return(none)
    }
    if (reopened[[i]] &&
          (granted_unknown[[i]] || is.na(entra_believed[[i]]))) {
      return(undecided)
    }
    if (is.na(entra_believed[[i]]) || is.na(carried_name) ||
          !nzchar(carried_name)) {
      return(none)
    }
    if (nzchar(entra_believed[[i]])) {
      change <- entra_account_change(
        carried_name, entra_believed[[i]], sweep[["users"]],
        revoked = revoked_rows[[i]], folds = folds
      )
      return(list(
        code = change[["code"]], upn = change[["upn"]], id = "",
        undecided = FALSE
      ))
    }
    since <- report_person_since(
      owners_log, record_ids[[i]], channel_account, username = carried_name,
      across_closures = TRUE
    )
    fill <- entra_fill(
      carried_name, sweep[["users"]], since, revoked = revoked_rows[[i]],
      folds = folds
    )
    if (reopened[[i]] && fill[["undecided"]]) {
      return(undecided)
    }
    list(code = fill[["code"]], upn = "", id = fill[["id"]], undecided = FALSE)
  })

  # RN2 of the review of the 0.26.0: a row the channel sealed whose field an
  # import emptied is a candidate of step 3b, and a composed name free on
  # Entra and known to REDCap makes it a collision, which creates nobody. Its
  # first verdict was `absent`: the person carried out is gone from Entra,
  # and for the rule of the pair a person to create on a row carried out is
  # somebody else, `TRASPORTO_IDENTITA_CAMBIATA` as in the 0.25.0.
  reborn <- candidates & nzchar(sealed) & first_verdicts == "absent"

  shifts <- lapply(seq_along(record_ids), function(i) {
    if (is.null(executed_pair[[i]]) || blind[[i]] || exiting[[i]]) {
      return(list(code = "", changed = character()))
    }
    # Whether somebody wrote the person: with the version verified, the
    # person as read differs from the one carried out, whoever wrote it and
    # wherever the write stands, above the seal or below it while the round
    # ran. Only somebody writes the person: the channel never does. Without
    # it, the writes above the seal in the row's log, as before; a row whose
    # seal did not move holds the person carried out.
    rewritten <- FALSE
    verified <- executed_row[[i]]
    if (!is.null(verified)) {
      now <- vapply(person_fields, function(field) {
        value <- trimws(as.character(register[[field]][[i]]))
        if (length(value) != 1L || is.na(value)) "" else value
      }, character(1))
      was <- vapply(person_fields, function(field) {
        as.character(verified[["row"]][[field]])
      }, character(1))
      rewritten <- any(now != was)
    } else if (checked[[i]] && !unread[[i]]) {
      who <- log_change_authors(
        events, record_ids[[i]], fields = person_fields,
        channel_account = channel_account,
        current = register_after[i, , drop = FALSE],
        creator = creators[[i]], approvers = approvers
      )
      rewritten <- if (anyNA(who)) NA else length(who) > 0L
    }
    # The account carried out renamed on Entra, and the resolution names it
    # under its new username: the person written is the same person, its
    # new surname say, and the row stops on the renaming, for IT, instead of
    # asking the referent to set the person back to a name Entra no longer
    # holds (item 10 of the limits, 0.28.0).
    renamed_to <- identity_normalize(entra[[i]][["upn"]])
    if (identical(entra[[i]][["code"]], "TRASPORTO_ACCOUNT_RINOMINATO") &&
          resolvable[[i]] && nzchar(renamed_to) &&
          identical(identity_normalize(resolved_names[[i]]), renamed_to)) {
      rewritten <- FALSE
    }
    # A closed row left revoked, with the person rewritten: carried out for
    # nobody, the rule of the pair saw no person, and the round revoked the
    # person written, whom the row never served (V2 of the verification of
    # the limits, option (a) of D1 of the design of the 0.29.0). The rule
    # reads the name granted, and the row stops on its pair. Only with the
    # person written: a closed row left as it was revokes as before, the
    # account of its identifier renamed included (V1 of the review).
    pair <- executed_pair[[i]]
    closed_rewritten <- closed[[i]] && revoked_rows[[i]] &&
      !isFALSE(rewritten) && length(granted_closed[[i]]) > 0L
    if (closed_rewritten) {
      pair[["username"]] <- granted_closed[[i]][[1L]]
    }
    # The person written resolves to the name granted, held now by another
    # account than the one the channel acted on: often a namesake, whose
    # contact the referent wrote after the stop on
    # `DATO_RECAPITO_NON_IDENTIFICA`. Revoked, the row would take his name
    # off the project, also an access of his own; it stops for IT instead (C2
    # of the review of the 0.30.2, decided on 2026-12-11). Another name is
    # still `DATO_COPPIA_CAMBIATA`, which `pair_change()` puts first; the
    # account of the identifier, a correction of the same person, revokes as
    # before. With no identifier believed the round cannot tell, and the row
    # goes on as before.
    account <- entra[[i]][["code"]]
    believed_id <- entra_believed[[i]]
    if (closed_rewritten && !nzchar(account) && resolvable[[i]] &&
          !is.na(believed_id) && nzchar(believed_id)) {
      account <- closed_account_change(
        resolved_names[[i]], believed_id, sweep[["users"]], folds = folds
      )
    }
    change <- pair_change(
      pair, register[i, , drop = FALSE],
      target = if (resolvable[[i]]) resolved_names[[i]] else "",
      creating = (creating[[i]] && !unheard[[i]]) || reborn[[i]],
      rewritten = rewritten,
      revoked = revoked_rows[[i]],
      account = account
    )
    # The pair the message names: on a closed row, the name granted on it in
    # every stop (M1 of the design of the 0.29.0), where the closure left the
    # empty name. Only for the message: the rule of the pair above, the
    # revocation and the claims read the pair as it was.
    if (closed[[i]] && length(granted_closed[[i]]) > 0L &&
          !is.na(pair[["username"]]) && !nzchar(pair[["username"]])) {
      pair[["username"]] <- granted_closed[[i]][[1L]]
    }
    c(change, list(pair = pair))
  })
  shift_code <- vapply(shifts, function(s) s[["code"]], character(1))
  moved <- nzchar(shift_code)
  awaiting <- awaiting & !moved

  # The identity door, decided on 2026-11-12 (L6): not on a row stopped on
  # its pair, nor on a sealed row whose pair this round could not judge (the
  # owners' log not read, or the row blind). There the round would write the
  # name it stops on: the register would lose the name carried out, and the
  # channel's own write would move the seal. `username` and `identity` go
  # together or not at all, so the verdict beside the name stays the one of
  # the execution, and the next round reads the name as the channel's, not
  # as a declaration.
  sealed_row <- if (is.null(owners_log)) nzchar(carried) else nzchar(sealed)
  unjudged <- vapply(seq_along(record_ids), function(i) {
    is.null(executed_pair[[i]]) || blind[[i]]
  }, logical(1))
  # A revocation on the name carried out (item 12) keeps the verdict the
  # register holds beside that name, and writes the name back only where the
  # door of the 0.24.0 or the 0.25.0 had written the new one: the register
  # then holds again what the seal of the revoked version covers.
  verdict_read <- trimws(as.character(register[["identity"]] %||% ""))
  verdict_read[is.na(verdict_read) |
                 !verdict_read %in% identity_vocabulary()] <- ""
  # Nor on a sealed row whose resolution names nobody (RR1 of the review of
  # the 0.26.0): a collision nobody answered, `ambiguous`, or no verdict at
  # all (a name that diverges, an internal contact the tenant no longer
  # holds). `pair_change()` does not stop such a row, and the door would
  # write the proposal or the empty name over the one carried out, moving
  # the seal by the channel's hand. A row the round creates for, a
  # revocation closed on a person the tenant no longer holds, and a row that
  # leaves by the item 12 are written as before.
  nobody <- !resolvable & !(creating & !unheard) & !exiting
  door_open <- !moved & !(sealed_row & (unjudged | nobody))
  door_verdicts <- ifelse(exiting, verdict_read, verdicts)
  # Nor, yet, on a closed row revoked (F1 of the final review of the 0.29.0,
  # way (a)): its seal is the closure's, under the empty name, and the
  # revocation brings the row back to that version. Written here, the name
  # would be the only difference from the seal, by the channel's hand; a
  # round that then does not act on the instance (Rome's day changed, an
  # instance that does not answer) leaves it there, and the next round holds
  # the row with no author. Its name enters with the seal of the revocation,
  # once the outcome is known: `deferred_door`, below.
  door_later <- door_open & closed & revoked_rows
  identity_written <- write_identities(
    door_open & !door_later,
    names = resolved_names,
    verdicts_of = door_verdicts
  )

  # A row whose name carried out the door had to write back, and could not
  # (RC2 of the review): register and seal would disagree, the next round
  # could not rebuild the version, and would read the new name as carried
  # out. The row stops before the plan, unsealed, on the register's code,
  # and the next round does it again. Which rows of the import REDCap took
  # is not known, so every row that needed it stops.
  as_read_name <- trimws(as.character(register[["username"]] %||% ""))
  as_read_name[is.na(as_read_name)] <- ""
  door_codes <- grep(
    "^TRASPORTO_", identity_written[["errors"]], value = TRUE
  )
  if (length(door_codes) == 0L) {
    door_codes <- "TRASPORTO_REGISTRO_RIFIUTATO"
  }
  unwritten <- exiting & !moved & as_read_name != resolved_names &
    length(identity_written[["errors"]]) > 0L

  # A revocation and nothing else, by somebody other than the owner, is free
  # when they manage the project, and only the instance can say whether they
  # do. So it is not held here: it stands provisionally and the gate decides,
  # asking the rights of everybody with a hand in it.
  intent <- register_intent_fields()
  revoked_now <- trimws(as.character(register[["request_status"]])) %in%
    "revoked"
  # Only a row the gate will see: one with a person to take the access from.
  # A revoked row whose person the tenant no longer holds is settled before
  # any instance is asked, so nobody's rights would ever be read for it.
  withdrawal <- awaits & !cleared & !blind & !moved & revoked_now & admitted
  withdrawal[withdrawal] <- vapply(which(withdrawal), function(i) {
    log_revocation_only(
      events, record_ids[[i]], creators[[i]], intent, approvers,
      channel_account = channel_account
    )
  }, logical(1))

  # Who has a hand in the version the round would carry out, read once per
  # row whose log the round read: what the gate judges, what a provisional
  # withdrawal stands on, and what the held message names. `NA` where the log
  # cannot say.
  pending <- lapply(seq_along(record_ids), function(i) {
    if (!checked[[i]] || unread[[i]]) {
      return(character())
    }
    log_pending_authors(
      events, record_ids[[i]], creators[[i]], intent, approvers,
      channel_account = channel_account,
      current = register_after[i, , drop = FALSE]
    )
  })

  # A pair that moved stops before a held change: an approval cannot let it
  # through, so the message asks for what can.
  held <- awaits & !cleared & !blind & !withdrawal & !moved & !unwritten
  standing <- (admitted | awaiting) & !held & !blind & !moved & !unwritten

  held_outcome <- function(i) {
    outcome_payload(
      record_ids[[i]], "held",
      detail = paste0("SIGILLO_DIVERSO:", seal_after[[i]]),
      at = at
    )
  }

  stopped <- do.call(rbind, c(
    list(empty_outcomes),
    lapply(which(!standing), function(i) {
      # Before the identity verdict, and not after it. A row can be both held
      # and unservable -- change the username on an applied row and it is
      # `ambiguous` as well as edited -- and of the two, "somebody changed this
      # after it was applied" is the one that names what happened and who can
      # undo it. `ambiguous` would send the referent to fix a name nobody
      # complained about until the edit.
      #
      # The detail carries the seal the owner has to paste, and that is what
      # tells the owner about a second change: the seal moves with it, so
      # the outcome reads as changed and the message leaves again with the
      # new value, while the one the owner holds approves nothing any more.
      # It is also where a referent who lost the message finds it, on the row
      # itself.
      # A pair that moved comes before the identity verdict too: a person the
      # resolution can name is another person, and a row withdrawn on a person
      # the tenant no longer holds still has its access on the instance.
      if (moved[[i]]) {
        return(outcome_payload(
          record_ids[[i]], round_outcome_kind(shift_code[[i]], dry_run),
          detail = shift_code[[i]], at = at
        ))
      }
      if (held[[i]]) {
        return(held_outcome(i))
      }
      if (blind[[i]]) {
        return(outcome_payload(
          record_ids[[i]],
          round_outcome_kind("TRASPORTO_AUTORE_NON_LEGGIBILE", dry_run),
          detail = "TRASPORTO_AUTORE_NON_LEGGIBILE", at = at
        ))
      }
      if (unwritten[[i]]) {
        return(outcome_payload(
          record_ids[[i]], round_outcome_kind(door_codes, dry_run),
          detail = paste(door_codes, collapse = ","), at = at
        ))
      }

      # Nothing to take away and nobody to make: the state this row asks for is
      # the one the tenant is already in. Settled the way `already_gone` settles
      # a revocation of a right that is not there -- the same word and the same
      # read-back -- because `pending` on a row nobody will ever touch again is
      # a row left open for ever.
      if (withdrawn[[i]]) {
        return(outcome_payload(
          record_ids[[i]], round_outcome_kind(character(), dry_run),
          at = at, applied_as = round_applied_as(NULL)
        ))
      }

      codes <- identity_stop_codes(
        verdicts[[i]], resolutions[[i]][["errors"]],
        resolutions[[i]][["username"]]
      )
      if (length(codes) == 0L) {
        # A verdict that is neither actionable nor `absent` and has nothing to
        # say about why is a word this function was never taught. `pending`
        # holds the row, where letting the empty code list reach
        # `round_outcome_kind()` would have it read as "nothing went wrong".
        return(outcome_payload(record_ids[[i]], "pending", at = at))
      }
      outcome_payload(
        record_ids[[i]], round_outcome_kind(codes, dry_run),
        detail = paste(codes, collapse = ","), at = at
      )
    })
  ))

  # From here on the round works on the rows it may still serve, carrying the
  # UPN this pass confirmed rather than the one somebody typed:
  # `register_to_desired()` builds a pair out of `username`, and the value it
  # must build it out of is the resolved one. An `absent` row travels with an
  # empty one, so it reaches the scope question without ever becoming a pair.
  # `requested_by` carries the owner the log named, and not what the row says.
  resolved <- register
  resolved[["username"]] <- resolved_names
  # A collision carries its proposal as its username, and the proposal is
  # nobody yet: a person still to be created travels with none, so that it
  # is never a pair.
  resolved[["username"]][creating] <- ""
  resolved[["identity"]] <- verdicts
  resolved[["requested_by"]] <- owners_now
  resolved <- resolved[standing, , drop = FALSE]

  # Whom the gate judges for each row: whoever wrote what the round carries
  # out, since each of them must be able to do it by hand, and the owner when
  # nobody changed the row. Whoever approved is not among them: approving is
  # not writing, and adds no power to the change. So an approved change by a
  # referent who does not manage the project stops at the gate, and an owner
  # who lost the rights can still let a manager's change through.
  subjects <- lapply(seq_along(record_ids), function(i) {
    if (length(pending[[i]]) > 0L) pending[[i]] else owners_now[[i]]
  })

  # 4. the pure layer
  #
  # A row the round carried out and nobody changed since keeps a last day that
  # has passed, decided on 2026-11-10: the expiration is REDCap's to apply on
  # the access, and the round compares the instance with the row as it does
  # every night. Refused, the row came back to its referent as an error that
  # asked for a date not yet passed, or none, and either reopened the access.
  # A row changed after its seal, or never carried out, would write a last
  # day anew, and is refused on it as before. The seal is the one the round
  # believes: with the channel's account configured, the channel's own in the
  # owners' log; without it, the field, as everywhere else in the round.
  intact <- record_ids[nzchar(sealed) & !tampered]
  plan <- register_to_desired(resolved, executed = intact, today = today)
  asks <- scope_pairs(scope_expand(resolved, subjects[standing]))

  # The revocations the gate may leave alone when the instance no longer
  # holds the pair, decided on 2026-11-10: nothing is taken away and nothing
  # granted, so nobody's rights are needed to settle them. Only a row the
  # channel carried out whose revocation is all that changed since, by its
  # seal (`seal_holds_but_revocation()`): its instance, project and username
  # are the ones carried out, and whoever reads the outcome knew already that
  # the access had been granted. Never a pair read from the log, which is
  # what a moved seal would leave, and never under a username the round
  # resolved differently from the one the register holds: the instance would
  # be asked about a name that was never carried out, find it absent, and the
  # name carried out would stay with no row to govern it.
  #
  # And only on the channel's own seal, read from the owners' log with the
  # channel's account configured. Without the account the round believes the
  # field, which an import writes as any other: a seal typed there would close
  # a revocation past the gate, and tell whoever typed it whether the person
  # is on the project. The channel has to have sealed the row active once,
  # too, which is what having granted the access means: a request withdrawn
  # before its person was created is closed and sealed without any instance,
  # and its seal stays put once the person exists.
  channel_sealed <- !is.null(channel_account) && !is.null(owners_log)
  seals <- lapply(seq_along(record_ids), function(i) {
    if (!channel_sealed || !revoked_now[[i]]) {
      return(character())
    }
    log_channel_seals(owners_log, record_ids[[i]], channel_account)
  })
  as_read <- identity_normalize(register[["username"]] %||% "")
  as_read[is.na(as_read)] <- ""
  vacatable <- channel_sealed &
    seal_holds_but_revocation(register, sealed, seals) &
    nzchar(as_read) & as_read == identity_normalize(resolved_names)

  # The rights a provisional withdrawal is judged on are those of whoever had a
  # hand in it, and the instance answers only for the pairs it is asked about.
  #
  # Redundant since the gate asks about every subject: a withdrawal's authors
  # are its subjects, so the pairs of `scope_expand()` above already hold
  # these, and the deduplication below drops them. It stays for the history:
  # it was written when the gate asked about the creator alone, and it is
  # the place a reader of the withdrawal looks for its question.
  extra <- lapply(which(withdrawal & standing), function(i) {
    who <- pending[[i]]
    who <- who[!is.na(who) & nzchar(who)]
    server <- trimws(as.character(register[["server"]][[i]]))
    project <- trimws(as.character(register[["project_id"]][[i]]))
    data.frame(
      server = rep(server, length(who)),
      project_id = rep(project, length(who)),
      username = who,
      stringsAsFactors = FALSE
    )
  })
  asks <- do.call(rbind, c(list(asks), extra))
  asks <- asks[
    !duplicated(scope_key(asks$server, asks$project_id, asks$username)), ,
    drop = FALSE
  ]

  # The person still to be created, judged as the pair they will become. Such
  # a row carries no username, so `register_to_desired()` passes over it, and
  # until now nothing else validated it: the account was born, the welcome and
  # the key left, and a past expiration or a second row for the same pair
  # surfaced one round later, on a person who now existed for a request that
  # could never be served. Handed the name the round is about to create, the
  # same function gives the same answers -- `validate_request()` and the rule
  # that the oldest row of a repeated pair keeps it -- and nothing of what it
  # builds enters the plan: these rows stay out of the desired state until the
  # person exists, and only their errors and their entries travel on, the
  # entries for the rehearsal on the instance below.
  #
  # Among themselves only. A name to create, composed or proposed, was found
  # free in the tenant, so it cannot be the username of a row that resolved
  # to an account.
  arriving <- creating[standing]
  arrivals <- resolved[arriving, , drop = FALSE]
  arrivals[["username"]] <- creation_names[standing][arriving]
  arrivals <- register_to_desired(arrivals, today = today)

  # A project_id the register accepted but that is not a number is a data
  # error, and it has to be named here. `validate_request()` catches the ones
  # that will not coerce; this catches the ones that coerce to something else,
  # while `scope_pairs()` admits the row on `requested_by` alone. Left to the
  # gate it would come back as a scope refusal: "you may not ask for that
  # project" instead of "that is not a project number", which sends the
  # referent to ask for a permission they already hold.
  trimmed_ids <- trimws(as.character(resolved[["project_id"]]))
  numbers <- suppressWarnings(as.integer(trimmed_ids))
  # `as.integer("9003.7")` is `9003L`, not `NA`: `is.na()` alone lets a
  # decimal id through as if it were the number it truncates to. The digit
  # check catches what the coercion silently rounds away.
  malformed <- scope_filled(resolved[["project_id"]]) &
    (is.na(numbers) | !grepl("^[0-9]+$", trimmed_ids))

  row_errors <- plan[["errors"]]
  for (id in names(arrivals[["errors"]])) {
    if (is.null(row_errors[[id]])) {
      row_errors[[id]] <- arrivals[["errors"]][[id]]
    }
  }

  # The oldest row of a pair keeps it whether this round serves it or not.
  # `register_to_desired()` sees only the rows still standing, so a younger
  # row on the pair of an older one the round has stopped (held, blind, on
  # its identity, on a pair that moved) was its pair's oldest and was carried
  # out on its own authority, for as long as the older one waited; back, the
  # older one would take the pair again, and the access would follow whichever
  # stood. So the rows the round does not serve hold their pair too: the one
  # carried out, when the log says it, and otherwise the one the row names
  # under the username the resolution found. A row stopped because its pair
  # moved holds the pair it was carried out on, which is still its own. A
  # revocation closed on a person the tenant no longer holds governs nothing
  # any more, and holds no pair: a request filed for that person when they
  # come back creates them, as before 0.24.0. Age is the `record_id`, as
  # there.
  claim_of <- function(server, project, username) {
    paste(
      trimws(server), trimws(project), identity_normalize(username),
      sep = "\r"
    )
  }
  field_at <- function(field, i) {
    value <- trimws(as.character(register[[field]][[i]]))
    if (length(value) != 1L || is.na(value)) "" else value
  }
  claims <- vapply(seq_along(record_ids), function(i) {
    if (standing[[i]] || (withdrawn[[i]] && !moved[[i]])) {
      return(NA_character_)
    }
    carried_pair <- executed_pair[[i]]
    if (!is.null(carried_pair) && !anyNA(carried_pair)) {
      return(claim_of(
        carried_pair[["server"]], carried_pair[["project_id"]],
        carried_pair[["username"]]
      ))
    }
    named <- resolvable[[i]] && nzchar(resolved_names[[i]])
    if (!named || !nzchar(field_at("server", i)) ||
          !nzchar(field_at("project_id", i))) {
      return(NA_character_)
    }
    claim_of(
      field_at("server", i), field_at("project_id", i), resolved_names[[i]]
    )
  }, character(1))
  age <- suppressWarnings(as.numeric(record_ids))
  rank <- integer(length(record_ids))
  rank[order(age, record_ids, na.last = TRUE)] <- seq_along(record_ids)
  for (i in which(standing)) {
    name <- if (creating[[i]]) creation_names[[i]] else resolved_names[[i]]
    if (!nzchar(name)) {
      next
    }
    mine <- claim_of(field_at("server", i), field_at("project_id", i), name)
    if (any(!is.na(claims) & claims == mine & rank < rank[[i]])) {
      row_errors[[record_ids[[i]]]] <- "DATO_COPPIA_DUPLICATA"
    }
  }
  for (id in as.character(resolved[["record_id"]])[malformed]) {
    if (is.null(row_errors[[id]])) {
      row_errors[[id]] <- "DATO_PROGETTO_INESISTENTE"
    }
  }

  # A row the log could not name is not a row nobody filed, and the difference
  # decides who gets told. Left to the gate it would come back as "you are not
  # authorized to ask for that project" -- a verdict about the referent, sent
  # to the one person who cannot act on it, when what actually failed is our
  # own reading of the register's log. So it takes a `TRASPORTO_` code: the
  # row stays queued and comes back next round, and the mail comes to us.
  # Same shape and same reason as `TRASPORTO_PERMESSO_NON_LEGGIBILE`.
  #
  # The same holds for a change whose authors the log cannot name, approved
  # or not: an approval adds no power to it, and the gate would have nobody
  # whose rights to ask for what is carried out.
  unnamed <- !scope_filled(resolved[["requested_by"]]) |
    vapply(subjects[standing], function(who) {
      anyNA(who) || !all(nzchar(trimws(who)))
    }, logical(1))
  for (id in as.character(resolved[["record_id"]])[unnamed]) {
    if (is.null(row_errors[[id]])) {
      row_errors[[id]] <- "TRASPORTO_AUTORE_NON_LEGGIBILE"
    }
  }

  form_errors <- outcome_rows(character(), "pending")
  if (length(row_errors) > 0L) {
    form_errors <- do.call(rbind, lapply(
      names(row_errors),
      function(id) {
        # The kind is read off the codes rather than fixed, because this list
        # is no longer all `DATO_`: a row held for a log nobody could read has
        # to come back next round, and only `transport_error` does that.
        outcome_payload(
          id, round_outcome_kind(row_errors[[id]], dry_run),
          detail = paste(row_errors[[id]], collapse = ","), at = at
        )
      }
    ))
  }

  entries <- c(plan[["desired"]], plan[["revoked"]], arrivals[["desired"]])
  servers <- sort(unique(c(
    vapply(entries, function(e) as.character(e[["server"]]), character(1)),
    asks[["server"]]
  )))

  # 5. one instance at a time
  per_instance <- lapply(servers, function(server) {
    rows <- resolved[
      trimws(as.character(resolved[["server"]])) == server, ,
      drop = FALSE
    ]
    # A row already carrying a form error keeps that outcome: it is the earlier
    # and more specific verdict, and the register takes one outcome per record.
    ids <- setdiff(as.character(rows[["record_id"]]), names(row_errors))

    mine <- function(collection) {
      Filter(
        function(e) identical(as.character(e[["server"]]), server), collection
      )
    }
    wanted <- mine(plan[["desired"]])
    revoked <- mine(plan[["revoked"]])

    # A row already carrying an error must not travel into the plan. Until now
    # this held without being written: every such row had failed validation,
    # and a row that fails validation never becomes a desired entry. A row
    # held because the log could not name who filed it is well formed in every
    # other way, so it does enter -- and the exclusion that was a consequence
    # has to become a statement.
    served <- function(e) {
      !as.character(e[["record_id"]]) %in% names(row_errors)
    }
    wanted <- Filter(served, wanted)
    revoked <- Filter(served, revoked)

    # The record ids of a row the round could actually have acted on. Not every
    # register row for this server: a row the identity gate stopped never
    # reached `resolved` at all, and one that did can still fail validation and
    # never enter `wanted` or `revoked`. Left as every row, an unreachable
    # instance would collect a transport error on a row the round never
    # touched, contradicting the early-feedback promise the scope-refusal path
    # below still keeps for exactly those rows.
    #
    # A row waiting for its person to be created is one the round could have
    # acted on too, although it is not a pair: it comes this far for the scope
    # question, and a creation hangs on the answer. Left out, a silent instance
    # kept it `pending` without limit and without a code -- the referent had
    # the first message and nothing after it, and nothing reached us -- while
    # a pair on the same instance came back with the instance's code. It
    # waits the same way now.
    newcomers <- intersect(
      as.character(rows[["record_id"]]), record_ids[creating]
    )
    asked_for <- unique(c(
      vapply(
        wanted, function(e) as.character(e[["record_id"]]), character(1)
      ),
      vapply(
        revoked, function(e) as.character(e[["record_id"]]), character(1)
      ),
      newcomers
    ))

    unreachable <- function(code) {
      list(
        stato = data.frame(
          server = server, raggiunta = FALSE, ambito_leggibile = NA,
          errori = paste(code, collapse = ","), stringsAsFactors = FALSE
        ),
        esiti = outcome_rows(
          intersect(ids, asked_for), "transport_error", detail = code
        )
      )
    }

    if (!server %in% names(hosts)) {
      return(unreachable("TRASPORTO_ISTANZA_SENZA_MODULO"))
    }
    if (!server %in% names(secrets) || is.na(secrets[[server]])) {
      return(unreachable("TRASPORTO_SEGRETO_NON_LEGGIBILE"))
    }

    state <- module_state(
      hosts[[server]], secrets[[server]],
      pairs = round_state_pairs(
        c(wanted, revoked),
        asks[asks[["server"]] == server, , drop = FALSE]
      )
    )

    if (!isTRUE(state[["ok"]])) {
      return(unreachable(state[["errors"]]))
    }

    # 6. the gate, asked only of an instance that answered this question
    if (!round_scope_readable(state)) {
      answer <- unreachable("TRASPORTO_AMBITO_NON_LEGGIBILE")
      answer[["stato"]][["raggiunta"]] <- TRUE
      answer[["stato"]][["ambito_leggibile"]] <- FALSE
      return(answer)
    }

    rights <- round_rights(server, state)
    provisional <- as.character(rows[["record_id"]]) %in%
      record_ids[withdrawal]
    # Every subject of a row is asked, and the row is one: refused when any
    # of them could not have done it by hand.
    judged <- rows[!provisional, , drop = FALSE]
    refused <- scope_merge(scope_errors(
      scope_expand(
        judged,
        subjects[match(as.character(judged[["record_id"]]), record_ids)]
      ),
      rights,
      today = today
    ))
    refused <- refused[names(refused) %in% ids]

    # A provisional withdrawal is judged on the rights of whoever had a hand
    # in it, and not on the owner's alone: one that stands goes on as any
    # other row, one that does not stand waits for the owner after all.
    waits <- character()
    for (id in intersect(ids, record_ids[withdrawal])) {
      i <- match(id, record_ids)
      verdict <- scope_withdrawal(
        rows[as.character(rows[["record_id"]]) == id, , drop = FALSE],
        pending[[i]], owners_now[[i]], nzchar(sealed[[i]]), rights,
        today = today
      )
      if (identical(verdict, "held")) {
        waits <- c(waits, id)
      } else if (nzchar(verdict)) {
        refused[[id]] <- verdict
      }
    }

    # A revocation refused for want of rights, on a pair this instance does
    # not hold, of a row whose revocation is all that changed since the
    # channel carried it out (`vacatable`): there is nothing to take away,
    # and the row goes on to be settled as `already_gone` settles any other.
    # Read off the state the instance gave before the gate, which holds every
    # pair the round asks to revoke. A permission nobody could read stays
    # ours, a withdrawal waiting for its owner keeps waiting, and a pair
    # still there stays refused: removing it is the gate's to allow. Still
    # there in any capitals, as REDCap matches usernames (`round_present()`).
    results <- state[["payload"]][["results"]] %||% list()
    present <- function(e) round_present(results, e)
    vacated <- character()
    for (e in revoked) {
      id <- as.character(e[["record_id"]])
      if (identical(refused[[id]], "DATO_AMBITO_NON_AUTORIZZATO") &&
            isTRUE(vacatable[[match(id, record_ids)]]) && !present(e)) {
        refused[[id]] <- NULL
        vacated <- c(vacated, id)
      }
    }

    in_scope <- function(e) {
      !as.character(e[["record_id"]]) %in% c(names(refused), waits)
    }
    wanted <- Filter(in_scope, wanted)
    revoked <- Filter(in_scope, revoked)

    # The rehearsal of a person still to be created. Whether the role and the
    # group a request names exist in its project is the instance's to say, and
    # only a write makes it say so: `Applier::resolveNames()` runs on every
    # plan, simulated or not, and refuses a name the project does not have. So
    # the grant the person will get once they exist is rehearsed now, as a dry
    # run and under the name the round is about to create, and only a row the
    # rehearsal let through may be born. Without it the account was made, its
    # welcome and its key left, and the refusal came one round later on the
    # first real grant: a person who exists for a request that cannot be
    # served.
    #
    # A dry run whatever the round is doing, and in a simulated round too: it
    # writes nothing, and a simulation that could not refuse what the real
    # round refuses could not warn. Batched by project like everything else
    # the round sends, for the reason `round_batches()` gives.
    #
    # Not answered is not allowed. A batch the instance did not answer keeps
    # its rows from being born under the code of the call that failed, and so
    # does a row the answer does not mention, which simply waits.
    to_create <- Filter(in_scope, Filter(served, mine(arrivals[["desired"]])))
    rehearsals <- lapply(round_batches(to_create), function(batch) {
      answer <- module_apply(
        hosts[[server]], secrets[[server]],
        requests = batch[["requests"]], dry_run = TRUE
      )
      if (!isTRUE(answer[["ok"]])) {
        return(list(
          fit = character(),
          esiti = outcome_rows(
            batch[["record_ids"]], "transport_error",
            detail = answer[["errors"]]
          )
        ))
      }
      # A list, for the reason `by_pair` below is one: a miss falls through.
      by_pair <- as.list(batch[["record_ids"]])
      names(by_pair) <- vapply(batch[["requests"]], function(r) {
        paste(r[["username"]], r[["project_id"]], sep = "\r")
      }, character(1))
      fit <- character()
      esiti <- list(empty_outcomes)
      for (entry in answer[["payload"]][["results"]] %||% list()) {
        id <- by_pair[[paste(
          as.character(entry[["username"]]), as.integer(entry[["project_id"]]),
          sep = "\r"
        )]] %||% NA_character_
        if (is.na(id)) {
          next
        }
        codes <- vapply(
          entry[["errors"]] %||% list(),
          function(error) as.character(error[["code"]]),
          character(1)
        )
        if (length(codes) == 0L) {
          fit <- c(fit, id)
          next
        }
        esiti[[length(esiti) + 1L]] <- outcome_payload(
          id, round_outcome_kind(codes, dry_run),
          detail = paste(codes, collapse = ","), at = at
        )
      }
      list(fit = fit, esiti = do.call(rbind, esiti))
    })
    unready <- setdiff(
      vapply(to_create, function(e) as.character(e[["record_id"]]), ""),
      unlist(lapply(rehearsals, function(r) r[["fit"]]))
    )

    # A pair goes by the name the instance holds. REDCap matches usernames
    # without regard to case (`round_present()`), and the module keys a
    # request on the name as written (`Planner`): a grant under the register's
    # capitals, where the instance stores the person under others, is planned
    # as a creation REDCap refuses or stores twice, and the row stays on an
    # error of ours that never clears. The grant is taken to the stored row
    # instead, which is an update, or nothing at all when it already says what
    # the row asks. The register keeps the name of Entra. REDCap allows one
    # user per name in any capitals, so the row found is the person's; should
    # the instance ever hold two, the one written as in the register goes
    # first. A person absent in every capital keeps the name of the register.
    held_as <- function(e) {
      held <- round_actual(results, list(e))
      if (length(held) == 0L) {
        held <- round_actual(results, list(e), any_case = TRUE)
      }
      if (length(held) > 0L) {
        e[["username"]] <- as.character(held[[1L]][["username"]])
      }
      e
    }
    wanted <- lapply(wanted, held_as)

    # 7. the diff, against the real rows somebody asked about and no others
    diff <- provisioning_diff(wanted, round_actual(results, wanted))
    # A list, not a character vector: `[[` on an unmatched character subscript
    # raises "subscript out of bounds" on an atomic vector but returns NULL on
    # a list, and a miss here has to fall through, not abort the round.
    # Unreachable today -- provisioning_diff() emits a row per desired entry
    # -- but the same latent crash as by_pair below, on the same construct.
    action <- as.list(as.character(diff[["action"]]))
    # Looked up as `acted()` does, without the blanks at the edges of the
    # name: a name the instance holds with a blank (`held_as()` takes it as
    # it is, which is what the module keys on) would otherwise find no answer,
    # and the row no outcome.
    names(action) <- paste(
      trimws(diff[["username"]]), diff[["project_id"]], sep = "\r"
    )
    acted <- function(e) {
      action[[paste(
        trimws(as.character(e[["username"]])),
        as.integer(e[["project_id"]]),
        sep = "\r"
      )]]
    }

    # A row whose last day has passed, carried out and unchanged, on a pair the
    # instance no longer holds: somebody removed the person after the access
    # ended, which whoever governs the project may do. Written again it would
    # be an access created already ended, and the person told they have one,
    # so nothing is written; and the row asks for no access any longer, so it
    # closes as a revocation already done does (decided on 2026-11-10): applied
    # and read back as absent, with no mail to the person. Refused on its last
    # day, the row would send the referent to write a date that has not passed,
    # or none, and either would reopen the access.
    #
    # A person gone in every capital: a name the instance holds under other
    # capitals was taken to the stored row (`held_as()`), so the diff sees the
    # pair, and a row whose person is still on the project is never `creato`
    # here. Closed as absent it would tell the owner that the person is gone
    # when they are not.
    lapsed <- Filter(function(e) {
      identical(acted(e), "creato") &&
        as.character(e[["record_id"]]) %in% plan[["lapsed"]]
    }, wanted)
    wanted <- Filter(function(e) {
      !as.character(e[["record_id"]]) %in%
        vapply(lapsed, function(l) as.character(l[["record_id"]]), "")
    }, wanted)

    conforming <- Filter(function(e) identical(acted(e), "noop"), wanted)
    to_apply <- Filter(
      function(e) isTRUE(acted(e) %in% c("creato", "aggiornato")), wanted
    )
    # Whether a pair to revoke is still there is asked as REDCap matches the
    # username, without regard to case (`round_present()`). Matched as
    # written, a person whose username changed on Entra in its capitals alone
    # read as gone, and the revocation closed with the person still on the
    # project. And the revoke is sent under the name the instance holds
    # (`held_as()`): the module plans a revoke on the name as written
    # (`Planner::planRevoke()`), so one sent under the register's capitals is
    # a `noop` there.
    to_revoke <- lapply(Filter(present, revoked), held_as)
    already_gone <- Filter(Negate(present), revoked)

    settled <- do.call(rbind, c(
      list(empty_outcomes),
      lapply(conforming, function(e) {
        outcome_payload(
          as.character(e[["record_id"]]),
          round_outcome_kind(character(), dry_run), at = at,
          applied_as = round_applied_as(round_actual(results, list(e))[[1]])
        )
      }),
      lapply(already_gone, function(e) {
        outcome_payload(
          as.character(e[["record_id"]]),
          round_outcome_kind(character(), dry_run), at = at,
          applied_as = round_applied_as(NULL)
        )
      }),
      lapply(lapsed, function(e) {
        outcome_payload(
          as.character(e[["record_id"]]),
          round_outcome_kind(character(), dry_run), at = at,
          applied_as = round_applied_as(NULL)
        )
      })
    ))

    # The last reading before this instance is written to, simulated or not:
    # a simulation that could not stop where the real round stops could not
    # warn. Every row the instance was asked about waits, as on an instance
    # that did not answer, refusals included: the next round judges them all
    # on its own day.
    if (day_turned()) {
      answer <- unreachable("TRASPORTO_GIORNO_CAMBIATO")
      answer[["stato"]][["raggiunta"]] <- TRUE
      answer[["stato"]][["ambito_leggibile"]] <- TRUE
      return(answer)
    }

    # 8. one batch per project, never across two
    batches <- c(
      lapply(round_batches(to_apply), function(b) c(b, list(op = "apply"))),
      lapply(round_batches(to_revoke), function(b) c(b, list(op = "revoke")))
    )

    written <- do.call(rbind, c(
      list(empty_outcomes),
      lapply(batches, function(batch) {
        call <- if (identical(batch[["op"]], "apply")) {
          module_apply
        } else {
          module_revoke
        }
        answer <- call(
          hosts[[server]], secrets[[server]],
          requests = batch[["requests"]], dry_run = dry_run
        )

        if (!isTRUE(answer[["ok"]])) {
          return(outcome_rows(
            batch[["record_ids"]], "transport_error",
            detail = answer[["errors"]]
          ))
        }

        # 9. What `applied` has to mean. A dry run has nothing to read back —
        # the instance is unchanged — so it carries the intention the module
        # planned. A real write carries what the instance says afterwards, and
        # if that cannot be read the write is not called applied: the write
        # may well have landed, but `applied` is a claim about evidence, not
        # about the absence of an error.
        reread <- NULL
        if (!dry_run) {
          seen <- module_state(
            hosts[[server]], secrets[[server]],
            pairs = lapply(batch[["requests"]], function(r) {
              list(username = r[["username"]], project_id = r[["project_id"]])
            })
          )
          if (!isTRUE(seen[["ok"]])) {
            return(outcome_rows(
              batch[["record_ids"]], "transport_error",
              detail = "TRASPORTO_RILETTURA_FALLITA"
            ))
          }
          reread <- seen[["payload"]][["results"]] %||% list()
        }

        # A list, not a character vector: `[[` on an unmatched character
        # subscript raises "subscript out of bounds" on an atomic vector but
        # returns NULL on a list, and the `%||%` right below only ever gets
        # consulted on a list. The key is rebuilt from what the instance
        # echoes, with no normalization, so an entry the module returns with a
        # different case or padding -- or one entry more than it was sent --
        # is not exotic, and the guard against it has to actually run instead
        # of the round losing every outcome it computed to an uncaught error.
        by_pair <- as.list(batch[["record_ids"]])
        names(by_pair) <- vapply(batch[["requests"]], function(r) {
          paste(r[["username"]], r[["project_id"]], sep = "\r")
        }, character(1))

        do.call(rbind, c(
          list(empty_outcomes),
          lapply(answer[["payload"]][["results"]] %||% list(), function(entry) {
            key <- paste(
              as.character(entry[["username"]]),
              as.integer(entry[["project_id"]]),
              sep = "\r"
            )
            id <- by_pair[[key]] %||% NA_character_
            if (is.na(id)) {
              return(empty_outcomes)
            }
            codes <- vapply(
              entry[["errors"]] %||% list(),
              function(error) as.character(error[["code"]]),
              character(1)
            )
            # A revoke is confirmed by absence, and absence in any capitals:
            # the person REDCap still holds under another case of the name is
            # still on the project. A grant is read back as written.
            observed <- round_observed(
              reread, entry, any_case = identical(batch[["op"]], "revoke")
            )
            # A write with no error code has said only that nothing went
            # wrong sending it -- the same thing the four spike cases said
            # while doing something else. Only the re-read settles it: an
            # apply not shown by the re-read, or a revoke still shown by it,
            # is not called applied, and the row returns to the queue instead
            # of closing on a claim nobody verified.
            kind <- round_outcome_kind(codes, dry_run)
            detail <- paste(codes, collapse = ",")
            if (identical(kind, "applied") &&
                  !round_write_confirmed(batch[["op"]], observed)) {
              kind <- "transport_error"
              detail <- "TRASPORTO_SCRITTURA_NON_CONFERMATA"
            }
            outcome_payload(
              id, kind,
              detail = detail, at = at,
              applied_as = round_applied_as(observed)
            )
          })
        ))
      })
    ))

    # The rows that get the access message: a grant this round created and
    # the read-back confirmed, and nothing else. The four cases of the design
    # fall out of `acted()` and `written` without any memory of what was sent
    # before. A bench switched back on finds the right in place, the pair is
    # `noop` and never enters `to_apply`; a role changed by hand is
    # `aggiornato`; a reactivation after a revoke finds the pair absent and is
    # `creato`, so the person hears again; a write the read-back does not
    # confirm is `transport_error`, and the next round, finding the right, is
    # `noop`. A simulated round writes nothing and is never `applied`.
    # Revokes are not in `to_apply` at all.
    granted_here <- vapply(
      Filter(function(e) identical(acted(e), "creato"), to_apply),
      function(e) as.character(e[["record_id"]]), character(1)
    )
    concessi <- intersect(
      granted_here,
      as.character(written[["record_id"]])[
        as.character(written[["outcome"]]) == "applied"
      ]
    )

    list(
      stato = data.frame(
        server = server, raggiunta = TRUE, ambito_leggibile = TRUE,
        errori = NA_character_, stringsAsFactors = FALSE
      ),
      # Only `acted()` knows a creation from an update, and it stays here:
      # what leaves the instance is the list of ids. The early returns above
      # carry no such key, since an instance not reached granted nothing.
      concessi = concessi,
      # The rows this instance was asked about and did not refuse. Only present
      # when the instance answered: the early returns above carry no such key,
      # and their silence is what keeps a creation from happening on a question
      # nobody got to ask. A person the rehearsal did not let through is not
      # among them, for the same reason.
      in_scope = setdiff(ids, c(names(refused), waits, unready)),
      # The withdrawals the gate sent back to wait for their owner.
      trattenute = waits,
      # The revocations settled on a pair already gone, which the gate had
      # refused: nobody's authority carried them out.
      chiuse_senza_cancello = vacated,
      esiti = do.call(rbind, c(
        list(empty_outcomes),
        # The gate refuses for more than one reason and they do not all belong
        # to the same person, so the outcome is read off the code's prefix
        # instead of being fixed here. Writing "data_error" once for every
        # refusal was the shorter line and the wrong one: it told a referent
        # whose rights row is unreadable that they are not authorized.
        lapply(names(refused), function(id) {
          code <- as.character(refused[[id]])
          outcome_payload(
            id, round_outcome_kind(code, dry_run), detail = code, at = at
          )
        }),
        lapply(rehearsals, function(r) r[["esiti"]]),
        list(settled, written)
      ))
    )
  })

  # 10. make exist whoever the gate allowed and the tenant does not hold.
  # `User.Create` is the whole permission this runs under: it cannot modify an
  # account that already exists, reset a credential, disable or delete one. So
  # the worst a wrong creation can do is leave an account nobody has used, with
  # the request that caused it written in the register next to the name of
  # whoever filed it.
  #
  # A simulated round creates nobody. It is the same line the instance writes
  # are on, and the one place it could have been forgotten: a creation is not a
  # write on an instance, so nothing else in the round would have stopped it.
  #
  # Nor does a round whose post is off, although it writes. The key leaves by
  # one road, the post, and every other place it could go is a place it would
  # outlive the act that made it; with no mailer `posted()` sends nothing and
  # looks at no birth, so the key dies with the process and the account stays
  # behind with rights nobody can use. The runner allows that configuration --
  # `UBEP_SCRITTURA=1` without `UBEP_POSTA=1` is the round as it was before the
  # post existed -- so the round has to refuse it here, where the act is. The
  # row waits exactly as it waits for a silent instance, and the record of the
  # round says why under a `TRASPORTO_` code, as the parameters sheet has a
  # missing `UBEP_GRAPH` do: ours, and it passes when somebody switches the
  # post on. Only when somebody was actually kept from being born, so that a
  # round with nobody to create does not fail on a switch it never needed.
  in_scope <- unlist(lapply(per_instance, function(a) a[["in_scope"]]))

  # The rows whose right this round created and confirmed, which the post
  # tells their person about (`mail_round()`).
  granted <- as.character(
    unlist(lapply(per_instance, function(a) a[["concessi"]]))
  )

  # The withdrawals the gate did not free are held as if they had been held
  # before the instance was asked: same outcome, same seal state, same message.
  sent_back <- unlist(lapply(per_instance, function(a) a[["trattenute"]]))
  late <- record_ids %in% sent_back
  held <- held | late
  late_held <- do.call(
    rbind, c(list(empty_outcomes), lapply(which(late), held_outcome))
  )

  creatable <- which(awaiting & record_ids %in% in_scope)

  # A name is created only when this round asked about it and found it
  # unknown on every production instance (step 3b). The verdict computed
  # there already says so for the rows it asked about; the check is for the
  # others, a row whose `applied_seal` an import filled although the channel
  # never sealed it, which would otherwise create with nobody asking.
  name_checked <- candidates & !unverified &
    identity_normalize(creation_names) %in% free_names
  unchecked_births <- creatable[!name_checked[creatable]]
  creatable <- creatable[name_checked[creatable]]
  unchecked_outcomes <- outcome_rows(
    record_ids[unchecked_births], "transport_error",
    detail = "TRASPORTO_NOME_NON_VERIFICATO"
  )

  # A post that cannot carry the welcome is no post: the welcome of a creation
  # has attachments, and a mailer of the previous contract (a runner in
  # `/opt` that the package has outrun) dies on the first one, after the
  # account is born, taking the welcome and the key with it. The mailer has
  # to take `attachments` (or `...`), and the files have to be the approved
  # ones, asked again here and not only when the runner starts. Otherwise the
  # round creates nobody and says so as it does for a post that is off; which
  # file stopped it goes to the journal, since the code does not say.
  welcome_ready <- function() {
    !is.null(mailer) &&
      any(c("attachments", "...") %in% names(formals(mailer))) &&
      isTRUE(tryCatch(
        mail_welcome_attachments_check(),
        error = function(e) {
          message(conditionMessage(e))
          FALSE
        }
      ))
  }
  unposted <- !dry_run && length(creatable) > 0L && !welcome_ready()

  # One creation per name in a round, `creation_shares()`. The resolution
  # found the name free for every row that waits for it, and a second POST of
  # it would be refused once the first has made the account: one person asked
  # for on two projects would draw two keys, and two namesakes would both be
  # sent. The other rows of the same person share the creation and go on as
  # its row does; a namesake waits, and meets the new account next round.
  shares <- creation_shares(
    register[creatable, , drop = FALSE], creation_names[creatable]
  )
  makers <- creatable[which(shares == seq_along(creatable))]

  # The last reading before a person is created, as before an instance is
  # written to: the gate and the rehearsal that let the row through were
  # asked of an instance, possibly before midnight. Only when somebody is to
  # be born, so that a round with nobody to create does not stop on a day it
  # never needed. The rows wait, under the code of the stop.
  late_births <- if (length(creatable) > 0L && day_turned()) {
    creatable
  } else {
    integer()
  }
  late_outcomes <- outcome_rows(
    record_ids[late_births], "transport_error",
    detail = "TRASPORTO_GIORNO_CAMBIATO"
  )
  day_stopped <- length(late_births) > 0L || any(vapply(
    per_instance, function(a) {
      identical(a[["stato"]][["errori"]], "TRASPORTO_GIORNO_CAMBIATO")
    }, logical(1)
  ))

  creations <- if (dry_run || unposted || length(late_births) > 0L) {
    list()
  } else {
    lapply(makers, function(i) {
      c(
        directory_create_user(
          graph_token, graph_url,
          as.list(register[i, , drop = FALSE]),
          # The name the resolution found free, carried out of the verdict
          # rather than composed a second time here. Two compositions would let
          # the round check that one name is free and create another. The
          # proposal of an answered collision, never the answer itself.
          creation_names[[i]]
        ),
        list(
          record_id = record_ids[[i]],
          # The rows of the same person, which take its failure too.
          shared = record_ids[creatable[
            which(shares == match(i, creatable) & creatable != i)
          ]]
        )
      )
    })
  }

  # A creation that failed leaves the row exactly as it was -- there is still
  # nobody there, so the verdict is still `absent` -- and adds the reason, so
  # the next round retries. Idempotent by construction rather than by a check:
  # if the account did come into being despite the error, the next sweep finds
  # it by its surname and contact address and the row becomes `created` without
  # anything being created twice.
  refused_creations <- Filter(function(a) !isTRUE(a[["ok"]]), creations)
  born <- Filter(function(a) isTRUE(a[["ok"]]), creations)

  # Idempotent, and silent too, which is the part that cannot stay. A creation
  # whose answer was lost may have made the account: its key was drawn in this
  # process and dies with it, the next sweep finds the account, the row turns
  # `created` and then `applied`, and a person holds rights on an account whose
  # key nobody knows -- with `credenziali_perse` at zero and no alarm. So it is
  # counted here as what it may be, a key and a welcome lost: the key's alarm
  # is the one that sends IT to reset it and write to the person, and the
  # welcome is part of what IT then writes.
  #
  # Counted in this round, and not in the next one when the account shows up,
  # although the next one would be exact where this can be wrong: when the
  # request never reached Graph, the alarm fires for an account that does not
  # exist, and the next round creates it with its key. The exact count needs a
  # memory, the row's previous detail, and the next round may not find it: a
  # failed sweep rewrites every row's detail, and a row whose message did not
  # leave is not written at all -- failures that come together with a lost
  # answer more often than apart. Between an alarm IT closes by finding no
  # account on Entra and an account with rights that nobody hears of, this is
  # the side that tells somebody. The row carries the creation code, which is
  # where IT finds the person.
  unanswered <- Filter(
    function(a) isTRUE(a[["unconfirmed"]]), refused_creations
  )

  created_outcomes <- do.call(rbind, c(
    list(empty_outcomes),
    unlist(lapply(refused_creations, function(answer) {
      lapply(c(answer[["record_id"]], answer[["shared"]]), function(id) {
        outcome_payload(
          id, round_outcome_kind(answer[["errors"]], dry_run),
          detail = paste(answer[["errors"]], collapse = ","), at = at
        )
      })
    }), recursive = FALSE)
  ))

  # The default for a row that is waiting to be created and has nothing more
  # specific to say: refused on scope, or a creation that failed, both come
  # first in the merge below and win. It is last so that it can only ever fill
  # a silence.
  waiting <- outcome_rows(record_ids[awaiting], "pending")

  outcomes <- do.call(rbind, c(
    list(stopped, late_held, form_errors),
    lapply(per_instance, function(answer) answer[["esiti"]]),
    list(created_outcomes, unchecked_outcomes, late_outcomes, waiting)
  ))
  # One outcome per record, and the first one wins: the identity verdict comes
  # first because a row the gate stopped never entered anything below it, and a
  # form error is the earlier and more specific verdict of the ones that
  # remain. Two rows with the same record_id in one import body is a write
  # whose result depends on the order REDCap applies them in.
  outcomes <- outcomes[!duplicated(outcomes[["record_id"]]), , drop = FALSE]

  # 11. only what changed, against the register as it was read and not as this
  # round has been rewriting it
  changed <- round_changed(register, outcomes)

  # The rows this round carried out, in the order of `register`, read once
  # for the two doors that depend on it: the owner a passage decides, and
  # the fresh seal.
  applied <- record_ids %in% as.character(outcomes[["record_id"]])[
    as.character(outcomes[["outcome"]]) == "applied"
  ]

  # The identity door for the closed rows revoked it left for later (F1):
  # only on the rows the round carried out, whose seal below covers the
  # name, and on the held ones, whose message asks for the seal computed on
  # it. Before the outcome, as the door stands in the log on any other row.
  # A row whose name did not reach the register is not sealed: the seal
  # would cover a name the register does not hold, and the next round finds
  # the closure intact and does it again.
  held_now <- record_ids %in% as.character(outcomes[["record_id"]])[
    as.character(outcomes[["outcome"]]) == "held"
  ]
  deferred_door <- door_later & (applied | held_now)
  deferred_written <- write_identities(
    deferred_door, names = resolved_names, verdicts_of = door_verdicts
  )
  identity_written[["errors"]] <- c(
    identity_written[["errors"]], deferred_written[["errors"]]
  )
  name_lost <- deferred_door & !isTRUE(deferred_written[["ok"]])
  # A write that failed may still have arrived: REDCap applied it and the
  # answer was lost. Left unsealed, such a row would differ from the
  # closure's seal by the channel's name alone, and the next round would
  # hold it with no author (RF3 of the review of the correction of F1). So
  # the register is read again, and a row that holds the name resolved is
  # sealed. A reading that fails too leaves the rows unsealed: the next
  # round finds them as they are.
  if (any(name_lost)) {
    reread <- register_records(register_url, register_token)
    if (isTRUE(reread[["ok"]])) {
      now <- reread[["records"]]
      arrived <- as.character(now[["username"]] %||% character())[
        match(record_ids, as.character(now[["record_id"]]))
      ]
      name_lost <- name_lost &
        !(!is.na(arrived) & trimws(arrived) == resolved_names)
    } else {
      identity_written[["errors"]] <- c(
        identity_written[["errors"]], reread[["errors"]]
      )
    }
  }

  # Who each row belongs to once this round is over. The passage is decided
  # here and once: by the round that carries the change out, after the gate
  # has let it through, on the row's log the round read before acting. The
  # row passes to the newest author who counts, `log_next_owner()`; a row
  # the round did not carry out this pass stays with the owner of today,
  # and so does one whose next owner the log cannot say, which is the
  # direction that does not grant. A simulated round carries nothing out,
  # so it passes nothing on; nor does a revocation settled on a pair already
  # gone after the gate had refused it, since the gate let nobody's change
  # through.
  unguarded <- record_ids %in% unlist(
    lapply(per_instance, function(a) a[["chiuse_senza_cancello"]])
  )
  owner_after <- vapply(seq_along(record_ids), function(i) {
    if (!(applied[[i]] && checked[[i]]) || unguarded[[i]]) {
      return(owners_now[[i]])
    }
    next_owner <- log_next_owner(
      events, record_ids[[i]], creators[[i]], intent, approvers,
      channel_account = channel_account,
      current = register_after[i, , drop = FALSE]
    )
    if (is.na(next_owner) || !nzchar(next_owner)) {
      owners_now[[i]]
    } else {
      next_owner
    }
  }, character(1))
  passed <- applied & checked & nzchar(owner_after) &
    owner_after != owners_now

  # The Entra account each row was carried out for, the value the field and
  # the log are to hold after this round (item 11 of the 0.27.0): at the
  # first execution, a row with no seal believed before the round that this
  # round applied, the account of the sweep that holds the name served; from
  # the fill, on a sealed row with none believed; otherwise the value
  # believed, written back where an import changed the field. Only at the
  # first execution: a sealed row carried out again, for a change of role,
  # may hold today a name given to somebody else since, and goes through the
  # fill and its guard. A revocation closed on a person the tenant no longer
  # holds has no account. `""` writes nothing.
  sweep_upns <- identity_normalize(sweep[["users"]][["userPrincipalName"]])
  entra_after <- vapply(seq_along(record_ids), function(i) {
    if (is.na(entra_believed[[i]])) {
      return("")
    }
    if (applied[[i]] && !nzchar(sealed[[i]])) {
      holder <- which(
        !is.na(sweep_upns) & nzchar(sweep_upns) &
          sweep_upns == identity_normalize(resolved_names[[i]])
      )
      if (length(holder) == 1L) {
        id <- trimws(as.character(sweep[["users"]][["id"]][[holder]]))
        if (!is.na(id) && nzchar(id) && !grepl("'", id, fixed = TRUE)) {
          return(id)
        }
      }
    }
    if (nzchar(entra[[i]][["id"]])) {
      return(entra[[i]][["id"]])
    }
    entra_believed[[i]]
  }, character(1))

  # The same minutes the identity door wrote, so the message names what the
  # round settled instead of what the referent left blank; on a closed row
  # revoked that the round stopped before the instance (`door_later`), what
  # the next round will write, while the register still holds the empty
  # name. And the owner, which
  # is where the outcome and the key go: the owner the log names once this
  # round is over, the only one whose approval of a held row counts, where
  # `requested_by` and `owned_by` are what an import wrote. A row this round
  # passed on goes to its new owner, and the message says the row is theirs.
  # With it, who changed the row, which is what the owner has to judge.
  edited_by <- vapply(pending, function(authors) {
    if (anyNA(authors)) "" else paste(authors, collapse = ", ")
  }, character(1))
  # Where the account each row resolved to reads mail, from the sweep this
  # round already made: the access message of an internal contact goes
  # there and not to the UPN (`mail_access_recipients()`). Only on a verdict
  # the gate admits, the only rows that can be granted: on any other the
  # `username` is a declaration or a proposal, not an account found.
  mailboxes <- directory_mailboxes(
    sweep[["users"]],
    ifelse(identity_actionable(verdicts), resolved_names, "")
  )
  carried_field <- function(field) {
    vapply(seq_along(record_ids), function(i) {
      value <- if (moved[[i]]) shifts[[i]][["pair"]][[field]] else ""
      if (is.na(value)) "" else value
    }, character(1))
  }
  posta <- posted(
    changed, born,
    granted = granted,
    identified = data.frame(
      record_id = as.character(record_ids),
      # A row stopped on its pair whose resolution names nobody carries no
      # account found: its username is a proposal or a declaration, and the
      # message would say "Account found now:" before it.
      username = ifelse(moved & !resolvable, "", resolved_names),
      identity = verdicts,
      # The name the round composed, which the register does not hold: the
      # message of a collision names it, since it is the name taken.
      composed = vapply(resolutions, function(answer) {
        as.character(answer[["composed"]] %||% "")
      }, character(1)),
      # A collision on a composed name free on Entra and known to REDCap
      # (item 4 (b')): nobody in the directory to look at, and the message
      # says so.
      known_to_redcap = vapply(resolutions, function(answer) {
        isTRUE(answer[["known_to_redcap"]])
      }, logical(1)),
      owner = owner_after,
      passed = passed,
      edited_by = edited_by,
      mailbox = mailboxes[["mailbox"]],
      external = mailboxes[["external"]],
      # What a row that moved was carried out on, which its message names so
      # that the referent knows what to set the fields back to; and what
      # moved. Empty on every other row.
      executed_server = carried_field("server"),
      executed_project_id = carried_field("project_id"),
      executed_username = carried_field("username"),
      # The seal the round believes for the row (from the owners' log, the
      # field when no log is read): empty on a row it never carried out. The
      # message of a collision on a row carried out sends the referent to IT
      # instead of asking for an answer that would create nothing. With no
      # log read the field is all there is, and an imported `applied_seal`
      # reads as carried out: the owner is not known then either, the
      # message goes to IT alone, and sending it to IT is the safe side.
      seal_carried = as.character(sealed),
      pair_changed = vapply(seq_along(record_ids), function(i) {
        if (moved[[i]]) paste(shifts[[i]][["changed"]], collapse = ",") else ""
      }, character(1)),
      # On a row stopped on its pair, whether its revocation written now with
      # the fields not set back would stay stopped: `revocation_exits()`
      # asked with the state at `revoked`. The message says it only then (C1
      # of the review of the limits, 0.28.0): with the person alone the
      # revocation leaves on the name carried out, but not when the person
      # written would be created, nor with the version carried out not
      # certain or the channel's account not configured. Asked on the pair
      # as the log gives it, not on the name granted of a closed row: such a
      # row revoked is closed again, and stays stopped (V2 of the
      # verification of the limits).
      revocation_stays = vapply(seq_along(record_ids), function(i) {
        if (!identical(shift_code[[i]], "DATO_COPPIA_CAMBIATA")) {
          return("")
        }
        as_revoked <- register[i, , drop = FALSE]
        as_revoked[["request_status"]] <- "revoked"
        leaves <- !is.null(channel_account) && revocation_exits(
          executed_plain[[i]], as_revoked, certain = certain[[i]],
          creating = creating[[i]] && !unheard[[i]],
          granted = log_granted_names(
            owners_log, record_ids[[i]], channel_account
          )
        )
        if (leaves) "no" else "yes"
      }, character(1)),
      # The username the account carried out holds now on Entra, on a row
      # stopped on `TRASPORTO_ACCOUNT_RINOMINATO` (item 11 of the 0.27.0).
      entra_now = vapply(seq_along(record_ids), function(i) {
        if (moved[[i]]) entra[[i]][["upn"]] else ""
      }, character(1)),
      # A closed row set back to active and stopped because the round could
      # not judge its account (item 14 of the limits, 0.29.0): the message
      # says what the round could not establish, and the way out.
      reopened_undecided = vapply(seq_along(record_ids), function(i) {
        stop_undecided <- moved[[i]] && isTRUE(entra[[i]][["undecided"]]) &&
          identical(shift_code[[i]], "TRASPORTO_IDENTITA_CAMBIATA")
        if (stop_undecided) "yes" else ""
      }, character(1)),
      # A closed row set back to active and stopped on its account: revoked,
      # it is closed again, and the message says that IT takes the old login
      # off and deletes the row (D4 of the design of the 0.29.0). On the name
      # given again, that with the name gone to somebody else the revocation
      # does not take the access off, and IT does (decision 23 of the 0.29.0,
      # the documents 00.07, measured in the 0.29.1).
      closed_reopened = vapply(seq_along(record_ids), function(i) {
        on_account <- moved[[i]] && reopened[[i]] && shift_code[[i]] %in% c(
          "TRASPORTO_ACCOUNT_RINOMINATO", "TRASPORTO_IDENTITA_CAMBIATA",
          "TRASPORTO_NOME_RIASSEGNATO"
        )
        if (on_account) "yes" else ""
      }, character(1)),
      # A closed row revoked, judged on its person (0.30.2): stopped because
      # the contact identifies nobody, the message sends the referent to IT
      # instead of asking to correct the contact, which would move the
      # revocation onto a namesake.
      closed_revoked = ifelse(closed & revoked_rows, "yes", ""),
      stringsAsFactors = FALSE
    )
  )
  import <- register_import(
    register_url, register_token, posta[["recapitate"]]
  )

  # Beside what the post counted, because neither message of an unanswered
  # creation had anything to be composed from. The code is the creation's own:
  # it says why both are missing, where `POSTA_` would send whoever reads the
  # record to look at the mail service.
  for (lost in c("credenziali_perse", "benvenuti_persi")) {
    posta[["contatori"]][[lost]] <-
      posta[["contatori"]][[lost]] + length(unanswered)
  }
  posta[["errori"]] <- c(
    posta[["errori"]], unlist(lapply(unanswered, function(a) a[["errors"]]))
  )

  # The owners, through a door that takes nothing else, after the outcome and
  # before the seals. Written whenever the owner is known and the field says
  # something else: the first execution, a row filed before the field existed
  # on the first round that sees it, every passage. Like the identity door,
  # it writes on a simulated round too, where nobody is passed on.
  #
  # Below the seal, and the order is what makes it hold: whoever owns a
  # stretch of the row's life is read below the seal that opens it, so the
  # owner this round decided has to land before this round's seal, never
  # above it.
  #
  # A passage that is not written is lost: the next round reads the owner
  # from the log, finds the old one, and the row asks the old owner for its
  # approvals. That is the direction that does not grant, so a refused body
  # goes into the round's errors and the round goes on. The outcome has left
  # already by then: the new owner has read that the row is theirs, and the
  # passage is not in the log. The error in the round's record is what IT
  # acts on.
  #
  # Without the channel's account the door is not called at all. A round that
  # does not know which account is its own would write the creator over a
  # real passage, and the configured round after it would read that write as
  # the channel's newest `owned_by`.
  #
  # A passage the field already shows, because somebody imported the new
  # owner's name before the round decided it, would not be written at all:
  # the door writes only what differs, and REDCap logs no write that leaves
  # a value as it was. So for those rows the door first writes the owner of
  # today, which differs, and then the new one: two writes of the channel,
  # the newest of them the passage. If the first is refused the passage is
  # not in the log; if the second is, the field and the log both keep the
  # owner of today, the direction that does not grant.
  #
  # A passage in the usual form, one write because the field does not show
  # the new owner yet, is not in the log either when that write is refused or
  # runs out of time. In either form the round's record says so,
  # `TRASPORTO_PASSAGGIO_NON_REGISTRATO`, and only when the round passed a
  # row on: a write of owners that carries no passage fails without it.
  shown <- trimws(as.character(register[["owned_by"]] %||% ""))
  shown[is.na(shown)] <- ""
  relog <- passed & nzchar(owners_now) & shown == owner_after
  owner_written <- if (!is.null(channel_account)) {
    before <- register
    first <- list(ok = TRUE, errors = character())
    if (any(relog)) {
      first <- register_owner_import(
        register_url, register_token,
        do.call(rbind, lapply(which(relog), function(i) {
          owner_payload(record_ids[[i]], owners_now[[i]])
        }))
      )
      if (isTRUE(first[["ok"]])) {
        before[["owned_by"]][relog] <- owners_now[relog]
      }
    }
    written <- register_owner_import(
      register_url, register_token,
      round_changed(
        before,
        do.call(rbind, c(
          # The builder refuses an empty owner, so the empty frame that fixes
          # the door's columns is cut from a placeholder.
          list(owner_payload("", "-")[0, , drop = FALSE]),
          lapply(which(nzchar(owner_after)), function(i) {
            owner_payload(record_ids[[i]], owner_after[[i]])
          })
        )),
        fields = "owned_by"
      )
    )
    lost_two <- any(relog) &&
      !(isTRUE(first[["ok"]]) && isTRUE(written[["ok"]]))
    lost_one <- any(passed & !relog) && !isTRUE(written[["ok"]])
    lost <- lost_two || lost_one
    written[["errors"]] <- c(
      first[["errors"]], written[["errors"]],
      if (lost) "TRASPORTO_PASSAGGIO_NON_REGISTRATO"
    )
    written
  }

  # The Entra accounts, through a door that takes nothing else (item 11 of
  # the 0.27.0), after the owner and before the seals: an identifier written
  # and a seal not written leave a row never carried out, which the next
  # round finds conforming and seals; a seal written and an identifier not
  # written leave a sealed row with none, which the fill takes. Not on a
  # simulated round, which carried nothing out, nor without the channel's
  # account or the owners' log, where no value is believed.
  #
  # A value the field shows already while the log holds no write of the
  # channel's would not be logged at all, REDCap logging no write that
  # leaves a field as it was: the door first empties the field and then
  # writes the value, as for `owned_by`. A write refused or timed out, one
  # of the two or the only one (first execution, fill), leaves the value out
  # of the log, `TRASPORTO_ENTRA_ID_NON_REGISTRATO`; the next round writes
  # it again.
  entra_written <- list(ok = TRUE, errors = character())
  if (!dry_run && !is.null(channel_account) && !is.null(owners_log)) {
    entra_shown <- trimws(as.character(
      register[["applied_entra_id"]] %||% rep("", nrow(register))
    ))
    entra_shown[is.na(entra_shown)] <- ""
    entra_relog <- nzchar(entra_after) &
      vapply(seq_along(record_ids), function(i) {
        !identical(entra_believed[[i]], entra_after[[i]])
      }, logical(1)) &
      entra_shown == entra_after
    entra_before <- register
    entra_before[["applied_entra_id"]] <- entra_shown
    entra_first <- list(ok = TRUE, errors = character())
    if (any(entra_relog)) {
      entra_first <- register_entra_id_import(
        register_url, register_token,
        do.call(rbind, lapply(which(entra_relog), function(i) {
          entra_id_payload(record_ids[[i]], "")
        }))
      )
      if (isTRUE(entra_first[["ok"]])) {
        entra_before[["applied_entra_id"]][entra_relog] <- ""
      }
    }
    entra_written <- register_entra_id_import(
      register_url, register_token,
      round_changed(
        entra_before,
        do.call(rbind, c(
          list(entra_id_payload("", "")[0, , drop = FALSE]),
          lapply(which(nzchar(entra_after)), function(i) {
            entra_id_payload(record_ids[[i]], entra_after[[i]])
          })
        )),
        fields = "applied_entra_id"
      )
    )
    # Every write of this door carries an identifier to log, so a write that
    # fails is a loss whether it was one of two or the only one; a body with
    # nothing in it calls nobody and comes back `ok`.
    entra_lost <-
      !(isTRUE(entra_first[["ok"]]) && isTRUE(entra_written[["ok"]]))
    entra_written[["errors"]] <- c(
      entra_first[["errors"]], entra_written[["errors"]],
      if (entra_lost) "TRASPORTO_ENTRA_ID_NON_REGISTRATO"
    )
  }

  # The seals, written last and through a door that takes nothing else.
  #
  # Only a row whose outcome is `applied` gets a fresh seal. A simulated round
  # applied nothing, so sealing it would state that a change had been carried
  # out and would leave the next real round believing it had already happened.
  #
  # A held row keeps the seal it already carries and only its state moves: the
  # seal is the record of what was applied, and the round has just refused to
  # apply anything. Rewriting it would adopt the very edit the round declined,
  # and the next pass would find the row conforming -- the protection would
  # erase its own evidence one round after firing.
  #
  # The seal of an applied row is computed on `register_after`, the register
  # as this round will have left it, for the reason given where it is built.
  # It is written whenever the field holds something else, so a field
  # another account rewrote gets the channel's seal back on the row's next
  # execution.

  # `approved` is sticky, and it has to be to mean anything. Recomputed as
  # `intact` on every ordinary round it would name a state that lasts one
  # pass: four hours after an approval the register would again be unable to
  # say whether a row had ever been contested, and the event log would be the
  # only witness left. Carried forward, the value answers the question the
  # register is asked -- how did the version now in force get here.
  state_before <- trimws(as.character(register[["seal_state"]] %||% ""))
  state_before[is.na(state_before)] <- ""

  sealing <- do.call(rbind, c(
    list(seal_payload("", "", "intact")[0, , drop = FALSE]),
    lapply(which(applied & !name_lost), function(i) {
      seal_payload(
        record_ids[[i]],
        seal_after[[i]],
        # Applied while waiting for an approval says an approval carried
        # this row here. A change the owner made alone was nobody's to
        # contest, and leaves the row as it was. Otherwise the row keeps
        # what it had: a change approved once stays approved until somebody
        # edits the row again, which is when `modified` takes over below.
        if (cleared[[i]] || identical(state_before[[i]], "approved")) {
          "approved"
        } else {
          "intact"
        }
      )
    }),
    # The field and not the believed seal: rewritten by the channel, a seal
    # the field lost would land in the log as one more execution, above the
    # change the row is held for, and that change would read as carried out.
    lapply(which(held), function(i) {
      seal_payload(record_ids[[i]], carried[[i]], "modified")
    })
  ))
  seal_written <- register_seal_import(
    register_url, register_token,
    round_changed(
      register, sealing, fields = c("applied_seal", "seal_state")
    )
  )

  # A seal the log cannot receive. An applied row whose field already holds
  # the seal the round writes, while the channel's last seal in the log is
  # another, was sealed by somebody else with the very value the round would
  # have written: the door has nothing to change, REDCap would log nothing
  # anyway, and the next round still finds the row moved, rereads its log
  # and carries it out again. Harmless, and it has to be seen.
  unlogged <- applied & carried == seal_after & sealed != seal_after

  list(
    at = at,
    fermato = FALSE,
    schema = schema,
    istanze = do.call(
      rbind, lapply(per_instance, function(answer) answer[["stato"]])
    ) %||% empty_instances,
    esiti = outcomes,
    # The credentials the accounts were born with, and the only road they take.
    # Sub-project 5 will deliver them from here. Everywhere else is a place a
    # credential would outlive the act that made it: the register is read by
    # referents, the telemetry record is shipped to a workspace and kept, and
    # standard output is what the timer collects. `round_record()` builds from
    # named fields and this is not one of them, which is what keeps it out
    # rather than a promise that nobody will add it.
    credenziali = data.frame(
      record_id = vapply(born, function(a) a[["record_id"]], character(1)),
      username = vapply(born, function(a) a[["upn"]], character(1)),
      credential = vapply(born, function(a) a[["credential"]], character(1)),
      stringsAsFactors = FALSE
    ),
    scritte = import[["scritte"]],
    # What the post did this round. It travels beside `scritte` because the two
    # are now bound: a row is written only if its message left, so a reader who
    # saw one without the other could not tell a quiet night from a mute one.
    posta = posta[["contatori"]],
    # Every write reports here. An identity body REDCap refused is not visible
    # in any outcome -- the round went on gating on what it computed, which is
    # right -- so without this the register would silently stop carrying the
    # verdicts while every row still reported its own fate correctly. A message
    # that did not leave is here for the same reason: nothing else says it.
    errori = c(
      identity_written[["errors"]], unique(log_errors), name_errors,
      import[["errors"]],
      posta[["errori"]], owner_written[["errors"]], entra_written[["errors"]],
      seal_written[["errors"]],
      if (unposted) "TRASPORTO_CREAZIONE_SENZA_POSTA",
      if (day_stopped) "TRASPORTO_GIORNO_CAMBIATO",
      if (any(unlogged)) "TRASPORTO_SIGILLO_NON_REGISTRATO"
    )
  )
}
