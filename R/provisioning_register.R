#' Read the request register's data dictionary
#'
#' The dictionary is the schema, and it lives as a file rather than as R code
#' because REDCap imports it as it is: one artifact, two consumers.
#'
#' Sixteen of its seventeen fields are exactly that. The seventeenth is not:
#' the choices of `server` are the fleet, a piece of operating data that
#' changes when the machines change rather than when the contract does. Kept in
#' the file, it coupled a release of this package to every movement of the
#' fleet, and published the list in a public repository. So the packaged file
#' is a **template** with that one cell empty, and the caller supplies the list.
#'
#' The template is deliberately not importable: REDCap refuses a `radio` with
#' no choices, so the template cannot be imported by mistake in place of the
#' real dictionary. A recognizable placeholder would have been importable, and
#' would have produced a project carrying one invented choice — a file that
#' looks like it worked costs more than one that refuses to.
#'
#' @param instances Character vector of instance names, or `NULL` for the
#'   template. A zero-length vector is refused rather than treated as `NULL`:
#'   `NULL` means "I am not passing it", while `character(0)` asserts that the
#'   fleet is empty, and the two must not reach the same result by opposite
#'   routes. Empty or missing names are refused for the same reason — they
#'   would become the choice `", "` inside a dictionary that looks sound.
#'
#' @return A data frame with the eighteen columns of a REDCap data dictionary.
#'
#' @keywords internal
register_dictionary <- function(instances = NULL) {
  path <- system.file(
    "extdata", "request-register-dictionary.csv",
    package = "ubep.azure"
  )
  dictionary <- readr::read_csv(path, show_col_types = FALSE)

  if (is.null(instances)) {
    return(dictionary)
  }

  if (!is.character(instances) || length(instances) == 0L ||
        anyNA(instances) || !all(nzchar(instances))) {
    stop(
      "register_dictionary(): `instances` must be a non-empty character ",
      "vector with no missing or empty names.",
      call. = FALSE
    )
  }

  row <- dictionary[["Variable / Field Name"]] == "server"
  dictionary[["Choices, Calculations, OR Slider Labels"]][row] <-
    paste0(instances, ", ", instances, collapse = " | ")

  dictionary
}


#' Split a REDCap choice string into codes and labels
#'
#' Choices travel as `"code, label | code, label"`, and only the **first** comma
#' separates the two: a label may carry commas of its own.
#'
#' @param text One cell of the dictionary's choices column.
#'
#' @return A data frame with `code` and `label`.
#'
#' @keywords internal
dictionary_choices <- function(text) {
  items <- trimws(strsplit(as.character(text), "|", fixed = TRUE)[[1]])
  items <- items[nzchar(items)]

  data.frame(
    code = trimws(sub("^([^,]*),.*$", "\\1", items)),
    label = trimws(sub("^[^,]*,\\s*", "", items)),
    stringsAsFactors = FALSE
  )
}


#' The register fields only the job writes
#'
#' Marked `@READONLY` in the dictionary, which governs the form and not the
#' API: the job keeps writing them while a requester cannot. Without the tag a
#' requester could type `applied` into the outcome, and the register would carry
#' a success nobody produced.
#'
#' `owned_by` is written by the channel alone, and its value is not believed
#' as written: who owns a row is read from the event log (`log_owner()`).
#' `applied_entra_id` likewise (decided on 2026-11-12, item 11 of the
#' 0.27.0): the identifier of the Entra account the row was first carried
#' out for, believed from the channel's own writes in the log only
#' (`log_channel_entra_id()`). Read-only, it stays out of the seal, so no
#' seal moves when it is written.
#'
#' @return A character vector of field names.
#'
#' @keywords internal
register_readonly_fields <- function() {
  c(
    "identity", "requested_by", "owned_by", "outcome", "outcome_detail",
    "outcome_at", "applied_as", "applied_seal", "applied_entra_id",
    "seal_state"
  )
}


#' The fields the seal does not cover
#'
#' Every read-only field, plus the one a person writes that must still stay out
#' of the seal.
#'
#' The two lists were the same until row protection needed them apart, and the
#' reason they were the same is worth keeping: a field the channel writes is a
#' field a requester must not, and a field the channel writes must not move the
#' seal, or the round would accuse itself one pass after every write.
#'
#' `approved_seal` breaks that coincidence. It carries the seal it approves, so
#' if writing it moved the seal it would never match the row it was written
#' for — the comparison would chase itself and no change could ever be
#' approved. But a person writes it, so it cannot be `@READONLY`, and
#' `register_readonly_fields()` is also what the dictionary test checks the
#' tags against. Two questions, two lists.
#'
#' @return A character vector of field names.
#'
#' @keywords internal
register_unsealed_fields <- function() {
  c(register_readonly_fields(), "approved_seal")
}


#' The fields only the channel writes
#'
#' Every read-only field but `requested_by`, which `@USERNAME` fills in with
#' the account that creates the row: it is the one read-only field a person
#' writes. The rest are `@READONLY` on the form, and only the round is meant
#' to write them.
#'
#' Meant, and not guaranteed. `@READONLY` governs the form REDCap draws, and
#' an import draws none: the import right is open to the referents, and an
#' import writes these fields as it writes any other. So a write of one of
#' them does not say by itself that the round made it. The account that holds
#' the round's token is therefore configured, `channel_account`, and with it
#' a write of one of these fields by any other account is ignored
#' (`log_channel_accounts()`). Without it the channel is guessed from who
#' wrote these fields, and two accounts writing them make the row's log
#' ambiguous.
#'
#' @return A character vector of field names.
#'
#' @keywords internal
register_channel_fields <- function() {
  setdiff(register_readonly_fields(), "requested_by")
}


#' The fields a row carries because somebody asked for them
#'
#' Derived and not listed: everything in the dictionary the seal has to cover.
#' A field added to the dictionary joins this set on its own, which is the
#' property that keeps the seal honest — a hand-picked list would silently
#' stop covering the column somebody added last week.
#'
#' It joins the intent fields on its own, and the seal only by a rule of its
#' own: a field added after the first seals were written is one of
#' `register_late_seal_fields()`, and enters the seal only when it holds a
#' value (`request_seal()`). Entered empty, it would move every seal already
#' written. Its writes count as a change of the row all the same, from the
#' day it exists.
#'
#' @return A character vector of field names, in dictionary order.
#'
#' @keywords internal
register_intent_fields <- function() {
  setdiff(
    register_dictionary()[["Variable / Field Name"]],
    register_unsealed_fields()
  )
}


#' The intent fields added after the first seals were written
#'
#' Listed and not derived, decided on 2026-10-27. The seal is a hash of the
#' intent fields joined in order, so a field added to them, even empty,
#' changes the seal of every row: on the first round after the dictionary is
#' imported every row the round ever carried out would read as changed with
#' nobody on record for it, and `change_needs_approval()` holds a sealed row
#' whose change has no author. Every executed row would be held, and every
#' owner mailed.
#'
#' So a field in this list enters the seal only when it holds a value, after
#' the others, as its name and its value (`request_seal()`): empty, the seal
#' is the one written before the field existed, bit for bit. A rule on empty
#' fields in general would change the seals already written, since the old
#' fields are sealed empty too. An intent field added from now on goes in
#' here, and a test fails while it is neither among the fields sealed from
#' the start nor in this list.
#'
#' @return A character vector of field names.
#'
#' @keywords internal
register_late_seal_fields <- function() {
  "distinct_username"
}


#' What the round applied, in twelve characters
#'
#' The seal the round writes beside a row once it has acted on it, and what the
#' next round compares the row against: a different seal means the row was
#' modified after it was applied.
#'
#' It covers the intent fields and nothing else, and that is the whole point.
#' A seal that moved when the round wrote the outcome would make every applied
#' row look modified one round later — the mechanism would accuse itself, on
#' every row, for ever.
#'
#' A field the register does not carry is sealed as empty rather than skipped,
#' so a row exported with a column missing and the same row with that column
#' blank seal alike. The absence itself is not lost: `compare_dictionary()`
#' reports it as `DIZIONARIO_CAMPO_ASSENTE`, which is where it belongs.
#'
#' Twelve hex characters, like the surface fingerprint, and for the same
#' reason: it goes in a text field a person may read aloud.
#'
#' The fields added after the first seals were written,
#' `register_late_seal_fields()`, are the exception to "sealed as empty":
#' each enters only when it holds a value, after the others, as
#' `\r<name>=<value>`. Empty, the seal is the one the row had before the
#' field existed. The name in front keeps two rows with the same value in
#' two different late fields from joining into the same string.
#'
#' @param register The register as read, one row per request.
#'
#' @return A character vector, one seal per row.
#'
#' @keywords internal
request_seal <- function(register) {
  stopifnot(is.data.frame(register))

  fields <- register_intent_fields()
  late <- intersect(register_late_seal_fields(), fields)
  value_of <- function(field) {
    if (is.null(register[[field]])) {
      rep("", nrow(register))
    } else {
      value <- trimws(as.character(register[[field]]))
      value[is.na(value)] <- ""
      value
    }
  }
  values <- lapply(setdiff(fields, late), value_of)

  # `\r` and not a comma: the separator has to be a character no register value
  # can contain, or two different rows could join into the same string --
  # role_name "a" with dag "b,c" against role_name "a,b" with dag "c".
  joined <- do.call(paste, c(values, list(sep = "\r")))
  for (field in late) {
    value <- value_of(field)
    joined <- paste0(
      joined, ifelse(nzchar(value), paste0("\r", field, "=", value), "")
    )
  }

  substr(as.character(openssl::sha256(joined)), 1L, 12L)
}


#' Whether a revocation is all that changed since the channel's seal
#'
#' `request_status` is an intent field, so a revocation always moves the
#' seal, and a row whose seal moved has its pair read from the log. This asks
#' the narrower question the seal can answer by itself: is the row as read
#' the version carried out, with at most its revocation added. It is, when
#' the seal of the row with `request_status` back to `active` is the
#' channel's, or when the seal has not moved at all, the revocation having
#' been carried out or settled already. Either way the instance, the project
#' and the username the register holds are the ones carried out, since the
#' seal covers them.
#'
#' And only when the channel carried that version out while it was active:
#' the seal of the row back to `active` is among the seals the channel wrote
#' in the row's current life. The round seals a revocation it closes without
#' asking any instance too, the request withdrawn before its person was
#' created; that row never granted anything, and its seal unmoved says
#' nothing about an access.
#'
#' @param register The register as read, one row per request.
#' @param sealed The seal the round believes for each row, the channel's
#'   own, `""` where there is none.
#' @param seals A list as long as the rows of `register`, each element the
#'   seals the channel wrote on that row in its current life,
#'   `log_channel_seals()`.
#'
#' @return A logical vector, one per row: `TRUE` only for a row that asks for
#'   `revoked` and that the channel sealed as above.
#'
#' @keywords internal
seal_holds_but_revocation <- function(register, sealed, seals) {
  stopifnot(
    is.data.frame(register), "request_status" %in% names(register),
    is.character(sealed), length(sealed) == nrow(register),
    is.list(seals), length(seals) == nrow(register)
  )

  status <- trimws(as.character(register[["request_status"]]))
  revoked <- !is.na(status) & status == "revoked"
  reopened <- register
  reopened[["request_status"]] <- "active"
  active <- request_seal(reopened)
  once_active <- vapply(seq_along(active), function(i) {
    active[[i]] %in% as.character(seals[[i]])
  }, logical(1))

  revoked & !is.na(sealed) & nzchar(sealed) & once_active &
    (sealed == request_seal(register) | sealed == active)
}


#' Every seal the channel wrote on a row
#'
#' The values of `applied_seal` at the channel's executions in the row's
#' current life, `log_executions()`, newest first: the first is
#' `log_channel_seal()`. What `seal_holds_but_revocation()` asks to know
#' whether the channel ever carried the row out while it was active.
#'
#' @param events The owners' log, `logtype = "record"`.
#' @param record The record id.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more. Not `NULL`: without them any account's seal would count.
#'
#' @return A character vector, empty when the channel never sealed the row.
#'
#' @keywords internal
log_channel_seals <- function(events, record, channel_account) {
  stopifnot(
    is.data.frame(events), !is.null(channel_account),
    channel_account_valid(channel_account)
  )

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  executed <- log_executions(mine, channel, channel_account)
  log_value(mine[executed, , drop = FALSE], "applied_seal")
}


#' The closed vocabulary of what the round thinks of a row
#'
#' Named here for the reason `outcome_vocabulary()` is: the CSV holds a copy,
#' and a word added to one and not the other is a value the live project
#' refuses to store or one the package never emits. The dictionary test walks
#' both.
#'
#' @return A character vector of the three states.
#'
#' @keywords internal
seal_state_vocabulary <- function() {
  c("intact", "modified", "approved")
}


#' Build the body that writes a seal back into the register
#'
#' A third door beside the outcome and the identity, and it exists for the
#' reason those two are separate rather than for a new one: the columns are
#' fixed here so a bug cannot rewrite anything else.
#'
#' It could not be a column of `outcome_payload()`, and the reason is worth
#' keeping. That body is written on every outcome, so a seal column would carry
#' a value on every outcome too — and the honest default is empty. A
#' `data_error` on an already applied row would then blank the seal, quietly
#' taking the protection off the one kind of row that has any.
#'
#' @param record_id The register record to write to.
#' @param seal The seal of what was applied, `""` when nothing was.
#' @param state One of `seal_state_vocabulary()`.
#'
#' @return A one-row data frame with exactly the seal columns.
#'
#' @keywords internal
seal_payload <- function(record_id, seal, state) {
  stopifnot(
    is.character(record_id), length(record_id) == 1L,
    is.character(seal), length(seal) == 1L,
    is.character(state), length(state) == 1L,
    state %in% seal_state_vocabulary()
  )

  data.frame(
    record_id = record_id,
    applied_seal = seal,
    seal_state = state,
    stringsAsFactors = FALSE
  )
}


#' Build the body that writes the row owner into the register
#'
#' A fourth door beside the outcome, the identity and the seal, with the same
#' reason: the columns are fixed here so a bug cannot rewrite anything else.
#' The owner is the referent a row belongs to after its last approved change,
#' and it is written apart from the seal and from the outcome because it is
#' neither: a body that also carried them could move a seal or restate what
#' the round did while only meaning to say whose the row is.
#'
#' An empty or missing owner is refused rather than written. The register
#' reads an empty `owned_by` as "whoever created the row", so writing one would
#' erase a decision with something that looks like an absence.
#'
#' @param record_id The register record to write to.
#' @param owner The owner's address, never empty.
#'
#' @return A one-row data frame with exactly `record_id` and `owned_by`.
#'
#' @keywords internal
owner_payload <- function(record_id, owner) {
  stopifnot(
    is.character(record_id), length(record_id) == 1L,
    is.character(owner), length(owner) == 1L,
    !is.na(owner), nzchar(trimws(owner))
  )

  data.frame(
    record_id = record_id,
    owned_by = owner,
    stringsAsFactors = FALSE
  )
}


#' Build the body that writes the Entra account of a row into the register
#'
#' A fifth door beside the outcome, the identity, the owner and the seal
#' (item 11 of the 0.27.0), and for the same reason: the columns are fixed
#' here so a bug cannot rewrite anything else. The value is the `id` of the
#' Entra account the row was first carried out for, as the sweep reads it.
#'
#' An empty value is accepted, unlike the owner's: the round writes one only
#' just before the value itself, when the field already shows the value and
#' the log holds no write of the channel's (`log_channel_entra_id()`),
#' since REDCap logs no write that leaves a field as it was.
#'
#' @param record_id The register record to write to.
#' @param entra_id The account's identifier, or `""`.
#'
#' @return A one-row data frame with exactly `record_id` and
#'   `applied_entra_id`.
#'
#' @keywords internal
entra_id_payload <- function(record_id, entra_id) {
  stopifnot(
    is.character(record_id), length(record_id) == 1L,
    is.character(entra_id), length(entra_id) == 1L, !is.na(entra_id),
    !grepl("'", entra_id, fixed = TRUE)
  )

  data.frame(
    record_id = record_id,
    applied_entra_id = entra_id,
    stringsAsFactors = FALSE
  )
}


#' Who last wrote one of these fields on this row
#'
#' Reads `details`, which REDCap fills with the fields an edit touched and the
#' values it gave them — `role_name = 'read only'` — so the question "who
#' changed what was asked" is answerable without holding a copy of the row.
#'
#' The most recent matching event wins, and which one that is comes from the
#' **order of the answer** rather than from the timestamp: REDCap stamps the
#' log to the minute, and an edit and the approval that follows it can easily
#' share one. The order is REDCap's own, newest first.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param fields Field names to look for in `details`.
#'
#' @return The username, or `""` when no event touched any of those fields.
#'
#' @keywords internal
log_last_author <- function(events, record, fields) {
  stopifnot(is.data.frame(events), is.character(fields))

  mine <- log_of_record(events, record)
  if (nrow(mine) == 0L || length(fields) == 0L) {
    return("")
  }

  hit <- log_wrote(mine, fields)
  if (!any(hit)) {
    return("")
  }

  trimws(as.character(mine[["username"]][which(hit)[[1L]]]))
}


