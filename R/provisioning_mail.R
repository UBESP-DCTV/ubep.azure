#' Turn the register's UTC stamp into the hour a person in Rome reads
#'
#' The register keeps UTC, which is the machine's truth and the one value the
#' comparison in `round_changed()` ignores by design. A person reading a mail
#' does not hold that convention, and the field test measured the cost: two
#' hours counted three times as latency before somebody read the code.
#'
#' The conversion belongs here, in the text a person reads, and not in the
#' field the code compares.
#'
#' @param at The register's `outcome_at`, `"%Y-%m-%d %H:%M"` in UTC.
#'
#' @return The same moment in Italian civil time, or `NA_character_` if `at`
#'   does not parse -- a wrong hour is worse than a missing one.
#'
#' @keywords internal
mail_local_time <- function(at) {
  stopifnot(is.character(at), length(at) == 1L)

  moment <- as.POSIXct(at, tz = "UTC", format = "%Y-%m-%d %H:%M")
  if (is.na(moment)) {
    return(NA_character_)
  }

  format(moment, "%Y-%m-%d %H:%M", tz = "Europe/Rome")
}


#' The last day a new account's first sign-in is promised
#'
#' A key handed over for a new account is valid for at least 60 days from the
#' creation of the account, or from the last reset by IT; after that it may no
#' longer work. The welcome and the mail of the keys tell a date, and this
#' is the one place it is computed.
#'
#' The day the account was born in the calendar of Rome, plus 59. Rome because
#' that is the day the person lives in: an account born at 23:30 UTC is born
#' the next day for them. 59 and not 60 because "by" a date is read as "up to
#' that day included", while the key can stop working at any hour of the
#' sixtieth day. Written `YYYY-MM-DD`, like every other date the messages
#' carry, which reads the same in both languages.
#'
#' It counts from the birth of the account and not from the round: the round
#' reads its clock before it sweeps, and the account is born minutes later.
#'
#' @param created_at The moment the account was born, as Graph writes
#'   `createdDateTime`: ISO 8601 in UTC, `2026-10-23T10:00:00Z`, with or
#'   without fractions of a second. Nothing may follow the final `Z`: an
#'   offset read as UTC would move the birth by hours, and the date with it.
#'
#' @return The date as `YYYY-MM-DD`, or `NA_character_` if `created_at` is not
#'   in that form: a wrong deadline is worse than a missing one.
#'
#' @keywords internal
mail_first_signin_deadline <- function(created_at) {
  if (is.null(created_at) || length(created_at) != 1L || is.na(created_at)) {
    return(NA_character_)
  }

  # Anchored at both ends: `as.POSIXct()` with a format ignores whatever
  # follows the part it reads, so `+02:00` after the seconds would be read as
  # UTC and the date could come one day late.
  utc <- "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?Z$"
  if (!grepl(utc, as.character(created_at))) {
    return(NA_character_)
  }

  moment <- as.POSIXct(
    sub("Z$", "", as.character(created_at)),
    tz = "UTC", format = "%Y-%m-%dT%H:%M:%OS"
  )
  if (is.na(moment)) {
    return(NA_character_)
  }

  born <- as.Date(format(moment, "%Y-%m-%d", tz = "Europe/Rome"))
  format(born + 59L, "%Y-%m-%d")
}


#' Say a value, or say why it is not there
#'
#' REDCap has no conditional piping, so the alert bodies gave every field a
#' line of its own and explained in prose that an empty one meant something.
#' Composing here, the empty case can change the sentence instead, which is a
#' large part of why the text moved out of REDCap at all.
#'
#' @param value The field as the register carries it.
#' @param absent What to say when it carries nothing.
#'
#' @return One string, never empty.
#'
#' @keywords internal
mail_said_or <- function(value, absent) {
  value <- if (is.null(value) || is.na(value)) "" else as.character(value)
  if (nzchar(value)) value else absent
}


#' Greet a person by first name, or without one
#'
#' A greeting that prints the field as it comes writes "Ciao NA," for a missing
#' name and breaks the line when the name carries a newline. Whitespace inside
#' the name collapses to one space, and a name that is missing, empty or only
#' whitespace leaves the bare greeting, without a stray space before the comma.
#'
#' @param word The greeting word, in the language of the message.
#' @param first_name The person's first name, from the row.
#'
#' @return One string: the word, the cleaned name when there is one, a comma.
#'
#' @keywords internal
mail_greeting <- function(word, first_name) {
  nome <- mail_clean_first_name(first_name)
  if (nzchar(nome)) paste0(word, " ", nome, ",") else paste0(word, ",")
}


#' The first name of a person as a greeting can print it
#'
#' The cleaning `mail_greeting()` does, on its own: white space inside the
#' name, a line break included, becomes one space, and a name that is missing
#' or only white space is empty.
#'
#' @param first_name The person's first name, from the row.
#'
#' @return One string, possibly empty.
#'
#' @keywords internal
mail_clean_first_name <- function(first_name) {
  trimws(gsub("[[:space:]]+", " ", mail_said_or(first_name, "")))
}


#' The greeting of a mail to a person, for `mail_frame()`
#'
#' "Ciao Anna" and "Hi Anna", with no comma, since `mail_frame()` joins the
#' two with " // " and writes "(English below)". A missing name leaves the
#' bare "Ciao" and "Hi".
#'
#' @param first_name The person's first name, from the row.
#'
#' @return A character vector named `it` and `en`.
#'
#' @keywords internal
mail_person_greeting <- function(first_name) {
  nome <- mail_clean_first_name(first_name)
  c(
    it = trimws(paste("Ciao", nome)),
    en = trimws(paste("Hi", nome))
  )
}


#' The two closing lines of every channel mail
#'
#' The sign-off and the line that says the message is automatic, each in
#' Italian and in English on the same line.
#'
#' @format A character vector of length 2.
#'
#' @keywords internal
MAIL_CLOSING <- c( # nolint: object_name_linter. A constant, in capitals.
  "Ciao, cheers,",
  "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
)


#' Put a message in Italian and in English between the English markers
#'
#' The English text goes between `=== ENGLISH START ===` and
#' `=== ENGLISH END ===`, with two blank lines around each marker, so that a
#' reader (or a filter) that wants only one language finds the cut at once.
#' There is no greeting and no sign-off: the monthly report wraps its own body
#' with this and keeps its own head and tail.
#'
#' @param it,en The Italian and the English text, one string each.
#'
#' @return One string.
#'
#' @keywords internal
mail_bilingual_body <- function(it, en) {
  stopifnot(
    is.character(it), length(it) == 1L,
    is.character(en), length(en) == 1L
  )
  paste(
    it, "", "", "=== ENGLISH START ===", "", "", en, "", "",
    "=== ENGLISH END ===",
    sep = "\n"
  )
}


#' The whole body of a channel mail
#'
#' Greeting, an optional TL;DR, the bilingual body
#' (`mail_bilingual_body()`), an optional line for questions and the closing
#' (`MAIL_CLOSING`), in this order. The greeting reads
#' `<it> // <en> (English below)`, the Italian and the English greeting. The
#' TL;DR is a block of one line per entry, each "it // en", closed by a rule
#' line; without entries there is no block and no rule, since a rule that
#' closes nothing is noise.
#'
#' @param it,en The Italian and the English text of the body.
#' @param greeting A named character vector with `it` and `en`: the greeting
#'   in each language, comma included when the caller wants one.
#' @param tldr `NULL`, or a list of named character vectors with `it` and
#'   `en`, one per TL;DR line.
#' @param reply `NULL`, or a named character vector with `it` and `en`: the
#'   line placed before the closing.
#'
#' @return One string: the whole body.
#'
#' @keywords internal
mail_frame <- function(it,
                       en,
                       greeting = c(it = "Ciao", en = "Hi"),
                       tldr = NULL,
                       reply = NULL) {
  has_both <- function(x) is.character(x) && all(c("it", "en") %in% names(x))
  stopifnot(
    has_both(greeting),
    is.null(tldr) || is.list(tldr),
    is.null(reply) || has_both(reply)
  )
  # Said here, with the entry's place: otherwise the first entry without a
  # language fails deep in the paste with "subscript out of bounds".
  senza <- which(!vapply(tldr, has_both, logical(1L)))
  if (length(senza) > 0L) {
    stop(
      "mail_frame(): the TL;DR entry ", senza[[1L]], " is not a character ",
      "vector with `it` and `en`.",
      call. = FALSE
    )
  }

  # One "it // en" line, whatever the pair carries.
  bilingue <- function(pair) paste0(pair[["it"]], " // ", pair[["en"]])

  testa <- paste0(bilingue(greeting), " (English below)")

  blocco <- if (length(tldr) > 0L) {
    c(
      "-- TL;DR --", "",
      paste0("- ", vapply(tldr, bilingue, character(1L))),
      "", "------------", ""
    )
  }

  coda <- c(
    if (!is.null(reply)) c(bilingue(reply), ""),
    MAIL_CLOSING
  )

  paste(
    c(testa, "", blocco, mail_bilingual_body(it, en), "", "", coda),
    collapse = "\n"
  )
}


