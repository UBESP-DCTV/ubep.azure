#' Say an outcome in both languages
#'
#' The vocabulary of outcomes is closed and counts six words. This function
#' names all six, and a test walks `outcome_vocabulary()` to say so: adding a
#' seventh outcome without a translation stops the suite instead of shipping a
#' message with an English gap in the middle of an Italian sentence. That gate
#' fired when `held` was added, which is what it is for.
#'
#' @param outcome One word of `outcome_vocabulary()`.
#'
#' @return A character vector named `it` and `en`.
#'
#' @keywords internal
mail_outcome_words <- function(outcome) {
  stopifnot(is.character(outcome), length(outcome) == 1L, !is.na(outcome))

  said <- list(
    pending         = c(it = "in lavorazione",      en = "in progress"),
    applied         = c(it = "eseguita",            en = "applied"),
    simulated       = c(it = "simulata",            en = "simulated"),
    data_error      = c(it = "errore di dato",      en = "data error"),
    transport_error = c(it = "errore di trasporto", en = "transport error"),
    # Not "sospesa" and not "bloccata": the first says the round is still
    # deciding and the second says something broke. The row is intact, the
    # round read it, and it is waiting for a person -- which is what a referent
    # has to understand from one word before reading the rest.
    held            = c(it = "trattenuta",           en = "held")
  )

  if (!outcome %in% names(said)) {
    stop(
      "mail_outcome_words(): esito fuori vocabolario: ", outcome,
      call. = FALSE
    )
  }

  said[[outcome]]
}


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
#' longer work. The welcome and the message with the key tell a date, and this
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
#' "Ciao Anna" and "Hi Anna", the form of the approved drafts: no comma, since
#' `mail_frame()` joins the two with " // " and writes "(English below)". A
#' missing name leaves the bare "Ciao" and "Hi".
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
#' Italian and in English on the same line, as the approved drafts have them.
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


#' The whole body of a channel mail, in the form of the approved drafts
#'
#' Greeting, an optional TL;DR, the bilingual body
#' (`mail_bilingual_body()`), an optional line for questions and the closing
#' (`MAIL_CLOSING`). The greeting reads "<it> // <en> (English below)". The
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