#' The events of the row that stands now under a record id
#'
#' The rows of the log that belong to `record`, in the order REDCap gave
#' them, and of those only the current life of the row, `log_current_life()`.
#' Every reader of a row's log comes through here (who changed the row, who
#' approved it, which account is the channel), so none of them reads the
#' history of an earlier row that had the same id. REDCap reuses the ids of
#' deleted records: the register was emptied on 2026-09-01, and the first
#' request filed after it took id 1, which had been a field test's.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id.
#'
#' @return The rows of `events` that belong to `record`, from its newest
#'   creation on.
#'
#' @keywords internal
log_of_record <- function(events, record) {
  mine <- events[
    trimws(as.character(events[["record"]])) == as.character(record), ,
    drop = FALSE
  ]
  log_current_life(mine)
}


#' The events of the row that stands now, without those of an earlier one
#'
#' A record id can be used twice: deleted, and made again by somebody else for
#' another request. The log keeps both lives under the same `record`, and
#' everything below the newest creation belongs to a row that no longer
#' exists. The creation itself is the first event of the row that stands now,
#' and stays: a row with one life is answered whole, as before the cut.
#'
#' Which event is newest comes from the order of the answer, REDCap's own,
#' newest first, as for `log_creators()`, which names as the creator the
#' author of this same event; the stamps are to the minute, and two lives can
#' share one. The creation is read as `log_creators()` reads it, from the
#' start of `action`, whose wording was measured on 2026-09-02. Read as a
#' guard, a wording that does not match cuts nothing, and the log is read
#' whole as before; `log_creators()` then names nobody, and the round holds
#' the row.
#'
#' Only the creation cuts, and not the deletion, whose wording was never
#' measured. Nothing is lost by it, since the deletion of an earlier life
#' stands below the creation of the current one. And an event that only
#' reads like a deletion, inside the current life, would cut that life's own
#' changes in the direction that grants: below it may stand a change by
#' somebody else, which the round would then carry out with nobody asked.
#'
#' Read by `log_of_record()`, so by every reader of a row's log.
#'
#' @param events The events of one record, newest first.
#'
#' @return The events from the newest creation on, or all of them when there
#'   is none.
#'
#' @keywords internal
log_current_life <- function(events) {
  stopifnot(is.data.frame(events))

  said <- trimws(as.character(events[["action"]]))
  born <- which(startsWith(said, "Create record"))
  if (length(born) == 0L) {
    return(events)
  }
  events[seq_len(born[[1L]]), , drop = FALSE]
}


#' Which events wrote one of these fields
#'
#' Reads `details`, which REDCap fills with the fields an event wrote and the
#' values it gave them, `role_name = 'read only'`, the fields apart by a
#' comma. A field counts where a field can start, `log_field_at()`: at the
#' start of `details` or after that comma, never inside the value of another
#' field.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param fields Field names to look for.
#'
#' @return A logical vector, one answer per event.
#'
#' @keywords internal
log_wrote <- function(events, fields) {
  if (length(fields) == 0L || nrow(events) == 0L) {
    return(logical(nrow(events)))
  }
  grepl(log_field_at(fields), as.character(events[["details"]]), perl = TRUE)
}


#' Where a field written by an event starts in its details
#'
#' REDCap logs an edit as `field = 'value'`, the fields apart by a comma and
#' a space or a line break. So a field starts at the start of `details`, or
#' right after a comma, and its name is followed by `=` and the apostrophe
#' that opens the value. Searched anywhere in `details`, as before
#' 2026-11-12, a field name matched inside the value of another field: the
#' channel's *Read back as*, `applied_as = 'role_name=...; dag_name=...;
#' expiration=...'` (`round_applied_as()`), read as a write of all three,
#' measured on 2026-11-12 (M1b), events that "wrote"
#' `role_name` on every row of the register. The name has to be followed by
#' the apostrophe too, which a value that quotes `name=` does not carry.
#'
#' What it cannot tell apart is a value that holds `', field = '` itself: the
#' log does not escape an apostrophe inside a value, and no reading of the
#' text can say where such a value ends.
#'
#' The one pattern every reader of a field in `details` starts from:
#' `log_wrote()`, `log_value()`, `log_written_value()`, and the check of a
#' whole value in `log_change_authors()`.
#'
#' @param fields Field names, one or more.
#'
#' @return A regular expression, Perl syntax, that matches up to and
#'   including the apostrophe that opens the value.
#'
#' @keywords internal
log_field_at <- function(fields) {
  stopifnot(is.character(fields), length(fields) > 0L)
  paste0("(?:^|,)\\s*(?:", paste(fields, collapse = "|"), ")\\s*=\\s*'")
}


#' Which accounts in a row's log are the channel
#'
#' The account that holds the round's token, as the machine that runs the
#' round configures it (more than one while the token changes hands), and
#' nobody else; or, where it is not configured, every account that wrote a
#' field only the channel is meant to write, `register_channel_fields()`, in
#' the row's current life. Callers drop the
#' channel's events by account, and read the answer one more way through
#' `log_channel_unknown()`: without the configuration, two accounts writing
#' those fields leave the log unable to say which writes are the round's.
#'
#' It has to be recognized by the account and not by the event. REDCap logs
#' only the fields an import changed, so when the round writes back a username
#' it resolved and the verdict has not moved, the event carries `username`
#' alone -- an intent field, written by the channel, with nothing in the event
#' itself to say so.
#'
#' The account is configured, decided on 2026-10-17. Recognized by what it
#' writes alone, the channel is whoever wrote a channel field, and the import
#' right is open to the referents: one who imports `owned_by` on a colleague's
#' new row, before the round has written on it, would be the only "channel"
#' of that row. Named by the configuration, the channel is the round's
#' account even on a row where it has not written yet, and **a write of a
#' channel field by any other account is ignored** (decided on 2026-10-17,
#' replacing the ambiguity this function used to answer). Such a write no
#' longer makes the row ambiguous: the log never forgets it, so an ambiguous
#' row was held for ever, even one whose referent imported by mistake a CSV
#' carrying the channel's columns; and with the account named there is
#' nothing to guess, since the owner comes only from that account's writes of
#' `owned_by`, `log_owner()`. A write of an intent field by another account
#' stays a change of its author, `log_change_authors()`, the channel's
#' columns beside it or not.
#'
#' More than one account can be configured, for the day the account that
#' holds the token changes (decided on 2026-10-17): every one of them is the
#' channel, so the old account's writes, its passages of `owned_by` among
#' them, stay believed while it is listed.
#'
#' The configured names are typed by hand on the machine, so they are
#' compared without regard to case, and answered with the spelling the log
#' carries when the log carries it. Without them, `NULL`, the answer is the
#' authors of the channel fields, as before the account was configured: what
#' the round judges does not change for a caller that does not pass it, and
#' `log_owner()` believes no write of `owned_by`.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#'
#' @return A character vector of usernames. With `channel_account`, every
#'   spelling of those accounts the row's log carries, and each configured
#'   name the log does not carry; nobody else. Without, the authors of the
#'   channel fields, empty when no event wrote one of them.
#'
#' @keywords internal
log_channel_accounts <- function(events, record, channel_account = NULL) {
  stopifnot(is.data.frame(events), channel_account_valid(channel_account))

  mine <- log_of_record(events, record)
  authors <- trimws(as.character(mine[["username"]]))
  if (is.null(channel_account)) {
    wrote <- log_wrote(mine, register_channel_fields())
    return(unique(authors[wrote & nzchar(authors)]))
  }

  configured <- unique(trimws(channel_account))
  logged <- unique(authors[tolower(authors) %in% tolower(configured)])
  c(logged, configured[!tolower(configured) %in% tolower(logged)])
}


#' Whether a row's log cannot say which account is the channel
#'
#' Only without the configured account, where the channel is guessed from
#' who wrote its fields: two accounts that did leave the log unable to say
#' which writes are the round's, and every caller holds the row. With the
#' account configured there is nothing to guess, `log_channel_accounts()`.
#'
#' @param channel What `log_channel_accounts()` answered.
#' @param channel_account What it was asked with.
#'
#' @return `TRUE` when the channel is not known.
#'
#' @keywords internal
log_channel_unknown <- function(channel, channel_account) {
  is.null(channel_account) && length(channel) > 1L
}


#' Which events of a row's log are the round's executions
#'
#' The writes of `applied_seal`, which the round makes only when it has
#' applied the row, newest first as the log holds them. With the channel's
#' account configured only the channel's writes count (decided on
#' 2026-10-17): the import right is open to the referents, and a seal one of
#' them imported, alone or in the same event as a change, would otherwise
#' stand as the last execution, and the change below it would read as
#' carried out. Without the account every write counts, as before: a second
#' account writing the seal makes the channel unknown, `log_channel_unknown()`,
#' and the callers stop there.
#'
#' The channel's event has to have the form of the seals door, too: `details`
#' holding `applied_seal` and at most `seal_state` beside it, nothing else.
#' The door has written only those two fields since the seal exists, and
#' REDCap logs only the fields an import changed. Read by the field name
#' alone, an outcome of the channel whose `applied_as` quotes a seal, from a
#' group name somebody chose on the instance, would pass for an execution
#' and move the boundary above a change.
#'
#' @param events The row's events, newest first.
#' @param channel What `log_channel_accounts()` answered for the row.
#' @param channel_account What it was asked with.
#'
#' @return The positions in `events` of the executions, newest first.
#'
#' @keywords internal
log_executions <- function(events, channel, channel_account) {
  wrote <- log_wrote(events, "applied_seal")
  if (is.null(channel_account)) {
    return(which(wrote))
  }
  which(
    wrote & log_seals_door(events) &
      trimws(as.character(events[["username"]])) %in% channel
  )
}


#' Which events have the form of the seals door
#'
#' `details` holding `applied_seal` and at most `seal_state` beside it,
#' nothing else: the door has written only those two fields since the seal
#' exists, and REDCap logs only the fields an import changed. A seal written
#' with any other field, a referent's CSV carrying the row and its seal, or
#' an outcome whose *Read back as* quotes a seal, does not have it.
#'
#' @param events Events of the log, as `register_log()` returns them.
#'
#' @return A logical vector, one answer per event.
#'
#' @keywords internal
log_seals_door <- function(events) {
  one <- "(applied_seal|seal_state)\\s*=\\s*'[^']*'"
  grepl(
    paste0("^\\s*", one, "(\\s*,\\s*", one, ")?\\s*$"),
    as.character(events[["details"]])
  )
}


#' The seal the channel last wrote on a row, from the log
#'
#' The value of the round's last execution, `log_executions()`, in the row's
#' current life: the seal of the version the round last carried out. What
#' the round compares the row against to tell whether it changed since,
#' with the channel's account configured (decided on 2026-10-17), in place of
#' the `applied_seal` field. The field is `@READONLY` on the form and written
#' by an import as any other: a referent who changes a row and imports the
#' seal of the changed row, a public hash, would make it look untouched, and
#' the change would be carried out on the owner's rights. The log names who
#' wrote each seal, as it names who wrote each owner.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more. Not `NULL`: without them the round reads the field.
#'
#' @return One seal; `""` when the channel never sealed the row in its
#'   current life, which makes it a row never carried out.
#'
#' @keywords internal
log_channel_seal <- function(events, record, channel_account) {
  stopifnot(
    is.data.frame(events), !is.null(channel_account),
    channel_account_valid(channel_account)
  )

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) == 0L) {
    return("")
  }
  log_value(mine[executed[[1L]], , drop = FALSE], "applied_seal")
}


#' Whether the configured channel never appears in a log it must be in
#'
#' The whole log, not one row's: `TRUE` when it holds a write of
#' `applied_seal`, so the channel has run on this register, and no account
#' in `channel_account` ever wrote a field of the channel,
#' `register_channel_fields()`. That is a name typed wrong on the machine,
#' or the token's old account dropped from the list before the new one wrote
#' anything. Read with it, every seal and every passage of the channel
#' would be somebody else's: rows back to their creators, every row with a
#' hand other than the owner's held. A register where nothing was ever
#' sealed answers `FALSE`: there is no channel yet to have seen.
#'
#' Only a seal in the form of the seals door counts, `log_seals_door()`,
#' decided on 2026-11-12 (RC3 of the review of unit G). The identity door
#' writes after this question is asked (L6), so on a register the channel
#' has never written on, a referent's CSV carrying the row and its seal
#' stopped every round, and the channel could never write to be seen. A
#' seal imported alone, in the door's form, still stops the round: from the
#' log it cannot be told from the channel's under a name typed wrong.
#'
#' @param events The owners' log, `logtype = "record"`.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more. Not `NULL`.
#'
#' @return `TRUE` or `FALSE`.
#'
#' @keywords internal
log_channel_absent <- function(events, channel_account) {
  stopifnot(
    is.data.frame(events), !is.null(channel_account),
    channel_account_valid(channel_account)
  )

  if (!any(log_wrote(events, "applied_seal") & log_seals_door(events))) {
    return(FALSE)
  }
  authors <- tolower(trimws(as.character(events[["username"]])))
  !any(
    authors %in% tolower(trimws(channel_account)) &
      log_wrote(events, register_channel_fields())
  )
}


#' Whether a value can name the channel's accounts
#'
#' `NULL`, not configured, or one or more REDCap usernames, none of them
#' blank or missing: a blank name would make the channel nobody, which is a
#' configuration that is missing and not one that says something. More than
#' one for the day the account that holds the token changes. The check every
#' function taking `channel_account` makes on entry.
#'
#' @param channel_account The value a caller was handed.
#'
#' @return `TRUE` or `FALSE`.
#'
#' @keywords internal
channel_account_valid <- function(channel_account) {
  is.null(channel_account) ||
    (is.character(channel_account) && length(channel_account) > 0L &&
       !anyNA(channel_account) && all(nzchar(trimws(channel_account))))
}


#' Who was authenticated when each of these rows was created
#'
#' The answer the register's own fields cannot give. `requested_by` is filled
#' in by `@USERNAME`, and an action tag governs the form REDCap draws: an
#' import draws no form, so it writes into that field whatever it is handed.
#' Measured on 2026-09-02 on a live instance, an import creation logs
#' `username` as the account that was authenticated and carries the forged
#' name only inside `details`, where it is a string somebody chose rather than
#' a fact REDCap established.
#'
#' It answers from `record` and `username`, which is what keeps it apart from
#' `log_last_author()`. That one searches `details` for a field pattern
#' because it asks "who wrote this field"; this one asks "who made this row",
#' and the caller has already had REDCap answer only with creations.
#'
#' `action` is then read as a **guard and not as the mechanism**, and the
#' distinction is the whole of it. REDCap ignores a parameter it does not
#' know rather than refusing it, so a `logtype` it silently dropped would
#' come back as a complete log that looks exactly like a valid answer -- and
#' the newest event for a row would be whoever last edited it, not whoever
#' opened it. Reading the prose is a bad primary mechanism, because the same
#' act reads `Create record 7` from the form and `Create record (import) 20`
#' from an import. It is a sound guard because it fails **closed**: reword the
#' string and nothing matches, the answer is empty, and the caller holds the
#' row instead of judging it against the wrong person.
#'
#' The most recent event wins, and which one that is comes from the order of
#' the answer rather than from the timestamp -- REDCap's own, newest first,
#' the same rule `log_last_author()` follows. A record id normally carries one
#' creation; it can carry two when an id was deleted and made again, and then
#' the row that exists now is the one made last.
#'
#' @param events The creation events, as `register_log()` returns them when
#'   asked with `logtype = "record_add"`. Handing it a wider log would answer
#'   with whoever last touched the row instead of whoever made it.
#' @param records The record ids to answer about.
#'
#' @return A character vector as long as `records`, holding the username or
#'   `""` where no creation event names that row. `""` is not "nobody made
#'   it": it is "the log did not say", and the caller decides what that means.
#'
#' @keywords internal
log_creators <- function(events, records) {
  stopifnot(is.data.frame(events))

  made <- trimws(as.character(events[["record"]]))
  authors <- trimws(as.character(events[["username"]]))
  said <- trimws(as.character(events[["action"]]))
  opened <- startsWith(said, "Create record")

  vapply(as.character(records), function(record) {
    hit <- which(made == record & opened)
    if (length(hit) == 0L) "" else authors[[hit[[1L]]]]
  }, character(1), USE.NAMES = FALSE)
}


#' Whether each of these stamps reads as one of the log's
#'
#' REDCap writes its stamps `"%Y-%m-%d %H:%M"`, to the minute, in the
#' instance's civil time. A stamp that does not start that way cannot be
#' placed before or after anything, and every reader that dates by the log
#' answers "unknown" on it rather than comparing a string it cannot read.
#'
#' @param stamps The stamps, as the log's `timestamp` column carries them.
#'
#' @return A logical vector, one answer per stamp.
#'
#' @keywords internal
log_stamp_reads <- function(stamps) {
  grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}", stamps)
}