#' Whether the expiration a read-back carries is reached on the day of a round
#'
#' The stored expiration is the day after the last day of access, so it is
#' reached when it is not later than the day of the round: REDCap denies
#' access when `expiration <= TODAY`, and its TODAY is the date in Rome,
#' `redcap_today()`. The day is the one in Rome of the instant `at`, not the
#' clock of whoever composes the message, so the same row says the same
#' thing whenever it is read and the tests do not depend on the machine.
#' The round takes the date it hands to `validate_request()`, the choice of
#' `lapsed` and the gate from the same instant, `at`, so between 22:00 and
#' 24:00 UTC, when the date in Rome is already the next day, the message
#' and the gate agree with REDCap. A round whose day in Rome turns before
#' it writes to an instance acts on nothing there. One whose day turns
#' after the write, while its messages leave, still tells them on the day
#' of `at`, the day the access was granted.
#'
#' @param applied_as The row's read-back, `role_name=...; dag_name=...;
#'   expiration=...`.
#' @param at The time of the round, `"%Y-%m-%d %H:%M"` in UTC. A bare date
#'   is read as the day itself.
#'
#' @return `TRUE` when both carry a date and the expiration is not later than
#'   the day of `at`; `FALSE` otherwise, which is the answer for every row
#'   that says nothing readable.
#'
#' @keywords internal
mail_expiration_reached <- function(applied_as, at) {
  day <- "[0-9]{4}-[0-9]{2}-[0-9]{2}"
  if (length(applied_as) != 1L || is.na(applied_as) ||
        length(at) != 1L || is.na(at)) {
    return(FALSE)
  }
  expiration <- regmatches(
    applied_as, regexec(paste0("(?:^|; )expiration=(", day, ")(?:;|$)"),
                        applied_as, perl = TRUE)
  )[[1L]]
  today <- regmatches(
    at, regexec(paste0("^(", day, ")(?: |$)"), at)
  )[[1L]]
  if (length(expiration) != 2L || length(today) != 2L) {
    return(FALSE)
  }
  expiration <- as.Date(expiration[[2L]], format = "%Y-%m-%d")
  instant <- as.POSIXct(at, format = "%Y-%m-%d %H:%M", tz = "UTC")
  today <- if (is.na(instant)) {
    as.Date(today[[2L]], format = "%Y-%m-%d")
  } else {
    redcap_today(instant)
  }
  !is.na(expiration) && !is.na(today) && expiration <= today
}


#' Who the round's mail to a row's referent goes to
#'
#' The row's owner: who the creation log names as having made the row, until
#' an approved change by another referent hands it over, which the log holds
#' as a write of `owned_by` by the channel's account. The round settles it
#' from the log and passes it on as `owner`. It is the only one whose
#' approval of a change counts, IT aside; the scope gate judges whoever wrote
#' what the round carries out, which is the owner only when nobody else
#' changed the row. Every message the round sends to whoever asked goes
#' there: the mail of the round, with the row's outcome whatever it is, and
#' the mail of the keys, with the key of an account just made.
#'
#' Not `requested_by`. On the form `@USERNAME` fills it in and the two agree;
#' the Data Import Tool writes it as the CSV has it (measured on 2026-09-02
#' and again on 2026-10-16), and the round does not write it back. Sent to
#' that field, an import that left it empty lost the key and the outcome, and
#' one naming another address sent both there, to the person themselves if
#' the file said so, against the rule that the key stays with the referent.
#'
#' And there is no fallback to it. Once a row can change hands, a fallback
#' would write to a former owner, the one person who should no longer hear
#' about the row. An empty owner means the round could not settle it, and
#' the row then goes in the mail of the round to IT alone, which says so
#' (see `mail_round()`). That
#' happens on a sweep of the tenant that failed, which asks no log; on a
#' creation log or an owners' log that could not be read; on a round with no
#' row to judge, which asks neither; on a creation log that does not name the
#' row; and on an owner the log cannot say, `log_owner()`, as when a write of
#' `owned_by` with no author stands above the channel's. No key reaches
#' anybody then: a row whose owner the log does not name stops at the gate
#' on `TRASPORTO_AUTORE_NON_LEGGIBILE`, and nobody is made for it.
#'
#' @param row One register row as a list, with this round's outcome and the
#'   `owner` the round settled.
#'
#' @return One address, possibly empty.
#'
#' @keywords internal
mail_referent <- function(row) {
  stopifnot(is.list(row))

  mail_said_or(row[["owner"]], "")
}


#' Say where the access message reaches the person
#'
#' To `contact_email`, as the welcome, when it is outside the tenant's
#' domain. When it is inside, decision 12 makes it the UPN, and the UPN is not
#' where the person reads mail: for most accounts of the tenant it has no
#' mailbox, Exchange Online refuses the message ("550 5.4.1 Recipient address
#' rejected: Access denied"), and the mail service then suppresses the
#' address and drops every later send to it in silence, while it still
#' answers 202 and `accessi_recapitati` still counts it. So the message goes,
#' decided on 2026-11-10, to the account's mailbox and to its first external
#' address, both read by the sweep (`directory_mailboxes()`) and carried here
#' by `identified`: to both in one message when both are there, the same
#' address once.
#'
#' Nothing when neither is: the caller then puts the access in the mail of
#' the round of the row's owner, who tells the person (`mail_round()`).
#' Never the UPN alone, for the reason above.
#'
#' A row that does not carry the two fields is another case, and not the
#' same as one that carries them empty: the round did not say where the
#' account reads mail, so nobody knows it has nowhere. `NULL` says so, and
#' the caller loses the message, as a row without an address loses it, rather
#' than tell the referent something nobody read.
#'
#' @param row One register row as a list, with `mailbox` and `external` as
#'   the round settled them.
#' @param domain The tenant's verified domain, as `identity_internal()` takes
#'   it.
#'
#' @return A character vector: the contact as written when it is external,
#'   possibly empty; otherwise the mailbox and the external address that are
#'   there, without duplicates, possibly none. `NULL` for an internal contact
#'   on a row that does not carry `mailbox` or `external`.
#'
#' @keywords internal
mail_access_recipients <- function(row, domain = "ubep.unipd.it") {
  stopifnot(is.list(row))

  contact <- mail_said_or(row[["contact_email"]], "")
  if (!identity_internal(contact, domain)) {
    return(contact)
  }

  # Not read is not empty: a row whose addresses the round did not carry
  # here has nobody known to write to, and the line the referent would read
  # ("neither a mailbox nor an external address") would be a guess.
  if (is.null(row[["mailbox"]]) || is.null(row[["external"]])) {
    return(NULL)
  }

  candidates <- trimws(c(
    mail_said_or(row[["mailbox"]], ""), mail_said_or(row[["external"]], "")
  ))
  candidates <- candidates[nzchar(candidates)]
  candidates[!duplicated(tolower(candidates))]
}


#' Say where an instance opens, from the host the inventory names
#'
#' The host is the one `provisioning_reconcile()` already holds, read from the
#' inventory on the machine: the address is not composed from `server` and is
#' not written anywhere in this repository. The scheme and the trailing slashes
#' are dropped first, as `module_call()` drops them, so a host the instances
#' answer on cannot turn into an address nobody can open.
#'
#' @param host The instance's host, optionally followed by the path REDCap is
#'   mounted under.
#'
#' @return The address as a person opens it, or `NULL` when there is no host.
#'
#' @keywords internal
mail_instance_url <- function(host) {
  if (is.null(host) || length(host) != 1L || is.na(host) || !nzchar(host)) {
    return(NULL)
  }
  base <- sub("^[A-Za-z][A-Za-z0-9+.-]*://", "", as.character(host))
  base <- sub("/+$", "", base)
  if (!nzchar(base)) {
    return(NULL)
  }
  paste0("https://", base, "/")
}


#' Whether a deadline was handed over, so that a message can say it
#'
#' @param deadline What `mail_first_signin_deadline()` returned, or `NULL`.
#'
#' @return `TRUE` when there is a date to print.
#'
#' @keywords internal
mail_has_deadline <- function(deadline) {
  !is.null(deadline) && length(deadline) == 1L && !is.na(deadline) &&
    nzchar(deadline)
}


#' The attachments the welcome carries, as approved
#'
#' The work instruction on the first sign-in (UBEP-WI_004b, version 01.01), in
#' Italian and in English, as PDF. They sit in `inst/extdata/benvenuto/`, and
#' this is where the approved version is fixed: the file in the package, the
#' name the recipient sees, the media type and the SHA-256 of the bytes.
#' Another version of the document is another file, another name here and
#' another hash, in the same commit as the change to the test that repeats
#' them.
#'
#' @param dir The folder the files are looked for in; the installed package's
#'   `extdata/benvenuto` by default.
#'
#' @return A list of attachments, each a list with `file`, `path`, `name`,
#'   `type` and `sha256`; `path` is where the file is expected, whether or not
#'   it is there (`mail_welcome_attachments_check()` says that).
#'
#' @keywords internal
mail_welcome_attachments <- function(
  dir = system.file("extdata", "benvenuto", package = "ubep.azure")
) {
  approvati <- list(
    list(
      file = "UBEP-WI_004b_01.01-PRIMO_ACCESSO_REDCAP.pdf",
      name = "Istruzioni primo accesso REDCap (UBEP-WI_004b 01.01).pdf",
      type = "application/pdf",
      sha256 = paste0(
        "461046ff725f025819fca4c1f88b2d9f2eda121d7b60d7c358783583ca02e6f5"
      )
    ),
    list(
      file = "UBEP-WI_004b_01.01-PRIMO_ACCESSO_REDCAP-EN.pdf",
      name = "REDCap first access instructions (UBEP-WI_004b 01.01).pdf",
      type = "application/pdf",
      sha256 = paste0(
        "a4b8cd0169c0e06a82e4df99438dd093625052f9b4f25ee8d1ba827f47b277ba"
      )
    )
  )
  lapply(approvati, function(allegato) {
    allegato[["path"]] <- file.path(dir, allegato[["file"]])
    allegato
  })
}


