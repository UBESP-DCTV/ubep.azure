#' One request as an entry of the mail of a round
#'
#' From the 0.32.0 the channel sends each owner one mail per round, with one
#' entry per request, instead of one outcome mail per request. This function
#' writes the entry of one request, in Italian and in English, and says in
#' which of the three groups of the mail it goes: what needs the referent's
#' action, what the channel or IT carries on by itself, what is done. The rule
#' that assigns a case to a group is the design's: an action asked of the
#' referent puts the row in `intervento`, an action of the channel or of IT in
#' `in_corso`, a finished one in `fatto`.
#'
#' The first line names the request, the person, the instance, the project and
#' the role, and says what happened. In `intervento` the lines after it say
#' what to do, indented by two spaces, with the value to paste, if any, on a
#' line of its own indented by six spaces between two blank lines: the layout
#' of the approved drafts. No code of the register, no raw outcome word and no
#' `field=value` reaches the text: they stay in the register and in the work
#' instruction.
#'
#' A case the entry does not tell yet falls on a line that asks the referent
#' to reply naming the request: a provisional line, in `intervento` so that
#' nobody reads it as done.
#'
#' @param row One register row as a list, as `mail_round()` composes it: the
#'   register as read, the fields of `identified`, those of `changed` and
#'   `seal_now`; plus `outcome_before`, the row's outcome in the register read
#'   at the start of the round, empty or `NA` when there was none.
#' @param url The address the row's instance opens at, from
#'   `mail_instance_url()`, for the access to relay; `NULL`, `NA` or empty
#'   leaves it out.
#' @param relay `TRUE` when the account has neither a mailbox nor an external
#'   address, and whoever receives the mail has to tell the person.
#' @param born_with Empty when no account was born for the row in the round;
#'   the row's own `record_id` when its creation made the account; another
#'   row's `record_id` when it shares that row's creation.
#'
#' @return A list with `group` (`"intervento"`, `"in_corso"` or `"fatto"`),
#'   `it` and `en` (the lines of the entry) and `order`, a list with `server`,
#'   `project_id` (an integer, `NA` when not one), `last_name` and
#'   `first_name`, the key the entries are sorted by within a group.
#'
#' @keywords internal
mail_round_line <- function(row, url = NULL, relay = FALSE, born_with = "") {
  stopifnot(
    is.list(row), !is.null(row[["record_id"]]),
    is.null(url) || length(url) == 1L,
    is.logical(relay), length(relay) == 1L, !is.na(relay),
    is.null(born_with) || length(born_with) == 1L
  )

  # One line per entry: a newline inside a name would break the layout the
  # mail relies on, so whitespace collapses to one space.
  campo <- function(nome) {
    trimws(gsub("[[:space:]]+", " ", mail_said_or(row[[nome]], "")))
  }
  id <- campo("record_id")
  persona <- trimws(paste(campo("first_name"), campo("last_name")))
  ruolo <- if (nzchar(campo("role_name"))) {
    paste0(", ", campo("role_name"))
  } else {
    ""
  }
  dove <- paste0(", ", campo("server"))
  testa_it <- paste0(
    "- Richiesta ", id, ": ", persona, dove, " progetto ",
    campo("project_id"), ruolo, ": "
  )
  testa_en <- paste0(
    "- Request ", id, ": ", persona, dove, " project ",
    campo("project_id"), ruolo, ": "
  )

  voce <- mail_round_case(
    row, id = id, url = url, relay = relay,
    born_with = trimws(mail_said_or(born_with, ""))
  )

  list(
    group = voce[["group"]],
    it = c(paste0(testa_it, voce[["it"]][[1L]]), voce[["it"]][-1L]),
    en = c(paste0(testa_en, voce[["en"]][[1L]]), voce[["en"]][-1L]),
    order = list(
      server = campo("server"),
      project_id = suppressWarnings(as.integer(campo("project_id"))),
      last_name = campo("last_name"),
      first_name = campo("first_name")
    )
  )
}