#' Who a row belongs to, from the log
#'
#' The value of the newest write of `owned_by` signed by an account that
#' holds the round's token, in the row's current life; the creator, as
#' `log_creators()` names it, when none of them ever wrote one.
#'
#' The field itself is not believed. `owned_by` is `@READONLY` on the form,
#' but an import draws no form: the import right is open to the referents,
#' and an import writes the field as it writes any other. The log names who
#' was authenticated for each write, so it says which value the round wrote,
#' the same principle that names the creator from the log and not from
#' `requested_by`.
#'
#' The round's account is configured, decided on 2026-10-17, and without it,
#' `NULL`, no write of `owned_by` is believed and the row belongs to its
#' creator; a row whose log names two accounts writing the channel's fields
#' is unknown then, `log_channel_unknown()`. Recognizing the round by what it
#' writes would hand the row to a referent who imports `owned_by` alone on a
#' colleague's new row before the round has written on it. With the account
#' configured, a write of `owned_by` by any other account is ignored
#' (decided on 2026-10-17): it names nobody, and the row stays with the
#' owner the channel last wrote, or with its creator.
#'
#' One write of another author is not ignored: a write of `owned_by` whose
#' author is blank or missing, above the channel's write the owner is read
#' from, or anywhere when there is none. It names nobody either, but it is not
#' known to be somebody else's: it could be the channel's, so the answer is
#' unknown, the direction that holds the row.
#'
#' `before` asks who the row belonged to at a moment, and only what stands
#' strictly before it counts. It is in the instance's civil time, which is
#' Rome, the time the log's stamps are in, as for `report_executions()`: no
#' conversion can move a write across it. A stamp of the row's log that does
#' not read as one, `log_stamp_reads()`, makes the answer unknown, since the
#' write it dates could stand on either side.
#'
#' The newest write is read from the order of the answer, REDCap's own,
#' newest first, as everywhere else in the log. A write by the channel that
#' leaves the field blank names nobody, and the one below it is read.
#'
#' The value is read whole, and not with `log_value()`, which stops at the
#' first apostrophe: a UPN can hold one, so `luca.d'amico` would read
#' `luca.d`, and the round would write that back as the owner and find it
#' stable. The door writes `owned_by` alone, `register_owner_import()`, and
#' REDCap logs only the fields an import changed, so the channel's event is
#' `owned_by = '<value>'` and the value is everything between the first
#' apostrophe and the last. The form is the one the rest of the log readers
#' assume, `field = 'value'` with nothing escaped; how REDCap logs an
#' apostrophe inside a value has not been measured. An event of the
#' channel that wrote `owned_by` in any other form, beside other fields,
#' makes the answer unknown: where one value ends and the next begins
#' cannot be told from an apostrophe inside a name, and an unknown owner is
#' the direction that holds the row.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#' @param before A moment, `"%Y-%m-%d %H:%M"` in Rome and exactly that long,
#'   or `NULL` to read the whole log. A longer stamp, with seconds, would make
#'   a write of that same minute count as before it.
#'
#' @return One username; `""` when no write of `owned_by` is believed and the
#'   creator is not known; `NA_character_` when the log cannot say.
#'
#' @keywords internal
log_owner <- function(events, record, creator, channel_account = NULL,
                      before = NULL) {
  stopifnot(
    is.data.frame(events), is.character(creator), length(creator) == 1L,
    is.null(before) ||
      (is.character(before) && length(before) == 1L &&
         nchar(before) == 16L && isTRUE(log_stamp_reads(before)))
  )

  fallback <- if (is.na(creator)) "" else trimws(creator)
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(NA_character_)
  }
  if (is.null(channel_account)) {
    return(fallback)
  }

  if (!is.null(before)) {
    stamps <- trimws(as.character(mine[["timestamp"]]))
    if (!all(log_stamp_reads(stamps))) {
      return(NA_character_)
    }
    mine <- mine[substr(stamps, 1L, 16L) < before, , drop = FALSE]
  }

  authors <- trimws(as.character(mine[["username"]]))
  details <- trimws(as.character(mine[["details"]]))
  details[is.na(details)] <- ""
  # Greedy, so the value runs to the last apostrophe. Another field after
  # `owned_by` shows inside what it took as `', field = '`; one before it
  # leaves details that do not start with `owned_by`.
  whole <- regmatches(
    details, regexec("^owned_by\\s*=\\s*'(.*)'$", details)
  )
  for (k in which(log_wrote(mine, "owned_by"))) {
    # Nobody named is not somebody else: it could be the channel's write.
    if (is.na(authors[[k]]) || !nzchar(authors[[k]])) {
      return(NA_character_)
    }
    if (!authors[[k]] %in% channel) {
      next
    }
    hit <- whole[[k]]
    if (length(hit) < 2L ||
          grepl("'\\s*,\\s*[A-Za-z0-9_]+\\s*=\\s*'", hit[[2L]])) {
      return(NA_character_)
    }
    owner <- trimws(hit[[2L]])
    if (nzchar(owner)) {
      return(owner)
    }
  }
  fallback
}


#' The Entra account the channel last wrote on a row, from the log
#'
#' Item 11 of the 0.27.0 (decided on 2026-11-12): `applied_entra_id` is
#' believed from the log only, as `owned_by` is (`log_owner()`). The value is
#' the newest write of the field signed by an account of `channel_account`
#' in the row's current life (`log_of_record()`), in the form of its door,
#' `register_entra_id_import()`: `details` holding `applied_entra_id =
#' '<value>'` and nothing else. The field is `@READONLY` on the form and
#' written by an import as any other, so a value a referent imported is not
#' the channel's and is passed over.
#'
#' Two writes make the answer unknown, the direction that neither checks nor
#' writes anything for the row: a write of the field whose author is blank
#' or missing, which could be the channel's, above the one believed; and a
#' write of the channel's in another form, beside other fields, whose value
#' cannot be told apart from theirs. A write of the channel's that leaves
#' the field empty names nobody, and the one below it is read: it is the
#' first half of a write the door makes twice, when the field already showed
#' the value.
#'
#' @param events The owners' log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more. Not `NULL`: without them no value is believed.
#'
#' @return One identifier; `""` when the channel never wrote one in the
#'   row's current life; `NA_character_` when the log cannot say.
#'
#' @keywords internal
log_channel_entra_id <- function(events, record, channel_account) {
  stopifnot(
    is.data.frame(events), !is.null(channel_account),
    channel_account_valid(channel_account)
  )

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  authors <- trimws(as.character(mine[["username"]]))
  details <- trimws(as.character(mine[["details"]]))
  details[is.na(details)] <- ""
  door <- regmatches(
    details, regexec("^applied_entra_id\\s*=\\s*'([^']*)'$", details)
  )
  for (k in which(log_wrote(mine, "applied_entra_id"))) {
    if (is.na(authors[[k]]) || !nzchar(authors[[k]])) {
      return(NA_character_)
    }
    if (!authors[[k]] %in% channel) {
      next
    }
    hit <- door[[k]]
    if (length(hit) < 2L) {
      return(NA_character_)
    }
    value <- trimws(hit[[2L]])
    if (nzchar(value)) {
      return(value)
    }
  }
  ""
}


#' Who changed a row since the round last applied it
#'
#' The people whose writes to an intent field stand between the round's last
#' execution of the row and now, newest first. The last execution is the
#' newest event that wrote `applied_seal`, which the round writes only when
#' it has applied the row, and with the channel's account configured only
#' an event of the channel counts, `log_executions()`: what came before it
#' was carried out already, under somebody's responsibility, and is not the
#' change the round is now asked to carry out. Where the row's log no longer
#' holds that event the whole history counts, which can only ask for an
#' approval more often.
#'
#' Only the writes still in the row count, decided on 2026-10-17 (option (a)
#' of three). For each intent field whose current value differs from the one
#' carried out, the author is whoever wrote that field last; a write somebody
#' other than the channel then overwrote is not part of the change, and a
#' field brought back to the value carried out is no change at all. The value
#' carried out is the newest write of the field below the seal, by anybody,
#' the channel included; where the log holds none it is unknown, and the
#' field counts if it was written above the seal. It is unknown as well where
#' that newest write is one the execution did not cover,
#' `log_uncovered_writes()` (decided on 2026-10-17): a change made while the
#' round ran sits below its seal without having been carried out, and read as
#' the value carried out it would make a third person who brings the field
#' back to it above the seal no author at all, so the change would be carried
#' out on the rights of somebody who did not write it. That reading needs
#' `creator`, from which the owner of the stretch is read; without it the
#' newest write below the seal is the value carried out.
#'
#' The current value comes from the register and not from the log, which
#' cuts a value at its first apostrophe and would call `D'Angelo` and
#' `D'Amico` equal. For the same reason a value carried out that holds an
#' apostrophe is unknown too: read `D`, it would make a later `D` look like no
#' change.
#'
#' On a row never carried out there is no value to compare with, and every
#' intent field written in its life counts, with its last author, empty or
#' not: an empty field decides what is granted too, an empty `dag_name` a user
#' in no group, an empty `expiration` an access with no end. The same holds
#' without the row in hand, `current = NULL`: every field written since the
#' last execution counts, with its last author.
#'
#' This is also the way out of a write by somebody who could not have made
#' it by hand: the owner writes that field again, and the other is no longer
#' its author. Without it a row touched by mistake would stay held for ever,
#' since nothing is ever deleted. REDCap logs no write that leaves the value
#' as it was, so writing again means changing the value and then putting it
#' back.
#'
#' "Carried out already" holds for what the round read, and the seal is
#' written at the end of the round: a change made while the round ran sits
#' below it and was not. `log_uncovered_authors()` looks for those, and
#' `log_pending_authors()` is the two together, which is what the round
#' judges.
#'
#' The round's own writes are not a change. It writes `username` back when it
#' resolves it, and `username` is an intent field: counted, the channel would
#' be an author of every row whose username it settles. Its account is the one
#' `log_channel_accounts()` names, and its events are dropped by account: a
#' field only the channel wrote since the last execution carries no author.
#' Another account's write of a field of the channel is no change either, and
#' with the account configured it is ignored; its write of an intent field,
#' `username` included, is a change of its author like any other.
#'
#' Two cases make the answer unknown rather than short, and the caller holds
#' the row on both. Without the configured account, a second account writing
#' what only the channel is meant to write, `log_channel_unknown()`: the
#' channel is guessed from those writes, and taking the wrong account for it
#' would drop its author from the change. And a write that counts whose
#' author is blank names nobody, which is not the same as naming the creator.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param fields The intent fields. Passed in by a caller that asks about
#'   many rows, since deriving them reads the packaged dictionary.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()`.
#' @param current The row as the round will leave it, a data frame of one
#'   row holding every field in `fields`, or `NULL` when there is no row in
#'   hand. Read only on a row the round has carried out.
#' @param creator Who created the row, as `log_creators()` answers, for
#'   `log_uncovered_writes()`; or `NULL`, and then every newest write below
#'   the seal is read as the value carried out. `log_pending_authors()`, the
#'   one the round asks, passes it.
#' @param approvers The IT accounts whose approval counts on any row, for
#'   `log_uncovered_writes()`.
#'
#' @return A character vector of usernames, newest first (by the write that
#'   counts) and each once; `character()` when no intent field changed, or
#'   nobody but the channel changed one; `NA_character_` when the log cannot
#'   say who did.
#'
#' @keywords internal
log_change_authors <- function(events, record,
                               fields = register_intent_fields(),
                               channel_account = NULL, current = NULL,
                               creator = NULL, approvers = character()) {
  stopifnot(
    is.data.frame(events), is.character(fields),
    is.null(current) ||
      (is.data.frame(current) && nrow(current) == 1L &&
         all(fields %in% names(current))),
    is.null(creator) || (is.character(creator) && length(creator) == 1L),
    is.character(approvers)
  )

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(NA_character_)
  }

  # The writes below the seal that no execution carried out, whose values are
  # not the ones carried out; all of them unknown when the stretch cannot be
  # read.
  open <- if (is.null(creator)) {
    integer()
  } else {
    log_uncovered_writes(
      events, record, creator, fields, approvers, channel_account
    )
  }

  # Newest first, which is REDCap's order: what stands above the newest write
  # of the seal happened after the round last applied the row, what stands
  # below it is what the round carried out.
  rows <- seq_len(nrow(mine))
  executed <- log_executions(mine, channel, channel_account)
  sealed <- length(executed) > 0L
  window <- if (sealed) rows < executed[[1L]] else rep(TRUE, nrow(mine))
  below <- if (sealed) rows > executed[[1L]] else rep(FALSE, nrow(mine))

  authors <- trimws(as.character(mine[["username"]]))
  theirs <- window & !authors %in% channel

  now <- function(field) {
    value <- trimws(as.character(current[[field]][[1L]]))
    if (is.na(value)) "" else value
  }
  counts <- function(field, wrote) {
    # A row never carried out has no value to compare with: what was written
    # counts, an emptied field included, since it decides what is granted.
    if (is.null(current) || !sealed) {
      return(any(wrote & window))
    }
    done <- which(wrote & below)
    if (length(done) == 0L) {
      # The value carried out is not in the log: the field counts as it did
      # before the row was compared, if somebody wrote it since.
      return(any(wrote & window))
    }
    if (anyNA(open) || done[[1L]] %in% open) {
      # Written below the seal by a hand the execution did not cover, the
      # newest value there is not the one carried out: unknown, and a later
      # write that brings the field back to it is a change.
      return(any(wrote & window))
    }
    carried <- mine[done[[1L]], , drop = FALSE]
    # The log does not escape an apostrophe inside a value, so the value read
    # is whole only when its closing apostrophe ends the details or opens
    # the next field. Otherwise where it ends cannot be told: cut at the
    # apostrophe, `D'Amico` reads `D`, and a later `D` would read as no
    # change. Unknown, as when the log does not hold it.
    whole <- paste0(
      log_field_at(field), "[^']*'(\\s*,\\s*[A-Za-z0-9_]+\\s*=\\s*'|\\s*$)"
    )
    if (!grepl(whole, as.character(carried[["details"]]), perl = TRUE)) {
      return(any(wrote & window))
    }
    now(field) != log_value(carried, field)
  }

  last <- vapply(fields, function(field) {
    wrote <- log_wrote(mine, field)
    hit <- which(wrote & theirs)
    if (length(hit) == 0L || !counts(field, wrote)) NA_integer_ else hit[[1L]]
  }, integer(1), USE.NAMES = FALSE)
  last <- sort(unique(last[!is.na(last)]))

  if (any(is.na(authors[last]) | !nzchar(authors[last]))) {
    return(NA_character_)
  }

  unique(authors[last])
}


#' The value each event wrote into one field
#'
#' Reads `details`, `applied_seal = '0a1b2c3d4e5f'`. Meant for the seals, which
#' are twelve hex characters and so never hold the quote that would end the
#' value early.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param field One field name.
#'
#' @return A character vector, one value per event, `""` where the event did
#'   not write the field.
#'
#' @keywords internal
log_value <- function(events, field) {
  stopifnot(is.character(field), length(field) == 1L)

  details <- as.character(events[["details"]])
  pattern <- paste0(log_field_at(field), "([^']*)'")
  found <- regmatches(details, regexec(pattern, details, perl = TRUE))
  vapply(found, function(hit) {
    if (length(hit) < 2L) "" else trimws(hit[[2L]])
  }, character(1))
}


#' The version a row's last execution carried out, rebuilt from the log
#'
#' Every intent field as the round read it when it last carried the row out,
#' accepted only when its seal, `request_seal()`, is the one the channel wrote
#' at that execution, `log_executions()`. The seal proves the reading: a
#' version rebuilt wrong does not give the channel's seal, and the answer is
#' then `NULL`, never a value that may be wrong.
#'
#' **How it is rebuilt**, decided on 2026-11-12. The round reads the
#' register, then the identity door writes the username it resolved, then
#' the round carries the row out and writes the seal, which covers the row as
#' read with the resolved name in place of the one read. In the log, between
#' the execution before (or the creation) and the newest one, stand the
#' writes the round read and, above them, those made while it ran, by
#' anybody. So the version carried out is the state of the log at a **cut**
#' below the seal:
#'
#' - each intent field holds the newest write at the cut or below it, in the
#'   row's current life, `log_of_record()`, by anybody, the channel included;
#'   a field never written is `""`; `record_id` is the record;
#' - `username` holds instead the channel's write between the cut and the
#'   seal, when there is one: the identity door of the round that carried the
#'   row out, written after the reading;
#' - the cuts are tried from the highest (right below the seal, no write
#'   left out) to the lowest (right above the execution before), and the
#'   first whose seal is the channel's is the answer. Two cuts that both give
#'   the channel's seal give the same values, so which one is taken does not
#'   matter.
#'
#' A write made before the reading is carried out whoever made it, with or
#' without an approval; one made after it is not, whoever made it: the
#' owner's own write while the round ran, the person written while it ran, a
#' revocation written while it ran. Who approved what is not needed.
#'
#' The values are read with `log_written_value()`, whole up to the apostrophe
#' that closes them, and brought to the form of the register by
#' `log_value_as_register()`. A value the log holds in another form makes no
#' cut give the seal, and the answer is `NULL`: the row is not verified, and
#' no value is guessed. Measured on 2026-11-12 on the live register (M1 and
#' M1b): the reconstruction gives the channel's seal on every row whose seal
#' did not move, once the field names inside *Read back as* are no longer
#' read as writes (`log_field_at()`); non-ASCII letters, capitals in an
#' address, spaces at the edges of the register's values and fields never
#' written among them. Not measured yet: apostrophes, `& < >` and quotes,
#' dates written by the form, a `project_id` with a leading zero, values
#' longer than 100 characters, emptied fields.
#'
#' No intent field is a checkbox. One that were would be logged as
#' `field(code) = checked`, and this function would have to learn it first.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured: then every write of
#'   the seal counts as an execution, as for `log_executions()`.
#'
#' @return `NULL` when the row was never carried out in its current life,
#'   the channel is not known, `log_channel_unknown()`, or no cut gives the
#'   channel's seal. Otherwise a list: `row`, a data frame of one row holding
#'   `record_id` and every intent field as carried out; `seal`, the seal it
#'   gives; `at`, the position of the execution in `log_of_record()`; `cut`,
#'   the position of the cut, the newest event the version holds.
#'
#' @keywords internal
log_executed_row <- function(events, record, channel_account = NULL) {
  stopifnot(is.data.frame(events), channel_account_valid(channel_account))

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(NULL)
  }
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) == 0L) {
    return(NULL)
  }
  top <- executed[[1L]]
  seal <- log_value(mine[top, , drop = FALSE], "applied_seal")
  if (!nzchar(seal)) {
    return(NULL)
  }

  # Newest first: the stretch is what stands below the newest execution and
  # above the one before it, or the whole life when there is none.
  bottom <- if (length(executed) > 1L) executed[[2L]] else nrow(mine) + 1L
  rows <- seq_len(nrow(mine))
  authors <- trimws(as.character(mine[["username"]]))
  fields <- setdiff(register_intent_fields(), "record_id")
  wrote <- lapply(stats::setNames(nm = fields), function(field) {
    log_wrote(mine, field)
  })
  value <- lapply(stats::setNames(nm = fields), function(field) {
    log_written_value(mine, field)
  })
  door <- wrote[["username"]] & authors %in% channel

  for (cut in seq.int(top + 1L, bottom)) {
    version <- list(record_id = as.character(record))
    for (field in fields) {
      at <- which(wrote[[field]] & rows >= cut)
      if (identical(field, "username")) {
        resolved <- which(door & rows > top & rows < cut)
        if (length(resolved) > 0L) {
          at <- resolved
        }
      }
      version[[field]] <- if (length(at) == 0L) {
        ""
      } else {
        value[[field]][[at[[1L]]]]
      }
    }
    # A write whose value does not read leaves this cut unknown; a lower one
    # may stand below it.
    if (anyNA(unlist(version))) {
      next
    }
    version <- as.data.frame(version, stringsAsFactors = FALSE)
    if (identical(request_seal(version), seal)) {
      return(list(row = version, seal = seal, at = top, cut = cut))
    }
  }
  NULL
}