#' Check that the welcome's attachments are there and are the approved ones
#'
#' Every approved file has to exist and to have the approved SHA-256. It
#' stops at the first that does not, naming the file, so that the runner can
#' refuse to start a round: an account born without its instructions costs
#' more than a round that did not run.
#'
#' @inheritParams mail_welcome_attachments
#'
#' @return `TRUE`, invisibly, or an error.
#'
#' @keywords internal
mail_welcome_attachments_check <- function(
  dir = system.file("extdata", "benvenuto", package = "ubep.azure")
) {
  for (allegato in mail_welcome_attachments(dir)) {
    if (!file.exists(allegato[["path"]])) {
      stop(
        "allegato del benvenuto mancante: ", allegato[["file"]], ".",
        call. = FALSE
      )
    }
    # A file that is there and cannot be read stops naming the file, as
    # `mail_attachment_json()` does: `readBin()` alone says "cannot open the
    # connection", and the runner would repeat it without the file.
    bytes <- tryCatch(
      readBin(
        allegato[["path"]], what = "raw", n = file.size(allegato[["path"]])
      ),
      error = function(e) NULL,
      warning = function(w) NULL
    )
    if (is.null(bytes)) {
      stop(
        "allegato del benvenuto non leggibile: ", allegato[["file"]], ".",
        call. = FALSE
      )
    }
    trovato <- unclass(as.character(openssl::sha256(bytes)))
    if (!identical(trovato, allegato[["sha256"]])) {
      stop(
        "allegato del benvenuto diverso dall'approvato: ", allegato[["file"]],
        " (sha256 trovato ", trovato, ", approvato ", allegato[["sha256"]],
        ").",
        call. = FALSE
      )
    }
  }
  invisible(TRUE)
}


#' Tell a person an account now exists for them, and what stands in the way
#'
#' The welcome, in the bilingual form of `mail_frame()`: the subject is
#' `[REDCap] Il tuo account UBEP // Your UBEP account: <upn>`, a TL;DR says who
#' sends the key and by when to sign in, and the body is Italian first and
#' English after.
#'
#' It carries no way in, and that is the decision rather than an omission:
#' `contact_email` is chosen by whoever fills the form and verified by nobody,
#' so a secret sent there would let anyone who can file a request have an
#' account born in the tenant and its key delivered to an address of their own
#' choosing. The owner who asked for the account sends it instead; this
#' message says so, and names them as `mail_referent()` does: the owner the
#' log settled, who receives the key, and not `requested_by`. Without an owner
#' it describes them ("il referente che ha chiesto l'account"), in the TL;DR,
#' in the sentence on the key, in the one on the deadline and in the closing,
#' so that no sentence is left without its subject.
#'
#' It does name the instance, as the address REDCap opens at, and that is the
#' same decision read from the other side. A message without a secret can carry
#' the context, and of the two messages a creation sends this is the one that
#' can: the mail of the keys carries none of it, because context is what
#' makes a key spendable. It also says that another message will come when
#' access to the project is ready, normally within four hours, which is the
#' cadence of the round. Without an address the message still leaves, without
#' that line, the address and the promise: the four hours are about the
#' instance the address names, and a missing address is no reason to lose the
#' message.
#'
#' After the sentence on the key it gives the date the first sign-in has to
#' happen by: the key is valid for at least 60 days from the creation of the
#' account, and the date is `mail_first_signin_deadline()`. The same sentence
#' says what happens after it: the key stops working, and an account nobody
#' signed in to is deactivated, never deleted, and then the person writes to
#' the owner. No other date and no other way: one date, one thing to do.
#' Without a date there is no such sentence, and the TL;DR says only who sends
#' the key.
#'
#' It lists the three things the first sign-in asks. The e-mail address of
#' the person's own that Entra asks for after Authenticator, to recover the
#' password, is said in the first item, with the second factor (decided on
#' 2026-11-25): the items stay three, as in the work instruction on the
#' first sign-in.
#'
#' After the items, in a sentence of their own and in each language, it says
#' that the work instruction on the first sign-in (UBEP-WI_004b) is attached,
#' in Italian and in English (0.31.0): the files are `attachments` of the
#' result, and the sentence is not one of the steps. An attachment does not
#' expire and asks for no sign-in, which a link to the shared drive does not
#' offer a person who has no account yet.
#'
#' It closes by sending the person to the owner first and to IT second.
#'
#' @param row One register row as a list.
#' @param upn The account's user principal name, as created.
#' @param url The address the row's instance opens at, from
#'   `mail_instance_url()`; `NULL`, `NA` or empty leaves it out.
#' @param deadline The date of the first sign-in, from
#'   `mail_first_signin_deadline()`; `NULL`, `NA` or empty leaves the date
#'   and the sentence on it out.
#'
#' @return A list with `subject`, `body` and `attachments`: the two files of
#'   the work instruction on the first sign-in, as
#'   `mail_welcome_attachments()` fixes them (`path`, `name`, `type`).
#'
#' @keywords internal
mail_welcome_message <- function(row, upn, url = NULL, deadline = NULL) {
  stopifnot(
    is.list(row), is.character(upn), length(upn) == 1L, nzchar(upn),
    is.null(url) || length(url) == 1L,
    is.null(deadline) || length(deadline) == 1L
  )

  referente <- mail_said_or(mail_referent(row), "")
  con_data <- mail_has_deadline(deadline)
  con_indirizzo <- !(is.null(url) || is.na(url) || !nzchar(url))

  # Who sends the key and whom to write to, worded to stand with or without
  # an owner: a missing one is described, never left as an empty slot.
  chi <- if (nzchar(referente)) {
    list(
      invia_it = paste0(
        "te la manda ", referente, ", che ha chiesto l'account per te"
      ),
      invia_en = paste0(
        referente, ", who requested the account for you, will send it to you"
      ),
      tldr_it = paste0("te la manda ", referente),
      tldr_en = paste0(referente, " will send you the key"),
      scrivi_it = paste0("a ", referente),
      scrivi_en = referente
    )
  } else {
    list(
      invia_it = "te la manda il referente che ha chiesto l'account per te",
      invia_en = paste0(
        "the referent who requested the account for you will send it to you"
      ),
      tldr_it = "te la manda il referente che ha chiesto l'account",
      tldr_en = "The referent who requested the account will send you the key",
      scrivi_it = "al referente che ha chiesto l'account per te",
      scrivi_en = "the referent who requested the account for you"
    )
  }

  tldr <- list(c(
    it = paste0(
      "La chiave per entrare ", chi[["tldr_it"]],
      if (con_data) paste0(": primo accesso entro il ", deadline), "."
    ),
    en = paste0(
      chi[["tldr_en"]],
      if (con_data) paste0(": first sign-in by ", deadline), "."
    )
  ))

  it <- c(
    "\u00c8 stato creato per te un account UBEP, per entrare in REDCap.",
    "",
    paste0("Nome utente: ", upn),
    if (con_indirizzo) paste0("REDCap si apre da: ", url),
    "",
    paste0(
      "La chiave d'ingresso, cio\u00e8 la password per il primo accesso, non ",
      "\u00e8 in questa mail: ",
      chi[["invia_it"]], "."
    ),
    "",
    if (con_data) {
      c(
        paste0(
          "Fai il primo accesso entro il ", deadline, ". Dopo quella data la ",
          "chiave non vale pi\u00f9, e senza primo accesso l'account viene ",
          "disattivato (non cancellato): scrivi allora ", chi[["scrivi_it"]],
          "."
        ),
        ""
      )
    },
    "Al primo accesso ti verranno chiesti, in quest'ordine:",
    "",
    paste0(
      "- un secondo fattore di autenticazione, con un tuo dispositivo, e un ",
      "tuo indirizzo di posta per recuperare la password;"
    ),
    "- i tuoi dati di base, in un modulo;",
    "- la conferma del tuo indirizzo di posta, con un link di REDCap.",
    "",
    paste0(
      "I passi sono nelle istruzioni allegate (UBEP-WI_004b), in italiano e ",
      "in inglese."
    ),
    "",
    if (con_indirizzo) {
      c(
        paste0(
          "Quando l'accesso al progetto sar\u00e0 pronto ti arriver\u00e0 ",
          "un'altra mail, di norma entro quattro ore."
        ),
        ""
      )
    },
    paste0(
      "Per qualunque problema scrivi prima ", chi[["scrivi_it"]], ". Se non ",
      "ricevi risposta, rispondi a questa mail: arriva a IT."
    )
  )

  en <- c(
    "A UBEP account has been created for you, to use REDCap.",
    "",
    paste0("Username: ", upn),
    if (con_indirizzo) paste0("REDCap opens at: ", url),
    "",
    paste0(
      "The sign-in key, the password for your first sign-in, is not in this ",
      "e-mail: ", chi[["invia_en"]], "."
    ),
    "",
    if (con_data) {
      c(
        paste0(
          "Sign in for the first time by ", deadline, ". After that date the ",
          "key no longer works, and if you never sign in the account is ",
          "deactivated (not deleted): then write to ", chi[["scrivi_en"]], "."
        ),
        ""
      )
    },
    "At your first sign-in you'll be asked for these, in this order:",
    "",
    paste0(
      "- a second authentication factor, with a device of your own, and an ",
      "e-mail address of yours to recover your password;"
    ),
    "- your basic details, in a form;",
    "- confirmation of your e-mail address, through a link from REDCap.",
    "",
    paste0(
      "The steps are in the attached instructions (UBEP-WI_004b), in Italian ",
      "and English."
    ),
    "",
    if (con_indirizzo) {
      c(
        paste0(
          "When your access to the project is ready, you'll get another ",
          "e-mail, normally within four hours."
        ),
        ""
      )
    },
    paste0(
      "For any problem, write first to ", chi[["scrivi_en"]], ". If you get ",
      "no answer, reply to this e-mail: it reaches IT."
    )
  )

  list(
    subject = paste0(
      "[REDCap] Il tuo account UBEP // Your UBEP account: ", upn
    ),
    body = mail_frame(
      paste(it, collapse = "\n"), paste(en, collapse = "\n"),
      greeting = mail_person_greeting(row[["first_name"]]), tldr = tldr
    ),
    attachments = lapply(
      mail_welcome_attachments(),
      function(allegato) allegato[c("path", "name", "type")]
    )
  )
}