#' Say what `applied` did, which is not the same thing twice
#'
#' `applied` is one word for two opposite facts and the module has no second
#' word: it means "what the row asked for was done", and what it asked for is
#' in `request_status`. The alert body had to print the vocabulary and ask the
#' reader to apply it. The mail of record 9 in the field test is what this
#' exists to prevent -- it said `applied` on a revocation, naming nobody, and
#' whoever read it understood that an access had been granted.
#'
#' A third fact has the same word: an active row whose last day has passed,
#' carried out and unchanged, and whose person somebody removed from the
#' project. The round writes nothing and reads the pair back as absent, which
#' is the row's own wish, and the message says that instead of a grant.
#'
#' A fourth fact has the same word again: an active row whose last day has
#' passed on the day of the round and whose person is on the project all the
#' same, because somebody put them back by hand, with the day the row says or
#' with another that the round brought back to it. REDCap stores the day after
#' the last, and on it does not let the person in. Whether the channel wrote
#' is no part of the sentence, which is the same for both.
#'
#' @param request_status The row's `request_status`.
#' @param applied_as The row's read-back, `"absent"` when the pair is not on
#'   the instance. Empty when the caller does not say.
#' @param at The time of the round, UTC, `"%Y-%m-%d %H:%M"`: the day against
#'   which the stored expiration of `applied_as` is read. Empty or not a date,
#'   and the fourth fact is not told.
#'
#' @return A character vector named `it` and `en`.
#'
#' @keywords internal
mail_status_words <- function(request_status, applied_as = "", at = "") {
  applied_as <- if (is.null(applied_as) || length(applied_as) != 1L ||
                      is.na(applied_as)) {
    ""
  } else {
    trimws(as.character(applied_as))
  }
  if (identical(as.character(request_status), "revoked")) {
    c(it = "l'accesso e' stato tolto", en = "the access has been removed")
  } else if (identical(applied_as, "absent")) {
    c(
      it = paste0(
        "l'ultimo giorno di accesso e' passato e la persona non e' piu' ",
        "sul progetto: il canale non ha scritto niente sull'istanza"
      ),
      en = paste0(
        "the last day of access has passed and the person is no longer on ",
        "the project: the channel wrote nothing on the instance"
      )
    )
  } else if (mail_expiration_reached(applied_as, at)) {
    c(
      it = paste0(
        "la persona e' sul progetto, ma l'ultimo giorno di accesso della ",
        "richiesta e' passato: REDCap non la fa entrare"
      ),
      en = paste0(
        "the person is on the project, but the last day of access of the ",
        "request has passed: REDCap does not let them in"
      )
    )
  } else {
    c(it = "l'accesso e' stato concesso", en = "the access has been granted")
  }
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


#' Compose the message that tells whoever filed a row how it went
#'
#' Both languages in one message, Italian above and English below: the channel
#' does not know which one the recipient reads -- the address it goes to,
#' `mail_referent()`, is a UPN and says nothing about it -- so sending two
#' would double the post without knowing which of them could be dropped.
#'
#' @param row One register row as a list, carrying the dictionary's fields.
#'
#' @return A list with `subject` and `body`, both length one.
#'
#' @keywords internal
mail_outcome_message <- function(row) {
  stopifnot(is.list(row), !is.null(row[["record_id"]]))

  said <- mail_outcome_words(as.character(row[["outcome"]]))
  status <- mail_status_words(
    row[["request_status"]], row[["applied_as"]], at = row[["outcome_at"]]
  )
  id <- as.character(row[["record_id"]])
  locale <- mail_said_or(mail_local_time(row[["outcome_at"]]), "non nota")

  # Only an executed row gets the sentence that says which of the two opposite
  # things `applied` meant. On every other outcome nothing was done, and the
  # sentence would be answering a question nobody asked.
  #
  # An applied change that handed the row over says so right after it: the
  # reader is the new owner, and the message is where they learn that the
  # approvals of the row's changes are theirs now.
  fatto <- if (identical(as.character(row[["outcome"]]), "applied")) {
    passaggio <- isTRUE(row[["passed"]])
    list(
      it = c(
        paste0("Che cosa e' successo: ", status[["it"]], "."),
        if (passaggio) {
          paste0(
            "Da questa modifica la riga e' tua: le modifiche di altri ",
            "referenti aspettano la tua approvazione, oppure quella di IT."
          )
        }
      ),
      en = c(
        paste0("What happened: ", status[["en"]], "."),
        if (passaggio) {
          paste0(
            "From this change on the row is yours: changes by other ",
            "referents wait for your approval, or IT's."
          )
        }
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # A deactivated account is the one transport code that does not clear by
  # itself: the row stays in the queue until IT enables the account, and the
  # generic line on TRASPORTO_ ("returns to the queue by itself") would tell the
  # referent to wait for something that only a reply to IT brings about. The
  # codes of a row are comma-separated in `outcome_detail`, and some carry a
  # value after a colon, `SIGILLO_DIVERSO:<seal>`: they are compared by name.
  codici <- trimws(strsplit(
    mail_said_or(row[["outcome_detail"]], ""), ",", fixed = TRUE
  )[[1]])
  nomi_codici <- sub(":.*$", "", codici)
  disattivato <- "TRASPORTO_ACCOUNT_DISATTIVATO" %in% nomi_codici
  # The other transport codes that do not clear by themselves, decided on
  # 2026-11-09 and on 2026-11-12 (item 11 of the 0.27.0): a row carried out
  # whose account changed on Entra, whose username names another account
  # now, or whose account carries another username.
  identita_cambiata <- "TRASPORTO_IDENTITA_CAMBIATA" %in% nomi_codici
  riassegnato <- "TRASPORTO_NOME_RIASSEGNATO" %in% nomi_codici
  rinominato <- "TRASPORTO_ACCOUNT_RINOMINATO" %in% nomi_codici
  # And, since the 0.31.0, a closed row revoked whose person written resolves
  # to the name granted, held by another account (C2 of the review of the
  # 0.30.2).
  diverso <- "TRASPORTO_ACCOUNT_DIVERSO" %in% nomi_codici
  cambiato <- identita_cambiata || riassegnato || rinominato || diverso
  # A closed row revoked (set back to active and revoked again, or left
  # revoked and edited), stopped because its contact does not identify the
  # person (0.30.2, decided on 2026-12-03): another account with the same
  # name and another contact, often a namesake who may hold the name of
  # then, or the contact on more than one account. The plain advice,
  # correct the contact, would move the revocation onto whoever the new
  # contact names: with the namesake's, the round can take his name off the
  # project, also an access of his own (measured in the 0.30.2). The
  # message sends the referent to IT, which removes the old login by hand
  # and deletes the row.
  recapito_chiusa <- identical(
    mail_said_or(row[["closed_revoked"]], ""), "yes"
  ) && "DATO_RECAPITO_NON_IDENTIFICA" %in% nomi_codici

  # What a row carried out on one pair and stopped on another was carried
  # out on (`pair_change()`): the referent sets the fields back to it, so
  # the message names it.
  eseguita <- list(
    server = mail_said_or(row[["executed_server"]], "non noto"),
    project_id = mail_said_or(row[["executed_project_id"]], "non noto"),
    username = mail_said_or(row[["executed_username"]], "non noto")
  )
  executed <- list(
    server = mail_said_or(row[["executed_server"]], "unknown"),
    project_id = mail_said_or(row[["executed_project_id"]], "unknown"),
    username = mail_said_or(row[["executed_username"]], "unknown")
  )

  # A row carried out does not change its pair, decided on 2026-11-09. The
  # message says what the row asks for now, what was carried out, and the
  # two ways out; and that an approval is not one of them, since the round
  # refuses the change whoever approves it.
  coppia <- if ("DATO_COPPIA_CAMBIATA" %in% nomi_codici) {
    parti <- trimws(strsplit(
      mail_said_or(row[["pair_changed"]], ""), ",", fixed = TRUE
    )[[1]])
    nomi <- list(
      server = c(it = "un'altra istanza", en = "another instance"),
      project_id = c(it = "un altro progetto", en = "another project"),
      person = c(it = "un'altra persona", en = "another person")
    )
    parti <- intersect(names(nomi), parti)
    if (length(parti) == 0L) {
      parti <- names(nomi)
    }
    # A revocation with the fields not set back stays stopped when the
    # instance or the project moved, and on the person alone only when the
    # round could not revoke the name carried out (`revocation_exits()`,
    # item 39 of the limits and C1 of its review): the round says which in
    # `revocation_stays`. Without it, the instance and the project decide.
    resta <- mail_said_or(row[["revocation_stays"]], "")
    ferma <- if (resta %in% c("yes", "no")) {
      identical(resta, "yes")
    } else {
      any(c("server", "project_id") %in% parti)
    }
    ferma_it <- if (ferma) {
      " Revocata senza riportare i campi, la riga resta ferma qui."
    } else {
      ""
    }
    ferma_en <- if (ferma) {
      " Revoked without setting the fields back, the row stays stopped here."
    } else {
      ""
    }
    chiede <- function(lingua, congiunzione) {
      parole <- vapply(nomi[parti], function(n) n[[lingua]], character(1))
      if (length(parole) == 1L) {
        return(parole)
      }
      paste(
        paste(parole[-length(parole)], collapse = ", "),
        congiunzione, parole[[length(parole)]]
      )
    }
    list(
      it = c(
        "",
        paste0(
          "Questa richiesta e' gia' stata eseguita, e la riga ora chiede ",
          chiede("it", "e"), ": una richiesta eseguita non cambia istanza, ",
          "progetto o persona. Il canale non ha scritto niente sull'istanza ",
          "e non ha creato nessun account: l'accesso eseguito resta com'era, ",
          "e la riga resta ferma."
        ),
        paste0(
          "Eseguita su: ", eseguita[["server"]], ", progetto ",
          eseguita[["project_id"]], ", per ", eseguita[["username"]], "."
        ),
        paste0("Modificata da: ", mail_said_or(
          row[["edited_by"]], "non stabilito dal registro degli eventi"
        )),
        "",
        "Le uscite sono due.",
        paste0(
          "- Se la modifica e' un errore, riporta istanza, progetto, nome, ",
          "cognome e indirizzo di contatto ai valori eseguiti: al giro ",
          "successivo la riga torna com'era."
        ),
        paste0(
          "- Se serve un'altra persona o un altro progetto, riporta i campi ",
          "ai valori eseguiti e porta Requested state a revoked, se l'accesso ",
          "eseguito non serve piu'; poi crea una richiesta nuova.", ferma_it
        ),
        "",
        paste0(
          "Non serve approvare: un'approvazione non fa passare un cambio di ",
          "istanza, progetto o persona."
        )
      ),
      en = c(
        "",
        paste0(
          "This request has already been applied, and the row now asks for ",
          chiede("en", "and"), ": an applied request does not change ",
          "instance, project or person. The channel wrote nothing on the ",
          "instance and created no account: the access that was applied ",
          "stays as it was, and the row stays stopped."
        ),
        paste0(
          "Applied on: ", executed[["server"]], ", project ",
          executed[["project_id"]], ", for ", executed[["username"]], "."
        ),
        paste0("Edited by: ", mail_said_or(
          row[["edited_by"]], "not established from the event log"
        )),
        "",
        "There are two ways out.",
        paste0(
          "- If the edit is a mistake, set instance, project, first name, ",
          "last name and contact e-mail back to the applied values: on the ",
          "next round the row is back as it was."
        ),
        paste0(
          "- If another person or another project is needed, set the fields ",
          "back to the applied values and set Requested state to revoked, if ",
          "the applied access is no longer needed; then file a new request.",
          ferma_en
        ),
        "",
        paste0(
          "No approval is needed: an approval does not let a change of ",
          "instance, project or person through."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # A row revoked and closed on a person gone from Entra, and set back to
  # active (item 14 of the limits, 0.29.0, D4 of its design). Revoked again,
  # it is closed again: the revocation goes to the name the round finds now,
  # not to the old login, and the row holds the pair against the new request.
  # Left to IT's procedure: the message of the stops whose way out is a
  # revocation and a new request says so.
  chiusa <- identical(mail_said_or(row[["closed_reopened"]], ""), "yes")
  indecisa <- identical(mail_said_or(row[["reopened_undecided"]], ""), "yes")
  # What a revocation of the closed row does, said once: after the closure
  # where the message has not told it yet, by itself in the paragraph of the
  # row set back to active, which opens with the closure.
  revoca_chiusa <- list(
    it = paste0(
      "puo' non togliere il vecchio login dal progetto, e tiene la coppia ",
      "contro la richiesta nuova. IT toglie a mano il vecchio login, se c'e' ",
      "ancora, e cancella la riga vecchia quando la revoca e' applicata; poi ",
      "la richiesta nuova si esegue."
    ),
    en = paste0(
      "may not take the old login off the project, and holds the pair ",
      "against the new request. IT takes the old login off by hand, if it is ",
      "still there, and deletes the old row once the revocation is applied; ",
      "then the new request is carried out."
    )
  )
  vecchio_login <- list(
    it = paste0(
      "Questa riga era stata revocata e chiusa quando la persona non era ",
      "piu' su Entra: revocata, ", revoca_chiusa[["it"]]
    ),
    en = paste0(
      "This row had been revoked and closed when the person was no longer on ",
      "Entra: revoked, it ", revoca_chiusa[["en"]]
    )
  )

  # The account carried out changed on Entra and nobody wrote the person in
  # the row, decided on 2026-11-09: the referent has nothing to undo, and IT,
  # in copy, looks at the account.
  #
  # On a closed row set back to active whose account the round could not
  # judge (`reopened_undecided`, item 14 of the limits, 0.29.0) the account
  # may be the one of then: the message says what the round could not
  # establish, and the way out, a revocation and a new request once IT has
  # looked at the account. An account born after the first execution of the
  # row holds a name given again, and IT looks at the rights of the login as
  # for a username given again, `TRASPORTO_NOME_RIASSEGNATO` (decision 23 of
  # the 0.29.0, WI_004c 00.07). The codes stay out of the sentences of the
  # paragraphs, as in the rest of the message (0.29.1).
  account <- if (identita_cambiata && indecisa) {
    trovato_it <- mail_said_or(row[["username"]], "nessuno")
    trovato_en <- mail_said_or(row[["username"]], "none")
    # V4b and V4c stop the row before the round looks at the directory, also
    # with the person still absent. Nobody found: revoked, the row closes
    # again and holds no pair, and IT has no old row to delete.
    trovato <- nzchar(mail_said_or(row[["username"]], ""))
    list(
      it = c(
        "",
        paste0(
          "Questa richiesta era stata revocata e chiusa quando la persona non ",
          "era piu' su Entra, ed e' stata riattivata. Il canale non e' ",
          "riuscito a stabilire se l'account che porta ora il nome utente ",
          "eseguito e' quello a cui aveva dato l'accesso, e non concede ",
          "finche' non lo sa: sull'istanza non e' cambiato niente, e la riga ",
          "resta ferma."
        ),
        paste0(
          "Eseguita per: ", eseguita[["username"]], ", su ",
          eseguita[["server"]], ", progetto ", eseguita[["project_id"]], "."
        ),
        paste0("Account trovato ora: ", trovato_it),
        if (trovato) {
          paste0(
            "IT verifica su Entra quando e' stato creato l'account che porta ",
            "il nome (proprieta' dell'utente, Created date time) e, per un ",
            "cambio recente, negli Audit logs, che tengono da 7 a 30 giorni. ",
            "Se l'account e' nato dopo la prima esecuzione della riga, il ",
            "nome e' stato ridato: IT guarda i diritti del login sulle ",
            "istanze come per un nome utente dato di nuovo. Non modificare ",
            "la riga: revocala e compila una richiesta nuova."
          )
        } else {
          paste0(
            "Il canale non ha trovato su Entra un account per la persona ",
            "della riga. IT verifica su Entra chi porta ora il nome utente ",
            "eseguito, se qualcuno lo porta, e che la persona non sia ",
            "tornata con un altro account. Non modificare la riga: revocala ",
            "e compila una richiesta nuova. Revocata, la riga si chiude di ",
            "nuovo, senza tenere la coppia contro la richiesta nuova."
          )
        },
        if (trovato) paste0("Revocata, la riga ", revoca_chiusa[["it"]])
      ),
      en = c(
        "",
        paste0(
          "This request had been revoked and closed when the person was no ",
          "longer on Entra, and was set back to active. The channel could not ",
          "establish whether the account that now holds the applied username ",
          "is the one it had given the access to, and grants nothing until it ",
          "knows: nothing has changed on the instance, and the row stays ",
          "stopped."
        ),
        paste0(
          "Applied for: ", executed[["username"]], ", on ",
          executed[["server"]], ", project ", executed[["project_id"]], "."
        ),
        paste0("Account found now: ", trovato_en),
        if (trovato) {
          paste0(
            "IT checks on Entra when the account holding the name was ",
            "created (user properties, Created date time) and, for a recent ",
            "change, the Audit logs, which keep 7 to 30 days. If the account ",
            "was born after the first execution of the row, the name was ",
            "given again: IT looks at the rights of the login on the ",
            "instances as for a username given again. Do not edit the row: ",
            "revoke it and file a new request."
          )
        } else {
          paste0(
            "The channel found no account on Entra for the person of the ",
            "row. IT checks on Entra who holds the applied username now, if ",
            "anybody does, and that the person has not come back with ",
            "another account. Do not edit the row: revoke it and file a new ",
            "request. Revoked, the row is closed again, without holding the ",
            "pair against the new request."
          )
        },
        if (trovato) paste0("Revoked, the row ", revoca_chiusa[["en"]])
      )
    )
  } else if (identita_cambiata) {
    trovato_it <- mail_said_or(row[["username"]], "nessuno")
    trovato_en <- mail_said_or(row[["username"]], "none")
    # Nobody found, a person to create: a revocation of the closed row closes
    # again and holds no pair, and the new request creates the person.
    altro <- chiusa && nzchar(mail_said_or(row[["username"]], ""))
    list(
      it = c(
        "",
        paste0(
          "La persona di questa richiesta non corrisponde piu', su Entra, ",
          "all'account a cui il canale aveva dato l'accesso: l'account e' ",
          "stato rinominato o cancellato, oppure ha cambiato nome o cognome, ",
          "e nella riga nessuno ha cambiato la persona. Il canale non cambia ",
          "il nome utente di una richiesta eseguita e non crea un account al ",
          "suo posto: sull'istanza non e' cambiato niente, e la riga resta ",
          "ferma."
        ),
        paste0(
          "Eseguita per: ", eseguita[["username"]], ", su ",
          eseguita[["server"]], ", progetto ", eseguita[["project_id"]], "."
        ),
        paste0("Account trovato ora: ", trovato_it),
        paste0(
          "IT verifica l'account su Entra; non serve modificare la riga."
        ),
        if (altro) {
          paste0(
            "Se IT conclude che l'account non e' quello di allora, revoca la ",
            "riga e compila una richiesta nuova. ", vecchio_login[["it"]]
          )
        }
      ),
      en = c(
        "",
        paste0(
          "The person of this request no longer matches, on Entra, the ",
          "account the channel had given the access to: the account was ",
          "renamed or deleted, or its first or last name changed, and nobody ",
          "changed the person in the row. The channel does not change the ",
          "username of an applied request nor create an account in its ",
          "place: nothing has changed on the instance, and the row stays ",
          "stopped."
        ),
        paste0(
          "Applied for: ", executed[["username"]], ", on ",
          executed[["server"]], ", project ", executed[["project_id"]], "."
        ),
        paste0("Account found now: ", trovato_en),
        "IT checks the account on Entra; the row needs no edit.",
        if (altro) {
          paste0(
            "If IT concludes that the account is not the one of then, revoke ",
            "the row and file a new request. ", vecchio_login[["en"]]
          )
        }
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # The username carried out names another account now (item 11 of the
  # 0.27.0): deleted and given again, or made again by hand. Whoever holds
  # it now holds what the old login had, so IT looks at Entra and at the
  # instances. The owner revokes the row in any case, decided on 2026-11-15
  # with the documents 00.05: the name carried out, with the access, belongs
  # now to another account, and the revocation takes the access away from it.
  # A person who still needs the access gets a new request.
  #
  # On a closed row set back to active the revocation may not take the
  # access off (decision 23 of the 0.29.0, SOP 00.07 section 4.5 and WI_004a
  # 00.07): revoked, the row is judged again on the empty name of the
  # closure, by the person it names. Measured in the 0.29.1: with the name
  # given to somebody else the person does not resolve to the account that
  # holds it, the revocation asks the instance nothing (on the test register
  # the row stops on a collision), and IT removes the access left on the
  # project; with the account made again by hand for the person of then the
  # revocation takes the access off the name.
  #
  # In that second case the new request resolves the same name, and the
  # revoked row holds the pair against it, closed or not (WI_004c 00.07): IT
  # deletes the old row once the revocation is applied. A name given to
  # somebody else makes the new request a collision under another name,
  # which no pair stops.
  nome_riassegnato <- if (riassegnato) {
    revoca <- if (chiusa) {
      list(
        it = paste0(
          ". Questa riga era stata revocata e chiusa quando la persona non ",
          "era piu' su Entra, ed e' stata riattivata: se il nome e' passato a ",
          "un'altra persona, la revoca non toglie l'accesso a quel nome, e ",
          "l'accesso rimasto sul progetto lo toglie IT."
        ),
        en = paste0(
          ". This row had been revoked and closed when the person was no ",
          "longer on Entra, and was set back to active: if the name went to ",
          "somebody else, the revocation does not take the access away from ",
          "that name, and IT removes the access left on the project."
        )
      )
    } else {
      list(
        it = ", e la revoca toglie l'accesso a quel nome.",
        en = ", and the revocation takes the access away from that name."
      )
    }
    list(
      it = c(
        "",
        paste0(
          "Il nome utente a cui il canale aveva dato l'accesso ora e' di un ",
          "altro account su Entra: l'account di allora e' stato cancellato ",
          "e il nome e' stato dato di nuovo, oppure l'account e' stato ",
          "ricreato a mano con lo stesso nome. Il canale non cambia il nome ",
          "utente di una richiesta eseguita: sull'istanza non e' cambiato ",
          "niente, e la riga resta ferma."
        ),
        paste0(
          "Eseguita per: ", eseguita[["username"]], ", su ",
          eseguita[["server"]], ", progetto ", eseguita[["project_id"]], "."
        ),
        paste0(
          "IT verifica su Entra chi porta ora il nome, e i diritti di quel ",
          "nome sulle istanze. Non modificare la riga: revocala in ogni caso, ",
          "perche' il nome eseguito, con l'accesso, ora e' di un altro ",
          "account", revoca[["it"]], " Se alla persona l'accesso serve ",
          "ancora, compila poi una richiesta nuova. Se il nuovo titolare e' ",
          "la persona di prima, con l'account ricreato a mano, la riga ",
          "revocata tiene la coppia contro la richiesta nuova: IT la cancella ",
          "quando la revoca e' applicata, e al giro dopo la richiesta nuova ",
          "si esegue."
        )
      ),
      en = c(
        "",
        paste0(
          "The username the channel had given the access to belongs now to ",
          "another account on Entra: the account of then was deleted and ",
          "the name given again, or the account was made again by hand ",
          "under the same name. The channel does not change the username of ",
          "an applied request: nothing has changed on the instance, and the ",
          "row stays stopped."
        ),
        paste0(
          "Applied for: ", executed[["username"]], ", on ",
          executed[["server"]], ", project ", executed[["project_id"]], "."
        ),
        paste0(
          "IT checks on Entra who holds the name now, and the rights of that ",
          "name on the instances. Do not edit the row: revoke it in any case, ",
          "because the username applied, with the access, belongs now to ",
          "another account", revoca[["en"]], " If the person still needs the ",
          "access, then fill in a new request. If the new holder is the ",
          "person of then, with the account made again by hand, the revoked ",
          "row holds the pair against the new request: IT deletes it once the ",
          "revocation is applied, and at the next round the new request is ",
          "carried out."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # The account carried out carries another username on Entra (item 11 of
  # the 0.27.0). The row is not edited: if the new name stays, the owner
  # revokes it, the next round takes the old login off the project, and a
  # new request finds the new name.
  account_rinominato <- if (rinominato) {
    nome_it <- mail_said_or(row[["entra_now"]], "non noto")
    nome_en <- mail_said_or(row[["entra_now"]], "unknown")
    list(
      it = c(
        "",
        paste0(
          "L'account a cui il canale aveva dato l'accesso e' stato ",
          "rinominato su Entra, e nessun account porta piu' il nome utente ",
          "di allora. Il canale non cambia il nome utente di una richiesta ",
          "eseguita: sull'istanza non e' cambiato niente, e la riga resta ",
          "ferma."
        ),
        paste0(
          "Eseguita per: ", eseguita[["username"]], ", su ",
          eseguita[["server"]], ", progetto ", eseguita[["project_id"]], "."
        ),
        paste0("Nome utente dell'account ora: ", nome_it),
        if (chiusa) {
          paste0(
            "Non serve modificare la riga: IT verifica l'account su Entra. Se ",
            "il nome nuovo resta, revoca la riga e compila una richiesta ",
            "nuova, che trova il nome nuovo."
          )
        } else {
          paste0(
            "Non serve modificare la riga: IT verifica l'account su Entra. Se ",
            "il nome nuovo resta, revoca la riga, che toglie l'accesso al ",
            "nome di allora, e compila una richiesta nuova, che trova il nome ",
            "nuovo."
          )
        },
        if (chiusa) vecchio_login[["it"]]
      ),
      en = c(
        "",
        paste0(
          "The account the channel had given the access to was renamed on ",
          "Entra, and no account carries the username of then any more. The ",
          "channel does not change the username of an applied request: ",
          "nothing has changed on the instance, and the row stays stopped."
        ),
        paste0(
          "Applied for: ", executed[["username"]], ", on ",
          executed[["server"]], ", project ", executed[["project_id"]], "."
        ),
        paste0("Username of the account now: ", nome_en),
        if (chiusa) {
          paste0(
            "The row needs no edit: IT checks the account on Entra. If the ",
            "new name stays, revoke the row and file a new request, which ",
            "finds the new name."
          )
        } else {
          paste0(
            "The row needs no edit: IT checks the account on Entra. If the ",
            "new name stays, revoke the row, which takes the access away from ",
            "the username of then, and file a new request, which finds the ",
            "new name."
          )
        },
        if (chiusa) vecchio_login[["en"]]
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  recapito_omonimo <- if (recapito_chiusa) {
    list(
      it = c(
        "",
        paste0(
          "Questa riga era stata revocata e chiusa quando la persona non era ",
          "piu' su Entra. Revocata, si giudica sulla persona che nomina, e il ",
          "recapito non la identifica: su Entra c'e' un altro account con lo ",
          "stesso nome e cognome e un altro recapito, di solito un omonimo, ",
          "che puo' portare il nome utente di allora, oppure il recapito e' ",
          "su piu' account. Sull'istanza non e' cambiato niente, e la riga ",
          "resta ferma."
        ),
        paste0(
          "Non cambiare il recapito: con quello di un omonimo, la revoca ",
          "potrebbe togliere dal progetto il suo nome utente, anche un ",
          "accesso suo. Scrivi a IT, che verifica l'account su Entra, toglie ",
          "a mano il vecchio login dal progetto, se c'e' ancora, e cancella ",
          "la riga."
        )
      ),
      en = c(
        "",
        paste0(
          "This row had been revoked and closed when the person was no longer ",
          "on Entra. Revoked, it is judged on the person it names, and the ",
          "contact does not identify them: Entra holds another account with ",
          "the same first and last name and another contact, usually a ",
          "namesake, who may hold the username of then, or the contact is on ",
          "more than one account. Nothing has changed on the instance, and ",
          "the row stays stopped."
        ),
        paste0(
          "Do not change the contact: with a namesake's, the revocation could ",
          "take his username off the project, an access of his own included. ",
          "Write to IT, who checks the account on Entra, takes the old login ",
          "off the project by hand, if it is still there, and deletes the row."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # The same row once the contact was changed anyway, or by an import (C2 of
  # the review of the 0.30.2, decided on 2026-12-11): the person written
  # resolves to the name granted, held now by another account, and the round
  # does not revoke it. The way out is IT's, as above.
  account_diverso <- if (diverso) {
    list(
      it = c(
        "",
        paste0(
          "Questa riga era stata revocata e chiusa quando la persona non era ",
          "piu' su Entra. Revocata, si giudica sulla persona che nomina: ",
          "nella riga la persona e' stata cambiata, e ora corrisponde su ",
          "Entra a un account diverso da quello a cui il canale aveva dato ",
          "l'accesso, con lo stesso nome utente, di solito un omonimo. Il ",
          "canale non revoca: toglierebbe dal progetto il nome utente di ",
          "quell'account, anche un accesso suo. Sull'istanza non e' cambiato ",
          "niente, e la riga resta ferma."
        ),
        paste0(
          "Eseguita per: ", eseguita[["username"]], ", su ",
          eseguita[["server"]], ", progetto ", eseguita[["project_id"]], "."
        ),
        paste0(
          "Non modificare la riga e non cambiare di nuovo il recapito: IT ",
          "verifica l'account su Entra, toglie a mano il vecchio login dal ",
          "progetto, se c'e' ancora, e cancella la riga."
        )
      ),
      en = c(
        "",
        paste0(
          "This row had been revoked and closed when the person was no longer ",
          "on Entra. Revoked, it is judged on the person it names: the person ",
          "in the row was changed, and now matches on Entra an account other ",
          "than the one the channel had given the access to, with the same ",
          "username, usually a namesake. The channel does not revoke: it ",
          "would take that account's username off the project, an access of ",
          "its own included. Nothing has changed on the instance, and the row ",
          "stays stopped."
        ),
        paste0(
          "Applied for: ", executed[["username"]], ", on ",
          executed[["server"]], ", project ", executed[["project_id"]], "."
        ),
        paste0(
          "Do not edit the row and do not change the contact again: IT checks ",
          "the account on Entra, takes the old login off the project by hand, ",
          "if it is still there, and deletes the row."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # A collision is the one data error whose answer is not a correction:
  # when the account that holds the composed name is somebody else, the
  # referent answers by pasting the proposal into `distinct_username`, and
  # the round creates the account (decided on 2026-10-27). The message says
  # both answers, names the name taken, which the referent looks up in the
  # directory, and writes the proposal out on a line of its own, to be
  # pasted as it is. The proposal is the one the code carries, which is
  # this round's; a code without it falls back on the row's username. An
  # answer written before the proposal does not count (`log_answer_stands()`),
  # and the referent who wrote it early finds the proposal already in the
  # field: the message says to empty it and paste it again, since REDCap logs
  # no write that leaves a value as it was.
  # A row the channel already carried out gets no such invitation (L5 of the
  # 0.24.0 notes): it is sent to IT.
  #
  # A composed name free on Entra and known to REDCap (item 4 (b') of the
  # 0.26.0, `known_to_redcap`) has nobody in the directory to look at: the
  # name was an account's that Entra no longer holds and a production
  # instance still remembers, and the only answer is the proposal. The code
  # is the same, so the table of codes, the answer and the work instruction
  # hold; the paragraph says what happened.
  collisione <- if ("DATO_IDENTITA_IN_COLLISIONE" %in% nomi_codici) {
    codice <- codici[nomi_codici == "DATO_IDENTITA_IN_COLLISIONE"][[1L]]
    proposta <- if (grepl(":", codice, fixed = TRUE)) {
      sub("^[^:]*:", "", codice)
    } else {
      mail_said_or(row[["username"]], "")
    }
    occupato <- mail_said_or(row[["composed"]], "")
    tra_virgole <- if (nzchar(occupato)) paste0(", ", occupato, ",") else ""
    # A row the channel has already carried out takes no such answer: with
    # the proposal pasted in, the round would not create the account, it
    # would find the row's account changed and stop on
    # `TRASPORTO_IDENTITA_CAMBIATA` with nothing made. The seal the round
    # believes, from the owners' log, comes as `seal_carried`; a caller that
    # does not say falls back on the field of the register.
    eseguita_dal_canale <- nzchar(mail_said_or(
      row[["seal_carried"]] %||% row[["applied_seal"]], ""
    ))
    if (eseguita_dal_canale) {
      list(
        it = c(
          "",
          paste0(
            "Il nome utente composto da nome e cognome della riga",
            tra_virgole, " e' di un account con nome o cognome diversi. La ",
            "richiesta e' gia' stata eseguita: il canale non crea un altro ",
            "account per una richiesta eseguita, e un altro nome utente ",
            "scritto nella riga non cambia l'esito."
          ),
          "",
          paste0(
            "Non modificare la riga: scrivi a IT, che verifica l'account ",
            "su Entra e dice come procedere."
          )
        ),
        en = c(
          "",
          paste0(
            "The username composed from the row's first and last name",
            tra_virgole, " belongs to an account with a different first or ",
            "last name. The request has already been carried out: the ",
            "channel does not create another account for a request carried ",
            "out, and another username written in the row does not change ",
            "the outcome."
          ),
          "",
          paste0(
            "Do not edit the row: write to IT, who checks the account on ",
            "Entra and says how to proceed."
          )
        )
      )
    } else if (isTRUE(as.logical(row[["known_to_redcap"]]))) {
      list(
        it = c(
          "",
          paste0(
            "Il nome utente composto da nome e cognome della riga",
            tra_virgole, " non e' di nessun account su Entra, ma REDCap ",
            "ricorda ancora un login con quel nome, con un account o con ",
            "diritti su un progetto: e' stato di qualcuno che su Entra non ",
            "c'e' piu'. Il canale non lo riusa, perche' chi lo ricevesse ",
            "troverebbe i progetti del vecchio login. In rubrica non c'e' ",
            "nessun account da guardare: la sola risposta e' incollare il ",
            "nome utente proposto"
          ),
          "",
          paste0("    ", proposta),
          "",
          paste0(
            "nel campo \"Another person: create this username\" ",
            "(distinct_username) della riga: al giro successivo il canale ",
            "crea l'account con quel nome, manda a te la chiave e alla ",
            "persona il benvenuto. La risposta vale solo per questa ",
            "proposta: se la proposta cambia, arriva un messaggio con ",
            "quella nuova. Se il campo porta gia' questo nome, scritto ",
            "prima di questo messaggio, non vale: svuotalo, salva la riga ",
            "e incollalo di nuovo. Scritta da un altro referente, aspetta ",
            "l'approvazione del referente della riga, oppure di IT."
          ),
          "",
          paste0(
            "Se la persona e' la stessa che aveva quel nome, riceve un nome ",
            "nuovo e non ritrova i progetti del vecchio login: chiedili di ",
            "nuovo con le richieste del nome nuovo."
          )
        ),
        en = c(
          "",
          paste0(
            "The username composed from the row's first and last name",
            tra_virgole, " belongs to no account on Entra, but REDCap still ",
            "remembers a login with that name, as an account or as rights on ",
            "a project: it was somebody's who is no longer on Entra. The ",
            "channel does not reuse it, since whoever received it would find ",
            "the old login's projects. There is no account in the directory ",
            "to look at: the only answer is to paste the proposed username"
          ),
          "",
          paste0("    ", proposta),
          "",
          paste0(
            "into the row's \"Another person: create this username\" field ",
            "(distinct_username): on the next round the channel creates the ",
            "account with that name, and sends you the key and the person the ",
            "welcome. The answer holds for this proposal only: if the ",
            "proposal changes, a message with the new one follows. If the ",
            "field already holds this name, written before this message, it ",
            "does not count: empty it, save the row and paste it again. ",
            "Written by another referent, it waits for the approval of ",
            "whoever owns the row, or of IT."
          ),
          "",
          paste0(
            "If the person is the one who had that name, they receive a new ",
            "one and do not find the old login's projects: ask for them again ",
            "with requests for the new name."
          )
        )
      )
    } else {
      list(
        it = c(
          "",
          paste0(
            "Il nome utente composto da nome e cognome della riga",
            tra_virgole, " e' di un account con nome o cognome diversi. Se ",
            "quell'account non e' la persona di questa riga, incolla il nome ",
            "utente proposto"
          ),
          "",
          paste0("    ", proposta),
          "",
          paste0(
            "nel campo \"Another person: create this username\" ",
            "(distinct_username) della riga: al giro successivo il canale ",
            "crea l'account con quel nome, manda a te la chiave e alla ",
            "persona il benvenuto. La risposta vale solo per questa ",
            "proposta: se la proposta cambia, arriva un messaggio con ",
            "quella nuova. Se il campo porta gia' questo nome, scritto ",
            "prima di questo messaggio, non vale: svuotalo, salva la riga ",
            "e incollalo di nuovo. Scritta da un altro referente, aspetta ",
            "l'approvazione del referente della riga, oppure di IT."
          ),
          "",
          paste0(
            "Se e' la stessa persona, lascia vuoto il campo: correggi nome o ",
            "cognome della riga, oppure scrivi a IT se e' sbagliato l'account."
          )
        ),
        en = c(
          "",
          paste0(
            "The username composed from the row's first and last name",
            tra_virgole, " belongs to an account with a different first or ",
            "last name. If that account is not the person this row is for, ",
            "paste the proposed username"
          ),
          "",
          paste0("    ", proposta),
          "",
          paste0(
            "into the row's \"Another person: create this username\" field ",
            "(distinct_username): on the next round the channel creates the ",
            "account with that name, and sends you the key and the person the ",
            "welcome. The answer holds for this proposal only: if the ",
            "proposal changes, a message with the new one follows. If the ",
            "field already holds this name, written before this message, it ",
            "does not count: empty it, save the row and paste it again. ",
            "Written by another referent, it waits for the approval of ",
            "whoever owns the row, or of IT."
          ),
          "",
          paste0(
            "If it is the same person, leave the field blank: correct the ",
            "row's first or last name, or write to IT if the account is wrong."
          )
        )
      )
    }
  } else {
    list(it = NULL, en = NULL)
  }

  # With nobody established as the row's owner the message goes to IT alone,
  # and says so on its first lines: IT reads it without knowing which of the
  # rows it concerns would have gone elsewhere.
  senza_referente <- if (nzchar(mail_referent(row))) {
    list(it = NULL, en = NULL)
  } else {
    list(
      it = "Referente della riga non stabilito: questo messaggio va solo a IT.",
      en = paste0(
        "Whoever owns the row is not established: this message goes to IT ",
        "only."
      )
    )
  }

  # A round stopped because the date in Rome turned before it acted
  # (`TRASPORTO_GIORNO_CAMBIATO`) leaves the rows of the instance with
  # nothing read back, as an instance that did not answer does. This one
  # answered: the round stopped before writing to it or creating the person.
  # Said as an instance that did not answer, the message sent the reader,
  # IT in copy, after a fault that is not there.
  giorno_cambiato <- "TRASPORTO_GIORNO_CAMBIATO" %in% nomi_codici
  giorno <- if (giorno_cambiato) {
    list(
      it = c(
        "",
        paste0(
          "La data di Roma e' cambiata mentre il giro girava, prima che ",
          "scrivesse sull'istanza o creasse la persona: il canale non ha ",
          "fatto niente, e il giro dopo giudica la riga sul suo giorno."
        )
      ),
      en = c(
        "",
        paste0(
          "The date in Rome changed while the round was running, before it ",
          "wrote to the instance or created the person: the channel did ",
          "nothing, and the next round judges the row on its own day."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }
  letto_vuoto <- if (giorno_cambiato) {
    list(
      it = "niente, il giro si e' fermato prima di scrivere",
      en = "nothing, the round stopped before writing"
    )
  } else {
    list(it = "l'istanza non ha risposto", en = "the instance did not answer")
  }

  # A held row is the only outcome that asks the reader to do something whose
  # instructions are not in the work instruction, and the value it asks them to
  # paste is computed from the row: a referent who is not told it cannot
  # approve anything, and a protection nobody can clear is an outage with a
  # nicer name. The message goes to whoever owns the row, the only person
  # whose approval counts, so it says that, and names who changed the row:
  # the owner is the one who has to judge the change. It does not say the
  # request had been applied: one still in the queue is held the same way.
  # And it says what the approval does not do: the gate asks the rights of
  # whoever wrote the change, not the approver's, and approving somebody
  # else's change hands the row over to them, a revocation alone excepted.
  trattenuta <- if (identical(as.character(row[["outcome"]]), "held")) {
    sigillo <- mail_said_or(row[["seal_now"]], "non disponibile, chiedi a IT")
    list(
      it = c(
        "",
        paste0(
          "Questa richiesta e' stata modificata, prima o dopo essere stata ",
          "eseguita, e il canale non ha applicato la modifica perche' non ",
          "risulta fatta solo dal referente della riga. La puo' approvare ",
          "solo il referente della riga, oppure IT: questo messaggio va al ",
          "referente della riga."
        ),
        paste0("Modificata da: ", mail_said_or(
          row[["edited_by"]], "non stabilito dal registro degli eventi"
        )),
        "",
        paste0(
          "Se la modifica e' giusta, incolla questo sigillo nel campo ",
          "approved_seal della riga:"
        ),
        "",
        paste0("    ", sigillo),
        "",
        paste0(
          "Vale per questa versione della riga e non per quelle dopo: se la ",
          "riga cambia ancora, arriva un sigillo nuovo. Vale una volta sola: ",
          "eseguita la modifica, l'approvazione e' consumata, e un sigillo ",
          "incollato prima della modifica non la approva. L'approvazione di ",
          "qualunque altro referente, compreso chi ha fatto la modifica, non ",
          "vale: il registro degli eventi di REDCap dice di chi e' la riga e ",
          "chi ha scritto che cosa."
        ),
        "",
        paste0(
          "Approvata, al giro successivo la modifica si esegue se chi l'ha ",
          "scritta ha User Rights con Full Access sul progetto (ognuno, se ",
          "sono piu' d'uno); altrimenti il giro la rifiuta con ",
          "DATO_AMBITO_NON_AUTORIZZATO. Se la modifica e' di altri, ",
          "approvandola cedi la riga a chi l'ha scritta per ultimo, salvo che ",
          "sia solo una revoca."
        ),
        "",
        paste0(
          "Se la modifica non e' giusta, riporta i campi ai valori di prima. ",
          "Una richiesta gia' eseguita torna cosi' alla versione eseguita e ",
          "non c'e' niente da approvare; una non ancora eseguita resta ferma, ",
          "e arriva il sigillo della versione ripristinata da incollare."
        )
      ),
      en = c(
        "",
        paste0(
          "This request was edited, before or after it was applied, and the ",
          "channel did not apply the edit because it is not on record as made ",
          "by whoever owns the row alone. Only whoever owns the row, or IT, ",
          "can approve it: this message goes to whoever owns the row."
        ),
        paste0("Edited by: ", mail_said_or(
          row[["edited_by"]], "not established from the event log"
        )),
        "",
        paste0(
          "If the edit is right, paste this seal into the row's approved_seal ",
          "field:"
        ),
        "",
        paste0("    ", sigillo),
        "",
        paste0(
          "It approves this version of the row and no later one: if the row ",
          "changes again, a new seal follows. It counts once: when the edit ",
          "has been applied the approval is spent, and a seal pasted before ",
          "the edit does not approve it. An approval by any other referent, ",
          "including whoever made the edit, does not count: REDCap's event ",
          "log says who owns the row and who wrote what."
        ),
        "",
        paste0(
          "Once approved, the edit is applied on the next round if whoever ",
          "wrote it holds User Rights with Full Access on the project (each ",
          "of them, if more than one); otherwise the round refuses it with ",
          "DATO_AMBITO_NON_AUTORIZZATO. If somebody else made the edit, ",
          "approving it hands the row over to whoever wrote it last, unless ",
          "it is only a revocation."
        ),
        "",
        paste0(
          "If the edit is wrong, set the fields back to what they were. A ",
          "request already applied then returns to the version that was ",
          "applied, with nothing to approve; one not applied yet stays held, ",
          "and the seal of the restored version follows for you to paste."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  # Whether the account was there before this run, from the identity the round
  # settled on the row. Without it a referent whose person already had an
  # account wonders why no key arrives. The verdict belongs to this run only:
  # `created` means "absent at the previous run, found now", and the run after
  # turns it into `existing` even for an account the channel made. So each
  # sentence says only what holds whenever the verdict is given. `existing`:
  # the account was there before this run, and this outcome sends no key.
  # `created`: the account was not there at the previous run; the key goes to
  # the owner of the oldest request for the person (`creation_shares()`) only
  # if the channel made it, and is lost on a row with no owner, so the key is
  # a rule, not a fact, and is left out where there is no owner. When the
  # account under the name changed (the four codes below) the paragraph above
  # says the channel cannot tell whose it is, and no line is added.
  identita <- identity_normalize(mail_said_or(row[["identity"]], ""))
  account_incerto <- identita_cambiata || riassegnato || rinominato || diverso
  con_proprietario <- nzchar(mail_said_or(mail_referent(row), ""))
  esito_account <- if (account_incerto) {
    list(it = NULL, en = NULL)
  } else if (identical(identita, "existing")) {
    list(
      it = paste0(
        "Account: esisteva gia' prima di questa lavorazione; con questo ",
        "esito non parte nessuna chiave d'ingresso."
      ),
      en = paste0(
        "Account: it already existed before this run; no sign-in key is ",
        "sent with this outcome."
      )
    )
  } else if (identical(identita, "created") && con_proprietario) {
    list(
      it = paste0(
        "Account: alla lavorazione precedente non c'era, ora c'e'; se l'ha ",
        "creato il canale, la chiave d'ingresso va in una mail a parte al ",
        "proprietario della richiesta piu' vecchia per questa persona."
      ),
      en = paste0(
        "Account: it did not exist at the previous run and exists now; if ",
        "the channel created it, the sign-in key goes in a separate mail to ",
        "the owner of the oldest request for this person."
      )
    )
  } else if (identical(identita, "created")) {
    list(
      it = "Account: alla lavorazione precedente non c'era, ora c'e'.",
      en = "Account: it did not exist at the previous run and exists now."
    )
  } else {
    list(it = NULL, en = NULL)
  }

  it <- c(
    paste0("La richiesta ", id, " del registro di provisioning ha un esito."),
    senza_referente[["it"]],
    "",
    paste0("Esito: ", said[["it"]], " (", row[["outcome"]], ")"),
    fatto[["it"]],
    paste0("Dettaglio: ", mail_said_or(row[["outcome_detail"]], "nessuno")),
    paste0("Quando: ", locale, ", ora italiana."),
    "",
    paste0(
      "Riguarda: ", row[["first_name"]], " ", row[["last_name"]],
      " - ", row[["contact_email"]]
    ),
    paste0(
      "Su: ", row[["server"]], ", progetto ", row[["project_id"]],
      ", ruolo ", row[["role_name"]]
    ),
    paste0("Stato richiesto: ", row[["request_status"]]),
    paste0("Nome utente risolto: ", mail_said_or(
      row[["username"]], "non ancora stabilito dalla lavorazione"
    )),
    esito_account[["it"]],
    paste0("Letto sull'istanza: ", mail_said_or(
      row[["applied_as"]], letto_vuoto[["it"]]
    )),
    giorno[["it"]],
    trattenuta[["it"]],
    collisione[["it"]],
    coppia[["it"]],
    account[["it"]],
    nome_riassegnato[["it"]],
    account_rinominato[["it"]],
    recapito_omonimo[["it"]],
    account_diverso[["it"]],
    "",
    paste0(
      if (recapito_chiusa) {
        paste0(
          "Un dettaglio che comincia per DATO_ riguarda cio' che e' stato ",
          "compilato, e di norma va corretto nel registro; ",
          "DATO_RECAPITO_NON_IDENTIFICA no, come detto sopra. "
        )
      } else {
        paste0(
          "Un dettaglio che comincia per DATO_ riguarda cio' che e' stato ",
          "compilato, e va corretto nel registro. "
        )
      },
      if (disattivato) {
        paste0(
          "L'account della persona e' disattivato, di solito perche' non ",
          "e' mai entrata. Se l'accesso serve ancora, rispondi a questo ",
          "messaggio: IT riattiva l'account e ti manda una chiave nuova."
        )
      } else if (cambiato) {
        paste0(
          "Uno che comincia per TRASPORTO_ e' nostro: questo non si risolve ",
          "da solo, e la riga resta ferma finche' IT non ha verificato ",
          "l'account."
        )
      } else {
        paste0(
          "Uno che comincia per TRASPORTO_ e' nostro: la riga torna in ",
          "coda da sola e non serve rifarla, ma se dura piu' di un giorno ",
          "segnalalo a IT."
        )
      }
    )
  )

  en <- c(
    paste0("Request ", id, " in the provisioning register has an outcome."),
    senza_referente[["en"]],
    "",
    paste0("Outcome: ", said[["en"]], " (", row[["outcome"]], ")"),
    fatto[["en"]],
    paste0("Detail: ", mail_said_or(row[["outcome_detail"]], "none")),
    paste0("When: ", locale, ", Italian local time."),
    "",
    paste0(
      "Concerns: ", row[["first_name"]], " ", row[["last_name"]],
      " - ", row[["contact_email"]]
    ),
    paste0(
      "On: ", row[["server"]], ", project ", row[["project_id"]],
      ", role ", row[["role_name"]]
    ),
    paste0("Requested status: ", row[["request_status"]]),
    paste0("Resolved user name: ", mail_said_or(
      row[["username"]], "not established yet"
    )),
    esito_account[["en"]],
    paste0("Read back on the instance: ", mail_said_or(
      row[["applied_as"]], letto_vuoto[["en"]]
    )),
    giorno[["en"]],
    trattenuta[["en"]],
    collisione[["en"]],
    coppia[["en"]],
    account[["en"]],
    nome_riassegnato[["en"]],
    account_rinominato[["en"]],
    recapito_omonimo[["en"]],
    account_diverso[["en"]],
    "",
    paste0(
      if (recapito_chiusa) {
        paste0(
          "A detail starting with DATO_ concerns what was filled in, and as a ",
          "rule has to be corrected in the register; not ",
          "DATO_RECAPITO_NON_IDENTIFICA, as said above. "
        )
      } else {
        paste0(
          "A detail starting with DATO_ concerns what was filled in, and has ",
          "to be corrected in the register. "
        )
      },
      if (disattivato) {
        paste0(
          "The person's account is deactivated, usually because they never ",
          "signed in. If the access is still needed, reply to this message: ",
          "IT reactivates the account and sends you a new key."
        )
      } else if (cambiato) {
        paste0(
          "One starting with TRASPORTO_ is ours: this one does not clear by ",
          "itself, and the row stays stopped until IT has checked the ",
          "account."
        )
      } else {
        paste0(
          "One starting with TRASPORTO_ is ours: the row returns to the ",
          "queue by itself and does not need refiling, but if it lasts more ",
          "than a day, report it to IT."
        )
      }
    )
  )

  list(
    subject = paste0(
      "Richiesta ", id, ": ", said[["it"]],
      " / Request ", id, ": ", said[["en"]]
    ),
    body = paste(c(it, "", "---", "", en), collapse = "\n")
  )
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
#' there: the outcome, whatever it is, and the key of an account just made.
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
#' the outcome then goes to IT alone and says so (see `mail_round()`). That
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
#' Nothing when neither is: the caller then sends the message to the
#' referent, who tells the person (`mail_access_message()`). Never the UPN
#' alone, for the reason above.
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


#' Say whom to write to first, in each language
#'
#' The same sentence closes the welcome and the access message, with one word
#' changed: what the referent asked for, the account or the access. It is
#' written once so the two cannot drift apart. With an address it names the
#' referent; without one it describes them in a form that does not repeat
#' itself, "the referent who requested your account, who is responsible for
#' your first sign-in", so that a missing owner does not turn the sentence
#' into a stutter in either language.
#'
#' @param referente The referent's address, as `mail_referent()` gives it;
#'   empty when the log settled no owner.
#' @param cosa What was asked for: `"account"` or `"accesso"`.
#'
#' @return A list with `it` and `en`, one string each.
#'
#' @keywords internal
mail_first_contact <- function(referente, cosa) {
  stopifnot(
    is.character(referente), length(referente) == 1L,
    is.character(cosa), length(cosa) == 1L, cosa %in% c("account", "accesso")
  )

  cosa_en <- if (cosa == "account") "account" else "access"
  ha_chiesto <- paste0("ha chiesto il tuo ", cosa)
  has_requested <- paste0("requested your ", cosa_en)

  if (nzchar(referente)) {
    chi <- list(
      it = paste0(referente, ", che ", ha_chiesto, " e risponde"),
      en = paste0(referente, ", who ", has_requested, " and is responsible")
    )
    it <- paste0(chi[["it"]], " del tuo primo accesso.")
    en <- paste0(chi[["en"]], " for your first sign-in.")
  } else {
    it <- paste0(
      "al referente che ", ha_chiesto, ", che risponde del tuo primo accesso."
    )
    en <- paste0(
      "the referent who ", has_requested,
      ", who is responsible for your first sign-in."
    )
  }

  list(
    it = paste0(
      "Per qualunque problema scrivi prima ",
      if (nzchar(referente)) "a " else "", it,
      " Se non riesci a raggiungerlo, rispondi a questo messaggio: ",
      "arriva a IT."
    ),
    en = paste0(
      "For any problem write first to ", en,
      " If you cannot reach them, reply to this message: it goes to IT."
    )
  )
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
#' The work instruction on the first sign-in (UBEP-WI_004b, version 01.00), in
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
      file = "UBEP-WI_004b_01.00-PRIMO_ACCESSO_REDCAP.pdf",
      name = "Istruzioni primo accesso REDCap (UBEP-WI_004b 01.00).pdf",
      type = "application/pdf",
      sha256 = paste0(
        "9cf016b5aece11f7a144bd74d11229d7ee1e6c489eadfc94f7be84c213acbe62"
      )
    ),
    list(
      file = "UBEP-WI_004b_01.00-PRIMO_ACCESSO_REDCAP-EN.pdf",
      name = "REDCap first access instructions (UBEP-WI_004b 01.00).pdf",
      type = "application/pdf",
      sha256 = paste0(
        "db83e4121157a8d3794ee15096d0de90cd638e5579304758cd5fa18d5505a370"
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
#' The eighth approved draft of the 0.32.0 thread, in the bilingual form of
#' `mail_frame()`: the subject is `[REDCap] Il tuo account UBEP // Your UBEP
#' account: <upn>`, a TL;DR says who sends the key and by when to sign in, and
#' the body is Italian first and English after.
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
#' can: the message with the key carries none of it, because context is what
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
#' say all of it. The key travels in `mail_credential_message()`, which says
#' none of this.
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
#' The message to the person (`relay = NULL`) is the ninth approved draft of
#' the 0.32.0 thread, in the bilingual form of `mail_frame()`: the subject is
#' `[REDCap] Hai accesso al progetto <project> su <server> // You have access
#' to project <project> on <server>`, which already says all that a TL;DR
#' would, so it has none. It names the owner as who requested the access and
#' answers for the project; without one it describes them ("il referente che
#' ha chiesto il tuo accesso"), so a missing owner costs no message. A
#' `Gruppo:` line goes under the role when the request has a group.
#'
#' A person whose account has neither a mailbox nor an external address
#' (`mail_access_recipients()`) cannot be written to, and the message goes to
#' somebody who can tell them: the referent, or IT when the row has no owner.
#' `relay` says which, and puts on top of each language a line naming the
#' person and asking the reader to tell them; the message below it is the one
#' the person would have received, in the form it had before the bilingual
#' one, with its old subject. The relay goes away in the same release (the
#' per-round mail to the owner takes it over), and so does that form.
#'
#' @param row One register row as a list.
#' @param url The address the row's instance opens at, from
#'   `mail_instance_url()`; `NULL`, `NA` or empty leaves the line out.
#' @param relay `NULL` for the message to the person; `"referent"` or `"it"`
#'   for the one that goes to whoever has to tell them.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_access_message <- function(row, url = NULL, relay = NULL) {
  stopifnot(
    is.list(row), is.null(url) || length(url) == 1L,
    is.null(relay) || (length(relay) == 1L && relay %in% c("referent", "it"))
  )

  if (is.null(relay)) {
    return(mail_access_to_person(row, url))
  }

  # Who the message is for, by name and by the address the request gave,
  # which is the UPN: the reader has to know whom to tell.
  persona <- paste0(
    trimws(paste(
      mail_said_or(row[["first_name"]], ""),
      mail_said_or(row[["last_name"]], "")
    )),
    " (", mail_said_or(row[["contact_email"]], ""), ")"
  )
  inoltro <- if (is.null(relay)) {
    list(it = NULL, en = NULL)
  } else if (identical(relay, "referent")) {
    list(
      it = c(
        paste0(
          "Avvisa tu ", persona, " che l'accesso e' pronto: il messaggio qui ",
          "sotto e' per questa persona, ma sul suo account UBEP non c'e' ne' ",
          "una casella di posta ne' un indirizzo esterno a cui mandarlo. Lo ",
          "ricevi tu, come referente della richiesta."
        ),
        ""
      ),
      en = c(
        paste0(
          "Please tell ", persona, " that the access is ready: the message ",
          "below is for them, but their UBEP account has neither a mailbox ",
          "nor an external address to send it to. It reaches you as the ",
          "referent of the request."
        ),
        ""
      )
    )
  } else {
    list(
      it = c(
        "Referente della riga non stabilito: questo messaggio va solo a IT.",
        paste0(
          "Il messaggio qui sotto e' per ", persona, ", ma sul suo account ",
          "UBEP non c'e' ne' una casella di posta ne' un indirizzo esterno a ",
          "cui mandarlo: avvisate la persona che l'accesso e' pronto."
        ),
        ""
      ),
      en = c(
        paste0(
          "Whoever owns the row is not established: this message goes to IT ",
          "only."
        ),
        paste0(
          "The message below is for ", persona, ", but their UBEP account ",
          "has neither a mailbox nor an external address to send it to: ",
          "please tell them the access is ready."
        ),
        ""
      )
    )
  }

  referente <- mail_said_or(mail_referent(row), "")
  contatto <- mail_first_contact(referente, "accesso")
  server <- row[["server"]]
  pid <- row[["project_id"]]
  gruppo <- mail_said_or(row[["dag_name"]], "")
  scadenza <- mail_said_or(row[["expiration"]], "")
  indirizzo <- !(is.null(url) || is.na(url) || !nzchar(url))

  it <- c(
    inoltro[["it"]],
    mail_greeting("Ciao", row[["first_name"]]),
    "",
    paste0("ora hai accesso in REDCap al progetto ", pid, " su ", server, "."),
    if (indirizzo) paste0("REDCap si apre da: ", url),
    paste0("Ruolo: ", row[["role_name"]]),
    if (nzchar(gruppo)) paste0("Gruppo: ", gruppo),
    if (nzchar(scadenza)) {
      paste0("Ultimo giorno di accesso: ", scadenza)
    } else {
      "Ultimo giorno di accesso: nessuno, l'accesso non scade."
    },
    "",
    if (nzchar(referente)) {
      c(
        paste0(
          "Del progetto risponde ", referente, ", il referente della richiesta."
        ),
        ""
      )
    },
    contatto[["it"]]
  )

  en <- c(
    inoltro[["en"]],
    mail_greeting("Hello", row[["first_name"]]),
    "",
    paste0(
      "you now have access in REDCap to project ", pid, " on ", server, "."
    ),
    if (indirizzo) paste0("REDCap opens at: ", url),
    paste0("Role: ", row[["role_name"]]),
    if (nzchar(gruppo)) paste0("Group: ", gruppo),
    if (nzchar(scadenza)) {
      paste0("Last day of access: ", scadenza)
    } else {
      "Last day of access: none, the access does not expire."
    },
    "",
    if (nzchar(referente)) {
      c(
        paste0(
          referente, ", who owns the request, answers for the project."
        ),
        ""
      )
    },
    contatto[["en"]]
  )

  list(
    subject = paste0(
      "Accesso a REDCap / REDCap access: ", server, ", progetto ", pid
    ),
    body = paste(c(it, "", "---", "", en), collapse = "\n")
  )
}


#' The access message in the form that goes to the person
#'
#' See `mail_access_message()`. The last day is the register's `expiration`;
#' when the request has none the line says that the access does not expire,
#' as it always did. The address line and the group line are left out when
#' there is nothing to say.
#'
#' @param row One register row as a list.
#' @param url The address the row's instance opens at; `NULL`, `NA` or empty
#'   leaves the line out.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_access_to_person <- function(row, url = NULL) {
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


#' Hand the way in to the person who asked for the account
#'
#' It carries the UPN, the key, the date of the first sign-in, a ready text
#' for the person in each language (`mail_credential_ready_text()`), and
#' nothing else. No project, no role, no instance, nobody in copy: a message
#' with a way in must not also carry the context that makes it spendable. The
#' date is not that context: it says until when the key is any use, which is
#' what the referent needs to hand it over in time.
#'
#' What it asks of the referent is the rule decided for handing the key over:
#' another channel if there is one, otherwise a new message with the ready
#' text, which carries the key without the user name, never a forward of
#' this one, and to the address the referent knows
#' from their own correspondence rather than the one copied from the request.
#' The welcome went to the address in the request, so a referent who finds the
#' two different is asked to stop and reply instead of sending. The same
#' sentence asks them to leave the key out of the reply: a mail client quotes
#' this body by default, and the reply goes to the round's reply address,
#' where a key not yet used would stay readable.
#'
#' This message has no second chance, and that is what separates it from every
#' other one the round sends. The account is already born and the round does
#' not create it twice, so a send that fails leaves an account nobody can get
#' into -- and the managed identity cannot repair that, because `User.Create`
#' and `User.Read.All` do not touch an account that exists. `mail_round()`
#' reports the failure under its own code, so an alarm can tell it apart from a
#' message that will simply be retried.
#'
#' Under the sentence on how to hand the key over it gives the date the first
#' sign-in has to happen by, the one the welcome gives the person, and where
#' to ask for a new key after it: a reply to this message, which reaches IT,
#' again with the key left out of it.
#'
#' Each half closes with the ready text of its language, between two
#' delimiter lines and under a sentence that tells the referent to copy only
#' that and add neither the user name, nor the address of REDCap, nor the
#' project. The text itself says where the person finds them.
#'
#' @param row One register row as a list.
#' @param upn The account's user principal name.
#' @param credential What the account was born with.
#' @param deadline The date of the first sign-in, from
#'   `mail_first_signin_deadline()`; `NULL`, `NA` or empty leaves the lines
#'   on the date out, here and in the ready text.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_credential_message <- function(row, upn, credential, deadline = NULL) {
  stopifnot(
    is.list(row),
    is.character(upn), length(upn) == 1L, nzchar(upn),
    is.character(credential), length(credential) == 1L, nzchar(credential),
    is.null(deadline) || length(deadline) == 1L
  )

  limite <- if (mail_has_deadline(deadline)) {
    list(
      it = c(
        "",
        paste0(
          "Consegnala subito: il primo accesso va fatto entro il ", deadline,
          ". Dopo quella data la chiave non vale piu': per una nuova rispondi ",
          "a questo messaggio senza la chiave (togli il testo citato)."
        )
      ),
      en = c(
        "",
        paste0(
          "Hand it over now: the first sign-in must happen by ", deadline,
          ". After that date the key no longer works: reply to this message ",
          "for a new one, without the key (delete the quoted text)."
        )
      )
    )
  } else {
    list(it = NULL, en = NULL)
  }

  pronto <- mail_credential_ready_text(
    row[["first_name"]], credential, deadline
  )

  it <- c(
    "Hai chiesto un account, ed e' stato creato. Ecco come entrarci.",
    "",
    paste0("Nome utente: ", upn),
    paste0("Chiave d'ingresso: ", credential),
    "",
    paste0(
      "Consegna la chiave alla persona, e non inoltrare questo messaggio. Se ",
      "hai un canale diverso dalla posta, usa quello; altrimenti scrivile una ",
      "mail nuova con il testo pronto qui sotto, che porta la chiave senza il ",
      "nome utente: il nome utente le e' gia' arrivato in un messaggio a ",
      "parte. Usa l'indirizzo che conosci dalla tua ",
      "corrispondenza con lei, non quello copiato dalla richiesta. Se i due ",
      "non coincidono, fermati e rispondi a questo messaggio senza la chiave ",
      "(togli il testo citato): quel messaggio a parte e' andato ",
      "all'indirizzo della richiesta."
    ),
    limite[["it"]],
    "",
    "Va cambiata al primo accesso, e chi la usa per prima si prende l'account.",
    "",
    paste0(
      "Il testo pronto e' fra le due righe qui sotto: copia solo quello, e ",
      "non aggiungere nome utente, indirizzo di REDCap o progetto, che la ",
      "persona riceve in altre mail. La versione inglese e' nella seconda ",
      "parte di questo messaggio."
    ),
    "",
    pronto[["it"]]
  )

  en <- c(
    "You requested an account, and it now exists. Here is how to get in.",
    "",
    paste0("User name: ", upn),
    paste0("Way in: ", credential),
    "",
    paste0(
      "Hand the key to the person, and do not forward this message. If you ",
      "have a channel other than e-mail, use it; otherwise write them a new ",
      "e-mail with the ready text below, which carries the key without the ",
      "user name: the user name has already reached them in a separate ",
      "message. Use the address you know from your own ",
      "correspondence with them, not the one copied from the request. If the ",
      "two differ, stop and reply to this message without the key (delete ",
      "the quoted text): that separate message went to the address in the ",
      "request."
    ),
    limite[["en"]],
    "",
    paste0(
      "It must be changed at first sign-in, and whoever uses it first takes ",
      "the account."
    ),
    "",
    paste0(
      "The ready text is between the two lines below: copy only that, and do ",
      "not add the user name, the REDCap address or the project, which the ",
      "person receives in other e-mails. The Italian version is in the first ",
      "part of this message."
    ),
    "",
    pronto[["en"]]
  )

  list(
    subject = "Accesso al nuovo account / New account access",
    body = paste(c(it, "", "---", "", en), collapse = "\n")
  )
}


#' The text a referent copies into a new e-mail to the person, with the key
#'
#' Proposed by the coordinator of the referents on 2026-11-19 and decided the
#' same day: with written steps for the first sign-in many people get in who
#' would not with the welcome alone, so the message with the key brings them
#' ready, one text per language, for the referent to copy. It carries the
#' person's first name, the key, the date of the first sign-in and the steps,
#' and nothing of the context: no instance address, no project, no username.
#' Those reach the person in the welcome and, for the project, in My Projects
#' when the access e-mail arrives; the text says where to find them. Key and
#' context do not travel together.
#'
#' The wording is the one of the sixth approved draft of the 0.32.0 thread:
#' the mails it names are cited with their subject, `[REDCap] Il tuo account
#' UBEP` and `[REDCap] Hai accesso al progetto`, and the date of the first
#' sign-in comes first in the sentence that says where the welcome is, so
#' that without a date the sentence simply starts later.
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
#' hand should know where to stop. The delimiters are not a bare `---`, the
#' line that separates the two languages of the mail of the round.
#'
#' With `first_name = "<<NOME>>"` and `credential = "<<KEY>>"` the text is
#' the one with the placeholders, the form the mail of the keys uses from four
#' people on (`mail_keys_message()`); for the English one, a second call
#' with the English placeholders.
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
#' error goes to the journal, and the key and the messages after it leave.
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
#' The two messages a creation sends are the asymmetry. The account is already
#' born, the round does not create it twice, and the managed identity cannot
#' repair it, so neither the welcome nor the key has a next round. Their
#' failure is not a retry: it is a person's job, and each goes out under its
#' own code, `POSTA_BENVENUTO_PERSO` and `POSTA_CREDENZIALE_PERSA`, so an alarm
#' can tell them apart from a message that will simply be retried. They are
#' counted apart from the outcome messages for the same reason, and a welcome
#' that did not leave holds no row back: holding it would not send the welcome
#' again, it would only keep the outcome out of the register.
#'
#' The access message is the third case of the same asymmetry. It leaves for
#' the rows in `granted`, whose right this round created and the read-back
#' confirmed, and the right is there whether it leaves or not: the next round
#' finds the row settled and does nothing, so nothing would send it again.
#' Its failure goes out under `POSTA_ACCESSO_PERSA`, is counted apart in
#' `accessi_recapitati` and `accessi_persi`, and holds no row back. It
#' leaves after the welcome, so a person created and granted in the same
#' round reads first that the account exists.
#'
#' The welcome and the access message go to `contact_email`, the person,
#' with nobody in copy. The outcome and the key go
#' to the referent, `mail_referent()`: the owner `identified` carries. The
#' outcome of a row without one goes to `copy_to` alone, with a line saying
#' so; its key goes nowhere.
#'
#' The access message of a row whose contact is internal, the UPN, is the
#' exception: it goes to the account's mailbox and its first external
#' address (`mail_access_recipients()`), in one message, and when the
#' account has neither, to the referent with a line asking them to tell the
#' person, or to `copy_to` when the row has no owner. Either counts as
#' delivered. A message to the two that the mail service refuses
#' (`TRASPORTO_POSTA_RIFIUTATA`) is tried once more to the mailbox alone, the
#' recipient it reached before; the two tries count as one message, delivered
#' or lost. Not on a transport that failed, which may have failed after the
#' service took the message, and not under `redirect_to`, where the one
#' recipient was the test address. A row whose `mailbox` and `external`
#' `identified` does not carry loses the message, as a row without an
#' address does: the round did not read where the account reads mail.
#'
#' @param changed The rows this round would write, from `round_changed()`.
#' @param register The register as read, carrying every field the messages
#'   name.
#' @param born The accounts created this round: lists with `record_id`, `upn`,
#'   `credential` and `created_at`, the moment the account was born, from
#'   which the welcome and the key count the first sign-in. Without it the
#'   two messages leave without the date.
#' @param mailer `function(to, cc, subject, body, attachments = NULL)`
#'   returning `ok` and `errors`. `attachments` is passed only with the
#'   welcome, as the message carries it, and is left out of every other call
#'   (a mailer that does not take it still serves every other message); it
#'   goes also when the post is redirected.
#' @param dry_run When `TRUE` nothing is sent and every row comes back
#'   writable -- the round behaves as it did before this file existed.
#' @param redirect_to One address replacing every recipient, for a field test.
#' @param copy_to Address in copy, on the outcome message only; and the one
#'   address the outcome goes to when the row has no established owner.
#' @param reply_to Kept for the caller's symmetry with `mail_send()`; the
#'   mailer closure is what carries it to the transport.
#' @param identified What this round settled about each row, as a frame with
#'   `record_id` and the fields it settled: the identity; `composed`, the
#'   name the round composed, which a collision's message names; `owner`, who
#'   the log says the row belongs to, where the outcome and the key go
#'   (`mail_referent()`); `passed`, whether the change applied this round
#'   handed the row over; `edited_by`, who changed a held row since
#'   it was applied, as the row's log says; `mailbox` and `external`, where
#'   the account the row resolved to reads mail (`directory_mailboxes()`),
#'   which the access message of an internal contact goes to. `register` is
#'   the register as read, on purpose; this is how the message names what
#'   the round has just established rather than what the referent typed.
#' @param hosts Named character vector, instance name to host, as
#'   `provisioning_reconcile()` receives it from the inventory. Only the
#'   welcome and the access message read it, to say where the row's
#'   instance opens; a row whose instance it does not name gets its message
#'   without that address.
#' @param granted The `record_id`s of the rows whose right this round created
#'   and the read-back confirmed: each gets the access message
#'   (`mail_access_message()`).
#'
#' @return A list with `recapitate`, `errori` and `contatori`.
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
                       granted = character()) {
  stopifnot(
    is.data.frame(changed), is.data.frame(register), is.list(born),
    is.function(mailer),
    is.logical(dry_run), length(dry_run) == 1L, !is.na(dry_run),
    is.null(hosts) || is.character(hosts),
    is.character(granted)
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
    at <- match(as.character(record_id), as.character(register[["record_id"]]))
    if (is.na(at)) {
      return(NULL)
    }
    riga <- as.list(register[at, , drop = FALSE])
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
      as.data.frame(riga, stringsAsFactors = FALSE, check.names = FALSE)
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
      # with the key of this person and of those after unsent and no record.
      # So it is a message that did not leave: the welcome is counted lost,
      # the key goes, and the error, naming the file, goes to the journal.
      # Only here: the welcome is the one message that reads files, and a
      # stop in any other send is a fault of the code that has to surface.
      # The code below stays inside the round: the welcome's failure reaches
      # the record as `POSTA_BENVENUTO_PERSO`, whatever the send said.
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

  errori <- character()
  partite <- logical(nrow(changed))

  for (i in seq_len(nrow(changed))) {
    riga <- riga_di(changed[["record_id"]][[i]])
    if (is.null(riga)) {
      errori <- c(errori, "POSTA_RIGA_NON_TROVATA")
      next
    }
    # The message describes THIS round's answer, not the one the register still
    # carries: `register` is what `changed` was measured against, so it holds
    # the previous outcome and would tell the referent yesterday's news.
    for (campo in intersect(names(changed), names(riga))) {
      riga[[campo]] <- changed[[campo]][[i]]
    }
    # To IT alone when nobody owns the row, and not in copy: there is nobody
    # to copy. The message says so itself.
    destinatario <- mail_referent(riga)
    esito <- if (nzchar(destinatario)) {
      consegna(destinatario, copy_to, mail_outcome_message(riga))
    } else {
      consegna(copy_to, NULL, mail_outcome_message(riga))
    }
    partite[[i]] <- isTRUE(esito[["ok"]])
    if (!partite[[i]]) errori <- c(errori, esito[["errors"]])
  }

  for (nato in born) {
    riga <- riga_di(nato[["record_id"]])
    if (is.null(riga)) {
      # Neither message has a row to be composed from, so both are lost, and
      # they are counted the way each is counted when its own send fails.
      errori <- c(errori, "POSTA_BENVENUTO_PERSO", "POSTA_CREDENZIALE_PERSA")
      conto[["benvenuti_persi"]] <- conto[["benvenuti_persi"]] + 1L
      conto[["credenziali_perse"]] <- conto[["credenziali_perse"]] + 1L
      next
    }
    # The date of the first sign-in, counted from the birth the creation
    # reported and the same in both messages.
    scadenza <- mail_first_signin_deadline(nato[["created_at"]])
    # The welcome is not retried either, for the reason the key is not: the
    # account is born and nothing in the next round sends it again. A row
    # held back for it would not bring it back, so its failure is counted and
    # coded instead, like the key's, and the outcome goes in all the same.
    benvenuto <- consegna(
      riga[["contact_email"]], NULL,
      mail_welcome_message(
        riga, upn = nato[["upn"]], url = indirizzo_di(riga[["server"]]),
        deadline = scadenza
      )
    )
    if (isTRUE(benvenuto[["ok"]])) {
      conto[["benvenuti_recapitati"]] <- conto[["benvenuti_recapitati"]] + 1L
    } else {
      conto[["benvenuti_persi"]] <- conto[["benvenuti_persi"]] + 1L
      errori <- c(errori, "POSTA_BENVENUTO_PERSO")
    }
    # To the owner, and not to the `requested_by` the row carries: an import
    # writes that one as it likes. With no owner the key has nowhere to go and
    # is lost and counted: not even IT receives it.
    segreto <- consegna(
      mail_referent(riga), NULL,
      mail_credential_message(
        riga, upn = nato[["upn"]], credential = nato[["credential"]],
        deadline = scadenza
      )
    )
    if (isTRUE(segreto[["ok"]])) {
      conto[["credenziali_recapitate"]] <-
        conto[["credenziali_recapitate"]] + 1L
    } else {
      conto[["credenziali_perse"]] <- conto[["credenziali_perse"]] + 1L
      # The code carries no value with it: this string reaches the telemetry
      # record, which is shipped to a workspace and kept.
      errori <- c(errori, "POSTA_CREDENZIALE_PERSA")
    }
  }

  # After the births, so a person created and granted in one round reads the
  # welcome first. Not retried, like the welcome: the right exists and the
  # next round finds nothing to do. A row the register does not hold, or one
  # without an address, loses the message the way a failed send does.
  #
  # An internal contact is the UPN, and the message goes where the account
  # reads mail instead (`mail_access_recipients()`). An account that reads
  # it nowhere has the message go to the referent, who tells the person, and
  # to IT when the row has no owner, as its outcome does: delivered either
  # way, since somebody who can tell the person has it.
  for (id in granted) {
    riga <- riga_di(id)
    accesso <- if (is.null(riga)) {
      list(ok = FALSE)
    } else {
      url <- indirizzo_di(riga[["server"]])
      persona <- mail_access_recipients(riga)
      if (is.null(persona)) {
        # Where the account reads mail was not read: lost, as a row without
        # an address, and not sent to the referent as if it were nowhere.
        list(ok = FALSE)
      } else if (length(persona) > 0L) {
        messaggio <- mail_access_message(riga, url = url)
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
      } else if (nzchar(mail_referent(riga))) {
        consegna(
          mail_referent(riga), NULL,
          mail_access_message(riga, url = url, relay = "referent")
        )
      } else {
        consegna(
          copy_to, NULL, mail_access_message(riga, url = url, relay = "it")
        )
      }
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