#' The usernames the channel carried out on a row while it was active
#'
#' For each of the channel's executions in the row's current life,
#' `log_executions()`, the version that execution sealed, rebuilt from the
#' log below it and verified by its seal, `log_executed_row()`; of those, the
#' usernames of the versions whose `request_status` is not `revoked`. They
#' are the names the channel gave an access to on this row: an execution of
#' such a version brought its pair onto the instance. Not `revoked` rather
#' than `active`, as `register_to_desired()` reads the field: a row imported
#' without the state, which the form requires and the API does not, is
#' served as active and sealed with the state empty (U8e of the review,
#' 2026-11-12).
#'
#' What `revocation_exits()` asks, decided on 2026-11-12 after the review of
#' unit G (RC1): the channel also seals a request withdrawn before its person
#' was created, without asking any instance, and under the name the round
#' would have created, a collision's proposal among them. That seal covers a
#' name nobody was ever given, which may later be another person's; the row
#' never granted it, and must not take it away. The guard of item 7,
#' `seal_holds_but_revocation()`, asks the same question of the seal alone;
#' here the name is asked too, so a revocation carried out together with
#' another change (the role, say), whose revoked version was never sealed
#' active, still finds the name it was given at an earlier execution.
#'
#' A version the log does not verify names nobody: the answer can only be
#' shorter, the direction that revokes less.
#'
#' @param events The owners' log, `logtype = "record"`.
#' @param record The record id.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more. Not `NULL`: without them any account's seal would count.
#'
#' @return A character vector of usernames as carried out, each once (folded
#'   as addresses are); empty when the channel never carried the row out
#'   active, or the log does not say.
#'
#' @keywords internal
log_granted_names <- function(events, record, channel_account) {
  stopifnot(
    is.data.frame(events), !is.null(channel_account),
    channel_account_valid(channel_account)
  )

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  executed <- log_executions(mine, channel, channel_account)
  names <- vapply(executed, function(at) {
    version <- log_executed_row(
      mine[seq.int(at, nrow(mine)), , drop = FALSE], record, channel_account
    )
    if (is.null(version) ||
          identical(version[["row"]][["request_status"]], "revoked")) {
      return(NA_character_)
    }
    version[["row"]][["username"]]
  }, character(1))
  names <- identity_normalize(names[!is.na(names) & nzchar(names)])
  unique(names[!is.na(names)])
}


#' The pair a row's last execution carried out, read as the 0.25.0 read it
#'
#' The value each of `fields` had in the version the round last carried
#' out: the newest write of the field below the round's newest execution,
#' `log_executions()`, in the row's current life, by anybody, the channel
#' included. The creation carries the fields a referent filled in, `server
#' = 'edc10'`, and the identity door the username the round resolved, which
#' it writes before the seal in the same pass. A write below the seal that
#' the execution did not cover, `log_uncovered_writes()`, is passed over:
#' made while the round ran, it holds a value the round had not read, and
#' the one below it is what was carried out.
#'
#' Not verified by the seal, and wrong in three cases the reconstruction
#' gets right (review of the 0.24.0): a change carried out with no approval
#' above it (A4), the owner's own write while the round ran (B), the person
#' written while it ran (B2). Kept for the rows whose reconstruction is not
#' verified, and for the rule of the pair only (decided on 2026-11-12).
#'
#' The value is read whole, up to the apostrophe that closes it, the one
#' followed by the next field or by the end of `details`: a UPN can hold an
#' apostrophe, and cut at the first one `luca.d'amico` would read `luca.d`.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers, for
#'   `log_uncovered_writes()`.
#' @param fields The fields to read.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#'
#' @return A character vector named by `fields`, `NA` where the log does not
#'   say: the row was never carried out in its current life, the log holds no
#'   write of the field below the seal, the stretch below the seal cannot be
#'   read, or the channel is not known.
#'
#' @keywords internal
log_executed_unverified <- function(events, record, creator,
                                    fields = c(
                                      "server", "project_id", "username"
                                    ),
                                    approvers = character(),
                                    channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.character(creator), length(creator) == 1L,
    is.character(fields), is.character(approvers)
  )

  unknown <- stats::setNames(rep(NA_character_, length(fields)), fields)
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(unknown)
  }
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) == 0L) {
    return(unknown)
  }
  open <- log_uncovered_writes(
    events, record, creator, register_intent_fields(), approvers,
    channel_account
  )
  if (anyNA(open)) {
    return(unknown)
  }

  rows <- seq_len(nrow(mine))
  vapply(fields, function(field) {
    done <- which(
      log_wrote(mine, field) & rows > executed[[1L]] & !rows %in% open
    )
    if (length(done) == 0L) {
      return(NA_character_)
    }
    log_written_value(mine[done[[1L]], , drop = FALSE], field)
  }, character(1))
}


#' The value each event wrote into one field, read whole
#'
#' Up to the apostrophe that closes the value, the one followed by the next
#' field or by the end of `details`: a UPN can hold an apostrophe, and cut at
#' the first one `luca.d'amico` would read `luca.d`. For every intent field;
#' a value ends early only where somebody typed `', name = '` inside it. The
#' one reader of a whole value: `log_executed_row()` rebuilds the version
#' carried out with it, and the monthly report reads the name each execution
#' carried out (`report_person_since()`), so that the values the two compare
#' are read the same way, and brought to the register's form in the same
#' place, `log_value_as_register()`.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param field One field name.
#'
#' @return A character vector, one value per event, `NA` where the event did
#'   not write the field or the value does not read.
#'
#' @keywords internal
log_written_value <- function(events, field) {
  stopifnot(is.character(field), length(field) == 1L)

  details <- as.character(events[["details"]])
  details[is.na(details)] <- ""
  pattern <- paste0(
    log_field_at(field),
    "(.*?)'(?=\\s*,\\s*[A-Za-z0-9_]+\\s*=\\s*'|\\s*$)"
  )
  read <- vapply(details, function(said) {
    hit <- regmatches(said, regexec(pattern, said, perl = TRUE))[[1L]]
    if (length(hit) < 2L) NA_character_ else trimws(hit[[2L]])
  }, character(1), USE.NAMES = FALSE)
  log_value_as_register(read, field)
}


#' A value of the log in the form the register gives it
#'
#' The one place where a value read from `details` would be brought to the
#' form the API gives for the same field, before anything compares the two:
#' the seal of a version rebuilt from the log, `log_executed_row()`, and the
#' names the report dates, `report_person_since()`, both read through
#' `log_written_value()`, which calls this.
#'
#' Today it changes nothing, decided on 2026-11-12: M1 found no difference
#' on the live register between the values the log carries and those of the
#' register (non-ASCII letters, capitals, spaces at the edges, fields never
#' written), and the forms it did not cover (apostrophes, `& < >`, quotes,
#' dates written by the form, emptied fields, a `project_id` with a leading
#' zero) are to be measured on the test instance (M2). A difference found
#' there, systematic and reversible (an HTML entity, the order of a date), is
#' undone here, by field. A wrong undoing cannot pass for a right one: the
#' rebuilt version would no longer give the channel's seal, and the row would
#' read as not verified.
#'
#' @param value Values as `details` carries them, `NA` where none was read.
#' @param field The field they were written into.
#'
#' @return `value`, in the register's form.
#'
#' @keywords internal
log_value_as_register <- function(value, field) {
  stopifnot(is.character(value), is.character(field), length(field) == 1L)
  value
}


#' Whether a row the round carried out now asks for another pair
#'
#' Decided on 2026-11-09: **a row the channel has sealed does not change its
#' pair**, the instance, the project and the person it was carried out for.
#' Carried out on the new pair, it would leave the old one on the instance
#' with no row to govern it, since the round revokes only what a row asks to
#' revoke; a revoked row moved to another pair would take away an access it
#' never governed. Whoever wrote the change, the owner included, and with an
#' approval or not: the row stops before the plan, nothing is written on the
#' instance, nobody is created, and the row keeps its seal and its owner.
#'
#' Two codes, for the two causes, so that whoever reads the message knows at
#' once what to do:
#'
#' - `DATO_COPPIA_CAMBIATA`, the referent's: `server` or `project_id` differ
#'   from the values carried out, or somebody wrote the person (first name,
#'   last name, contact address) and the round would now serve somebody
#'   else, another account or a person to create. Setting the fields back to
#'   the values carried out brings the row back as it was; another person or
#'   another project is a new request, and this one is revoked, its fields
#'   back first;
#' - `TRASPORTO_IDENTITA_CAMBIATA`, for IT, decided on 2026-11-09 as well: the
#'   round would serve another account or create one while nobody wrote the
#'   person in the row, so the account changed on Entra (renamed, on a row
#'   with no identifier; deleted; its name corrected). Nothing in the row
#'   explains it, and the referent has nothing to undo.
#'
#' The pair comes first: it is a change the referent made and can undo, and
#' the account is looked at once it is back.
#'
#' **The account carried out is the identifier on Entra too**, decided on
#' 2026-11-12 (item 11 of the 0.27.0). Two codes more, for IT, read from
#' `applied_entra_id` and handed in as `account` (`entra_account_change()`,
#' `entra_fill()`), after `DATO_COPPIA_CAMBIATA` and before
#' `TRASPORTO_IDENTITA_CAMBIATA`, with `changed = "account"`:
#'
#' - `TRASPORTO_NOME_RIASSEGNATO`: the username carried out names now
#'   another account, deleted and given again, or made again by hand under
#'   the same name. The resolution may see nothing, since the name and the
#'   contact are the same;
#' - `TRASPORTO_ACCOUNT_RINOMINATO`: nobody carries the username carried out,
#'   and the account carried out is on Entra under another one.
#'
#' One more for IT since the 0.31.0 (C2 of the review of the 0.30.2,
#' decided on 2026-12-11), handed in the same way:
#'
#' - `TRASPORTO_ACCOUNT_DIVERSO`: on a closed row left revoked, with the
#'   person rewritten, the person written resolves to the name granted, held
#'   now by an account with another identifier. Revoked, the row would take
#'   that account's name off the project, also an access of its own; the
#'   caller says it (`closed_account_change()`).
#'
#' The identifier only adds stops: one that matches lets nothing through
#' that the rest of this function stops.
#'
#' Who the round would serve is the resolution's to say. A verdict that
#' names nobody, `ambiguous` or a collision nobody answered, is left to the
#' code of the identity, which concedes nothing either; a person to create is
#' somebody else on a row carried out, whatever name the round would give
#' them. A username carried out the log does not say decides nothing, except
#' against a creation, and nor does an empty one: a revocation closed before
#' anybody was resolved was carried out for nobody.
#'
#' **A revoked row whose person the tenant no longer holds is no change**,
#' decided on 2026-11-10, when nobody wrote the person in it: there is nobody
#' to take the access from and nobody to create, and the round closes the row
#' before any instance is asked, as it did before the rule. Stopped for IT,
#' the rows long closed that way would bring an outcome and a copy each on
#' the first round. A revoked row that resolves to another account that
#' exists still stops here: revoking that account would take away an access
#' the row never gave. Since 2026-11-12 the round does not ask this function
#' about a revoked row whose version carried out is certain and whose
#' instance and project did not move, `revocation_exits()`: it revokes the
#' username carried out instead.
#'
#' @param executed The `server`, `project_id` and `username` carried out:
#'   the row as read when its seal did not move, otherwise what
#'   `log_executed_row()` or `log_executed_unverified()` answered.
#' @param current The row as the register holds it, a list or a one-row data
#'   frame with `server` and `project_id`.
#' @param target The username the round would now serve, `""` when the
#'   resolution names nobody or would create somebody.
#' @param creating Whether the round would create a person for the row.
#' @param rewritten Whether a write of the person fields by somebody other
#'   than the channel stands in the row since its last execution; `NA` when
#'   the log does not say who wrote it, which counts as a write.
#' @param revoked Whether the row asks for `revoked`.
#' @param account What the identifier on Entra says, `""` when it says
#'   nothing: `TRASPORTO_NOME_RIASSEGNATO` or `TRASPORTO_ACCOUNT_RINOMINATO`;
#'   `TRASPORTO_IDENTITA_CAMBIATA` for a row closed on a person gone from
#'   Entra and set back to active, whose account the round cannot judge
#'   (item 14 of the limits, 0.29.0); `TRASPORTO_ACCOUNT_DIVERSO` for a
#'   closed row left revoked whose person written resolves to another
#'   account (0.31.0).
#'
#' @return A list with `code`, one of the five codes or `""`, and `changed`,
#'   which of `"server"`, `"project_id"` and `"person"` moved, or `"account"`
#'   for the other four.
#'
#' @keywords internal
pair_change <- function(executed, current, target, creating, rewritten,
                        revoked = FALSE, account = "") {
  stopifnot(
    is.character(executed),
    all(c("server", "project_id", "username") %in% names(executed)),
    is.character(target), length(target) == 1L,
    is.logical(creating), length(creating) == 1L, !is.na(creating),
    is.logical(rewritten), length(rewritten) == 1L,
    is.logical(revoked), length(revoked) == 1L, !is.na(revoked),
    is.character(account), length(account) == 1L,
    account %in% c(
      "", "TRASPORTO_NOME_RIASSEGNATO", "TRASPORTO_ACCOUNT_RINOMINATO",
      "TRASPORTO_IDENTITA_CAMBIATA", "TRASPORTO_ACCOUNT_DIVERSO"
    )
  )

  now <- function(field) {
    value <- trimws(as.character(current[[field]] %||% ""))
    if (length(value) != 1L || is.na(value)) "" else value
  }
  changed <- character()
  if (!is.na(executed[["server"]]) && now("server") != executed[["server"]]) {
    changed <- c(changed, "server")
  }
  if (!is.na(executed[["project_id"]]) &&
        !same_project(now("project_id"), executed[["project_id"]])) {
    changed <- c(changed, "project_id")
  }

  # A revocation on a person the tenant no longer holds creates nobody: it
  # closes, unless somebody wrote that person.
  closing <- creating && revoked && isFALSE(rewritten)
  person <- (creating && !closing) || (
    !is.na(target) && nzchar(target) && !is.na(executed[["username"]]) &&
      nzchar(executed[["username"]]) &&
      identity_normalize(target) != identity_normalize(executed[["username"]])
  )
  if (person && !isFALSE(rewritten)) {
    changed <- c(changed, "person")
  }

  if (length(changed) > 0L) {
    return(list(code = "DATO_COPPIA_CAMBIATA", changed = changed))
  }
  if (nzchar(account)) {
    return(list(code = account, changed = "account"))
  }
  if (person) {
    return(list(code = "TRASPORTO_IDENTITA_CAMBIATA", changed = "account"))
  }
  list(code = "", changed = character())
}