#' Tell a person they now have access to a project
#'
#' The second message of a creation, and the one that carries the context the
#' welcome leaves out on purpose: which project, on which instance, with which
#' role and group, until when. It carries no secret and no way in, so it can
#' say all of it. The key travels to the owner in the mail of the keys
#' (`mail_keys_message()`), which says none of this.
#'
#' The last day is the register's `expiration`, the day the request wrote, and
#' not the day REDCap stores. REDCap's expiration is the first day without
#' access, one day later than the last day the person has it
#' (`to_redcap_expiration()`), and the value in `applied_as` is that stored
#' one: printed as "last day" it would
#' promise a day more than the person gets.
#'
#' The project is named by its number and not by its title. The title is
#' written by whoever builds the project, the register does not hold it, and
#' fetching it would add a call to REDCap to a message whose job is to leave.
#'
#' The message is in the bilingual form of `mail_frame()`: the subject is
#' `[REDCap] Hai accesso al progetto <project> su <server> // You have access
#' to project <project> on <server>`, which already says all that a TL;DR
#' would, so it has none. It
#' names the owner as who requested the access and answers for the project;
#' without one it describes them ("il referente che ha chiesto il tuo
#' accesso"), so a missing owner costs no message. A `Gruppo:` line goes
#' under the role when the request has a group, the address line only when
#' there is an address. When the request has no last day the line says that
#' the access does not expire, as it always did.
#'
#' A person whose account has neither a mailbox nor an external address
#' (`mail_access_recipients()`) gets no message: `mail_round()` puts the
#' access in the mail of the round of the row's owner instead, for them to
#' tell the person (`mail_round_line()` with `relay`).
#'
#' @param row One register row as a list.
#' @param url The address the row's instance opens at, from
#'   `mail_instance_url()`; `NULL`, `NA` or empty leaves the line out.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_access_message <- function(row, url = NULL) {
  stopifnot(is.list(row), is.null(url) || length(url) == 1L)

  referente <- mail_said_or(mail_referent(row), "")
  server <- row[["server"]]
  pid <- row[["project_id"]]
  gruppo <- mail_said_or(row[["dag_name"]], "")
  scadenza <- mail_said_or(row[["expiration"]], "")
  indirizzo <- !(is.null(url) || is.na(url) || !nzchar(url))

  # Without an owner a description in their place, so the sentence keeps its
  # subject.
  chi <- if (nzchar(referente)) {
    list(
      it = paste0(
        "a ", referente, ", che ha chiesto il tuo accesso e risponde del ",
        "progetto"
      ),
      en = paste0(
        referente, ", who requested your access and is responsible for the ",
        "project"
      )
    )
  } else {
    list(
      it = paste0(
        "al referente che ha chiesto il tuo accesso e risponde del progetto"
      ),
      en = paste0(
        "the referent who requested your access and is responsible for the ",
        "project"
      )
    )
  }

  it <- c(
    paste0("Ora hai accesso in REDCap al progetto ", pid, " su ", server, "."),
    "",
    if (indirizzo) paste0("REDCap si apre da: ", url),
    paste0("Ruolo: ", row[["role_name"]]),
    if (nzchar(gruppo)) paste0("Gruppo: ", gruppo),
    if (nzchar(scadenza)) {
      paste0("Ultimo giorno di accesso: ", scadenza)
    } else {
      "Ultimo giorno di accesso: nessuno, l'accesso non scade."
    },
    "",
    paste0(
      "Per qualunque problema scrivi prima ", chi[["it"]], ". Se non ricevi ",
      "risposta, rispondi a questa mail: arriva a IT."
    )
  )

  en <- c(
    paste0(
      "You now have access in REDCap to project ", pid, " on ", server, "."
    ),
    "",
    if (indirizzo) paste0("REDCap opens at: ", url),
    paste0("Role: ", row[["role_name"]]),
    if (nzchar(gruppo)) paste0("Group: ", gruppo),
    if (nzchar(scadenza)) {
      paste0("Last day of access: ", scadenza)
    } else {
      "Last day of access: none, the access does not expire."
    },
    "",
    paste0(
      "For any problem, write first to ", chi[["en"]], ". If you get no ",
      "answer, reply to this e-mail: it reaches IT."
    )
  )

  list(
    subject = paste0(
      "[REDCap] Hai accesso al progetto ", pid, " su ", server,
      " // You have access to project ", pid, " on ", server
    ),
    body = mail_frame(
      paste(it, collapse = "\n"), paste(en, collapse = "\n"),
      greeting = mail_person_greeting(row[["first_name"]])
    )
  )
}