#' What an entry of the mail of a round says after the request's name
#'
#' Picks the case from the outcome and the codes of `outcome_detail`, and
#' falls back on the provisional line when no case tells the row.
#'
#' @inheritParams mail_round_line
#' @param id The row's `record_id`, as the entry writes it.
#'
#' @return A list with `group`, `it` and `en`: the first element of `it` and
#'   `en` follows the colon of the first line, the others are whole lines.
#'
#' @keywords internal
mail_round_case <- function(row, id, url, relay, born_with) {
  codici <- trimws(strsplit(
    mail_said_or(row[["outcome_detail"]], ""), ",", fixed = TRUE
  )[[1L]])
  nomi <- sub(":.*$", "", codici)

  voce <- switch(mail_said_or(row[["outcome"]], ""),
    applied = mail_round_applied(row, url = url, relay = relay),
    pending = mail_round_pending(id, born_with),
    held = mail_round_held(row),
    data_error = mail_round_data_error(row, codici, nomi),
    transport_error = mail_round_transport(id, nomi),
    NULL
  )

  voce %||% list(
    group = "intervento",
    it = paste0(
      "ferma: rispondi a questa mail indicando la richiesta ", id, "."
    ),
    en = paste0("stopped: reply to this e-mail and mention request ", id, ".")
  )
}


#' A line of what to do in an entry of the mail of a round
#'
#' @param ... Pieces of the line, pasted together.
#'
#' @return The line, indented by two spaces.
#'
#' @keywords internal
mail_round_action <- function(...) paste0("  ", ...)


#' A value to paste in an entry of the mail of a round
#'
#' @param value The value, a seal or a username.
#'
#' @return Three lines: blank, the value indented by six spaces, blank.
#'
#' @keywords internal
mail_round_value <- function(value) c("", paste0("      ", value), "")


#' The entry of an executed row
#'
#' A revocation says the access was removed. A grant says it was granted;
#' when the round found the account already there on a row never worked
#' before, it adds that no key comes. Only then: the round after a creation
#' says `existing` of the account the channel made, and the row worked before
#' (a creation, a transport error) may have had its key already. With the
#' strict rule the sentence is missing in some true case, and never appears in
#' a false one.
#'
#' An access the person cannot be told by mail goes to `intervento`, with the
#' address of REDCap and the last day, which the referent passes on. The last
#' day is the register's `expiration`, written as the access message writes
#' it.
#'
#' @inheritParams mail_round_line
#'
#' @return A list with `group`, `it` and `en`, or `NULL` for a case this
#'   entry does not tell yet.
#'
#' @keywords internal
mail_round_applied <- function(row, url, relay) {
  if (identical(as.character(row[["request_status"]]), "revoked")) {
    return(list(group = "fatto", it = "accesso tolto.", en = "access removed."))
  }

  # The person no longer on the project, the last day passed, a row handed
  # over to a new owner: each has its own sentence, not yet written here.
  letto <- trimws(mail_said_or(row[["applied_as"]], ""))
  if (identical(letto, "absent") ||
        mail_expiration_reached(letto, mail_said_or(row[["outcome_at"]], "")) ||
        isTRUE(row[["passed"]])) {
    return(NULL)
  }

  if (relay) {
    scadenza <- mail_said_or(row[["expiration"]], "")
    indirizzo <- !(is.null(url) || is.na(url) || !nzchar(url))
    detto_it <- c(
      if (indirizzo) paste0("REDCap si apre da ", url),
      if (nzchar(scadenza)) {
        paste0("ultimo giorno di accesso ", scadenza)
      } else {
        "l'accesso non scade"
      }
    )
    detto_en <- c(
      if (indirizzo) paste0("REDCap opens at ", url),
      if (nzchar(scadenza)) {
        paste0("last day of access ", scadenza)
      } else {
        "the access does not expire"
      }
    )
    return(list(
      group = "intervento",
      it = c(
        paste0(
          "accesso concesso, ma il suo account non ha una casella di posta, ",
          "e la mail di accesso non pu\u00f2 partire."
        ),
        mail_round_action(
          "Avvisa tu la persona: ", paste(detto_it, collapse = ", "), "."
        )
      ),
      en = c(
        paste0(
          "access granted, but the account has no mailbox, so the access ",
          "e-mail can't be sent."
        ),
        mail_round_action(
          "Please tell the person yourself: ",
          paste(detto_en, collapse = ", "), "."
        )
      )
    ))
  }

  mai_lavorata <- !nzchar(trimws(mail_said_or(row[["outcome_before"]], "")))
  esistente <- identical(
    identity_normalize(mail_said_or(row[["identity"]], "")), "existing"
  )
  if (esistente && mai_lavorata) {
    list(
      group = "fatto",
      it = paste0(
        "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
      ),
      en = "access granted. The account already existed, so no key."
    )
  } else {
    list(group = "fatto", it = "accesso concesso.", en = "access granted.")
  }
}