#' Whether the Entra account a row was carried out for moved
#'
#' Item 11 of the 0.27.0 (decided on 2026-11-12). The username a row was
#' carried out for is compared with the account whose identifier the
#' channel wrote at the first execution, `applied_entra_id`, against the
#' sweep whole, guests included: a username is unique in the tenant, not
#' among its members.
#'
#' - The username carried out is another account's, one with another
#'   identifier: `TRASPORTO_NOME_RIASSEGNATO`, unless the row is revoked. A
#'   revoked row governs its pair, and taking away is the direction that
#'   does not grant.
#' - Nobody carries the username carried out, and the account of the
#'   identifier is in the sweep under another username:
#'   `TRASPORTO_ACCOUNT_RINOMINATO`, with that username.
#' - Nobody carries it and the identifier is not in the sweep, the account
#'   deleted and its name not given again: nothing, `pair_change()` decides
#'   as before.
#' - The username carried out is the account of the identifier: nothing.
#' - Two accounts with the same username, or with the same identifier, a
#'   sweep this package does not understand: nothing.
#'
#' Pure: the caller asks only on a row whose version carried out is certain,
#' with an identifier believed, and that does not leave by `revocation_exits()`.
#'
#' @param executed_username The username the row was carried out for.
#' @param believed_id The identifier believed, never empty.
#' @param directory The sweep, as `directory_users()` returns it.
#' @param revoked Whether the row asks for `revoked`.
#' @param folds The sweep folded, `directory_folds()`, made from
#'   `directory`; by default folded here.
#'
#' @return A list with `code`, one of the two codes or `""`, and `upn`, the
#'   username the account of the identifier carries now when it was renamed,
#'   `""` otherwise.
#'
#' @keywords internal
entra_account_change <- function(executed_username, believed_id, directory,
                                 revoked = FALSE,
                                 folds = directory_folds(directory)) {
  stopifnot(
    is.character(executed_username), length(executed_username) == 1L,
    is.character(believed_id), length(believed_id) == 1L,
    !is.na(believed_id), nzchar(trimws(believed_id)),
    is.data.frame(directory),
    is.logical(revoked), length(revoked) == 1L, !is.na(revoked)
  )

  nothing <- list(code = "", upn = "")
  name <- identity_normalize(executed_username)
  if (is.na(name) || !nzchar(name)) {
    return(nothing)
  }
  stopifnot(
    "entra_account_change(): folds made from another directory" =
      identical(folds[["directory"]], directory)
  )
  upns <- folds[["upns"]]
  ids <- folds[["ids"]]
  id <- identity_normalize(believed_id)

  holders <- which(!is.na(upns) & upns == name)
  if (length(holders) > 1L) {
    return(nothing)
  }
  if (length(holders) == 1L) {
    if (!is.na(ids[[holders]]) && ids[[holders]] == id) {
      return(nothing)
    }
    if (revoked) {
      return(nothing)
    }
    return(list(code = "TRASPORTO_NOME_RIASSEGNATO", upn = ""))
  }

  same <- which(!is.na(ids) & ids == id)
  if (length(same) != 1L) {
    return(nothing)
  }
  now <- trimws(as.character(directory[["userPrincipalName"]][[same]]))
  if (is.na(now) || !nzchar(now)) {
    return(nothing)
  }
  list(code = "TRASPORTO_ACCOUNT_RINOMINATO", upn = now)
}


#' Whether the person written on a closed row resolves to another account
#'
#' C2 of the review of the 0.30.2, decided on 2026-12-11 for the 0.31.0. A
#' closed row, revoked when its person was gone from Entra and sealed under
#' the empty name, left revoked with the person rewritten: the rule of the
#' pair reads the name the channel granted on it, and a person written that
#' resolves to another name stops on `DATO_COPPIA_CAMBIATA`. A person written
#' that resolves to the same name passed, also when the name is held now by
#' another account: the contact of a namesake who holds the name, written by
#' the referent or by an import, and the revocation took that name off the
#' project, also an access the namesake held there by a request of his own.
#'
#' The name the round would revoke is compared with the identifier the
#' channel wrote at the first execution, `applied_entra_id`, against the
#' sweep: held by one account with another identifier,
#' `TRASPORTO_ACCOUNT_DIVERSO`, for IT, and the row does not revoke. Held by
#' the account of the identifier, a correction of the same person, nothing:
#' the revocation goes on as before. Nobody holding it, two accounts holding
#' it, an account with no identifier: nothing, as in
#' `entra_account_change()`.
#'
#' Pure: the caller asks only on a closed row left revoked, with the person
#' rewritten, a name granted on it, a resolution that names an account and
#' an identifier believed.
#'
#' @param resolved_username The username the resolution names now.
#' @param believed_id The identifier believed, never empty.
#' @param directory The sweep, as `directory_users()` returns it.
#' @param folds The sweep folded, `directory_folds()`, made from
#'   `directory`; by default folded here.
#'
#' @return `TRASPORTO_ACCOUNT_DIVERSO` or `""`.
#'
#' @keywords internal
closed_account_change <- function(resolved_username, believed_id, directory,
                                  folds = directory_folds(directory)) {
  stopifnot(
    is.character(resolved_username), length(resolved_username) == 1L,
    is.character(believed_id), length(believed_id) == 1L,
    !is.na(believed_id), nzchar(trimws(believed_id)),
    is.data.frame(directory)
  )

  name <- identity_normalize(resolved_username)
  if (is.na(name) || !nzchar(name)) {
    return("")
  }
  stopifnot(
    "closed_account_change(): folds made from another directory" =
      identical(folds[["directory"]], directory)
  )
  upns <- folds[["upns"]]
  ids <- folds[["ids"]]
  holders <- which(!is.na(upns) & upns == name)
  if (length(holders) != 1L || is.na(ids[[holders]]) ||
        !nzchar(ids[[holders]])) {
    return("")
  }
  if (ids[[holders]] == identity_normalize(believed_id)) {
    return("")
  }
  "TRASPORTO_ACCOUNT_DIVERSO"
}


#' The Entra account of a row carried out before the identifier existed
#'
#' Item 11 of the 0.27.0 (decided on 2026-11-12): the rows the channel
#' carried out before `applied_entra_id` existed have none, and get it from
#' the sweep, with a guard. The account that carries the username carried
#' out now is the one served only if it was born before the row was first
#' carried out under that name: `since` is the first seal of the newest run
#' of executions of that name, `report_person_since()`, in Rome's civil time
#' and to the minute as the log stamps it. The reference is the first seal
#' of the run and not the last: with the last, a name given again and then
#' an execution for a change of role would pass. The run goes across a
#' closure on a person gone from Entra (`across_closures`, item 14 of the
#' limits, 0.29.0): a row set back to active after it, or granted again
#' after it by an earlier version, is dated from the first execution of the
#' name, not from the reopening.
#'
#' - Born before the end of that minute, `createdDateTime` read in UTC
#'   (`report_graph_time()`): the identifier is written, with no message.
#' - Born after: on a row not revoked `TRASPORTO_NOME_RIASSEGNATO` and no
#'   identifier; on a revoked row neither.
#' - Nobody carrying the name, or no name: nothing to say.
#' - Two accounts carrying the name, no `since` or one that does not read, a
#'   date of creation that does not read, an identifier the door would
#'   refuse: the guard cannot decide, `undecided`.
#'
#' The last two write nothing and stop nothing, and the next round tries
#' again. The caller tells them apart on a row closed on a person gone from
#' Entra and set back to active, which stops for IT when the guard cannot
#' decide (item 14 of the limits, 0.29.0); on every other row both are
#' nothing.
#'
#' An account born in the same minute as the first seal passes: the log has
#' minutes and Graph seconds, and a creation precedes the first execution by
#' a round. An older account renamed onto the name freed by a deleted one
#' passes too, the one case the guard does not see.
#'
#' @param executed_username The username the row was carried out for.
#' @param directory The sweep, as `directory_users()` returns it.
#' @param since `"%Y-%m-%d %H:%M"` in Rome, as `report_person_since()`
#'   answers; `character()` or `NA` when the log does not say.
#' @param revoked Whether the row asks for `revoked`.
#' @param folds The sweep folded, `directory_folds()`, made from
#'   `directory`; by default folded here.
#'
#' @return A list with `id`, the identifier to write or `""`, `code`,
#'   `TRASPORTO_NOME_RIASSEGNATO` or `""`, and `undecided`, `TRUE` when the
#'   guard cannot decide.
#'
#' @keywords internal
entra_fill <- function(executed_username, directory, since,
                       revoked = FALSE,
                       folds = directory_folds(directory)) {
  stopifnot(
    is.character(executed_username), length(executed_username) == 1L,
    is.data.frame(directory),
    is.character(since) || (length(since) == 1L && is.na(since)),
    length(since) <= 1L,
    is.logical(revoked), length(revoked) == 1L, !is.na(revoked)
  )

  nothing <- list(id = "", code = "", undecided = FALSE)
  undecided <- list(id = "", code = "", undecided = TRUE)
  name <- identity_normalize(executed_username)
  if (is.na(name) || !nzchar(name)) {
    return(nothing)
  }
  stopifnot(
    "entra_fill(): folds made from another directory" =
      identical(folds[["directory"]], directory)
  )
  upns <- folds[["upns"]]
  holders <- which(!is.na(upns) & upns == name)
  if (length(holders) == 0L) {
    return(nothing)
  }
  if (length(holders) > 1L) {
    return(undecided)
  }

  if (length(since) != 1L || is.na(since) ||
        !grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$", since)) {
    return(undecided)
  }
  limit <- as.POSIXct(since, format = "%Y-%m-%d %H:%M", tz = "Europe/Rome")
  if (is.na(limit)) {
    return(undecided)
  }
  limit <- limit + 60

  id <- trimws(as.character(directory[["id"]][[holders]]))
  born <- report_graph_time(directory[["createdDateTime"]][[holders]])
  # An identifier the door would refuse (`entra_id_payload()`) is no
  # identifier, as at the first execution: Graph gives GUIDs.
  if (is.na(id) || !nzchar(id) || grepl("'", id, fixed = TRUE) ||
        is.na(born)) {
    return(undecided)
  }
  # Compared as instants: the two clocks are Rome's and UTC.
  if (as.numeric(born) < as.numeric(limit)) {
    return(list(id = id, code = "", undecided = FALSE))
  }
  if (revoked) {
    return(nothing)
  }
  list(id = "", code = "TRASPORTO_NOME_RIASSEGNATO", undecided = FALSE)
}


#' Whether two project ids name the same project
#'
#' A project is a number, and `09003` is the project `9003`. Anything that is
#' not all digits is compared as it is.
#'
#' @param a,b Two project ids, one string each.
#'
#' @return `TRUE` or `FALSE`.
#'
#' @keywords internal
same_project <- function(a, b) {
  if (grepl("^[0-9]+$", a) && grepl("^[0-9]+$", b)) {
    as.numeric(a) == as.numeric(b)
  } else {
    identical(a, b)
  }
}


#' Whether a revoked row takes the access away from the name carried out
#'
#' Decided on 2026-11-12 (item 12, widened): a revoked row the channel
#' carried out revokes the username carried out on the pair carried out,
#' whatever the resolution says now, when the version carried out is
#' **certain** and the row still names the instance and the project carried
#' out. The account renamed on Entra stays the way it is (option (a) of the
#' 2026-11-10): the owner revokes the old row, which takes the old login off
#' the project, and files a new one, which finds the new name; IT does not
#' touch the instance. Widened to every verdict that names nobody, because a
#' renamed account with an internal contact does not reach
#' `TRASPORTO_IDENTITA_CAMBIATA`: its contact is the old UPN, which the tenant
#' no longer holds, and the resolution stops on
#' `DATO_RECAPITO_INTERNO_INESISTENTE`. The same for `ambiguous` and for a
#' collision nobody answered.
#'
#' Certain means the seal of the channel did not move and the register as
#' read is the version carried out, or `log_executed_row()` rebuilt it and
#' the seal verified it. On a version the log does not verify the row stays
#' where the rule of the pair puts it, as before.
#'
#' Outside, decided on 2026-11-12:
#'
#' - an instance or a project moved: the gate would judge the rights on the
#'   wrong project, and the row stays on `DATO_COPPIA_CAMBIATA` until the
#'   referent brings them back;
#' - a person the tenant no longer holds, a row to create: its revocation
#'   closes before any instance is asked (`pair_change()`), and the old login
#'   stays for IT to take off by hand, as before;
#' - a row carried out for nobody, closed before anybody was resolved;
#' - a name the channel never carried out on the row while it was active,
#'   `log_granted_names()`: a request withdrawn before its person was
#'   created is sealed under the name the round would have created, a
#'   collision's proposal among them, and that name may be somebody else's
#'   later (RC1 of the review of unit G, 2026-11-12).
#'
#' @param executed The `server`, `project_id` and `username` carried out, as
#'   for `pair_change()`, or `NULL` when the row was never carried out.
#' @param current The row as the register holds it, a list or a one-row data
#'   frame with `server`, `project_id` and `request_status`.
#' @param certain Whether `executed` is the version carried out for certain.
#' @param creating Whether the round would create a person for the row.
#' @param granted The usernames the channel carried out on the row while it
#'   was active, `log_granted_names()`.
#'
#' @return `TRUE` when the row revokes the username carried out.
#'
#' @keywords internal
revocation_exits <- function(executed, current, certain, creating,
                             granted = character()) {
  pair <- c("server", "project_id", "username")
  stopifnot(
    is.null(executed) ||
      (is.character(executed) && all(pair %in% names(executed))),
    is.logical(certain), length(certain) == 1L, !is.na(certain),
    is.logical(creating), length(creating) == 1L, !is.na(creating),
    is.character(granted)
  )

  now <- function(field) {
    value <- trimws(as.character(current[[field]] %||% ""))
    if (length(value) != 1L || is.na(value)) "" else value
  }
  if (!identical(now("request_status"), "revoked") || !certain || creating ||
        is.null(executed) || anyNA(executed)) {
    return(FALSE)
  }

  nzchar(executed[["username"]]) &&
    identity_normalize(executed[["username"]]) %in% granted &&
    identical(now("server"), executed[["server"]]) &&
    same_project(now("project_id"), executed[["project_id"]])
}


#' Whether each of these authors may approve a row
#'
#' Whoever owns the row, `log_owner()`, or one of the IT accounts. The owner
#' is compared as REDCap logs it, which is the same source on both sides. The
#' IT list is typed by hand on the machine, so it is compared without regard
#' to case: a capital letter must not void an approval by IT in silence. A
#' blank name approves nothing, whatever the list holds.
#'
#' @param authors Usernames, as the log carries them.
#' @param owner Who owns the row, as `log_owner()` answers.
#' @param approvers The IT accounts whose approval counts on any row.
#'
#' @return A logical vector, one answer per author.
#'
#' @keywords internal
log_approver <- function(authors, owner, approvers = character()) {
  authors <- trimws(as.character(authors))
  it <- tolower(setdiff(trimws(approvers), ""))
  nzchar(authors) &
    (authors == trimws(owner) | tolower(authors) %in% it)
}


#' Who changed a row before its last execution without the owner's leave
#'
#' `log_change_authors()` drops what stands below the round's newest seal as
#' already carried out. That holds for what the round **read**, and the seal is
#' written last: an edit somebody makes while the round sweeps the tenant and
#' talks to the instances lands below the seal in the log and was never
#' applied. Dropped with the rest, it would pass for the owner's as soon as
#' the owner edits the row again.
#'
#' So the stretch between the newest seal and the one before it, both the
#' round's executions as `log_executions()` reads them (or the start of the
#' row's log, its creation when the log holds it), is read again, for
#' changes by anybody other than whoever owned the row in that stretch.
#' The round applies such a change only once the owner has approved it, so
#' one that the round did carry out has the owner's approval above it in
#' that stretch, carrying the very seal the execution wrote. A change with no
#' such approval above it is one the execution did not cover, and it is still
#' part of the change the round is being asked to carry out.
#'
#' **The stretch is read with the owner of then**, decided on 2026-10-17: the
#' newest write of `owned_by` by the channel below the seal that opens the
#' stretch, `log_owner()`, or the creator when there is none or only one seal.
#' The round that writes a seal writes `owned_by` below it, so the passage it
#' decided belongs to the stretch after it. Read with today's owner instead,
#' the approval of the one before would be a stranger's after a passage, and
#' the row would be held again with no new change in it.
#'
#' One write is judged with today's owner as well: one that stands above the
#' newest approval that covers, written while the round that passes the row
#' ran, after the approval and before the seal. The outgoing owner who writes
#' there is not the new owner, and nobody else would name the change, since
#' `log_change_authors()` reads only what stands above the seal. So a write
#' above that approval counts when its author is not the owner of then or not
#' the owner of today, `log_owner()` on the whole log.
#'
#' **Only the writes still in the row count**, as above the last execution
#' (decided on 2026-10-17): a write counts for each field it wrote that no
#' account but the channel's has written since, in the row's current life.
#' Read whole, an uncovered write by somebody without the rights held the row
#' for good: the owner who writes the field again brings the row back to the
#' seal, no round seals it anew, the stretch never moves, and the gate would
#' ask that somebody's rights at every later change of the owner's, a
#' revocation included. The value such a write left below the seal is not the
#' value carried out, `log_change_authors()`, so whoever writes it again
#' above the seal is the author of that change.
#'
#' One stretch is enough. An uncovered change makes the next round hold the
#' row, and a held row writes no seal: the stretch does not move until the
#' owner approves, and that approval covers the version holding the change.
#' Writing the field again does not move it: it takes the change out of the
#' row, and a row back at the seal is not sealed anew.
#'
#' Two kinds of leave besides the owner's, both from 2026-10-15. An approval
#' by one of the IT accounts covers as the owner's does, since it is what
#' carried the change out. And a revocation alone, `request_status =
#' 'revoked'` and no other intent field, is never uncovered: it grants
#' nothing, so whether or not the execution above it carried it out, nothing
#' in it can reach anybody through the owner's next edit. Counted, it would
#' make the owner approve the reactivation of their own request after a
#' manager's free revocation.
#'
#' Unknown, `NA_character_`, when the owner of the stretch is not known, when
#' the channel is not known, `log_channel_unknown()`, or when an uncovered
#' change still in the row has a blank author: the caller holds the row on
#' all three. With the channel's account configured, another account's write
#' of a field of the channel is ignored, and its write of an intent field is
#' a change like any other.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers; the owners
#'   are read from the log with it.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()` and `log_owner()`.
#'
#' @return A character vector of usernames, newest first and each once;
#'   `character()` when the stretch holds no uncovered change or the log holds
#'   no seal at all; `NA_character_` when the log cannot say.
#'
#' @keywords internal
log_uncovered_authors <- function(events, record, creator,
                                  fields = register_intent_fields(),
                                  approvers = character(),
                                  channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.character(creator), length(creator) == 1L,
    is.character(fields), is.character(approvers)
  )

  open <- log_uncovered_writes(
    events, record, creator, fields, approvers, channel_account
  )
  if (anyNA(open)) {
    return(NA_character_)
  }

  # Only the writes still in the row count, as above the last execution: for
  # each field it wrote, a write counts while no account but the channel's
  # has written that field since, in the row's current life.
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  authors <- trimws(as.character(mine[["username"]]))
  authors[is.na(authors)] <- ""
  hand <- !authors %in% channel
  kept <- vapply(open, function(k) {
    newer <- seq_len(k - 1L)
    any(vapply(fields, function(field) {
      wrote <- log_wrote(mine, field)
      wrote[[k]] && !any(wrote[newer] & hand[newer])
    }, logical(1)))
  }, logical(1))
  open <- open[kept]
  if (any(!nzchar(authors[open]))) {
    return(NA_character_)
  }

  unique(authors[open])
}