#' The text a referent copies into a new e-mail to the person, with the key
#'
#' Proposed by the coordinator of the referents on 2026-11-19 and decided the
#' same day: with written steps for the first sign-in many people get in who
#' would not with the welcome alone, so the mail of the keys brings them
#' ready, one text per language, for the referent to copy. It carries the
#' person's first name, the key, the date of the first sign-in and the steps,
#' and nothing of the context: no instance address, no project, no username.
#' Those reach the person in the welcome and, for the project, in My Projects
#' when the access e-mail arrives; the text says where to find them. Key and
#' context do not travel together.
#'
#' The mails the text names are cited with their subject, `[REDCap] Il tuo
#' account UBEP` and `[REDCap] Hai accesso al progetto`, and the date of the
#' first sign-in comes first in the sentence that says where the welcome is,
#' so that without a date the sentence simply starts later.
#'
#' The steps are those of the work instruction on the first sign-in, cut to
#' what a person needs on the day, with three choices made there: a private
#' window always, the second factor with `Microsoft Authenticator`, through
#' `Verified IDs` and `Scan QR code`, and `Yes` to `Stay signed in?`.
#' The self-service reset asks for two methods, Authenticator and an e-mail
#' address confirmed with a code, and no longer accepts a phone, so after
#' Authenticator the person gives an address of their own (decided on
#' 2026-11-24, seen on a test account). The Italian text gives the Italian
#' label with the English one in brackets where that test or the work
#' instruction 00.06 shows it (`Avanti`, `Fine`, `Metodo 2 di 2`), and the
#' English label alone elsewhere.
#'
#' Step 5 closes with what to do when the code for the recovery address
#' does not arrive, not even in the junk folder (decided on 2026-12-02,
#' after a hospital mailbox held back the mail of Microsoft): close the
#' private window, open a new one with the REDCap address, sign in again
#' with the password just chosen and give another address of one's own, a
#' personal one too. A new private window, as in step 1, because the
#' normal browser may already be signed in to another Microsoft account,
#' the hospital's. Signing in again brings the registration back: with
#' "Require users to register when signing in", a user who cancels it or
#' closes the window is asked to register at each sign-in until the
#' registration is complete (Microsoft Learn, "How it works: Microsoft Entra
#' self-service password reset", section "Require users to register when
#' they sign in").
#'
#' The sentence that says where the welcome is also says what to do if it is
#' not there, whether it was lost, went to the junk folder or never arrived:
#' write to the referent (decided on 2026-11-25). The ban on `Skip for now`
#' opens step 4, before the instructions of the step: the first page of the
#' step is the one that offers it.
#'
#' Each text sits between two delimiter lines, because the line with the
#' username stands above it in the same message, and a referent copying by
#' hand should know where to stop: they are the only marks of where the text
#' starts and ends, whatever stands around it in the message.
#'
#' With `first_name = "<<NOME>>"` and `credential = "<<CHIAVE>>"` the text is
#' the one with the placeholders, the form the mail of the keys uses from four
#' people on (`mail_keys_message()`); for the English one, a second call
#' with `<<NAME>>` and `<<KEY>>`.
#'
#' @param first_name The person's first name, from the row; missing or empty
#'   leaves the greeting without it. The referent fills the field, so white
#'   space inside it, a line break included, becomes one space: the greeting
#'   stays one line.
#' @param credential What the account was born with.
#' @param deadline The date of the first sign-in, from
#'   `mail_first_signin_deadline()`; `NULL`, `NA` or empty leaves the sentence
#'   on the date out.
#'
#' @return A list with `it` and `en`, each a character vector of lines, the
#'   delimiters included.
#'
#' @keywords internal
mail_credential_ready_text <- function(first_name, credential, deadline) {
  data <- mail_has_deadline(deadline)

  it <- c(
    "----- INIZIO DEL TESTO DA COPIARE -----",
    mail_greeting("Ciao", first_name),
    "",
    paste0(
      "ecco la chiave d'ingresso del tuo account UBEP, la password temporanea ",
      "per il primo accesso a REDCap:"
    ),
    "",
    credential,
    "",
    paste0(
      if (data) {
        paste0(
          "Fai il primo accesso entro il ", deadline, ": dopo, la chiave non ",
          "vale pi\u00f9. "
        )
      },
      "Il nome utente e l'indirizzo di REDCap sono nella mail ",
      "\"[REDCap] Il tuo account UBEP\" (se non la trovi, nemmeno nella posta ",
      "indesiderata, scrivimi)."
    ),
    "",
    paste0(
      "Ti servono un computer e il tuo smartphone con l'app Microsoft ",
      "Authenticator, da Google Play o dall'App Store."
    ),
    "",
    paste0(
      "1. Sul computer apri una finestra privata (anonima) del browser e vai ",
      "all'indirizzo di REDCap della mail di benvenuto."
    ),
    paste0(
      "2. Scrivi il nome utente e premi Avanti (Next); poi la chiave, e premi ",
      "Sign in."
    ),
    paste0(
      "3. Scegli una password nuova: in Current password scrivi la chiave, ",
      "poi due volte la password nuova."
    ),
    paste0(
      "4. Microsoft ti chiede di proteggere l'account. Non premere Skip for ",
      "now. Premi Avanti (Next) finch\u00e9 compare un codice QR. Sul ",
      "telefono apri Authenticator, tocca Verified IDs (in basso a destra), ",
      "poi Scan QR code, e inquadra il codice. Sul computer premi Avanti ",
      "(Next) e approva la notifica sul telefono; se l'app chiede un numero, ",
      "scrivi quello che vedi sul computer. Chiudi con Fine (Done)."
    ),
    paste0(
      "5. A \"Metodo 2 di 2\" (\"Method 2 of 2\") scrivi un tuo indirizzo di ",
      "posta, che serve a recuperare la password, poi il codice che ti ",
      "arriva l\u00ec, e premi Avanti (Next). Se il codice non arriva, ",
      "nemmeno nella posta indesiderata, chiudi la finestra privata, aprine ",
      "una nuova con l'indirizzo di REDCap, rientra con la password nuova e ",
      "scrivi un altro tuo indirizzo, anche personale."
    ),
    "6. A \"Stay signed in?\" rispondi Yes: si apre REDCap.",
    paste0(
      "7. Compila il modulo con nome, cognome e l'indirizzo a cui ti ",
      "\u00e8 arrivata la mail di benvenuto. Poi apri la mail di conferma di ",
      "REDCap (guarda anche nella posta indesiderata) e segui il link."
    ),
    paste0(
      "8. In My Projects apri il progetto. Se non c'\u00e8 ancora, aspetta la ",
      "mail \"[REDCap] Hai accesso al progetto\": arriva quando l'accesso ",
      "\u00e8 pronto."
    ),
    "",
    "Se qualcosa non va, scrivimi.",
    "----- FINE DEL TESTO DA COPIARE -----"
  )

  en <- c(
    "----- START OF THE TEXT TO COPY -----",
    mail_greeting("Hi", first_name),
    "",
    paste0(
      "here is the sign-in key of your UBEP account, the temporary password ",
      "for your first sign-in to REDCap:"
    ),
    "",
    credential,
    "",
    paste0(
      if (data) {
        paste0(
          "Sign in for the first time by ", deadline, ": after that, the key ",
          "no longer works. "
        )
      },
      "Your username and the REDCap address are in the e-mail ",
      "\"[REDCap] Your UBEP account\" (if you can't find it, not even in ",
      "your junk folder, write to me)."
    ),
    "",
    paste0(
      "You need a computer and your smartphone with the Microsoft ",
      "Authenticator app, from Google Play or the App Store."
    ),
    "",
    paste0(
      "1. On the computer, open a private (incognito) browser window and go ",
      "to the REDCap address in the welcome e-mail."
    ),
    "2. Enter your username and press Next; then the key, and press Sign in.",
    paste0(
      "3. Choose a new password: in Current password enter the key, then ",
      "your new password twice."
    ),
    paste0(
      "4. Microsoft asks you to protect your account. Don't press Skip for ",
      "now. Press Next until a QR code appears. On your phone, open ",
      "Authenticator, tap Verified IDs (bottom right), then Scan QR code, ",
      "and scan the code. On the computer, press Next and approve the ",
      "notification on your phone; if the app asks for a number, enter the ",
      "one you see on the computer. Finish with Done."
    ),
    paste0(
      "5. At \"Method 2 of 2\", enter an e-mail address of yours, used to ",
      "recover your password, then the code you get there, and press Next. ",
      "If the code doesn't arrive, not even in your junk folder, close the ",
      "private window, open a new one with the REDCap address, sign in again ",
      "with your new password and enter another address of yours, even a ",
      "personal one."
    ),
    "6. At \"Stay signed in?\" answer Yes: REDCap opens.",
    paste0(
      "7. Fill in the form with your first name, last name and the address ",
      "the welcome e-mail was sent to. Then open REDCap's confirmation ",
      "e-mail (check your junk folder too) and follow the link."
    ),
    paste0(
      "8. In My Projects, open the project. If it isn't there yet, wait for ",
      "the e-mail \"[REDCap] You have access to project\": it arrives when ",
      "your access is ready."
    ),
    "",
    "If anything goes wrong, write to me.",
    "----- END OF THE TEXT TO COPY -----"
  )

  list(it = it, en = en)
}


#' Time limits of a message to the mail service
#'
#' One minute for a message and ten seconds to connect, the connection as
#' for the module (`module_timeouts()`).
#'
#' The service answers as soon as it has queued the message. The sending
#' was never timed on its own; the readings of the suppressions, on the
#' same service, fit in a short report. Every message costs its
#' own wait, so a service that hangs costs a round a minute a message: as
#' many minutes as rows changed together, plus the keys, the welcomes and
#' the access messages.
#'
#' A message that runs out of time may have been accepted. It is
#' `TRASPORTO_POSTA_NON_RAGGIUNGIBILE`, like a service that cannot be
#' reached, and is never sent a second time in the same round, since a
#' transport that failed may have failed after the service took the
#' message: an outcome is not written and goes again next round, and a key,
#' a welcome or an access message is counted lost even if it left.
#'
#' @return A list with `total` and `connect`, in seconds.
#'
#' @keywords internal
mail_timeouts <- function() {
  list(total = 60, connect = 10)
}


#' One attachment, as the mail service takes it
#'
#' The file is read here, as bytes, and sent as base64 without line breaks.
#' A file that is not there, or is there and cannot be read, is a programming
#' or installation fault, not an outcome of the post: the call stops with an
#' error that names the attachment the recipient would have seen, and nothing
#' is sent for that message. `mail_send()` lets the error through. In a round
#' that creates accounts the files are checked right before the first creation
#' (`mail_welcome_attachments_check()`), so this stop needs a file that
#' disappears or becomes unreadable in between; when it happens `mail_round()`
#' catches it: that welcome is counted lost (`POSTA_BENVENUTO_PERSO`), the
#' error goes to the journal, and the keys and the messages after it leave.
#'
#' @param attachment A list with `path`, `name` and `type`.
#'
#' @return A list for the `attachments` array of the JSON.
#'
#' @keywords internal
mail_attachment_json <- function(attachment) {
  stopifnot(
    is.list(attachment),
    is.character(attachment[["path"]]), length(attachment[["path"]]) == 1L,
    is.character(attachment[["name"]]), length(attachment[["name"]]) == 1L,
    nzchar(attachment[["name"]]),
    is.character(attachment[["type"]]), length(attachment[["type"]]) == 1L,
    nzchar(attachment[["type"]])
  )
  path <- attachment[["path"]]
  if (is.na(path) || !file.exists(path)) {
    stop(
      "allegato non trovato: ", attachment[["name"]], " (",
      basename(path), ").",
      call. = FALSE
    )
  }
  bytes <- tryCatch(
    readBin(path, what = "raw", n = file.size(path)),
    error = function(e) NULL,
    warning = function(w) NULL
  )
  if (is.null(bytes)) {
    stop(
      "allegato non leggibile: ", attachment[["name"]], " (",
      basename(path), ").",
      call. = FALSE
    )
  }
  list(
    content = openssl::base64_encode(bytes),
    filename = attachment[["name"]],
    type = attachment[["type"]],
    disposition = "attachment"
  )
}