#' The entry of a row waiting for its account's access
#'
#' A row whose account was born in the round gets the access in the next one.
#' A row that shares another row's creation (the same person on more requests
#' in the same round) names that request, whose owner receives the key.
#'
#' @inheritParams mail_round_case
#'
#' @return A list with `group`, `it` and `en`, or `NULL` for a row with no
#'   birth in the round, which this entry does not tell yet.
#'
#' @keywords internal
mail_round_pending <- function(id, born_with) {
  if (!nzchar(born_with)) {
    return(NULL)
  }
  if (identical(born_with, id)) {
    return(list(
      group = "in_corso",
      it = "account creato, l'accesso arriva al prossimo giro.",
      en = "account created, access follows in the next round."
    ))
  }
  list(
    group = "in_corso",
    it = paste0(
      "account creato con la richiesta ", born_with, "; la chiave va al ",
      "proprietario di quella richiesta, l'accesso arriva al prossimo giro."
    ),
    en = paste0(
      "account created with request ", born_with, "; the key goes to the ",
      "owner of that request, access follows in the next round."
    )
  )
}


#' The entry of a row held for the owner's approval
#'
#' Who changed the row, the seal to paste if the change is right, and what to
#' do if it is not. The validity of the seal and the check on Full Access are
#' in the work instruction, not here. `seal_now` is the seal `mail_round()`
#' computes on the row; without it the referent is sent to IT for one, rather
#' than given an empty value to paste.
#'
#' @inheritParams mail_round_line
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_held <- function(row) {
  chi <- trimws(mail_said_or(row[["edited_by"]], ""))
  sigillo <- trimws(mail_said_or(row[["seal_now"]], ""))

  causa_it <- if (nzchar(chi)) {
    paste0(chi, " ha modificato la richiesta")
  } else {
    paste0(
      "la richiesta \u00e8 stata modificata (il registro degli eventi non ",
      "dice da chi)"
    )
  }
  causa_en <- if (nzchar(chi)) {
    paste0(chi, " changed the request")
  } else {
    "the request was changed (the event log doesn't say by whom)"
  }
  sbagliata_it <- paste0(
    "Se non \u00e8 giusta, riporta i campi ai valori di prima. Approvata, la ",
    "richiesta passa a chi l'ha modificata, salvo che la modifica sia solo ",
    "una revoca."
  )
  sbagliata_en <- paste0(
    "If it's wrong, set the fields back to what they were. Once approved, ",
    "the request passes to whoever made the change, unless the change is ",
    "only a revocation."
  )

  azione_it <- if (nzchar(sigillo)) {
    c(
      mail_round_action(
        "Se la modifica \u00e8 giusta, incolla questo sigillo nel campo ",
        "Approve this change:"
      ),
      mail_round_value(sigillo),
      mail_round_action(sbagliata_it)
    )
  } else {
    mail_round_action(
      "Se la modifica \u00e8 giusta, chiedi a IT il sigillo da incollare nel ",
      "campo Approve this change. ", sbagliata_it
    )
  }
  azione_en <- if (nzchar(sigillo)) {
    c(
      mail_round_action(
        "If the change is right, paste this seal into the Approve this ",
        "change field:"
      ),
      mail_round_value(sigillo),
      mail_round_action(sbagliata_en)
    )
  } else {
    mail_round_action(
      "If the change is right, ask IT for the seal to paste into the ",
      "Approve this change field. ", sbagliata_en
    )
  }

  list(
    group = "intervento",
    it = c(
      paste0(
        "ferma, perch\u00e9 ", causa_it, " e la modifica aspetta la tua ",
        "approvazione."
      ),
      azione_it
    ),
    en = c(
      paste0(
        "stopped, because ", causa_en, " and the change is waiting for your ",
        "approval."
      ),
      azione_en
    )
  )
}