#' The writes below a row's newest execution that no approval covered
#'
#' The stretch `log_uncovered_authors()` reads, between the round's newest
#' execution and the one before it (or the start of the row's current life),
#' and in it the writes of an intent field by anybody other than whoever
#' owned the row in that stretch, or, above the newest approval that covers,
#' by the owner of then who is not the owner of today; a revocation alone is
#' never one of them. Each write is answered whole, whether or not somebody
#' wrote its fields again since: `log_uncovered_authors()` keeps the ones
#' still in the row, and `log_change_authors()` reads as unknown a value
#' carried out that one of them wrote.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#'
#' @return The positions of those writes in the row's current life, as
#'   `log_of_record()` returns it, newest first; `integer()` when there are
#'   none or the log holds no execution; `NA_integer_` when the log cannot
#'   say, because the channel or the owner of the stretch is not known.
#'
#' @keywords internal
log_uncovered_writes <- function(events, record, creator, fields, approvers,
                                 channel_account) {
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(NA_integer_)
  }
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) == 0L) {
    return(integer())
  }

  # Newest first: the stretch is what stands below the newest seal and above
  # the one before it.
  rows <- seq_len(nrow(mine))
  last <- if (length(executed) > 1L) executed[[2L]] else nrow(mine) + 1L
  inside <- which(rows > executed[[1L]] & rows < last)
  stretch <- mine[inside, , drop = FALSE]
  sealed <- log_value(mine[executed[[1L]], , drop = FALSE], "applied_seal")

  # The owner of the stretch is read below the seal that opens it, where the
  # round that wrote that seal wrote owned_by too; with one seal, nothing
  # stands below the stretch and the row is its creator's.
  older <- mine[rows > last, , drop = FALSE]
  owner <- log_owner(older, record, creator, channel_account)
  if (is.na(owner) || !nzchar(owner)) {
    return(NA_integer_)
  }

  # Who owns the row now, past the passage the newest seal's round wrote.
  now <- log_owner(mine, record, creator, channel_account)
  if (is.na(now)) {
    now <- ""
  }

  authors <- trimws(as.character(stretch[["username"]]))
  authors[is.na(authors)] <- ""
  withdrawal <- log_value(stretch, "request_status") == "revoked" &
    !log_wrote(stretch, setdiff(fields, "request_status"))
  leave <- which(
    log_wrote(stretch, "approved_seal") &
      log_approver(authors, owner, approvers) &
      log_value(stretch, "approved_seal") == sealed & nzchar(sealed)
  )
  # Above the newest approval stands what the round wrote the seal over: a
  # write there by the owner of then is not the new owner's, and nobody
  # else names it, since `log_change_authors()` reads only above the seal.
  above <- if (length(leave) > 0L) {
    seq_len(nrow(stretch)) < min(leave)
  } else {
    rep(FALSE, nrow(stretch))
  }
  foreign <- which(
    log_wrote(stretch, fields) & !authors %in% channel & !withdrawal &
      (authors != owner | (above & authors != now))
  )
  # Covered is below an approval; what stands above the newest one is not.
  if (length(leave) > 0L) {
    foreign <- foreign[foreign < min(leave)]
  }

  inside[foreign]
}


#' Who has a hand in the version the round is asked to carry out
#'
#' The changes since the round's last execution, `log_change_authors()`, and
#' the changes below it that the execution did not cover,
#' `log_uncovered_authors()`. What `change_needs_approval()` judges, and what
#' the held message names.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()`.
#' @param current The row as the round will leave it, a data frame of one
#'   row, or `NULL` when there is no row in hand, for `log_change_authors()`.
#'
#' @return A character vector of usernames, each once; `NA_character_` when
#'   either half cannot say.
#'
#' @keywords internal
log_pending_authors <- function(events, record, creator,
                                fields = register_intent_fields(),
                                approvers = character(),
                                channel_account = NULL, current = NULL) {
  authors <- c(
    log_change_authors(
      events, record, fields,
      channel_account = channel_account, current = current,
      creator = creator, approvers = approvers
    ),
    log_uncovered_authors(
      events, record, creator, fields, approvers, channel_account
    )
  )
  if (anyNA(authors)) {
    return(NA_character_)
  }

  unique(authors)
}


#' Whether a change to a request waits for an approval
#'
#' **The one place the rule lives**, decided on 2026-10-14. A request belongs
#' to whoever owns it, and the row answers to its owner: a change somebody
#' else had a hand in is carried out only once the owner, or IT, has approved
#' it. The owner is whoever created the row until the round passes it on:
#' since 2026-10-16 the row belongs to the last referent whose change was
#' approved and carried out, `log_owner()`. So:
#'
#' - a change made only by the owner is carried out on the next round, with
#'   nobody to ask;
#' - a change in which anybody else had a hand waits for the owner, even
#'   when the owner edited the row afterwards: a later edit does not say the
#'   owner saw the other one, and an approval is the act that does;
#' - a change whose authors or whose owner the log cannot establish waits
#'   too. "I could not establish who did this" is not "the owner did it".
#'
#' It holds whether or not the round has applied the row yet. The one
#' difference is what a log naming nobody means. On a row that carries a seal
#' the seal has already moved, so the row did change and nobody is on record
#' for it: it waits. On a row never applied there is no such evidence, and a
#' log that names nobody says nobody changed it.
#'
#' **A revocation is the one exception**, decided on 2026-10-15: somebody
#' else's withdrawal of the request does not wait when everybody other than
#' the owner who has a hand in it holds User Rights with Full Access on the
#' project. Taking an access away grants nothing, and whoever manages the
#' users of a project could have removed that person by hand -- the rule the
#' scope gate enforces, "nobody does through the channel what they could not
#' do by hand", holds as it is. What counts as a revocation is narrow on
#' purpose, `log_revocation_only()`: the row now asks for `revoked`, and what
#' the others wrote is that and nothing else. A withdrawal that also moves the
#' role, the person or the project is a change like any other.
#'
#' The rights come from the instance, and the round has them only once it has
#' asked it. So the round asks this question twice for a revocation: before
#' talking to the instance, with no managers, which holds it provisionally;
#' and at the gate, with the managers the instance reported, which decides.
#'
#' @param authors Who has a hand in the version the round would carry out,
#'   as `log_pending_authors()` answers.
#' @param owner Who owns the row, as `log_owner()` answers, with `""` where it
#'   answers `NA`.
#' @param sealed Whether the row carries the seal of an execution, whose
#'   mismatch is what says it changed.
#' @param revocation Whether the change is a revocation and nothing else: the
#'   row asks for `revoked` and `log_revocation_only()` holds.
#' @param managers Who holds User Rights with Full Access on the project the
#'   row names, as the instance reported it this round.
#'
#' @return `TRUE` when the change has to wait for the owner's approval.
#'
#' @keywords internal
change_needs_approval <- function(authors, owner, sealed = TRUE,
                                  revocation = FALSE,
                                  managers = character()) {
  stopifnot(
    is.character(authors), is.character(owner), length(owner) == 1L,
    is.logical(sealed), length(sealed) == 1L, !is.na(sealed),
    is.logical(revocation), length(revocation) == 1L, !is.na(revocation),
    is.character(managers)
  )

  owner <- trimws(owner)
  if (is.na(owner) || !nzchar(owner)) {
    return(TRUE)
  }
  if (anyNA(authors)) {
    return(TRUE)
  }
  if (length(authors) == 0L) {
    return(sealed)
  }
  others <- setdiff(trimws(authors), owner)
  if (length(others) == 0L) {
    return(FALSE)
  }
  !(revocation && all(others %in% trimws(managers)))
}


#' Whether what somebody other than the owner wrote is a revocation alone
#'
#' The half of the revocation exception that the log answers, for
#' `change_needs_approval()`. Since the round's last execution, every write to
#' an intent field by an account that is neither the owner nor the channel
#' wrote `request_status = 'revoked'` and no other intent field; and there is
#' at least one such write, or there is no withdrawal by somebody else to
#' free. The owner is the one the row has now, `log_owner()`: after a passage
#' the creator's withdrawal is somebody else's.
#'
#' A change below the newest execution that the execution did not cover,
#' `log_uncovered_authors()`, makes the answer `FALSE`. That stretch is the
#' rare case of an edit made while a round ran, and reading it for its fields
#' as well would buy nothing but code: the row waits for the owner, as it
#' would have before the exception existed.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers; the owner
#'   is read from the log with it.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()` and `log_owner()`.
#'
#' @return `TRUE` when the others wrote a revocation and nothing else; `FALSE`
#'   too when the owner is not known, or the channel, `log_channel_unknown()`.
#'
#' @keywords internal
log_revocation_only <- function(events, record, creator,
                                fields = register_intent_fields(),
                                approvers = character(),
                                channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.character(creator), length(creator) == 1L,
    is.character(fields), is.character(approvers)
  )

  owner <- log_owner(events, record, creator, channel_account)
  if (is.na(owner) || !nzchar(owner)) {
    return(FALSE)
  }
  uncovered <- log_uncovered_authors(
    events, record, creator, fields, approvers, channel_account
  )
  if (anyNA(uncovered) || length(uncovered) > 0L) {
    return(FALSE)
  }

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(FALSE)
  }
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) > 0L) {
    mine <- mine[seq_len(executed[[1L]] - 1L), , drop = FALSE]
  }

  authors <- trimws(as.character(mine[["username"]]))
  others <- log_wrote(mine, fields) & !authors %in% channel &
    authors != owner
  if (!any(others)) {
    return(FALSE)
  }

  theirs <- mine[others, , drop = FALSE]
  all(log_value(theirs, "request_status") == "revoked") &&
    !any(log_wrote(theirs, setdiff(fields, "request_status")))
}


#' Who owns a row once the round has carried it out
#'
#' The owner after the execution of the version the log describes: the row
#' passes to the newest of the authors who count, `log_pending_authors()`,
#' which is the referent whose change the round is carrying out. IT included:
#' a change IT wrote and the round carried out makes IT the owner.
#'
#' The passage is decided once, by the round that carries the change out,
#' after the gate has let it through: what this function reads is a version
#' already approved, and it does not judge the approval again.
#'
#' The act is judged, not the path that led to it (decided on 2026-10-17). A
#' revocation does not move the row, whether it went through freely or was
#' approved: whoever wrote only `request_status = 'revoked'` and no other
#' intent field never becomes the owner, even when the version also holds
#' somebody else's change. The row passes to the newest of the other authors
#' who count, and stays with the owner of today when only withdrawals are
#' left.
#'
#' An author counts in two stretches, and is a withdrawal alone only when
#' every write of theirs that counts, in both, is one. Above the last
#' execution, every write of theirs is read, not only the ones still in the
#' row, as `log_revocation_only()` reads the others. Below it, an uncovered
#' change, `log_uncovered_authors()`, is never a withdrawal, which that
#' function leaves out: an author it names changed something the version
#' carried out holds, and can take the row, whatever they wrote above. So a
#' revocation above the execution over an uncovered change by somebody else
#' passes the row to that somebody, and over an uncovered change of their
#' own to its author.
#'
#' Without the channel's account, `channel_account = NULL`, no write of
#' `owned_by` is believed and no row passes: the answer is the one of
#' `log_owner()`, the creator, or unknown on a row whose channel the log
#' cannot tell.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#' @param current The row as the round will leave it, a data frame of one
#'   row, or `NULL` when there is no row in hand, for `log_pending_authors()`.
#'
#' @return One username; `""` or `NA_character_` as `log_owner()` answers
#'   them, and `NA_character_` too when the log cannot say who the authors
#'   are.
#'
#' @keywords internal
log_next_owner <- function(events, record, creator,
                           fields = register_intent_fields(),
                           approvers = character(),
                           channel_account = NULL, current = NULL) {
  owner <- log_owner(events, record, creator, channel_account)
  if (is.na(owner) || !nzchar(owner) || is.null(channel_account)) {
    return(owner)
  }

  pending <- log_pending_authors(
    events, record, creator, fields, approvers,
    channel_account = channel_account, current = current
  )
  if (anyNA(pending)) {
    return(NA_character_)
  }
  if (length(pending) == 0L) {
    return(owner)
  }

  # An uncovered change below the last execution is never a withdrawal.
  uncovered <- log_uncovered_authors(
    events, record, creator, fields, approvers, channel_account
  )

  # Above the last execution, newest first; when there is none, the whole
  # life.
  mine <- log_of_record(events, record)
  executed <- log_executions(
    mine, log_channel_accounts(events, record, channel_account),
    channel_account
  )
  if (length(executed) > 0L) {
    mine <- mine[seq_len(executed[[1L]] - 1L), , drop = FALSE]
  }
  authors <- trimws(as.character(mine[["username"]]))
  wrote <- log_wrote(mine, fields)
  withdrew <- vapply(pending, function(who) {
    theirs <- mine[which(wrote & authors == who), , drop = FALSE]
    !who %in% uncovered && nrow(theirs) > 0L &&
      all(log_value(theirs, "request_status") == "revoked") &&
      !any(log_wrote(theirs, setdiff(fields, "request_status")))
  }, logical(1), USE.NAMES = FALSE)
  changed <- pending[!withdrew]
  if (length(changed) == 0L) {
    return(owner)
  }

  changed[[1L]]
}


#' Whether each changed row waits for an approval
#'
#' `change_needs_approval()` asked once per row, of the authors the row's log
#' names, `log_pending_authors()`, and of whoever owns the row, `log_owner()`,
#' read from the log with the creator the creation log names. Whether the row
#' carries a seal is read from its `applied_seal`, and the authors are read
#' against the row as it stands, so a field brought back to the value carried
#' out names nobody.
#'
#' @param register The register as read, one row per request, carrying every
#'   intent field.
#' @param events The event log of the rows that changed, as `register_log()`
#'   returns it.
#' @param creators Who created each row, as `log_creators()` answers, in the
#'   order of `register`.
#' @param approvers The IT accounts whose approval counts on any row: it
#'   decides what an earlier execution covered.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()` and `log_owner()`.
#'
#' @return A logical vector, one answer per row. It answers about every row
#'   it is handed, so the caller restricts it to the rows that changed.
#'
#' @keywords internal
seal_needs_approval <- function(register, events, creators,
                                approvers = character(),
                                channel_account = NULL) {
  stopifnot(
    is.data.frame(register), is.data.frame(events),
    is.character(creators), length(creators) == nrow(register),
    is.character(approvers)
  )

  ids <- as.character(register[["record_id"]])
  sealed <- trimws(as.character(register[["applied_seal"]] %||% ""))
  sealed[is.na(sealed)] <- ""
  intent <- register_intent_fields()
  vapply(seq_along(ids), function(i) {
    owner <- log_owner(events, ids[[i]], creators[[i]], channel_account)
    change_needs_approval(
      log_pending_authors(
        events, ids[[i]], creators[[i]], intent, approvers, channel_account,
        current = register[i, , drop = FALSE]
      ),
      if (is.na(owner)) "" else owner,
      sealed = nzchar(sealed[[i]])
    )
  }, logical(1))
}