#' Hand one message to the mail service
#'
#' REDCap on the register's instance does not send over SMTP: it sends through
#' its mail provider's HTTP API. So does this, which is why no new dependency
#' appears -- the call is a JSON POST, the same shape `module_call()` already
#' uses.
#'
#' `202` is what success looks like, and it means "accepted", not "delivered".
#' A bounce happens afterwards and asynchronously, and never comes back into
#' the round. What the round can promise is that it did not lose the message
#' through a fault of its own; it cannot promise the referent read it.
#'
#' `from` is not a choice: the account has one verified sender identity and any
#' other address is refused. It arrives as an argument all the same, because a
#' resource name written into a public repository is a resource name published.
#'
#' @param api_key The service key, which the runner reads from Key Vault.
#' @param from The verified sender identity.
#' @param to Recipient addresses: one, or more for the access message of a
#'   row whose contact is internal (`mail_access_recipients()`). All go in
#'   one personalization, so the service sends one message that names them
#'   all; an address repeated in it is refused, which is why the caller drops
#'   duplicates first.
#' @param subject,body The composed message.
#' @param cc Optional address in copy.
#' @param reply_to Optional address replies should reach.
#' @param attachments `NULL` for none, or a list of attachments, each a list
#'   with `path` (the file, read as bytes), `name` (the file name the
#'   recipient sees) and `type` (its media type). They go in the JSON as
#'   base64 with `disposition = "attachment"`. Without any, the body is the
#'   one this function sent before attachments existed: no key `attachments`.
#'
#' @return A list with `ok` and `errors`.
#'
#' @keywords internal
mail_send <- function(api_key,
                      from,
                      to,
                      subject,
                      body,
                      cc = NULL,
                      reply_to = NULL,
                      attachments = NULL) {
  stopifnot(
    is.character(api_key), length(api_key) == 1L, nzchar(api_key),
    is.character(from), length(from) == 1L, nzchar(from),
    is.character(to), length(to) >= 1L, all(!is.na(to) & nzchar(to)),
    is.character(subject), length(subject) == 1L,
    is.character(body), length(body) == 1L,
    is.null(attachments) || is.list(attachments)
  )

  destinatari <- list(to = lapply(to, function(address) list(email = address)))
  if (!is.null(cc) && nzchar(cc)) {
    destinatari[["cc"]] <- list(list(email = cc))
  }

  payload <- list(
    personalizations = list(destinatari),
    from = list(email = from),
    subject = subject,
    content = list(list(type = "text/plain", value = body))
  )
  if (!is.null(reply_to) && nzchar(reply_to)) {
    payload[["reply_to"]] <- list(email = reply_to)
  }
  if (length(attachments) > 0L) {
    payload[["attachments"]] <- unname(
      lapply(attachments, mail_attachment_json)
    )
  }

  # Same shape as `module_call()`, and for the same reasons: a transport that
  # cannot be reached is not an exception to propagate but an outcome to
  # report, and an HTTP error is read here rather than thrown by httr2.
  response <- tryCatch(
    httr2::request("https://api.sendgrid.com/v3/mail/send") |>
      httr2::req_method("POST") |>
      httr2::req_headers(Authorization = paste("Bearer", api_key)) |>
      httr2::req_body_json(payload, auto_unbox = TRUE) |>
      # A message that runs out of time is a service that cannot be reached:
      # `mail_timeouts()`.
      req_limits(mail_timeouts()) |>
      httr2::req_error(is_error = function(resp) FALSE) |>
      httr2::req_perform(),
    error = function(e) NULL
  )

  if (is.null(response)) {
    return(list(ok = FALSE, errors = "TRASPORTO_POSTA_NON_RAGGIUNGIBILE"))
  }

  if (!identical(httr2::resp_status(response), 202L)) {
    # `errors` carries a closed vocabulary: that is what telemetry counts and
    # what the alarms watch, so it stays exactly as it is. What says *why* is
    # the service's own answer, and until now it was thrown away. On
    # 2026-08-27 that same condition gave 403 on one endpoint and 401 on
    # another, both carrying "The requestor's IP Address is not whitelisted" --
    # without that sentence one goes looking for a network fault instead. It
    # goes to stderr, hence to the journal, which is where whoever is
    # diagnosing a round is already looking, and not into the outcome, so the
    # vocabulary the alarms count keeps its shape.
    detto <- tryCatch(
      httr2::resp_body_string(response),
      error = function(e) ""
    )
    message(
      "Il servizio di posta ha rifiutato (HTTP ",
      httr2::resp_status(response), "): ",
      if (nzchar(detto)) {
        substr(gsub("[[:space:]]+", " ", detto), 1L, 500L)
      } else {
        "nessun corpo nella risposta"
      }
    )
    return(list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA"))
  }

  list(ok = TRUE, errors = character())
}


#' Put a redirected message's real recipient into the message
#'
#' A field test runs on real data with every recipient replaced by one address.
#' The line saying who it would have gone to is what makes the run readable; the
#' counter saying the round was redirected is what keeps a forgotten redirect
#' from being silent.
#'
#' @param body The composed body.
#' @param to,cc Who the message was addressed to before the redirect; `to`
#'   can name more than one address.
#'
#' @return The body, with the declaration on top.
#'
#' @keywords internal
mail_redirect_note <- function(body, to, cc) {
  paste(
    c(
      "[PROVA] Questo messaggio e' stato dirottato.",
      paste0("[PROVA] Sarebbe andato a: ", paste(to, collapse = ", ")),
      if (!is.null(cc) && nzchar(cc)) paste0("[PROVA] In copia a: ", cc),
      "",
      body
    ),
    collapse = "\n"
  )
}


#' Send this round's messages, and say which rows may now be written
#'
#' The order is the decision: send first, write after. A row whose message did
#' not leave stays as the register has it, so the next round finds it changed
#' again and retries -- the queue is the register, and no second state exists
#' to keep aligned. The cost accepted in exchange is a duplicate, never a loss.
#'
#' From the 0.32.0 the round sends, in this order:
#'
#' 1. **One mail of the round per owner** (`mail_round_message()`), with an
#'    entry (`mail_round_line()`) for each of the owner's rows in `changed`
#'    and for each access of theirs to relay (below), and `copy_to` in copy.
#'    The owner is `mail_referent()`, the `owner` `identified` carries, and
#'    two spellings of one address that differ only in case or surrounding
#'    space are one owner: one mail, to the spelling met first. The rows with
#'    no owner go in one mail to `copy_to` alone, nobody in copy, which says
#'    so in its subject and its TL;DR. The mails leave in the order of
#'    their first entry: the rows of `changed` in their order, then the
#'    accesses to relay that `changed` does not hold.
#' 2. **The welcome**, one per account born, to the person
#'    (`mail_welcome_message()`), nobody in copy.
#' 3. **One mail of the keys per owner** (`mail_keys_message()`), with the
#'    keys of all the accounts born in the round from the owner's rows,
#'    nobody in copy, not even IT. The owner is grouped as for the mail of
#'    the round, and the mail goes to the spelling of the owner's first valid
#'    birth in `born` (one with a key, a user name and a row), which may
#'    differ from the one the mail of the round went to.
#'    A key whose row has no owner goes nowhere.
#' 4. **The access message**, one per right granted, to the person
#'    (`mail_access_message()`), nobody in copy.
#'
#' The rule per owner is the rule per row of before, one level up: the rows
#' of an owner may be written if and only if their mail of the round left.
#' A mail that did not leave holds back all its rows and only those, each
#' counted in `posta_fallite` and each adding the mail's `errors` to
#' `errori`, so the record keeps the scale of the rows. A mail that has only
#' accesses to relay holds back no row.
#'
#' The keys, the welcomes and the accesses are the asymmetry. The account is
#' already born, the round does not create it twice, and the right exists
#' whether the message leaves or not: nothing in the next round sends them
#' again, so their failure is not a retry but a person's job, and holds no
#' row back. Each is counted apart and goes out under its own code:
#' `POSTA_BENVENUTO_PERSO` per welcome, `POSTA_CREDENZIALE_PERSA` per key,
#' `POSTA_ACCESSO_PERSA` per access. A mail of the keys that does not leave
#' loses every key it carries, each counted in `credenziali_perse` with its
#' code; a key without an owner, or a birth whose row the register does not
#' hold, is lost the same way (the birth without a row loses its welcome
#' too). The welcomes leave before the keys and the accesses after both, so
#' a person created and granted in the same round reads first that the
#' account exists, and the owner gets the keys after the people have the
#' welcome that names the owner.
#'
#' The access message goes to `contact_email` when it is outside the
#' tenant's domain. An internal contact is the UPN, and the message goes
#' instead to the account's mailbox and its first external address
#' (`mail_access_recipients()`), in one message. A message to the two that
#' the mail service refuses (`TRASPORTO_POSTA_RIFIUTATA`) is tried once more
#' to the mailbox alone, the recipient it reached before; the two tries count
#' as one message, delivered or lost. Not on a transport that failed, which
#' may have failed after the service took the message, and not under
#' `redirect_to`, where the one recipient was the test address. A row whose
#' `mailbox` and `external` `identified` does not carry loses the message,
#' as a row without an address does: the round did not read where the
#' account reads mail.
#'
#' An account that reads mail nowhere is an access to relay: no message to
#' the person, and an entry in the mail of the round of the row's owner (or
#' in the one to IT, when the row has none) that asks the reader to tell the
#' person, with the address of REDCap and the last day. A row that is not
#' among `changed` enters the mail all the same, composed from the register
#' as read, and is not counted in `posta_partite`. The access counts in
#' `accessi_recapitati` when that mail leaves, in `accessi_persi` with
#' `POSTA_ACCESSO_PERSA` when it does not.
#'
#' A row of `changed` the register does not hold is counted in
#' `posta_fallite` under `POSTA_RIGA_NON_TROVATA`, and no mail names it.
#'
#' A row that shares the creation of another (`creation_shares()`: the same
#' person asked for on another project in the same round) says in its entry
#' which request made the account, whose owner gets the key. The rows
#' sharing a creation are those the birth carries in `shared`; a namesake
#' that waits for the same name is not one of them.
#'
#' With `dry_run` nothing is sent and every row comes back writable. With
#' `redirect_to` every message goes to that one address, with nobody in copy
#' and the recipients it would have had declared on top of the body
#' (`mail_redirect_note()`).
#'
#' @param changed The rows this round would write, from `round_changed()`.
#' @param register The register as read, carrying every field the messages
#'   name; its `outcome` is what each entry compares with this round's one.
#' @param born The accounts created this round: lists with `record_id`, `upn`,
#'   `credential`, `created_at`, the moment the account was born, from which
#'   the welcome and the key count the first sign-in (without it the two
#'   leave without the date), and `shared`, the `record_id`s of the rows that
#'   share the creation.
#' @param mailer `function(to, cc, subject, body, attachments = NULL)`
#'   returning `ok` and `errors`. `attachments` is passed only with the
#'   welcome, as the message carries it, and is left out of every other call
#'   (a mailer that does not take it still serves every other message); it
#'   goes also when the post is redirected.
#' @param dry_run When `TRUE` nothing is sent and every row comes back
#'   writable -- the round behaves as it did before this file existed.
#' @param redirect_to One address replacing every recipient, for a field test.
#' @param copy_to Address in copy on the mails of the round, and the one
#'   address the mail of the rows with no established owner goes to.
#' @param reply_to Kept for the caller's symmetry with `mail_send()`; the
#'   mailer closure is what carries it to the transport.
#' @param identified What this round settled about each row, as a frame with
#'   `record_id` and the fields it settled: the identity; `composed`, the
#'   name the round composed, which a collision's entry names; `owner`, who
#'   the log says the row belongs to, where the mail of the round and the
#'   keys go (`mail_referent()`); `passed`, whether the change applied this
#'   round handed the row over; `edited_by`, who changed a held row since
#'   it was applied, as the row's log says; `mailbox` and `external`, where
#'   the account the row resolved to reads mail (`directory_mailboxes()`),
#'   which the access message of an internal contact goes to. `register` is
#'   the register as read, on purpose; this is how the mail names what the
#'   round has just established rather than what the referent typed.
#' @param hosts Named character vector, instance name to host, as
#'   `provisioning_reconcile()` receives it from the inventory. The welcome,
#'   the access message and the entry of an access to relay read it, to say
#'   where the row's instance opens; a row whose instance it does not name
#'   gets its message without that address.
#' @param granted The `record_id`s of the rows whose right this round created
#'   and the read-back confirmed: each gets the access message, or an entry
#'   to relay.
#' @param at The time of the round, UTC, `"%Y-%m-%d %H:%M"`, which the mails
#'   of the round and of the keys name. `NULL` takes the first `outcome_at`
#'   of `changed` that is not empty; without one the mails leave without the
#'   time.
#'
#' @return A list with `recapitate`, the rows of `changed` that may be
#'   written; `errori`, the codes of what did not leave; `contatori`,
#'   `posta_partite` and `posta_fallite` (rows of `changed` announced and
#'   not), `credenziali_*` (keys), `benvenuti_*` (welcomes), `accessi_*`
#'   (accesses, relays included) and `posta_dirottata`.
#'
#' @keywords internal
mail_round <- function(changed,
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
                       at = NULL) {
  stopifnot(
    is.data.frame(changed), is.data.frame(register), is.list(born),
    is.function(mailer),
    is.logical(dry_run), length(dry_run) == 1L, !is.na(dry_run),
    is.null(hosts) || is.character(hosts),
    is.character(granted),
    is.null(at) || (is.character(at) && length(at) == 1L)
  )

  # The address the welcome names, looked up by the row's instance. A server
  # the map does not hold is not an error here: the welcome leaves anyway,
  # without the address, because the account is born either way.
  indirizzo_di <- function(server) {
    server <- as.character(server %||% "")
    known <- length(server) == 1L && !is.na(server) && server %in% names(hosts)
    if (!known) {
      return(NULL)
    }
    mail_instance_url(hosts[[server]])
  }

  conto <- list(
    posta_partite = 0L, posta_fallite = 0L,
    credenziali_recapitate = 0L, credenziali_perse = 0L,
    benvenuti_recapitati = 0L, benvenuti_persi = 0L,
    accessi_recapitati = 0L, accessi_persi = 0L,
    posta_dirottata = !is.null(redirect_to)
  )

  if (isTRUE(dry_run)) {
    return(list(recapitate = changed, errori = character(), contatori = conto))
  }

  # The time the mails name: the round's, or the first one a row carries.
  if (is.null(at) && "outcome_at" %in% names(changed)) {
    ore <- as.character(changed[["outcome_at"]])
    ore <- ore[!is.na(ore) & nzchar(ore)]
    if (length(ore) > 0L) at <- ore[[1L]]
  }

  # `register` is the register as read, and it stays that way: it is the metro
  # the change was measured against. But the round settles `username` and
  # `identity` earlier and writes them through their own door, before the mail
  # leaves -- so a message composed from `register` alone would tell the
  # referent the UPN is not established yet, about a value this same round has
  # already put in the register. This is the only place that difference is
  # visible, so it is repaired here rather than by widening what `changed`
  # carries: that frame is also what gets imported, and the two doors stay
  # separate.
  riga_di <- function(record_id) {
    posto <- match(
      as.character(record_id), as.character(register[["record_id"]])
    )
    if (is.na(posto)) {
      return(NULL)
    }
    riga <- as.list(register[posto, , drop = FALSE])
    # What the row said before this round, which the entry compares with
    # this round's outcome: taken before anything is laid over it.
    riga[["outcome_before"]] <- mail_said_or(riga[["outcome"]], "")
    riga[["identity_before"]] <- mail_said_or(riga[["identity"]], "")
    found <- if (is.null(identified)) {
      NA_integer_
    } else {
      match(as.character(record_id), as.character(identified[["record_id"]]))
    }
    if (!is.na(found)) {
      for (campo in setdiff(names(identified), "record_id")) {
        riga[[campo]] <- identified[[campo]][[found]]
      }
    }
    # What the row is worth now, which a held message has to carry: it is
    # computed from the row, and the round writes it into the outcome detail
    # too. Computed after what the round settled, and not on the register as
    # read: the round has already written the resolved username when this
    # message leaves, `username` is inside the seal, and the referent pastes
    # the value into a row that carries the resolved name.
    riga[["seal_now"]] <- request_seal(
      as.data.frame(
        riga[setdiff(names(riga), c("outcome_before", "identity_before"))],
        stringsAsFactors = FALSE, check.names = FALSE
      )
    )
    riga
  }

  # `to` is one address, or more for the access message of an internal
  # contact; an empty or missing one is nobody.
  consegna <- function(to, cc, message) {
    to <- as.character(to)
    to <- to[!is.na(to) & nzchar(to)]
    if (length(to) == 0L) {
      return(list(ok = FALSE, errors = "POSTA_SENZA_DESTINATARIO"))
    }
    corpo <- message[["body"]]
    if (!is.null(redirect_to)) {
      corpo <- mail_redirect_note(corpo, to, cc)
      cc <- NULL
      to <- redirect_to
    }
    # The attachments of the message, if it carries any, and only then: the
    # welcome has them and nothing else does, redirected or not.
    allegati <- message[["attachments"]]
    if (length(allegati) > 0L) {
      # A send with attachments reads files, and a file can go away or turn
      # unreadable after the check before the first creation (a package
      # reinstalled while the round runs). `mail_send()` stops on it, and
      # here that stop would end the round after the accounts were born,
      # with the keys of the round unsent and no record. So it is a message
      # that did not leave: the welcome is counted lost, the keys go, and
      # the error, naming the file, goes to the journal. Only here: the
      # welcome is the one message that reads files, and a stop in any other
      # send is a fault of the code that has to surface. The code below
      # stays inside the round: the welcome's failure reaches the record as
      # `POSTA_BENVENUTO_PERSO`, whatever the send said.
      tryCatch(
        mailer(
          to = to, cc = cc, subject = message[["subject"]], body = corpo,
          attachments = allegati
        ),
        error = function(e) {
          message(
            "Il benvenuto non e' partito: ", conditionMessage(e)
          )
          list(ok = FALSE, errors = "POSTA_ALLEGATI_NON_INVIATI")
        }
      )
    } else {
      mailer(to = to, cc = cc, subject = message[["subject"]], body = corpo)
    }
  }

  # The owner as a grouping key: two spellings of one address are one owner.
  chiave_di <- function(owner) tolower(trimws(owner))

  errori <- character()
  partite <- logical(nrow(changed))

  # --- the rows of `changed`, as the mails will name them ---
  righe <- vector("list", nrow(changed))
  for (i in seq_len(nrow(changed))) {
    riga <- riga_di(changed[["record_id"]][[i]])
    if (is.null(riga)) {
      errori <- c(errori, "POSTA_RIGA_NON_TROVATA")
      next
    }
    # The message describes THIS round's answer, not the one the register
    # still carries: `register` is what `changed` was measured against, so
    # it holds the previous outcome and would tell the referent yesterday's
    # news.
    for (campo in intersect(names(changed), names(riga))) {
      riga[[campo]] <- changed[[campo]][[i]]
    }
    righe[[i]] <- riga
  }

  # --- the births: who made each account, and whose keys they are ---
  # `born_with` of a row: its own id when its creation made the account,
  # the maker's when it shares that creation. Only the rows the birth names
  # in `shared`, which `creation_shares()` matched on the person and not on
  # the name alone: a namesake waiting for the same name is somebody else.
  nato_con <- character()
  for (nato in born) {
    id <- as.character(nato[["record_id"]])
    for (altro in as.character(nato[["shared"]] %||% character())) {
      if (is.na(nato_con[altro])) nato_con[[altro]] <- id
    }
    nato_con[[id]] <- id
  }
  born_with_di <- function(record_id) {
    trovato <- nato_con[as.character(record_id)]
    if (is.na(trovato)) "" else unname(trovato)
  }

  # --- the accesses: to the person, or to relay in the mail of the round ---
  # A row the register does not hold, or one whose addresses were not read,
  # loses the message as a failed send does.
  accessi <- lapply(granted, function(id) {
    riga <- riga_di(id)
    if (is.null(riga)) {
      return(list(id = id, modo = "perso"))
    }
    persona <- mail_access_recipients(riga)
    if (is.null(persona)) {
      list(id = id, modo = "perso")
    } else if (length(persona) > 0L) {
      list(id = id, modo = "persona", riga = riga, persona = persona)
    } else {
      list(id = id, modo = "girare", riga = riga)
    }
  })
  da_girare <- vapply(
    accessi, function(a) identical(a[["modo"]], "girare"), logical(1L)
  )

  # --- the mails of the round, one per owner ---
  # Each entry is a row of `changed` (`indice` its position) or an access to
  # relay that `changed` does not hold (`indice` NA).
  voci <- list()
  for (i in seq_along(righe)) {
    if (is.null(righe[[i]])) next
    voci[[length(voci) + 1L]] <- list(riga = righe[[i]], indice = i)
  }
  ids_cambiati <- as.character(changed[["record_id"]])
  girare <- character()
  for (a in accessi[da_girare]) {
    girare <- c(girare, a[["id"]])
    dove <- match(a[["id"]], ids_cambiati)
    if (is.na(dove) || is.null(righe[[dove]])) {
      voci[[length(voci) + 1L]] <- list(
        riga = a[["riga"]], indice = NA_integer_
      )
    }
  }

  proprietari <- vapply(
    voci, function(v) mail_referent(v[["riga"]]), character(1L)
  )
  gruppi <- chiave_di(proprietari)

  # A birth whose upn or key is not one non-empty string has no key to hand
  # over: it is lost and counted below, and it must not stop the keys of the
  # others, which the keys mail would do (it refuses an empty key).
  stringa_piena <- function(x) {
    is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
  }
  nascita_valida <- function(nato) {
    stringa_piena(nato[["upn"]]) && stringa_piena(nato[["credential"]])
  }

  # The keys each owner receives, counted now: the mail of the round says
  # how many come apart. One "no owner" predicate for collecting and for
  # counting the lost ones: the trimmed key, as the grouping above.
  chiavi <- list()
  for (nato in born) {
    riga <- riga_di(nato[["record_id"]])
    if (is.null(riga)) next
    proprietario <- mail_referent(riga)
    k <- chiave_di(proprietario)
    if (!nzchar(k) || !nascita_valida(nato)) next
    if (is.null(chiavi[[k]])) {
      chiavi[[k]] <- list(a = proprietario, righe = list())
    }
    scadenza <- mail_first_signin_deadline(nato[["created_at"]])
    chiavi[[k]][["righe"]][[length(chiavi[[k]][["righe"]]) + 1L]] <-
      data.frame(
        first_name = mail_said_or(riga[["first_name"]], ""),
        last_name = mail_said_or(riga[["last_name"]], ""),
        upn = as.character(nato[["upn"]]),
        credential = as.character(nato[["credential"]]),
        deadline = if (is.null(scadenza) || is.na(scadenza)) {
          ""
        } else {
          format(scadenza)
        },
        stringsAsFactors = FALSE
      )
  }

  for (g in unique(gruppi)) {
    qui <- which(gruppi == g)
    linee <- lapply(voci[qui], function(v) {
      riga <- v[["riga"]]
      relay <- as.character(riga[["record_id"]]) %in% girare
      mail_round_line(
        riga,
        url = if (relay) indirizzo_di(riga[["server"]]),
        relay = relay,
        born_with = born_with_di(riga[["record_id"]])
      )
    })
    esito <- if (nzchar(g)) {
      consegna(
        proprietari[[qui[[1L]]]], copy_to,
        mail_round_message(
          linee, at = at,
          keys = length(chiavi[[g]][["righe"]] %||% list())
        )
      )
    } else {
      # To IT alone when nobody owns the rows, and not in copy: there is
      # nobody to copy. The mail says so itself.
      consegna(copy_to, NULL, mail_round_message(linee, at = at, owner = FALSE))
    }
    ok <- isTRUE(esito[["ok"]])
    for (v in voci[qui]) {
      if (is.na(v[["indice"]])) next
      partite[[v[["indice"]]]] <- ok
      if (!ok) errori <- c(errori, esito[["errors"]])
    }
    for (v in voci[qui]) {
      if (!(as.character(v[["riga"]][["record_id"]]) %in% girare)) next
      if (ok) {
        conto[["accessi_recapitati"]] <- conto[["accessi_recapitati"]] + 1L
      } else {
        conto[["accessi_persi"]] <- conto[["accessi_persi"]] + 1L
        errori <- c(errori, "POSTA_ACCESSO_PERSA")
      }
    }
  }

  # --- the welcomes, one per birth ---
  # Not retried, for the reason the key is not: the account is born and
  # nothing in the next round sends it again. A row held back for it would
  # not bring it back, so its failure is counted and coded instead, and the
  # outcome goes in all the same.
  for (nato in born) {
    riga <- riga_di(nato[["record_id"]])
    if (is.null(riga)) {
      # Neither the welcome nor the key has a row to be composed from, so
      # both are lost: the welcome is counted here, the key with the others.
      errori <- c(errori, "POSTA_BENVENUTO_PERSO")
      conto[["benvenuti_persi"]] <- conto[["benvenuti_persi"]] + 1L
      next
    }
    if (!stringa_piena(nato[["upn"]])) {
      # The welcome names the account: with no upn it cannot be composed,
      # and the stop would end the round after the births.
      errori <- c(errori, "POSTA_BENVENUTO_PERSO")
      conto[["benvenuti_persi"]] <- conto[["benvenuti_persi"]] + 1L
      next
    }
    benvenuto <- consegna(
      riga[["contact_email"]], NULL,
      mail_welcome_message(
        riga, upn = nato[["upn"]], url = indirizzo_di(riga[["server"]]),
        deadline = mail_first_signin_deadline(nato[["created_at"]])
      )
    )
    if (isTRUE(benvenuto[["ok"]])) {
      conto[["benvenuti_recapitati"]] <- conto[["benvenuti_recapitati"]] + 1L
    } else {
      conto[["benvenuti_persi"]] <- conto[["benvenuti_persi"]] + 1L
      errori <- c(errori, "POSTA_BENVENUTO_PERSO")
    }
  }

  # --- the keys, one mail per owner ---
  # To the owner, and not to the `requested_by` the row carries: an import
  # writes that one as it likes. With no owner the key has nowhere to go and
  # is lost and counted: not even IT receives it. So is a birth with no key
  # to send, whoever its owner is, and one whose row the register does not
  # hold. Every lost key is counted once, below, whatever lost it: the
  # births that never reach a keys mail, and the keys of a mail that did not
  # leave.
  perse <- 0L
  for (nato in born) {
    riga <- riga_di(nato[["record_id"]])
    if (is.null(riga) || !nzchar(chiave_di(mail_referent(riga))) ||
          !nascita_valida(nato)) {
      perse <- perse + 1L
    }
  }
  for (k in names(chiavi)) {
    tabella <- do.call(rbind, chiavi[[k]][["righe"]])
    n <- nrow(tabella)
    segreto <- consegna(
      chiavi[[k]][["a"]], NULL, mail_keys_message(tabella, at = at)
    )
    if (isTRUE(segreto[["ok"]])) {
      conto[["credenziali_recapitate"]] <- conto[["credenziali_recapitate"]] + n
    } else {
      perse <- perse + n
    }
  }
  conto[["credenziali_perse"]] <- conto[["credenziali_perse"]] + perse
  # The code carries no value with it: this string reaches the telemetry
  # record, which is shipped to a workspace and kept.
  errori <- c(errori, rep("POSTA_CREDENZIALE_PERSA", perse))

  # --- the accesses to the person ---
  # After the welcomes, so a person created and granted in one round reads
  # the welcome first. Not retried, like the welcome: the right exists and
  # the next round finds nothing to do.
  for (a in accessi[!da_girare]) {
    accesso <- if (identical(a[["modo"]], "perso")) {
      list(ok = FALSE)
    } else {
      riga <- a[["riga"]]
      persona <- a[["persona"]]
      messaggio <- mail_access_message(
        riga, url = indirizzo_di(riga[["server"]])
      )
      inviato <- consegna(persona, NULL, messaggio)
      # A refusal of two recipients is a refusal of both, and the mailbox
      # is the one that received this message before the external address
      # travelled with it: one more try to it alone, counted as one
      # message either way.
      casella <- trimws(mail_said_or(riga[["mailbox"]], ""))
      # Only on a refusal the service answered: a transport that failed
      # may have failed after the service took the message, and a second
      # send would deliver it twice. Not when redirected either: then the
      # one recipient was the test address, and the refusal was not the
      # external address's.
      rifiutato <- identical(
        as.character(inviato[["errors"]]), "TRASPORTO_POSTA_RIFIUTATA"
      )
      ritenta <- rifiutato && length(persona) > 1L && is.null(redirect_to)
      if (ritenta && nzchar(casella)) {
        inviato <- consegna(casella, NULL, messaggio)
      }
      inviato
    }
    if (isTRUE(accesso[["ok"]])) {
      conto[["accessi_recapitati"]] <- conto[["accessi_recapitati"]] + 1L
    } else {
      conto[["accessi_persi"]] <- conto[["accessi_persi"]] + 1L
      errori <- c(errori, "POSTA_ACCESSO_PERSA")
    }
  }

  conto[["posta_partite"]] <- sum(partite)
  conto[["posta_fallite"]] <- sum(!partite)

  list(
    recapitate = changed[partite, , drop = FALSE],
    errori = errori,
    contatori = conto
  )
}