#' The entry of a row stopped on what was filled in
#'
#' Two cases so far: a group the project does not hold, and a collision, the
#' one data error whose answer is a value to paste. The name taken is the one
#' the round composed (`composed`); the proposal is the one the code carries,
#' or the row's username when the code carries none. A name Entra no longer
#' holds and REDCap remembers (`known_to_redcap`) has nobody to look up in the
#' directory, so the entry asks only for the proposal. A row the channel has
#' already carried out takes no such answer and is not told here yet.
#'
#' @inheritParams mail_round_line
#' @param codici,nomi The codes of `outcome_detail`, whole and by name.
#'
#' @return A list with `group`, `it` and `en`, or `NULL` for a case this
#'   entry does not tell yet.
#'
#' @keywords internal
mail_round_data_error <- function(row, codici, nomi) {
  if (identical(unique(nomi), "DATO_DAG_INESISTENTE")) {
    gruppo <- trimws(mail_said_or(row[["dag_name"]], ""))
    causa_it <- if (nzchar(gruppo)) {
      paste0("il gruppo \"", gruppo, "\" non c'\u00e8 nel progetto")
    } else {
      "il gruppo della richiesta non c'\u00e8 nel progetto"
    }
    causa_en <- if (nzchar(gruppo)) {
      paste0("the group \"", gruppo, "\" is not in the project")
    } else {
      "the request's group is not in the project"
    }
    return(list(
      group = "intervento",
      it = c(
        paste0("ferma, perch\u00e9 ", causa_it, "."),
        mail_round_action(
          "Nel campo Data access group scrivi un gruppo del progetto, con il ",
          "nome che il progetto mostra, oppure lascialo vuoto. Al giro dopo ",
          "la richiesta riparte."
        )
      ),
      en = c(
        paste0("stopped, because ", causa_en, "."),
        mail_round_action(
          "In the Data access group field, enter a group of the project, ",
          "with the name the project shows, or leave the field blank. On the ",
          "next round the request starts again."
        )
      )
    ))
  }

  if (!identical(unique(nomi), "DATO_IDENTITA_IN_COLLISIONE")) {
    return(NULL)
  }
  eseguita_dal_canale <- nzchar(mail_said_or(
    row[["seal_carried"]] %||% row[["applied_seal"]], ""
  ))
  codice <- codici[[1L]]
  proposta <- trimws(if (grepl(":", codice, fixed = TRUE)) {
    sub("^[^:]*:", "", codice)
  } else {
    mail_said_or(row[["username"]], "")
  })
  if (eseguita_dal_canale || !nzchar(proposta)) {
    return(NULL)
  }

  occupato <- trimws(mail_said_or(row[["composed"]], ""))
  nome_it <- if (nzchar(occupato)) {
    paste0("il nome utente ", occupato)
  } else {
    "il nome utente composto da nome e cognome"
  }
  nome_en <- if (nzchar(occupato)) {
    paste0("the username ", occupato)
  } else {
    "the username composed from first and last name"
  }
  crea_it <- "Al giro dopo il canale crea l'account e ti manda la chiave."
  crea_en <- paste0(
    "On the next round the channel creates the account and sends you the key."
  )

  if (isTRUE(as.logical(row[["known_to_redcap"]]))) {
    return(list(
      group = "intervento",
      it = c(
        paste0(
          "ferma, perch\u00e9 ", nome_it, " \u00e8 stato di un account che ",
          "non c'\u00e8 pi\u00f9, e REDCap lo ricorda."
        ),
        mail_round_action(
          "Incolla questo nome nel campo Another person: create this username:"
        ),
        mail_round_value(proposta),
        mail_round_action(crea_it)
      ),
      en = c(
        paste0(
          "stopped, because ", nome_en, " belonged to an account that no ",
          "longer exists, and REDCap remembers it."
        ),
        mail_round_action(
          "Paste this name into the Another person: create this username ",
          "field:"
        ),
        mail_round_value(proposta),
        mail_round_action(crea_en)
      )
    ))
  }

  list(
    group = "intervento",
    it = c(
      paste0(
        "ferma, perch\u00e9 ", nome_it, " \u00e8 gi\u00e0 di un account con ",
        "un altro nome o cognome."
      ),
      mail_round_action(
        "Cercalo in rubrica. Se \u00e8 un'altra persona, incolla questo nome ",
        "nel campo Another person: create this username:"
      ),
      mail_round_value(proposta),
      mail_round_action(
        crea_it, " Se \u00e8 la stessa persona, lascia vuoto il campo: ",
        "correggi nome o cognome nella richiesta, oppure scrivi a IT se ",
        "\u00e8 sbagliato l'account."
      )
    ),
    en = c(
      paste0(
        "stopped, because ", nome_en, " belongs to an account with a ",
        "different first or last name."
      ),
      mail_round_action(
        "Look it up in the directory. If it's another person, paste this ",
        "name into the Another person: create this username field:"
      ),
      mail_round_value(proposta),
      mail_round_action(
        crea_en, " If it's the same person, leave the field blank: correct ",
        "the first or last name in the request, or write to IT if the ",
        "account is wrong."
      )
    )
  )
}