#' Whether a closed row revoked differs from its closure by the channel's name
#'
#' RF1 and RF4 of the review of the correction of F1 of the 0.29.0, way (b)
#' restricted, decided on 2026-11-25, beside the way (a) of the identity
#' door. A closed row is sealed by its closure under the empty name. A round
#' that writes the name on it and does not seal the row (on the row set back
#' to active, a round stopped or held; under the 0.28.0, a round that did not
#' act), followed by the owner putting the row back to revoked, leaves the
#' row differing from the closure by that name alone, written by the
#' channel: the round would hold it with no author, and ask its owner to
#' approve the channel's own write while the revocation waits.
#'
#' `TRUE` only when all of these hold, and the caller asks it only of a
#' closed row whose change has no author, `log_pending_authors()`:
#'
#' - the channel's account is configured and the row asks for `revoked`;
#' - the row as read, with its name emptied, gives the seal the round
#'   believes, the closure's: every other intent field is the closure's;
#' - in the row's log, above the newest execution, every write of `username`
#'   is the channel's, and the newest one wrote the name the row holds.
#'
#' It only lets a revocation go on: a row that asks for an access, or with
#' any other difference from the closure, or a name written by anybody else,
#' is judged as before.
#'
#' @param events The row's log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param row The row as read, a data frame of one row.
#' @param seal The seal the round believes for the row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured.
#'
#' @return `TRUE` or `FALSE`.
#'
#' @keywords internal
log_closure_named_by_channel <- function(events, record, row, seal,
                                         channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.data.frame(row), nrow(row) == 1L,
    is.character(seal), length(seal) == 1L
  )

  if (is.null(channel_account) || is.na(seal) || !nzchar(seal)) {
    return(FALSE)
  }
  value_of <- function(field) {
    value <- trimws(as.character(row[[field]] %||% ""))
    if (length(value) != 1L || is.na(value)) "" else value
  }
  name <- value_of("username")
  if (!identical(value_of("request_status"), "revoked") || !nzchar(name)) {
    return(FALSE)
  }
  closure <- row
  closure[["username"]] <- ""
  if (!identical(request_seal(closure), seal)) {
    return(FALSE)
  }

  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  executed <- log_executions(mine, channel, channel_account)
  if (length(executed) == 0L) {
    return(FALSE)
  }
  wrote <- which(
    log_wrote(mine, "username") & seq_len(nrow(mine)) < executed[[1L]]
  )
  if (length(wrote) == 0L) {
    return(FALSE)
  }
  authors <- trimws(as.character(mine[["username"]][wrote]))
  all(authors %in% channel) && identical(
    log_written_value(mine[wrote[[1L]], , drop = FALSE], "username"), name
  )
}


#' Whether a change to an applied row has been approved
#'
#' Three conditions, and none is enough on its own.
#'
#' The approval has to carry **this** row's seal. A value that is some other
#' seal approves some other version of the row, and accepting it would make one
#' approval stand for every change that came after it.
#'
#' It has to come from **whoever owns the row**, `log_owner()`: its creator
#' until the round passes it on, then the last referent whose change was
#' approved and carried out. Not merely from somebody other than the author of
#' the change: the request is the owner's, so an approval from a third
#' referent would grant on the word of somebody the row does not answer to.
#' The seal detects that the row moved; only the log can say who approved it
#' and who owns the row, because it names whoever was authenticated rather
#' than a value somebody typed -- which is the same reason neither
#' `requested_by` nor `owned_by` can be trusted alone. An owner the log cannot
#' establish approves nothing.
#'
#' And it has to be **newer than what it approves**: above the round's last
#' execution and above every change somebody other than the owner made, as
#' `log_approval_stands()` reads the log. The value alone cannot say so.
#' `approved_seal` is never blanked, so an approval the round has already
#' carried out would approve again any later change that brings the row back
#' to it; and the seal is a public hash of the intent fields, so it can be
#' pasted before the change it names exists.
#'
#' **IT approves as the owner does**, decided on 2026-10-15: the accounts
#' named in `approvers` stand where the owner stands, under the same three
#' conditions. It is what keeps a request whose owner has left UBEP from
#' waiting for ever, without deleting the row and losing who filed it. The
#' list lives on the machine that runs the round and never in this
#' repository. Whoever approves has no rights checked: the scope gate asks
#' the rights of whoever wrote the change the round carries out, so an
#' approval carries a manager's change on a row whose owner no longer manages
#' the project, and never a change by somebody who does not.
#'
#' An unreadable log is not this function's to decide. It answers about the
#' events and the creators it was handed, and a caller holding neither gets
#' `FALSE` on every changed row: the row waits, which is the direction that
#' does not grant.
#'
#' @param register The register as read, one row per request.
#' @param events The event log, as `register_log()` returns it.
#' @param creators Who created each row, as `log_creators()` answers, in the
#'   order of `register`; the owner is read from the log with them.
#' @param approvers The IT accounts whose approval counts on any row, as REDCap
#'   usernames.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()` and `log_owner()`.
#'
#' @return A logical vector, one answer per row.
#'
#' @keywords internal
seal_approved <- function(register, events, creators,
                          approvers = character(),
                          channel_account = NULL) {
  stopifnot(
    is.data.frame(register), is.data.frame(events),
    is.character(creators), length(creators) == nrow(register),
    is.character(approvers)
  )

  current <- request_seal(register)
  approved <- trimws(as.character(register[["approved_seal"]] %||% ""))
  approved[is.na(approved)] <- ""
  ids <- as.character(register[["record_id"]])
  creators <- trimws(creators)
  intent <- register_intent_fields()

  vapply(seq_len(nrow(register)), function(i) {
    if (!nzchar(approved[[i]]) || !identical(approved[[i]], current[[i]])) {
      return(FALSE)
    }

    log_approval_stands(
      events, ids[[i]], creators[[i]], intent, approvers, channel_account
    )
  }, logical(1))
}


#' Whether the newest approval in a row's log still stands
#'
#' The log half of `seal_approved()`: the newest write of `approved_seal` is
#' the owner's, `log_owner()`, or one of the IT accounts', and nothing it could
#' not have seen stands above it. An owner the log cannot establish, or a
#' blank one, approves nothing, and no approval stands where the log cannot
#' say which account is the channel, `log_channel_unknown()`.
#'
#' - **No execution above it.** The newest write of `applied_seal`, by the
#'   channel when its account is configured (`log_executions()`), is the
#'   round's last execution, and an approval below it was the one that
#'   execution carried out, or one older still. Either way it is spent. A
#'   seal another account imported executed nothing, and spends nothing.
#' - **No change by anybody else above it.** An intent field written by an
#'   account that is neither the owner nor the channel, or by a blank
#'   account, after the approval, is a change the approval cannot have seen:
#'   written before the change, the approval is a seal computed in advance.
#'
#' The owner's own edits above it do not withdraw it here. They move the
#' seal, and the value check in `seal_approved()` is what refuses an approval
#' of a version the owner changed afterwards.
#'
#' The order is REDCap's, newest first, as everywhere else in the log.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param creator Who created the row, as `log_creators()` answers; the owner
#'   is read from the log with it.
#' @param fields The intent fields.
#' @param approvers The IT accounts whose approval counts on any row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()` and `log_owner()`.
#'
#' @return `TRUE` when the approval stands.
#'
#' @keywords internal
log_approval_stands <- function(events, record, creator,
                                fields = register_intent_fields(),
                                approvers = character(),
                                channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.character(creator), length(creator) == 1L,
    is.character(fields), is.character(approvers)
  )

  owner <- log_owner(events, record, creator, channel_account)
  if (is.na(owner) || !nzchar(owner)) {
    return(FALSE)
  }
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(FALSE)
  }

  authors <- trimws(as.character(mine[["username"]]))
  approvals <- which(log_wrote(mine, "approved_seal"))
  if (length(approvals) == 0L ||
        !log_approver(authors[[approvals[[1L]]]], owner, approvers)) {
    return(FALSE)
  }
  newest <- approvals[[1L]]

  executed <- log_executions(mine, channel, channel_account)
  foreign <- which(
    log_wrote(mine, fields) & !authors %in% channel & authors != owner
  )
  !any(executed <= newest) && !any(foreign < newest)
}


#' Whether a referent's answer to a collision came after the question
#'
#' The log half of the answer, beside `collision_answered()`, which compares
#' its value with the proposal: the newest write of `distinct_username` in the
#' row's current life stands above the newest write of `username` carrying
#' that proposal by the channel, the account `log_channel_accounts()` names.
#' The round writes the proposal through the identity door, together with the
#' verdict `collision`, the first time it finds it, so that write is the
#' question; an answer below it was written before anybody was asked.
#'
#' Decided on 2026-10-27, and the case is the referent who knows the
#' convention of the suffixes and fills the field in when the row is filed,
#' or imports it already filled, without having looked at who holds the
#' composed name. The answer has to be written again after the proposal;
#' REDCap logs no write that leaves a value as it was, so writing again means
#' emptying the field and pasting the proposal anew.
#'
#' Who wrote the answer is not asked here: it is an intent field, so its
#' author is an author of the row, `log_change_authors()`, and the row waits
#' for its owner when it is somebody else.
#'
#' The proposal and the value in the log are folded as addresses are, on
#' both sides. The order is REDCap's, newest first, as everywhere else in the
#' log. A log that cannot say which account is the channel,
#' `log_channel_unknown()`, holds no answer.
#'
#' @param events The event log, as `register_log()` returns it.
#' @param record The record id to look at.
#' @param proposal The proposal the resolution has just made for the row.
#' @param channel_account The REDCap usernames that hold the round's token,
#'   one or more, or `NULL` when they are not configured, for
#'   `log_channel_accounts()`.
#'
#' @return `TRUE` when the answer stands.
#'
#' @keywords internal
log_answer_stands <- function(events, record, proposal,
                              channel_account = NULL) {
  stopifnot(
    is.data.frame(events), is.character(proposal), length(proposal) == 1L
  )

  wanted <- identity_normalize(proposal)
  if (is.na(wanted) || !nzchar(wanted)) {
    return(FALSE)
  }
  mine <- log_of_record(events, record)
  channel <- log_channel_accounts(events, record, channel_account)
  if (log_channel_unknown(channel, channel_account)) {
    return(FALSE)
  }

  authors <- trimws(as.character(mine[["username"]]))
  answers <- which(log_wrote(mine, "distinct_username"))
  asked <- which(
    log_wrote(mine, "username") & authors %in% channel &
      identity_normalize(log_value(mine, "username")) == wanted
  )
  length(answers) > 0L && length(asked) > 0L && answers[[1L]] < asked[[1L]]
}


#' The fields a dictionary makes read-only on every row
#'
#' The fields whose annotation carries `@READONLY` outside any `@IF(...)`.
#' A tag inside an `@IF` holds only on the rows its condition picks, and the
#' field can be written on the others: `server` and `project_id` are locked
#' that way once a row carries a seal (decided on 2026-11-09), and they are
#' intent fields, not fields of the channel. Counted with the rest, they
#' would read as read-only fields the live register lost, on a register that
#' has not imported the tag yet, and the round would stop.
#'
#' The `@IF` is cut with its parentheses balanced, skipping what stands
#' inside quotes, since a condition can hold a parenthesis of its own; an
#' `@IF` nested in another goes with it. A tag after the `@IF` still counts.
#'
#' Only the bare tag counts: `@READONLY-SURVEY` is read-only on the survey
#' and writable on the form, so it is not one of these fields; nor is
#' `@READONLY-FORM`, read-only on the form and writable on the survey. A
#' field some page can write is not a field only the round writes.
#'
#' @param dictionary A data dictionary, with `Variable / Field Name` and
#'   `Field Annotation`.
#'
#' @return The names of those fields, in dictionary order.
#'
#' @keywords internal
dictionary_readonly <- function(dictionary) {
  annotation <- as.character(dictionary[["Field Annotation"]])
  annotation[is.na(annotation)] <- ""

  # The text left once every `@IF(...)` is taken out, the first one at each
  # pass: from its opening parenthesis a scan with a depth counter, what
  # stands inside quotes skipped. An `@IF` left open takes the rest.
  unconditional <- vapply(annotation, function(text) {
    repeat {
      at <- regexpr("@IF\\s*\\(", text)
      if (at < 0L) {
        return(text)
      }
      start <- as.integer(at)
      chars <- strsplit(text, "", fixed = TRUE)[[1]]
      i <- start + attr(at, "match.length")
      depth <- 1L
      quote <- ""
      while (i <= length(chars) && depth > 0L) {
        ch <- chars[[i]]
        if (nzchar(quote)) {
          if (ch == quote) quote <- ""
        } else if (ch %in% c("'", "\"")) {
          quote <- ch
        } else if (ch == "(") {
          depth <- depth + 1L
        } else if (ch == ")") {
          depth <- depth - 1L
        }
        i <- i + 1L
      }
      text <- paste0(
        substr(text, 1L, start - 1L), " ", substr(text, i, nchar(text))
      )
    }
  }, character(1), USE.NAMES = FALSE)

  # The bare tag only: `@READONLY-SURVEY` locks the field on the survey and
  # leaves it writable on the form, which is where the channel's fields are
  # read, so a tag followed by a hyphen or a letter is another tag.
  dictionary[["Variable / Field Name"]][
    grepl("@READONLY(?![-A-Za-z])", unconditional, perl = TRUE)
  ]
}


#' Compare a project's dictionary against the packaged one
#'
#' The packaged CSV is the schema and REDCap imports it as it is, so the two
#' start identical. What this reads is whether they still are: an import that
#' dropped a field, a hand edit on the form, a field type loosened to get past
#' a validation complaint.
#'
#' None of those raise anywhere else. `request_from_row()` reads a missing
#' column as "not set" rather than as an error, and the channel ignores fields
#' it does not know — which is correct behavior and also the reason drift here
#' is silent. The comparison is the only thing that looks.
#'
#' The codes it can report, and why each is not cosmetic:
#'
#' - `DIZIONARIO_CAMPO_ASSENTE` — the request loses that field without saying
#'   so;
#' - `DIZIONARIO_CAMPO_IN_PIU` — breaks nothing, and is direct evidence that
#'   somebody edited the form by hand;
#' - `DIZIONARIO_TIPO_DIVERSO` — a `request_status` gone free-text turns a
#'   typo into a request to grant what somebody asked to revoke;
#' - `DIZIONARIO_SCELTE_DIVERSE` — same type, and the value that revokes is
#'   gone;
#' - `DIZIONARIO_READONLY_CADUTO` — a requester can type `applied` into the
#'   outcome, and the register carries a success nobody produced. Only the
#'   tag that holds on every row is compared, `dictionary_readonly()`: one
#'   inside an `@IF` is not;
#' - `DIZIONARIO_COLONNA_ASSENTE` — the dictionary is malformed, and without
#'   this code it would read as conforming rather than as unreadable;
#' - `DIZIONARIO_SCELTE_NON_CONFRONTATE` — reported for `server` when no
#'   instance list was given: its choices are the fleet, so without the list
#'   only their shape can be judged. It makes `conforms` false on an otherwise
#'   sound dictionary, deliberately — a comparison that could not look at a
#'   field must not be able to return a green, which is the same reason
#'   `DIZIONARIO_COLONNA_ASSENTE` exists.
#'
#' @param actual The dictionary read back from the live project, in the same
#'   eighteen-column shape `register_dictionary()` returns.
#' @param instances Character vector of instance names, passed through to
#'   `register_dictionary()`. With it, the choices of `server` are compared by
#'   content as every other field is. Without it, they are compared by shape
#'   and the substitution is declared.
#'
#' @return A list with `conforms` and `differences`, the latter a character
#'   vector of `CODE:field` strings. Shaped like `compare_readback()` because
#'   it answers the same kind of question.
#'
#' @keywords internal
compare_dictionary <- function(actual, instances = NULL) {
  expected <- register_dictionary(instances)
  field <- "Variable / Field Name"

  # paste0() treats a zero-length vector as "" instead of propagating the
  # empty, so the naive form reports one nameless difference on a dictionary
  # that matches perfectly.
  tag <- function(code, fields) {
    if (length(fields) == 0L) character(0) else paste0(code, ":", fields)
  }

  # Only the tag that holds on every row, `dictionary_readonly()`: a tag
  # inside an `@IF` is not compared, so a register that has not imported one
  # reads as conforming, and one wrapped around an outcome's tag is a tag
  # that fell.
  readonly_in <- function(dictionary) {
    dictionary_readonly(dictionary)
  }

  # Checked up front because an absent column does not raise downstream: the
  # comparison of a seventeen-long vector against a zero-long one yields
  # logical(0), nothing gets reported, and a malformed dictionary reads as
  # conforming. That is the silent pass this function exists to prevent,
  # happening inside the function.
  columns <- c(
    field, "Field Type", "Choices, Calculations, OR Slider Labels",
    "Field Annotation"
  )

  # Only fields both sides carry can drift: the ones only one side has are
  # already reported as absent, and comparing them here would say the same
  # thing twice in a different vocabulary.
  common <- intersect(expected[[field]], actual[[field]])

  cell <- function(dictionary, column) {
    at <- match(common, dictionary[[field]])
    value <- as.character(dictionary[[column]][at])
    value[is.na(value)] <- ""
    value
  }

  drifted <- function(column) {
    common[cell(expected, column) != cell(actual, column)]
  }

  # Compared as parsed pairs, not as the raw cell: REDCap may hand the same
  # choices back with different spacing around the separators, and a check
  # that cries drift on a round trip is one nobody reads by the third run.
  # Order stays significant — a reordering is an edit somebody made.
  choices_of <- function(dictionary) {
    vapply(
      cell(dictionary, "Choices, Calculations, OR Slider Labels"),
      function(text) {
        parsed <- dictionary_choices(text)
        if (nrow(parsed) == 0L) {
          return("")
        }
        paste0(parsed[["code"]], "\r", parsed[["label"]], collapse = "\n")
      },
      character(1),
      USE.NAMES = FALSE
    )
  }

  # The one field whose choices are operating data rather than the contract's
  # vocabulary. Without the list there is nothing to compare them against, so
  # what can still be asserted is their shape: every choice carries its code
  # equal to its label, none is empty, and there is at least one.
  fleet_field <- "server"

  well_formed_fleet <- function() {
    at <- match(fleet_field, common)
    if (is.na(at)) {
      return(TRUE)
    }
    text <- cell(actual, "Choices, Calculations, OR Slider Labels")
    if (length(text) < at) {
      return(FALSE)
    }
    parsed <- dictionary_choices(text[[at]])
    nrow(parsed) > 0L &&
      all(nzchar(parsed[["code"]])) &&
      identical(parsed[["code"]], parsed[["label"]])
  }

  drifted_choices <- common[choices_of(expected) != choices_of(actual)]
  not_compared <- character(0)

  if (is.null(instances)) {
    # Judged by shape instead of by content, and the substitution is declared:
    # a check that could not look must not be able to return a green.
    drifted_choices <- setdiff(drifted_choices, fleet_field)
    if (!well_formed_fleet()) {
      drifted_choices <- c(drifted_choices, fleet_field)
    }
    if (fleet_field %in% common) {
      not_compared <- fleet_field
    }
  }

  differences <- c(
    tag("DIZIONARIO_COLONNA_ASSENTE", setdiff(columns, names(actual))),
    tag(
      "DIZIONARIO_CAMPO_ASSENTE",
      setdiff(expected[[field]], actual[[field]])
    ),
    tag(
      "DIZIONARIO_CAMPO_IN_PIU",
      setdiff(actual[[field]], expected[[field]])
    ),
    tag("DIZIONARIO_TIPO_DIVERSO", drifted("Field Type")),
    tag("DIZIONARIO_SCELTE_DIVERSE", drifted_choices),
    tag("DIZIONARIO_SCELTE_NON_CONFRONTATE", not_compared),
    tag(
      "DIZIONARIO_READONLY_CADUTO",
      setdiff(readonly_in(expected), readonly_in(actual))
    )
  )

  list(conforms = length(differences) == 0L, differences = differences)
}