#' The entry of a row stopped on the channel's side
#'
#' A deactivated account is the one transport code the referent clears, with
#' a reply naming the request, since the mail carries several. An owner the
#' event log does not name leaves the row untouched until the next round. Any
#' other transport code is a problem the channel retries by itself. The codes
#' of an account changed on Entra, and a data code travelling with a
#' transport one, are not told here yet.
#'
#' @inheritParams mail_round_case
#' @param nomi The names of the codes of `outcome_detail`.
#'
#' @return A list with `group`, `it` and `en`, or `NULL` for a case this
#'   entry does not tell yet.
#'
#' @keywords internal
mail_round_transport <- function(id, nomi) {
  if ("TRASPORTO_ACCOUNT_DISATTIVATO" %in% nomi) {
    # "la persona" and not the bare participle: the sentence to the referent
    # does not say the person's gender.
    return(list(
      group = "intervento",
      it = c(
        paste0(
          "ferma, perch\u00e9 il suo account \u00e8 disattivato (di solito ",
          "perch\u00e9 la persona non \u00e8 mai entrata)."
        ),
        mail_round_action(
          "Se l'accesso serve ancora, rispondi a questa mail indicando la ",
          "richiesta ", id, ": IT riattiva l'account e ti manda una chiave ",
          "nuova."
        )
      ),
      en = c(
        paste0(
          "stopped, because the account is deactivated (usually because the ",
          "person never signed in)."
        ),
        mail_round_action(
          "If the access is still needed, reply to this e-mail and mention ",
          "request ", id, ": IT reactivates the account and sends you a new ",
          "key."
        )
      )
    ))
  }

  cambiato <- c(
    "TRASPORTO_IDENTITA_CAMBIATA", "TRASPORTO_NOME_RIASSEGNATO",
    "TRASPORTO_ACCOUNT_RINOMINATO", "TRASPORTO_ACCOUNT_DIVERSO"
  )
  if (any(cambiato %in% nomi) || any(startsWith(nomi, "DATO_"))) {
    return(NULL)
  }

  if ("TRASPORTO_AUTORE_NON_LEGGIBILE" %in% nomi) {
    return(list(
      group = "in_corso",
      it = paste0(
        "il registro degli eventi non dice chi \u00e8 il proprietario. Il ",
        "canale non ha fatto niente e riprova al prossimo giro."
      ),
      en = paste0(
        "the event log doesn't say who owns the request. The channel did ",
        "nothing and tries again in the next round."
      )
    ))
  }

  list(
    group = "in_corso",
    it = paste0(
      "problema tecnico, il canale riprova da solo al prossimo giro. Se fra ",
      "un giorno \u00e8 ancora ferma, scrivi a IT."
    ),
    en = paste0(
      "technical problem, the channel tries again by itself in the next ",
      "round. If it's still stopped in a day, write to IT."
    )
  )
}