#' Turn one register row into a request
#'
#' The register's field names are the request's field names, so there is no map
#' between the two and no key can fall into a default without raising. That is
#' the whole reason the names were chosen.
#'
#' A blank cell is dropped rather than carried as `""`. The difference matters
#' downstream: `provisioning_diff()` reads an absent field as "not set", while
#' an empty string would be a value nobody asked for — and a DAG nobody asked
#' for is an update, never a `noop`.
#'
#' @param row A one-row data frame from the register.
#'
#' @return A named list holding only the fields that carry a value.
#'
#' @keywords internal
request_from_row <- function(row) {
  stopifnot(is.data.frame(row), nrow(row) == 1L)

  fields <- c(
    "server", "username", "project_id", "role_name", "dag_name",
    "expiration", "contact_email"
  )

  value_of <- function(field) {
    if (!field %in% names(row)) {
      return(NULL)
    }
    raw <- row[[field]]
    if (length(raw) != 1L || is.na(raw)) {
      return(NULL)
    }
    text <- trimws(as.character(raw))
    if (nzchar(text)) text else NULL
  }

  request <- lapply(fields, value_of)
  names(request) <- fields
  request[!vapply(request, is.null, logical(1))]
}


#' Turn the register into the desired state
#'
#' The register declares requests; it does not describe reality. A pair that
#' exists in REDCap and appears nowhere here means nothing, so this function
#' never produces a revocation that a person did not ask for: only
#' `request_status = "revoked"` does that.
#'
#' Three things keep a row out of the desired state, and they are not the same
#' thing. A row with no resolved username is not a pair yet and is not an
#' error. A pair that appears twice is an error on **every row but the oldest**.
#' A row that fails validation carries the data-error codes back to whoever
#' wrote it.
#'
#' **Why the oldest row survives a duplicate, when it used to fail with the
#' rest.** The two rows were never equals: the older one may already have
#' granted an access, and the newer is the one that did what the work
#' instruction says not to do, which is to file a second request instead of
#' changing the first. Failing closed on both looked like refusing to guess,
#' and was: a marked row never reaches the plan, so **a revocation written on
#' the older row was never carried out either**. The access stayed, the mandate
#' read `data_error`, and nothing in the register could take the access away —
#' a right standing with its mandate marked invalid, which is the failure this
#' register exists to prevent, arriving from the side nobody was watching.
#'
#' Age is the `record_id` and nothing else. "The row already served wins" would
#' name the right row more precisely and is refused on the same ground as the
#' identity gate's: it would ask the `outcome` the register carries, a verdict
#' up to four hours old, instead of a fact about the row.
#'
#' A row the round carried out and nobody changed since keeps a last day that
#' has passed, `validate_request()`: the expiration is REDCap's to apply. Its
#' id is returned in `lapsed`, because such a row may be compared with the
#' instance and brought back to what it says, and never written as a new
#' access: on a pair the instance no longer holds, the round writes nothing
#' and closes the row as a revocation already done is closed, `applied` and
#' read back as absent (`provisioning_reconcile()`).
#'
#' @param register The register as a data frame, one row per pair, carrying at
#'   least `record_id` and `request_status`.
#' @param executed The `record_id`s of the rows the round carried out and
#'   nobody changed since: the channel's seal is there and has not moved.
#' @param today REDCap's date, the one in Rome, `redcap_today()` by default.
#'   The round computes it once, from the instant it started, and passes it
#'   down, so that every row is judged on the same day.
#'
#' @return A list with `desired`, `revoked`, `errors` and `lapsed`. The first
#'   two hold requests that already went through `intake_request()`, each
#'   carrying its `record_id` so the outcome knows where to go back. `errors`
#'   is named by `record_id`. `lapsed` holds the `record_id`s of the rows in
#'   `desired` whose last day has passed, admitted because they are in
#'   `executed`.
#'
#' @keywords internal
register_to_desired <- function(register, executed = character(),
                                today = redcap_today()) {
  stopifnot(
    is.data.frame(register),
    all(c("record_id", "request_status") %in% names(register)),
    is.character(executed)
  )

  ids <- as.character(register[["record_id"]])
  statuses <- as.character(register[["request_status"]])
  requests <- lapply(
    seq_len(nrow(register)),
    function(i) request_from_row(register[i, , drop = FALSE])
  )

  is_pair <- vapply(
    requests,
    function(request) {
      all(
        vapply(
          c("server", "project_id", "username"),
          function(field) !is.null(request[[field]]),
          logical(1)
        )
      )
    },
    logical(1)
  )

  keys <- vapply(seq_along(requests), function(i) {
    if (!is_pair[[i]]) {
      return(NA_character_)
    }
    paste(
      requests[[i]][["server"]],
      requests[[i]][["project_id"]],
      requests[[i]][["username"]],
      sep = "\r"
    )
  }, character(1))

  # The oldest row of a repeated pair keeps its mandate, and only the rows
  # filed after it are told they are duplicates. Marking all of them failed
  # closed on the row that may already hold a granted access -- and a marked
  # row never reaches the plan, so that access could no longer be revoked
  # either. A right standing with its mandate marked invalid is the shape this
  # register exists to make impossible, arriving from the other side.
  #
  # Age is the `record_id`, which REDCap auto-numbers, so it is a fact about
  # the row. "The row already served wins" would be more precise and is
  # refused on the same ground as everywhere else: it would ask the outcome
  # the register carries, which is a verdict up to four hours old.
  #
  # `request_status` in the key was the other candidate and is unsafe. It
  # would stop an `active` and a `revoked` row for one pair from being
  # duplicates, and both would enter the plan: `provisioning_reconcile()`
  # builds its apply batches before its revoke batches and reads the real
  # state before either, so the round would grant the pair and remove it in
  # the same pass, every four hours, without an outcome changing and
  # therefore without a word to anybody.
  #
  # The NA guard is not decoration: `NA %in% NA` is TRUE, so without it every
  # row still waiting for an identity would report itself as a duplicate.
  age <- suppressWarnings(as.numeric(ids))
  eldest <- list()
  for (i in order(age, ids, na.last = TRUE)) {
    key <- keys[[i]]
    # `[[` with an unmatched character subscript is NULL on a list, which is
    # what makes "the first one wins" a single line instead of a lookup.
    if (!is.na(key) && is.null(eldest[[key]])) {
      eldest[[key]] <- i
    }
  }
  repeated <- vapply(
    seq_along(keys),
    function(i) !is.na(keys[[i]]) && !identical(eldest[[keys[[i]]]], i),
    logical(1)
  )

  desired <- list()
  revoked <- list()
  errors <- list()
  lapsed <- character()

  for (i in seq_along(requests)) {
    if (!is_pair[[i]]) {
      next
    }

    if (repeated[[i]]) {
      errors[[ids[[i]]]] <- "DATO_COPPIA_DUPLICATA"
      next
    }

    # A revocation writes no last day, so the one the row still carries is
    # not validated: checked, a revoked row whose date had passed was refused
    # with `DATO_SCADENZA_NON_VALIDA` at every round, never reached the plan,
    # and the access it asked to remove stayed for good, because the date only
    # gets older. Dropped here, before the intake, so that it is neither
    # checked nor converted, and the revoke batch carries no expiration.
    request <- requests[[i]]
    if (identical(statuses[[i]], "revoked")) {
      request[["expiration"]] <- NULL
    }

    # A row carried out and unchanged keeps the last day it was carried out
    # with, passed or not. The question asked twice, so that the round knows
    # which rows passed only because of it.
    carried <- ids[[i]] %in% executed
    taken <- intake_request(request, executed = carried, today = today)
    if (length(taken[["errors"]]) > 0L) {
      errors[[ids[[i]]]] <- taken[["errors"]]
      next
    }

    entry <- taken[["request"]]
    entry[["record_id"]] <- ids[[i]]
    if (identical(statuses[[i]], "revoked")) {
      revoked[[length(revoked) + 1L]] <- entry
    } else {
      desired[[length(desired) + 1L]] <- entry
      if (carried && length(validate_request(request, today = today)) > 0L) {
        lapsed <- c(lapsed, ids[[i]])
      }
    }
  }

  list(desired = desired, revoked = revoked, errors = errors, lapsed = lapsed)
}


#' The closed vocabulary of identity verdicts
#'
#' What the round observed about the person a request names, never what somebody
#' should do about it. The distinction is the same one `outcome` makes: a
#' verdict, not an instruction.
#'
#' Six words, and they are exhaustive over the three questions the resolution
#' asks (how many accounts match the contact address, whether the composed
#' UPN is taken, and whether the one account matched can sign in):
#'
#' - one match: `existing`, or `created` when the account was not there when
#'   the row was last looked at;
#' - one match on a deactivated account: `disabled`;
#' - no match, composed UPN free: `absent`;
#' - no match, composed UPN taken: `collision`;
#' - more than one match: `ambiguous`.
#'
#' `absent` is the one the four approved on 2026-08-07 were missing, and its
#' absence was not an oversight: they assume resolving and creating are a single
#' act, so the case became `created` at once. It does not, and a state that can
#' last needs a name — for a creation that failed, and for the row a person is
#' still looking at.
#'
#' `disabled` is the sixth, and the last in the list so that the five the live
#' dictionary already carried keep their order. The channel never enables an
#' account, so the row waits for IT (`identity_stop_codes()`).
#'
#' Only the first two admit an action: the gate refuses a row whose verdict is
#' any of the other four, which is why the vocabulary being closed matters more
#' here than a vocabulary usually does. A revocation on a `disabled` account is
#' the one exception, and it is the round's (`provisioning_reconcile()`):
#' taking a right away does not need anybody to sign in.
#'
#' @return A character vector of the six verdicts.
#'
#' @keywords internal
identity_vocabulary <- function() {
  c("existing", "created", "absent", "collision", "ambiguous", "disabled")
}


#' Build the body that writes a resolved identity back into the register
#'
#' The twin of `outcome_payload()`, for the second family of fields the round
#' owns, and separate from it for the reason `register_import()` states in its
#' own refusal: the register's intent and what the round decided must not
#' travel together. The columns are fixed here rather than assembled by the
#' caller, so that a bug cannot rewrite what a person asked for.
#'
#' **Neither field is ever written without the other.** A username written
#' without the verdict that authorizes it is exactly the state this sub-project
#' exists to close: the channel today decides by looking at whether `username`
#' is non-empty, and nothing has ever put a verdict beside it.
#'
#' The invariant this establishes is **conditional**, and it is the same
#' condition the gate checks: *a username is authoritative if and only if
#' `identity` is `existing` or `created`*.
#'
#' It is conditional rather than absolute because a collision carries the
#' proposal of decision 11 — there is a determined value to show, and it is the
#' one a person has to act on, so keeping it out of the register would leave it
#' living only inside an e-mail. `disabled` carries the UPN of the account
#' found, which is the account IT has to enable. On `absent` and `ambiguous`
#' there is nothing to propose and the username is empty. What the referent
#' had typed does not survive the resolution either way; REDCap's Logging
#' keeps it.
#'
#' @param record_id The register record to write to.
#' @param username The confirmed UPN, the proposal of a collision, or `""`.
#' @param identity One of the six verdicts, or `""` for a row the resolution
#'   stopped. The empty string is not a missing value here: it is the verdict
#'   "not resolved", and it has to be writable, or a row that stops would keep
#'   the username it earned when it still resolved — which is precisely the
#'   value that has become false.
#'
#' @return A one-row data frame with exactly the identity columns.
#'
#' @keywords internal
identity_payload <- function(record_id, username, identity) {
  stopifnot(
    is.character(record_id), length(record_id) == 1L,
    is.character(username), length(username) == 1L,
    is.character(identity), length(identity) == 1L
  )

  if (!(identity %in% c(identity_vocabulary(), ""))) {
    stop(
      "identity_payload(): \"", identity,
      "\" is not one of the six verdicts, nor the empty one a stopped row ",
      "carries. The six are ",
      paste(identity_vocabulary(), collapse = ", "), ".",
      call. = FALSE
    )
  }

  data.frame(
    record_id = record_id,
    username = username,
    identity = identity,
    stringsAsFactors = FALSE
  )
}


#' The closed vocabulary of outcomes
#'
#' Six words, and the register's `outcome` field offers exactly these. Kept in
#' one place because two readers already need it — the payload builder, which
#' refuses anything else, and the run record, which carries one counter per
#' word. A second copy would let the two drift, and the drift would show as a
#' counter that silently stops counting a word somebody added.
#'
#' `held` is the one that is neither a state nor a fault. The other five split
#' in two: three say where the row is (`pending`, `applied`, `simulated`) and
#' two say what went wrong and therefore who hears about it — `data_error` to
#' whoever filed the row, `transport_error` to us. A row modified after it was
#' applied is a third thing: nothing went wrong, and the round stopped on
#' purpose until somebody approves the change. Filing it under either `_error`
#' would send an alarm to a person with nothing to fix, and `pending` would say
#' nobody has looked at it yet.
#'
#' @return A character vector of the six outcomes.
#'
#' @keywords internal
outcome_vocabulary <- function() {
  c(
    "pending", "applied", "data_error", "transport_error", "simulated",
    "held"
  )
}


#' Build the body that writes an outcome back into the register
#'
#' The register holds two kinds of field and they must never mix. What a person
#' asked for is intent; what happened is observation. This body carries only the
#' second, and the columns are fixed here rather than assembled from the caller
#' so that a bug cannot rewrite intent: without that separation a repeated
#' transport error could switch off legitimate requests, and nobody could tell
#' "a person removed it" from "a bug removed it".
#'
#' `applied_as` is meant to carry what the channel **read back** after writing,
#' not the return code. An outcome that only said "no error" would be the same
#' thing as the four spike cases that reported `true` while doing something
#' else.
#'
#' @param record_id The register record to write to.
#' @param outcome One of `"pending"`, `"applied"`, `"data_error"`,
#'   `"transport_error"`, `"simulated"`.
#' @param detail Error codes or a human-readable note.
#' @param at When the outcome was recorded, as `YYYY-MM-DD HH:MM`.
#' @param applied_as What the re-read found.
#'
#' @return A one-row data frame with exactly the outcome columns.
#'
#' @keywords internal
outcome_payload <- function(record_id,
                            outcome,
                            detail = "",
                            at = "",
                            applied_as = "") {
  vocabulary <- outcome_vocabulary()
  stopifnot(
    is.character(record_id), length(record_id) == 1L,
    is.character(outcome), length(outcome) == 1L, outcome %in% vocabulary
  )

  data.frame(
    record_id = record_id,
    outcome = outcome,
    outcome_detail = as.character(detail),
    outcome_at = as.character(at),
    applied_as = as.character(applied_as),
    stringsAsFactors = FALSE
  )
}
