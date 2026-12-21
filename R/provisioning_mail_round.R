#' One request as an entry of the mail of a round
#'
#' From the 0.32.0 the channel sends each owner one mail per round, with one
#' entry per request, instead of one outcome mail per request. This function
#' writes the entry of one request, in Italian and in English, and says in
#' which of the three groups of the mail it goes: what needs the referent's
#' action, what the channel or IT carries on by itself, what is done. An
#' action asked of the referent puts the row in `intervento`, an action of the
#' channel or of IT in `in_corso`, a finished one in `fatto`.
#'
#' The first line names the request, the person, the instance, the project and
#' the role, and says what happened. In `intervento` the lines after it say
#' what to do, indented by two spaces, with the value to paste, if any, on a
#' line of its own indented by six spaces between two blank lines. No code of
#' the register, no raw outcome word and no
#' `field=value` reaches the text: they stay in the register and in the work
#' instruction. A part of the first line the row leaves empty is left out,
#' with its comma, rather than written as a gap.
#'
#' Every outcome the package writes has its own entry. An outcome it never
#' writes falls on a last-resort line that asks the referent to reply naming
#' the request, in `intervento`, and does not say the row stopped: the line
#' cannot know.
#'
#' @param row One register row as a list, as `mail_round()` composes it: the
#'   register as read, the fields of `identified`, those of `changed` and
#'   `seal_now`; plus `outcome_before`, the row's outcome in the register read
#'   at the start of the round, empty or `NA` when there was none. A row with
#'   no `outcome_before` at all counts as worked before. `identity_before` is
#'   the row's identity in the same register read: `"created"` there means the
#'   channel made the account in an earlier round, and a row with none counts
#'   as created.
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
#'   `it` and `en` (the lines of the entry), `waits_on_it` and `order`, a list
#'   with `server`, `project_id` (an integer, `NA` when not one), `last_name`
#'   and `first_name`, the key the entries are sorted by within a group.
#'   `waits_on_it` is a single logical, `FALSE` unless the entry is in
#'   progress and its action is IT's: an account changed on Entra that IT is
#'   checking. The mail of the round counts them in its TL;DR.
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
  # The parts of the header that are there, joined by commas: an empty name
  # or server would otherwise leave ", ," or a double space behind.
  testa <- function(parola, progetto) {
    pid <- campo("project_id")
    dove <- trimws(paste(
      campo("server"), if (nzchar(pid)) paste(progetto, pid) else ""
    ))
    parti <- c(
      trimws(paste(campo("first_name"), campo("last_name"))), dove,
      campo("role_name")
    )
    parti <- parti[nzchar(parti)]
    paste0(
      "- ", parola, " ", id, ": ",
      if (length(parti) > 0L) paste0(paste(parti, collapse = ", "), ": ")
    )
  }
  testa_it <- testa("Richiesta", "progetto")
  testa_en <- testa("Request", "project")

  voce <- mail_round_case(
    row, id = id, url = url, relay = relay,
    born_with = trimws(mail_said_or(born_with, ""))
  )

  list(
    group = voce[["group"]],
    it = c(paste0(testa_it, voce[["it"]][[1L]]), voce[["it"]][-1L]),
    en = c(paste0(testa_en, voce[["en"]][[1L]]), voce[["en"]][-1L]),
    waits_on_it = isTRUE(voce[["waits_on_it"]]),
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
#' Picks the case from the outcome and the codes of `outcome_detail`. An
#' outcome the package never writes falls on the last-resort line, which
#' asks for a reply and says nothing of how the row went. With `relay` the
#' row is an access granted in the round whatever outcome it carries (a row
#' `mail_round()` composes from the register as read may carry an older
#' one), and the entry is the relay's.
#'
#' @inheritParams mail_round_line
#' @param id The row's `record_id`, as the entry writes it.
#'
#' @return A list with `group`, `it` and `en`: the first element of `it` and
#'   `en` follows the colon of the first line, the others are whole lines.
#'   `waits_on_it` is `TRUE` when the case is in progress on IT's action.
#'
#' @keywords internal
mail_round_case <- function(row, id, url, relay, born_with) {
  codici <- trimws(strsplit(
    mail_said_or(row[["outcome_detail"]], ""), ",", fixed = TRUE
  )[[1L]])
  codici <- codici[nzchar(codici)]
  nomi <- sub(":.*$", "", codici)

  # A relay is an access this round granted and `mail_round()` counts as
  # delivered when the mail leaves: the line has to say it whatever outcome
  # the row carries, also a row composed from the register as read.
  esito <- if (relay) "applied" else mail_said_or(row[["outcome"]], "")
  voce <- switch(esito,
    applied = mail_round_applied(row, url = url, relay = relay),
    pending = mail_round_pending(id, born_with),
    held = mail_round_held(row),
    data_error = mail_round_data_error(row, id, codici, nomi),
    transport_error = mail_round_transport(row, id, codici, nomi),
    simulated = list(
      group = "in_corso",
      it = paste0(
        "giro di prova: il canale non ha scritto niente, e la richiesta si ",
        "esegue in un giro vero."
      ),
      en = paste0(
        "trial round: the channel wrote nothing, and the request is carried ",
        "out in a real round."
      )
    ),
    NULL
  )

  rispondi <- mail_round_reply(id)
  voce %||% list(
    group = "intervento",
    it = paste0(
      "il canale non sa dire com'\u00e8 andata: ", rispondi[["it"]],
      ", e IT controlla."
    ),
    en = paste0(
      "the channel can't tell how it went: ", rispondi[["en"]],
      ", and IT checks."
    )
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


#' How an entry of the mail of a round asks for a reply
#'
#' The mail carries several requests, so a reply names the one it is about;
#' a reply reaches IT. Lower case, to go inside a sentence.
#'
#' @param id The row's `record_id`.
#'
#' @return A list with `it` and `en`.
#'
#' @keywords internal
mail_round_reply <- function(id) {
  list(
    it = paste0("rispondi a questa mail indicando la richiesta ", id),
    en = paste0("reply to this e-mail and mention request ", id)
  )
}


#' The same text with its first letter in upper case
#'
#' @param x One string.
#'
#' @return The string, its first character in upper case.
#'
#' @keywords internal
mail_round_capital <- function(x) {
  paste0(toupper(substr(x, 1L, 1L)), substring(x, 2L))
}


#' Join the pieces of a sentence: `a`, `a e b`, `a, b e c`
#'
#' @param parti The pieces.
#' @param e The conjunction, `"e"` or `"and"`.
#'
#' @return One string.
#'
#' @keywords internal
mail_round_join <- function(parti, e) {
  n <- length(parti)
  if (n <= 1L) {
    return(paste(parti, collapse = ""))
  }
  paste(paste(parti[-n], collapse = ", "), e, parti[[n]])
}


#' The entry of an executed row
#'
#' A revocation says the access was removed. A row whose last day passed
#' with the person gone from the project says so, and so does one whose
#' person is still on the project but whom REDCap no longer lets in: neither
#' asks anything of the referent, so both are done. A
#' grant says it was granted; when the round found the account already there
#' on a row never worked before, it adds that no key comes. Only then: the
#' round after a creation says `existing` of the account the channel made,
#' and the row worked before (a creation, a transport error) may have had its
#' key already. With the strict rule the sentence is missing in some true
#' case, and never appears in a false one. The same for an account the
#' register already had as created: a birth round whose round mail failed
#' left no outcome behind, but the key went out. A row with no
#' `outcome_before` or no `identity_before` at all is taken as worked, so that
#' a caller that does not pass them cannot make the line say something false.
#'
#' An access the person cannot be told by mail goes to `intervento`, with the
#' address of REDCap and the last day, which the referent passes on. The last
#' day is the register's `expiration`, written as the access message writes
#' it. This case comes before every other: the round granted the access and
#' counts it as delivered through this entry, so the entry says it even when
#' the read-back already shows the last day past.
#'
#' A change that handed the row over (`passed`) adds, to whatever happened,
#' that the request is the reader's now and that other referents' changes
#' wait for the reader's approval: the mail is where the new owner learns it.
#'
#' @inheritParams mail_round_line
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_applied <- function(row, url, relay) {
  voce <- mail_round_applied_case(row, url = url, relay = relay)
  if (isTRUE(row[["passed"]])) {
    voce[["it"]][[1L]] <- paste0(
      voce[["it"]][[1L]], " Da ora la richiesta \u00e8 tua: le modifiche di ",
      "altri referenti aspettano la tua approvazione, oppure quella di IT."
    )
    voce[["en"]][[1L]] <- paste0(
      voce[["en"]][[1L]], " From now on the request is yours: changes by ",
      "other referents wait for your approval, or IT's."
    )
  }
  voce
}


#' What an executed row says, before the hand-over
#'
#' @inheritParams mail_round_line
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_applied_case <- function(row, url, relay) {
  # First: the access was granted this round and is counted as delivered
  # through this line, so no other reading of the row may take its place.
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

  if (identical(as.character(row[["request_status"]]), "revoked")) {
    return(list(group = "fatto", it = "accesso tolto.", en = "access removed."))
  }

  letto <- trimws(mail_said_or(row[["applied_as"]], ""))
  if (identical(letto, "absent")) {
    return(list(
      group = "fatto",
      it = paste0(
        "l'ultimo giorno di accesso \u00e8 passato e la persona non \u00e8 ",
        "pi\u00f9 sul progetto; il canale non ha scritto niente."
      ),
      en = paste0(
        "the last day of access has passed and the person is no longer on ",
        "the project; the channel wrote nothing."
      )
    ))
  }
  if (mail_expiration_reached(letto, mail_said_or(row[["outcome_at"]], ""))) {
    return(list(
      group = "fatto",
      it = paste0(
        "la persona \u00e8 sul progetto, ma l'ultimo giorno di accesso \u00e8 ",
        "passato e REDCap non la fa entrare."
      ),
      en = paste0(
        "the person is on the project, but the last day of access has passed ",
        "and REDCap doesn't let them in."
      )
    ))
  }

  # Only an explicit empty or `NA` earlier outcome means never worked: a
  # missing field must not make the line promise that no key comes.
  prima <- row[["outcome_before"]]
  mai_lavorata <- !is.null(prima) &&
    !nzchar(trimws(mail_said_or(prima, "")))
  # A birth round whose round mail failed leaves no outcome in the register
  # but writes `identity = "created"` through its own door: the key went out
  # then. This relies on that identity write having landed; with no
  # `identity_before` at all there is no way to know, so the sentence stays out.
  prima_identita <- row[["identity_before"]]
  non_creata <- !is.null(prima_identita) &&
    !identical(identity_normalize(mail_said_or(prima_identita, "")), "created")
  esistente <- identical(
    identity_normalize(mail_said_or(row[["identity"]], "")), "existing"
  )
  if (esistente && mai_lavorata && non_creata) {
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
#' in the same round) names that request, whose owner receives the key. Any
#' other waiting row, a namesake of somebody created in the round among them,
#' is taken up again by the next round; the entry, as the work instruction,
#' asks the referent to write to IT only if it lasts a day.
#'
#' @inheritParams mail_round_case
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_pending <- function(id, born_with) {
  if (!nzchar(born_with)) {
    return(list(
      group = "in_corso",
      it = paste0(
        "in attesa: il canale la riprende al prossimo giro. Se fra un giorno ",
        "\u00e8 ancora in attesa, scrivi a IT."
      ),
      en = paste0(
        "waiting: the channel takes it up again in the next round. If it's ",
        "still waiting in a day, write to IT."
      )
    ))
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
#' than given an empty value to paste. A row closed and set back to active is
#' held the same way, with nothing more to say.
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
#' Each data code of the row gives a cause and what to do about it, with the
#' field named by its label on the form (`mail_round_data_code()`). One code:
#' the first line says the row stopped because of the cause, and the lines
#' after it what to do. More codes: the causes joined in one sentence, the
#' actions one per line. A row whose
#' outcome is a data error with no data code takes the generic line of an
#' unknown code.
#'
#' @inheritParams mail_round_case
#' @param codici,nomi The codes of `outcome_detail`, whole and by name.
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_data_error <- function(row, id, codici, nomi) {
  dati <- startsWith(nomi, "DATO_") & !duplicated(nomi)
  codici <- codici[dati]
  nomi <- nomi[dati]
  if (length(nomi) == 0L) {
    codici <- nomi <- ""
  }
  solo <- length(nomi) == 1L
  voci <- Map(
    function(codice, nome) {
      mail_round_data_code(row, id, codice, nome, solo = solo)
    },
    codici, nomi
  )
  parte <- function(campo) lapply(voci, `[[`, campo)

  list(
    group = "intervento",
    it = c(
      paste0(
        "ferma, perch\u00e9 ",
        mail_round_join(unlist(parte("cause_it")), "e"), "."
      ),
      unlist(parte("do_it"), use.names = FALSE)
    ),
    en = c(
      paste0(
        "stopped, because ",
        mail_round_join(unlist(parte("cause_en")), "and"), "."
      ),
      unlist(parte("do_en"), use.names = FALSE)
    )
  )
}


#' One data code as a cause and what to do about it
#'
#' The meaning of each code and the field it points at are those of the
#' work instruction (WI_004a, "I codici di Outcome detail"); the field is
#' named by its label on the form. A code the package does not know gives a
#' generic cause, without the code, and sends the referent to the fields and,
#' failing that, to IT. A contact that does not identify the person on a row
#' closed and revoked is the one case whose answer is not a correction:
#' changing the contact could revoke a namesake's own access, so the line
#' says not to and sends the referent to IT.
#'
#' @inheritParams mail_round_case
#' @param codice The code as `outcome_detail` carries it.
#' @param nome The code's name, without what follows a colon.
#' @param solo `TRUE` when the code is the row's only data code, so that the
#'   lines of what to do come right after its cause; with `FALSE` the lines
#'   of a collision name the username they are about.
#'
#' @return A list with `cause_it`, `cause_en` (a clause, no final stop) and
#'   `do_it`, `do_en` (whole lines).
#'
#' @keywords internal
mail_round_data_code <- function(row, id, codice, nome, solo = TRUE) {
  rispondi <- mail_round_reply(id)
  voce <- function(cause_it, do_it, cause_en, do_en) {
    list(
      cause_it = cause_it, cause_en = cause_en,
      do_it = mail_round_action(do_it), do_en = mail_round_action(do_en)
    )
  }
  utente_it <- "Correggi il campo Username (UPN), oppure svuotalo."
  utente_en <- "Correct the Username (UPN) field, or empty it."

  if (identical(nome, "DATO_IDENTITA_IN_COLLISIONE")) {
    return(mail_round_collision(row, id, codice, solo = solo))
  }
  if (identical(nome, "DATO_COPPIA_CAMBIATA")) {
    return(mail_round_pair(row))
  }
  if (identical(nome, "DATO_DAG_INESISTENTE")) {
    gruppo <- trimws(mail_said_or(row[["dag_name"]], ""))
    return(voce(
      cause_it = if (nzchar(gruppo)) {
        paste0("il gruppo \"", gruppo, "\" non c'\u00e8 nel progetto")
      } else {
        "il gruppo della richiesta non c'\u00e8 nel progetto"
      },
      do_it = paste0(
        "Nel campo Data access group scrivi un gruppo del progetto, con il ",
        "nome che il progetto mostra, oppure lascialo vuoto. Al giro dopo la ",
        "richiesta riparte."
      ),
      cause_en = if (nzchar(gruppo)) {
        paste0("the group \"", gruppo, "\" is not in the project")
      } else {
        "the request's group is not in the project"
      },
      do_en = paste0(
        "In the Data access group field, enter a group of the project, with ",
        "the name the project shows, or leave the field blank. On the next ",
        "round the request starts again."
      )
    ))
  }
  if (identical(nome, "DATO_RUOLO_INESISTENTE")) {
    ruolo <- trimws(mail_said_or(row[["role_name"]], ""))
    return(voce(
      cause_it = if (nzchar(ruolo)) {
        paste0("il ruolo \"", ruolo, "\" non c'\u00e8 nel progetto")
      } else {
        "il ruolo della richiesta non c'\u00e8 nel progetto"
      },
      do_it = paste0(
        "Nel campo Role name copia il nome di un ruolo da User Rights del ",
        "progetto."
      ),
      cause_en = if (nzchar(ruolo)) {
        paste0("the role \"", ruolo, "\" is not in the project")
      } else {
        "the request's role is not in the project"
      },
      do_en = paste0(
        "In the Role name field, copy a role's name from the project's User ",
        "Rights."
      )
    ))
  }
  if (identical(nome, "DATO_RECAPITO_NON_IDENTIFICA") &&
        identical(mail_said_or(row[["closed_revoked"]], ""), "yes")) {
    return(voce(
      cause_it = paste0(
        "la richiesta era stata chiusa quando la persona non era pi\u00f9 su ",
        "Entra, e il recapito non dice quale account revocare: c'\u00e8 un ",
        "altro account con lo stesso nome e cognome, di solito un omonimo"
      ),
      do_it = paste0(
        "Non cambiare il campo Contact e-mail: con il recapito di un ",
        "omonimo, la revoca potrebbe togliere un suo accesso. ",
        mail_round_capital(rispondi[["it"]]), ": IT toglie a mano il vecchio ",
        "login dal progetto e cancella la richiesta."
      ),
      cause_en = paste0(
        "the request had been closed when the person was no longer on Entra, ",
        "and the contact address doesn't say which account to revoke: there's ",
        "another account with the same first and last name, usually a ",
        "namesake"
      ),
      do_en = paste0(
        "Don't change the Contact e-mail field: with a namesake's contact ",
        "address, the revocation could remove an access of theirs. ",
        mail_round_capital(rispondi[["en"]]), ": IT removes the old login ",
        "from the project by hand and deletes the request."
      )
    ))
  }

  switch(nome,
    DATO_AMBITO_NON_AUTORIZZATO = voce(
      cause_it = paste0(
        "chi ha scritto la richiesta, o l'ha modificata, non ha User Rights ",
        "con Full Access sul progetto"
      ),
      do_it = paste0(
        "Se il campo Project PID \u00e8 sbagliato, correggilo. Se \u00e8 ",
        "giusto, chi non ha il diritto lo chiede a IT."
      ),
      cause_en = paste0(
        "whoever wrote or changed the request doesn't hold User Rights with ",
        "Full Access on the project"
      ),
      do_en = paste0(
        "If the Project PID field is wrong, correct it. If it's right, ",
        "whoever lacks the right asks IT for it."
      )
    ),
    DATO_COGNOME_ASSENTE = voce(
      cause_it = "manca il cognome",
      do_it = "Scrivi il cognome nel campo Last name.",
      cause_en = "the last name is missing",
      do_en = "Enter the last name in the Last name field."
    ),
    DATO_COPPIA_DUPLICATA = voce(
      cause_it = paste0(
        "c'\u00e8 una richiesta pi\u00f9 vecchia per la stessa persona sullo ",
        "stesso progetto, e vale quella"
      ),
      do_it = paste0(
        "Per cambiare o togliere l'accesso usa la richiesta pi\u00f9 vecchia. ",
        "Se questa ha sbagliato REDCap instance o Project PID, correggili."
      ),
      cause_en = paste0(
        "there's an older request for the same person on the same project, ",
        "and that one counts"
      ),
      do_en = paste0(
        "To change or remove the access, use the older request. If this one ",
        "has the wrong REDCap instance or Project PID, correct them."
      )
    ),
    DATO_NOME_DIVERGENTE = voce(
      cause_it = paste0(
        "l'account con l'indirizzo UBEP del recapito ha un altro nome o ",
        "cognome"
      ),
      do_it = paste0(
        "Correggi First name e Last name, oppure l'indirizzo nel campo ",
        "Contact e-mail."
      ),
      cause_en = paste0(
        "the account with the UBEP address of the contact has a different ",
        "first or last name"
      ),
      do_en = paste0(
        "Correct First name and Last name, or the address in the Contact ",
        "e-mail field."
      )
    ),
    DATO_PROGETTO_INESISTENTE = voce(
      cause_it = "il numero del progetto non \u00e8 valido",
      do_it = "Nel campo Project PID scrivi il numero intero del progetto.",
      cause_en = "the project number is not valid",
      do_en = "In the Project PID field, enter the project's whole number."
    ),
    DATO_RECAPITO_ASSENTE = voce(
      cause_it = "manca il recapito della persona",
      do_it = "Scrivi il recapito nel campo Contact e-mail.",
      cause_en = "the person's contact address is missing",
      do_en = "Enter the contact address in the Contact e-mail field."
    ),
    DATO_RECAPITO_INTERNO_DIVERGENTE = voce(
      cause_it = "il recapito e il nome utente indicano due persone diverse",
      do_it = paste0(
        "Correggi uno dei due campi, Contact e-mail o Username (UPN); nel ",
        "dubbio svuota Username (UPN)."
      ),
      cause_en = paste0(
        "the contact address and the username point to two different people"
      ),
      do_en = paste0(
        "Correct one of the two fields, Contact e-mail or Username (UPN); if ",
        "in doubt, empty Username (UPN)."
      )
    ),
    DATO_RECAPITO_INTERNO_INESISTENTE = voce(
      cause_it = paste0(
        "l'indirizzo UBEP del recapito non \u00e8 di nessun account, di ",
        "solito per un refuso"
      ),
      do_it = "Correggilo nel campo Contact e-mail.",
      cause_en = paste0(
        "the UBEP address of the contact belongs to no account, usually ",
        "because of a typo"
      ),
      do_en = "Correct it in the Contact e-mail field."
    ),
    DATO_RECAPITO_NON_IDENTIFICA = voce(
      cause_it = paste0(
        "qualcuno ha gi\u00e0 lo stesso nome e cognome, e il recapito non ",
        "dice se \u00e8 la stessa persona"
      ),
      do_it = paste0(
        "Se \u00e8 la stessa persona e ha gi\u00e0 un account UBEP, scrivi il ",
        "suo indirizzo UBEP nel campo Contact e-mail. Se \u00e8 una persona ",
        "nuova con lo stesso nome, ", rispondi[["it"]], "."
      ),
      cause_en = paste0(
        "someone already has the same first and last name, and the contact ",
        "address doesn't say whether it's the same person"
      ),
      do_en = paste0(
        "If it's the same person and they already have a UBEP account, enter ",
        "their UBEP address in the Contact e-mail field. If it's a new person ",
        "with the same name, ", rispondi[["en"]], "."
      )
    ),
    DATO_SCADENZA_NON_VALIDA = voce(
      cause_it = paste0(
        "la data dell'ultimo giorno di accesso non \u00e8 valida, o \u00e8 ",
        "gi\u00e0 passata"
      ),
      do_it = paste0(
        "Nel campo Last day of access scrivi una data valida e non passata; ",
        "non svuotarlo, perch\u00e9 vuoto vuol dire un accesso senza fine."
      ),
      cause_en = paste0(
        "the last day of access is not a valid date, or has already passed"
      ),
      do_en = paste0(
        "In the Last day of access field, enter a valid date that hasn't ",
        "passed; don't empty it, since an empty field means access with no ",
        "end."
      )
    ),
    DATO_UTENTE_DICHIARATO_DIVERSO = voce(
      cause_it = "il nome utente scritto non corrisponde all'account trovato",
      do_it = utente_it,
      cause_en = "the username written doesn't match the account found",
      do_en = utente_en
    ),
    DATO_UTENTE_NON_VALIDO = voce(
      cause_it = "il nome utente non ha la forma di un indirizzo",
      do_it = utente_it,
      cause_en = "the username is not in the form of an address",
      do_en = utente_en
    ),
    voce(
      cause_it = "un dato della richiesta non va bene",
      do_it = paste0(
        "Controlla i campi della richiesta; se non trovi che cosa correggere, ",
        rispondi[["it"]], "."
      ),
      cause_en = "a field of the request is not right",
      do_en = paste0(
        "Check the request's fields; if you can't find what to correct, ",
        rispondi[["en"]], "."
      )
    )
  )
}


#' A collision as a cause and what to do about it
#'
#' The name taken is the one the round composed (`composed`); the proposal
#' is the one the code carries, or the row's username when the code carries
#' none. A name Entra no longer holds and REDCap remembers (`known_to_redcap`)
#' has nobody to look up in the directory, so the entry asks only for the
#' proposal, and keeps one warning: the person who had that name does not
#' find the old login's projects under the new one. With
#' no proposal at all IT gives the name, rather than an empty value to paste.
#' A row the channel has already carried out takes no such answer: a name
#' pasted there creates nothing, and the referent is sent to IT.
#'
#' The line that asks to look the name up in the directory says "Cercalo"
#' ("Look it up") when the collision is the row's one cause, right above it;
#' among more causes it names the username again.
#'
#' @inheritParams mail_round_data_code
#'
#' @return As `mail_round_data_code()`.
#'
#' @keywords internal
mail_round_collision <- function(row, id, codice, solo = TRUE) {
  rispondi <- mail_round_reply(id)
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
  preso_it <- paste0(
    nome_it, " \u00e8 gi\u00e0 di un account con un altro nome o cognome"
  )
  preso_en <- paste0(
    nome_en, " belongs to an account with a different first or last name"
  )

  eseguita_dal_canale <- nzchar(mail_said_or(
    row[["seal_carried"]] %||% row[["applied_seal"]], ""
  ))
  if (eseguita_dal_canale) {
    return(list(
      cause_it = paste0(
        preso_it, ", e la richiesta \u00e8 gi\u00e0 stata eseguita"
      ),
      cause_en = paste0(
        preso_en, ", and the request has already been carried out"
      ),
      do_it = mail_round_action(
        "Non modificare la richiesta: ", rispondi[["it"]], ", e IT verifica ",
        "l'account e ti dice come procedere."
      ),
      do_en = mail_round_action(
        "Don't edit the request: ", rispondi[["en"]], ", and IT checks the ",
        "account and tells you how to proceed."
      )
    ))
  }

  proposta <- trimws(if (grepl(":", codice, fixed = TRUE)) {
    sub("^[^:]*:", "", codice)
  } else {
    mail_said_or(row[["username"]], "")
  })
  campo_it <- "nel campo Another person: create this username"
  campo_en <- "into the Another person: create this username field"
  chiedi_it <- paste0(
    mail_round_capital(rispondi[["it"]]), ": IT ti dice il nome da ",
    "incollare ", campo_it, "."
  )
  chiedi_en <- paste0(
    mail_round_capital(rispondi[["en"]]), ": IT tells you the name to paste ",
    campo_en, "."
  )
  crea_it <- "Al giro dopo il canale crea l'account e ti manda la chiave."
  crea_en <- paste0(
    "On the next round the channel creates the account and sends you the key."
  )

  if (isTRUE(as.logical(row[["known_to_redcap"]]))) {
    stessa_it <- paste0(
      "Se \u00e8 la persona che aveva quel nome, con il nome nuovo non ",
      "ritrova i progetti del vecchio login: chiedili di nuovo per il nome ",
      "nuovo."
    )
    stessa_en <- paste0(
      "If it's the person who had that name, with the new name they won't ",
      "find the old login's projects: ask for them again for the new name."
    )
    return(list(
      cause_it = paste0(
        nome_it, " \u00e8 stato di un account che non c'\u00e8 pi\u00f9, e ",
        "REDCap lo ricorda"
      ),
      cause_en = paste0(
        nome_en, " belonged to an account that no longer exists, and REDCap ",
        "remembers it"
      ),
      do_it = if (nzchar(proposta)) {
        c(
          mail_round_action("Incolla questo nome ", campo_it, ":"),
          mail_round_value(proposta),
          mail_round_action(crea_it, " ", stessa_it)
        )
      } else {
        mail_round_action(chiedi_it, " ", stessa_it)
      },
      do_en = if (nzchar(proposta)) {
        c(
          mail_round_action("Paste this name ", campo_en, ":"),
          mail_round_value(proposta),
          mail_round_action(crea_en, " ", stessa_en)
        )
      } else {
        mail_round_action(chiedi_en, " ", stessa_en)
      }
    ))
  }

  stessa_it <- paste0(
    "Se \u00e8 la stessa persona, lascia vuoto il campo: correggi nome o ",
    "cognome nella richiesta, oppure scrivi a IT se \u00e8 sbagliato ",
    "l'account."
  )
  stessa_en <- paste0(
    "If it's the same person, leave the field blank: correct the first or ",
    "last name in the request, or write to IT if the account is wrong."
  )
  # Among more causes the pronoun has no antecedent right above it.
  cerca_it <- if (solo) {
    "Cercalo in rubrica."
  } else {
    paste0("Cerca in rubrica ", nome_it, ".")
  }
  cerca_en <- if (solo) {
    "Look it up in the directory."
  } else {
    paste0("Look up ", nome_en, " in the directory.")
  }
  list(
    cause_it = preso_it,
    cause_en = preso_en,
    do_it = if (nzchar(proposta)) {
      c(
        mail_round_action(
          cerca_it, " Se \u00e8 un'altra persona, incolla questo nome ",
          campo_it, ":"
        ),
        mail_round_value(proposta),
        mail_round_action(crea_it, " ", stessa_it)
      )
    } else {
      mail_round_action(
        cerca_it, " Se \u00e8 un'altra persona, ", rispondi[["it"]],
        ": IT ti dice il nome da incollare ", campo_it, ". ", stessa_it
      )
    },
    do_en = if (nzchar(proposta)) {
      c(
        mail_round_action(
          cerca_en, " If it's another person, paste this name ", campo_en,
          ":"
        ),
        mail_round_value(proposta),
        mail_round_action(crea_en, " ", stessa_en)
      )
    } else {
      mail_round_action(
        cerca_en, " If it's another person, ", rispondi[["en"]],
        ": IT tells you the name to paste ", campo_en, ". ", stessa_en
      )
    }
  )
}


#' A changed pair as a cause and what to do about it
#'
#' A row carried out does not change its instance, project or person. The
#' entry says what the row asks for now, the values it was carried out on
#' (the referent sets the fields back to them) and the two ways out. A
#' revocation with the fields not set back stays stopped when the round says
#' so (`revocation_stays`); without it, when the instance or the project
#' moved.
#'
#' @inheritParams mail_round_line
#'
#' @return As `mail_round_data_code()`.
#'
#' @keywords internal
mail_round_pair <- function(row) {
  parti <- trimws(strsplit(
    mail_said_or(row[["pair_changed"]], ""), ",", fixed = TRUE
  )[[1L]])
  nomi <- list(
    server = c(it = "un'altra istanza", en = "another instance"),
    project_id = c(it = "un altro progetto", en = "another project"),
    person = c(it = "un'altra persona", en = "another person")
  )
  parti <- intersect(names(nomi), parti)
  if (length(parti) == 0L) {
    parti <- names(nomi)
  }
  chiede <- function(lingua, e) {
    mail_round_join(
      vapply(nomi[parti], function(n) n[[lingua]], character(1L)), e
    )
  }

  resta <- mail_said_or(row[["revocation_stays"]], "")
  ferma <- if (resta %in% c("yes", "no")) {
    identical(resta, "yes")
  } else {
    any(c("server", "project_id") %in% parti)
  }

  eseguita <- function(progetto, per) {
    pid <- trimws(mail_said_or(row[["executed_project_id"]], ""))
    utente <- trimws(mail_said_or(row[["executed_username"]], ""))
    pezzi <- c(
      trimws(mail_said_or(row[["executed_server"]], "")),
      if (nzchar(pid)) paste(progetto, pid) else "",
      if (nzchar(utente)) paste(per, utente) else ""
    )
    pezzi <- pezzi[nzchar(pezzi)]
    if (length(pezzi) > 0L) paste0(" (", paste(pezzi, collapse = ", "), ")")
  }

  list(
    cause_it = paste0(
      "la richiesta, gi\u00e0 eseguita, ora chiede ", chiede("it", "e"),
      ", e una richiesta eseguita non cambia istanza, progetto o persona"
    ),
    cause_en = paste0(
      "the request, already carried out, now asks for ", chiede("en", "and"),
      ", and a request carried out does not change instance, project or ",
      "person"
    ),
    do_it = c(
      mail_round_action(
        "Se \u00e8 un errore, riporta REDCap instance, Project PID, First ",
        "name, Last name e Contact e-mail ai valori eseguiti",
        eseguita("progetto", "per"), ": al giro dopo la richiesta torna ",
        "com'era."
      ),
      mail_round_action(
        "Se serve un'altra persona o un altro progetto, riporta i campi ai ",
        "valori eseguiti, porta Requested state a revoked se l'accesso ",
        "eseguito non serve pi\u00f9, e crea una richiesta nuova.",
        if (ferma) {
          " Revocata senza riportare i campi, la richiesta resta ferma."
        }
      )
    ),
    do_en = c(
      mail_round_action(
        "If it's a mistake, set REDCap instance, Project PID, First name, ",
        "Last name and Contact e-mail back to the values carried out",
        eseguita("project", "for"), ": on the next round the request is back ",
        "as it was."
      ),
      mail_round_action(
        "If another person or another project is needed, set the fields back ",
        "to the values carried out, set Requested state to revoked if the ",
        "access carried out is no longer needed, and file a new request.",
        if (ferma) {
          " Revoked without setting the fields back, the request stays stopped."
        }
      )
    )
  )
}


#' The entry of a row stopped on the channel's side
#'
#' The codes are looked at in this order, and the first that applies writes
#' the entry. A deactivated account asks the referent for a reply naming the
#' request, since the mail carries several, and IT reactivates the account.
#' An account changed on Entra under a row carried out does not clear by
#' itself either: `mail_round_account_changed()` writes the entry, in
#' `intervento` or in `in_corso` as the case asks. A data code travelling
#' with a transport one asks for its correction, as `mail_round_data_error()`
#' writes it. An owner the event log does not name leaves the row untouched
#' until the next round; a round stopped because the date in Rome turned did
#' nothing, and the next round judges the row on its own day. Any other
#' transport code is a problem the channel retries by itself, and the entry
#' asks the referent to write to IT if it lasts a day.
#'
#' @inheritParams mail_round_data_error
#'
#' @return A list with `group`, `it` and `en`.
#'
#' @keywords internal
mail_round_transport <- function(row, id, codici, nomi) {
  rispondi <- mail_round_reply(id)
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
          "Se l'accesso serve ancora, ", rispondi[["it"]], ": IT riattiva ",
          "l'account e ti manda una chiave nuova."
        )
      ),
      en = c(
        paste0(
          "stopped, because the account is deactivated (usually because the ",
          "person never signed in)."
        ),
        mail_round_action(
          "If the access is still needed, ", rispondi[["en"]], ": IT ",
          "reactivates the account and sends you a new key."
        )
      )
    ))
  }

  cambiato <- mail_round_account_changed(row, nomi)
  if (!is.null(cambiato)) {
    return(cambiato)
  }

  dati <- startsWith(nomi, "DATO_")
  if (any(dati)) {
    return(mail_round_data_error(row, id, codici[dati], nomi[dati]))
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

  if ("TRASPORTO_GIORNO_CAMBIATO" %in% nomi) {
    return(list(
      group = "in_corso",
      it = paste0(
        "la data di Roma \u00e8 cambiata mentre il giro girava: il canale non ",
        "ha fatto niente, e il giro dopo giudica la richiesta sul suo giorno."
      ),
      en = paste0(
        "the date in Rome changed while the round was running: the channel ",
        "did nothing, and the next round judges the request on its own day."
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


#' The entry of a row whose account changed on Entra
#'
#' Four transport codes say that the account a row was carried out for is
#' not the one Entra shows now: the person matches another account
#' (`TRASPORTO_IDENTITA_CAMBIATA`), the username belongs to another account
#' (`TRASPORTO_NOME_RIASSEGNATO`), the account carries another username
#' (`TRASPORTO_ACCOUNT_RINOMINATO`), or a closed row revoked names another
#' account with the same username (`TRASPORTO_ACCOUNT_DIVERSO`). None clears
#' by itself, and nothing changed on the instance.
#'
#' Where the referent has nothing to do but leave the row alone while IT, in
#' copy, checks the account, the entry is `in_corso`, waits on IT
#' (`waits_on_it`) and says that IT is checking and the row stays stopped
#' until then: a changed identity on a row never closed, and another account
#' under the name of a closed row. The second carries a prohibition, not to
#' change the contact, since that could revoke a namesake's own access, in
#' its second sentence: a prohibition, not an action, so the entry stays in
#' progress. Where the referent has something to do, the entry is
#' `intervento` with that
#' action: a revocation, and a new request if the access is still needed, for
#' a username given again; a revocation and a new request if the new name of
#' a renamed account stays; on a closed row set back to active
#' (`closed_reopened`), a revocation and a new request if IT concludes the
#' account is not the one of then, and IT takes off the old login; on one
#' whose account the round could not judge (`reopened_undecided`), a
#' revocation and a new request.
#'
#' A revocation is a field and a value, never "leave the request alone": when
#' it is to be done now the line says to change no other field and to set
#' Requested state to revoked; when it comes only after IT's check, the line
#' opens with "for now, don't change the request" and the later instruction
#' sets Requested state to revoked. Where the revoked row keeps the pair
#' against the new request until IT deletes it (a closed row set back to
#' active with the account found, whether the round could judge it or not,
#' and a renamed account on a closed row), the line adds that the new request
#' starts once IT has deleted the old one and stays stopped until then. Not
#' on a username given again: there the old row keeps the pair only when the
#' new holder of the name is the person of then, with the account made again
#' by hand, and the round cannot tell that case from a name given to somebody
#' else, whose new request no pair stops.
#'
#' @inheritParams mail_round_data_error
#'
#' @return A list with `group`, `it` and `en`, or `NULL` when the row
#'   carries none of the four codes.
#'
#' @keywords internal
mail_round_account_changed <- function(row, nomi) {
  chiusa <- identical(mail_said_or(row[["closed_reopened"]], ""), "yes")
  indecisa <- identical(mail_said_or(row[["reopened_undecided"]], ""), "yes")
  trovato <- nzchar(trimws(mail_said_or(row[["username"]], "")))
  niente_it <- " Sull'istanza non \u00e8 cambiato niente."
  niente_en <- " Nothing has changed on the instance."
  intervento <- function(it, en) list(group = "intervento", it = it, en = en)
  # An entry in progress here is one whose action is IT's: it waits on IT.
  in_corso <- function(it, en) {
    list(group = "in_corso", it = it, en = en, waits_on_it = TRUE)
  }
  # Where the revoked row keeps the pair against the new request until IT
  # deletes it, the referent is told that the new request
  # waits, and that this is how it should be.
  nuova_it <- paste0(
    "La richiesta nuova parte quando IT ha cancellato quella vecchia; fino ",
    "ad allora resta ferma, ed \u00e8 normale."
  )
  nuova_en <- paste0(
    "The new request starts once IT has deleted the old one; until then it ",
    "stays stopped, and that is expected."
  )

  if ("TRASPORTO_IDENTITA_CAMBIATA" %in% nomi && indecisa) {
    return(intervento(
      c(
        paste0(
          "ferma, perch\u00e9 la richiesta, chiusa quando la persona non era ",
          "pi\u00f9 su Entra, \u00e8 stata riattivata, e il canale non sa se ",
          "l'account che ha ora il nome utente \u00e8 quello a cui aveva dato ",
          "l'accesso."
        ),
        mail_round_action(
          "Non cambiare gli altri campi: porta solo Requested state a ",
          "revoked. Poi compila una richiesta nuova. IT verifica l'account",
          if (trovato) {
            ", toglie il vecchio login e cancella la richiesta vecchia"
          },
          ".",
          if (trovato) paste0(" ", nuova_it)
        )
      ),
      c(
        paste0(
          "stopped, because the request, closed when the person was no ",
          "longer on Entra, was set back to active, and the channel can't ",
          "tell whether the account that now holds the username is the one it ",
          "had given the access to."
        ),
        mail_round_action(
          "Don't change the other fields: only set Requested state to ",
          "revoked. Then file a new request. IT checks the account",
          if (trovato) ", removes the old login and deletes the old request",
          ".",
          if (trovato) paste0(" ", nuova_en)
        )
      )
    ))
  }

  if ("TRASPORTO_IDENTITA_CAMBIATA" %in% nomi) {
    cambiato_it <- paste0(
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso (rinominato, cancellato, o con un altro ",
      "nome o cognome)"
    )
    cambiato_en <- paste0(
      "on Entra the account no longer matches the one the channel had given ",
      "the access to (renamed, deleted, or with another first or last name)"
    )
    # Only on a closed row set back to active, with an account found, is the
    # referent asked something: a revocation if IT concludes the account is
    # not the one of then.
    if (!(chiusa && trovato)) {
      return(in_corso(
        paste0(
          cambiato_it, ": IT verifica l'account, e fino ad allora la ",
          "richiesta resta ferma."
        ),
        paste0(
          cambiato_en, ": IT is checking the account, and the request stays ",
          "stopped until then."
        )
      ))
    }
    return(intervento(
      c(
        paste0("ferma, perch\u00e9 ", cambiato_it, ".", niente_it),
        mail_round_action(
          "Per ora non cambiare la richiesta: IT verifica l'account. Se IT ",
          "conclude che l'account non \u00e8 quello di allora, porta ",
          "Requested state a revoked e compila una richiesta nuova; il ",
          "vecchio login e la richiesta vecchia li toglie IT. ", nuova_it
        )
      ),
      c(
        paste0("stopped, because ", cambiato_en, ".", niente_en),
        mail_round_action(
          "For now, don't change the request: IT is checking the account. If ",
          "IT concludes that the account is not the one of then, set ",
          "Requested state to revoked and file a new request; IT removes the ",
          "old login and the old request. ", nuova_en
        )
      )
    ))
  }

  if ("TRASPORTO_NOME_RIASSEGNATO" %in% nomi) {
    return(intervento(
      c(
        paste0(
          "ferma, perch\u00e9 il nome utente a cui il canale aveva dato ",
          "l'accesso ora \u00e8 di un altro account su Entra.", niente_it
        ),
        mail_round_action(
          "Non cambiare gli altri campi: porta solo Requested state a ",
          "revoked, perch\u00e9 con quel nome l'accesso ora \u00e8 di un ",
          "altro account. IT verifica chi porta il nome.",
          if (chiusa) {
            paste0(
              " Su questa richiesta, riattivata dopo la chiusura, la revoca ",
              "pu\u00f2 non togliere l'accesso: lo toglie IT."
            )
          },
          " Se alla persona l'accesso serve ancora, compila poi una richiesta ",
          "nuova."
        )
      ),
      c(
        paste0(
          "stopped, because the username the channel had given the access to ",
          "now belongs to another account on Entra.", niente_en
        ),
        mail_round_action(
          "Don't change the other fields: only set Requested state to ",
          "revoked, since with that name the access now belongs to another ",
          "account. IT checks who holds the name.",
          if (chiusa) {
            paste0(
              " On this request, set back to active after its closure, the ",
              "revocation may not remove the access: IT removes it."
            )
          },
          " If the person still needs the access, then file a new request."
        )
      )
    ))
  }

  if ("TRASPORTO_ACCOUNT_RINOMINATO" %in% nomi) {
    nuovo <- trimws(mail_said_or(row[["entra_now"]], ""))
    nuovo <- if (nzchar(nuovo)) paste0(", ", nuovo) else ""
    return(intervento(
      c(
        paste0(
          "ferma, perch\u00e9 l'account a cui il canale aveva dato l'accesso ",
          "ora ha un altro nome utente su Entra", nuovo, ".", niente_it
        ),
        mail_round_action(
          "Per ora non cambiare la richiesta: IT verifica l'account. Se il ",
          "nome nuovo resta, porta Requested state a revoked",
          if (!chiusa) ", che toglie l'accesso al nome di prima,",
          " e compila una richiesta nuova, che trova il nome nuovo",
          if (chiusa) {
            "; il vecchio login e la richiesta vecchia li toglie IT"
          },
          ".",
          if (chiusa) paste0(" ", nuova_it)
        )
      ),
      c(
        paste0(
          "stopped, because the account the channel had given the access to ",
          "now has another username on Entra", nuovo, ".", niente_en
        ),
        mail_round_action(
          "For now, don't change the request: IT is checking the account. If ",
          "the new name stays, set Requested state to revoked",
          if (!chiusa) ", which removes the access from the old name,",
          " and file a new request, which finds the new name",
          if (chiusa) "; IT removes the old login and the old request",
          ".",
          if (chiusa) paste0(" ", nuova_en)
        )
      )
    ))
  }

  if ("TRASPORTO_ACCOUNT_DIVERSO" %in% nomi) {
    return(in_corso(
      paste0(
        "la richiesta era stata chiusa quando la persona non era pi\u00f9 su ",
        "Entra, e la persona scritta ora corrisponde a un altro account con ",
        "lo stesso nome utente, di solito un omonimo. IT verifica l'account, ",
        "toglie a mano il vecchio login dal progetto e cancella la richiesta; ",
        "nel frattempo la richiesta resta ferma, e il campo Contact e-mail ",
        "non va cambiato, perch\u00e9 la revoca potrebbe togliere l'accesso a ",
        "un omonimo."
      ),
      paste0(
        "the request had been closed when the person was no longer on Entra, ",
        "and the person written now matches another account with the same ",
        "username, usually a namesake. IT is checking the account, will take ",
        "the old login off the project by hand and delete the request; ",
        "meanwhile the request stays stopped, and the Contact e-mail field ",
        "must not be changed, since the revocation could take the access ",
        "away from a namesake."
      )
    ))
  }

  NULL
}


#' The time of a round, in the date and the hour a person in Rome reads
#'
#' The round clause of the mails of a round (`mail_round_message()`,
#' `mail_keys_message()`) is written from this, so the two say the same
#' moment the same way.
#'
#' @param at The time of the round, UTC, `"%Y-%m-%d %H:%M"`.
#'
#' @return `NULL` when `at` is `NULL`, `NA`, not one string or unparseable (a
#'   wrong hour is worse than a missing one, as in `mail_local_time()`);
#'   otherwise a named character vector with `date` (`YYYY-MM-DD`) and `time`
#'   (`HH:MM`), in Italian time.
#'
#' @keywords internal
mail_round_moment <- function(at) {
  ora <- if (is.character(at) && length(at) == 1L && !is.na(at)) {
    mail_local_time(at)
  } else {
    NA_character_
  }
  if (is.na(ora)) {
    return(NULL)
  }
  c(date = substr(ora, 1L, 10L), time = substr(ora, 12L, 16L))
}


#' The mail of a round, for one owner or for the rows with none
#'
#' Assembles the entries of `mail_round_line()` in one mail: what needs the
#' referent's action first, then what is in progress, then what is done, each
#' group a section with a title and the number of its entries. Within a group
#' the entries are sorted by server, project (as a number, so 57 comes before
#' 812), last name and first name, whatever the case. The entries of the first
#' group span several lines and are separated by a blank line; the others are
#' one line each and are not.
#'
#' The subject follows the highest group present: action needed, then in
#' progress, then done. The TL;DR says how many requests the round brought
#' and how many ask for an action; when some entries wait on IT
#' (`waits_on_it`) it says how many, in a line of its own right after that
#' one (the subject does not change); and with `keys` it says that the keys of
#' the new accounts come in a separate mail. The mail to IT for the rows with
#' no owner opens its TL;DR with that fact, has `Senza proprietario,` in its
#' subject, and carries neither the keys line nor the line for questions. The
#' subtitle of the in-progress section says that nothing is asked of the
#' reader: the channel or IT takes care of it.
#'
#' @param lines A list of results of `mail_round_line()`: the requests of one
#'   owner, or the ones with no owner.
#' @param at The time of the round, UTC, `"%Y-%m-%d %H:%M"`. The mail reads it
#'   in Italian time; `NULL`, `NA` or unparseable leaves the round clause out.
#' @param owner `FALSE` for the mail to IT of the rows with no owner.
#' @param keys How many keys reach this owner in the mail of the keys.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_round_message <- function(lines, at = NULL, owner = TRUE, keys = 0L) {
  stopifnot(
    is.list(lines), length(lines) > 0L,
    is.logical(owner), length(owner) == 1L, !is.na(owner),
    length(keys) == 1L, !is.na(keys), keys >= 0L
  )
  keys <- as.integer(keys)
  gruppo <- vapply(lines, function(x) x[["group"]], character(1L))
  # A group outside the three would leave its entries out of every section.
  stopifnot(all(gruppo %in% c("intervento", "in_corso", "fatto")))
  n <- length(lines)
  a <- sum(gruppo == "intervento")
  p <- sum(gruppo == "in_corso")
  d <- sum(gruppo == "fatto")

  # "k request(s)" in both languages: the singular for 1.
  richieste <- function(k) {
    c(it = paste(k, if (k == 1L) "richiesta" else "richieste"),
      en = paste(k, if (k == 1L) "request" else "requests"))
  }

  # --- subject ---
  testa <- if (a > 0L) {
    c(it = paste0("Serve un tuo intervento: ", richieste(a)[["it"]],
                  " su ", n),
      en = paste0("Action needed: ", richieste(a)[["en"]], " of ", n))
  } else if (p > 0L) {
    c(it = paste0("In corso: ", richieste(n)[["it"]]),
      en = paste0("In progress: ", richieste(n)[["en"]]))
  } else {
    c(it = paste0("Fatto: ", richieste(n)[["it"]]),
      en = paste0("Done: ", richieste(n)[["en"]]))
  }
  if (!owner) {
    # Lower case after the comma, so IT tells this mail from the copies of
    # the owners' mails it also receives.
    minuscola <- function(x) {
      paste0(tolower(substr(x, 1L, 1L)), substring(x, 2L))
    }
    testa <- c(
      it = paste0("Senza proprietario, ", minuscola(testa[["it"]])),
      en = paste0("No owner, ", minuscola(testa[["en"]]))
    )
  }
  subject <- paste0("[REDCap] ", testa[["it"]], " // ", testa[["en"]])

  # --- TL;DR ---
  ora <- mail_round_moment(at)
  giro <- if (is.null(ora)) {
    c(it = "", en = "")
  } else {
    c(it = paste0("Giro del ", ora[["date"]], " alle ", ora[["time"]],
                  " (ora italiana): "),
      en = paste0("Round of ", ora[["date"]], " at ", ora[["time"]],
                  " (Italian time): "))
  }
  esito <- if (a > 0L) {
    c(it = paste0(richieste(n)[["it"]], ", ", a, " ",
                  if (a == 1L) "chiede" else "chiedono",
                  " un tuo intervento."),
      en = paste0(richieste(n)[["en"]], ", ", a, " ",
                  if (a == 1L) "needs" else "need", " your action."))
  } else if (p == 0L) {
    c(it = paste0(richieste(n)[["it"]], ", ",
                  if (n == 1L) "fatta" else "tutte fatte",
                  ". Non serve fare niente."),
      en = paste0(richieste(n)[["en"]], ", ",
                  if (n == 1L) "done" else "all done", ". Nothing to do."))
  } else if (d == 0L) {
    c(it = paste0(richieste(n)[["it"]], ", in corso."),
      en = paste0(richieste(n)[["en"]], ", in progress."))
  } else {
    c(it = paste0(n, " richieste, ", p, " in corso e ", d, " ",
                  if (d == 1L) "fatta" else "fatte",
                  ". Non serve fare niente."),
      en = paste0(n, " requests, ", p, " in progress and ", d,
                  " done. Nothing to do."))
  }
  tldr <- list(c(it = paste0(giro[["it"]], esito[["it"]]),
                 en = paste0(giro[["en"]], esito[["en"]])))
  # Right after the round line: the requests that wait on a check by IT,
  # which the group of the mail ("in corso") does not tell apart from those
  # the channel carries on by itself.
  w <- sum(vapply(
    lines, function(x) isTRUE(x[["waits_on_it"]]), logical(1L)
  ))
  attesa <- if (w > 0L) {
    list(c(
      it = if (w == 1L) {
        "1 richiesta aspetta un controllo di IT."
      } else {
        paste0(w, " richieste aspettano un controllo di IT.")
      },
      en = if (w == 1L) {
        "1 request is waiting for a check by IT."
      } else {
        paste0(w, " requests are waiting for a check by IT.")
      }
    ))
  }
  tldr <- c(tldr, attesa)
  if (!owner) {
    tldr <- c(
      list(c(
        it = paste0(
          "Il canale non ha stabilito il proprietario di ",
          if (n == 1L) "questa richiesta" else "queste richieste",
          ": questa mail va solo a IT."
        ),
        en = paste0(
          "The channel couldn't establish who owns ",
          if (n == 1L) "this request" else "these requests",
          ": this e-mail goes to IT only."
        )
      )),
      tldr
    )
  } else if (keys > 0L) {
    tldr <- c(tldr, list(c(
      it = paste0(
        keys, if (keys == 1L) " account creato" else " account creati",
        ": l'accesso arriva al prossimo giro, ",
        if (keys == 1L) "la chiave" else "le chiavi", " in una mail a parte."
      ),
      en = paste0(
        keys, if (keys == 1L) " account" else " accounts",
        " created: access follows in the next round, the ",
        if (keys == 1L) "key" else "keys", " in a separate e-mail."
      )
    )))
  }

  # --- sections ---
  titoli <- list(
    intervento = c(it = "SERVE UN TUO INTERVENTO", en = "ACTION NEEDED"),
    in_corso = c(it = "IN CORSO", en = "IN PROGRESS"),
    fatto = c(it = "FATTO", en = "DONE")
  )
  sotto <- c(
    it = "Non serve fare niente da parte tua: ci pensano il canale o IT.",
    en = "Nothing for you to do: the channel or IT takes care of it."
  )
  sezione <- function(g, lingua) {
    voci <- lines[gruppo == g]
    if (length(voci) == 0L) {
      return(NULL)
    }
    chiave <- function(f) {
      vapply(voci, function(x) as.character(x[["order"]][[f]]), character(1L))
    }
    # `mail_round_line()` already made the project an integer, NA when not
    # one: taken as it is, so 57 comes before 812.
    progetto <- vapply(
      voci, function(x) as.integer(x[["order"]][["project_id"]]), integer(1L)
    )
    ordine <- order(
      tolower(chiave("server")), progetto,
      tolower(chiave("last_name")), tolower(chiave("first_name")),
      method = "radix"
    )
    # Entries of several lines need a blank line between them.
    voci <- vapply(
      voci[ordine], function(x) paste(x[[lingua]], collapse = "\n"),
      character(1L)
    )
    paste(
      c(paste0(titoli[[g]][[lingua]], " (", length(voci), ")"),
        if (g == "in_corso") sotto[[lingua]], "",
        paste(voci, collapse = if (g == "intervento") "\n\n" else "\n")),
      collapse = "\n"
    )
  }
  corpo <- function(lingua) {
    paste(
      Filter(Negate(is.null), lapply(names(titoli), sezione, lingua = lingua)),
      collapse = "\n\n"
    )
  }

  list(
    subject = subject,
    body = mail_frame(
      corpo("it"), corpo("en"), tldr = tldr,
      reply = if (owner) c(
        it = "Per domande rispondi a questa mail: arriva a IT.",
        en = "For questions, reply to this e-mail: it reaches IT."
      )
    )
  )
}


#' The mail with the sign-in keys of the accounts born in a round
#'
#' One mail to an owner with the keys of all the accounts their requests
#' brought to life in the round, in place of one mail per person. It carries
#' no server, project, role or request number, and nobody is in copy: a mail
#' with ways in must not also hold what makes them spendable. The date is not
#' that context: it says until when a key is any use.
#'
#' The people are sorted by last name and first name, whatever the case, and
#' namesakes by username. A person with neither name is named by the
#' username. Up to
#' three, the mail holds a ready text already compiled for each of them, under
#' a line with their name and username. From four on it holds the ready text
#' once, with `<<NOME>>` and `<<CHIAVE>>` (in English `<<NAME>>` and `<<KEY>>`)
#' where the referent puts what the list at the end says, and that list: name,
#' username, key and, when known, the date by which to sign in. The ready text
#' is `mail_credential_ready_text()`, which the owner copies into a new mail.
#'
#' Where the person has to be named the sentences use the singular for one
#' person ("la sua chiave", "alla persona"). The date in the sentences, and in
#' the ready text of the placeholder form, is the nearest one; the compiled
#' texts and the list carry each person's own. Without any date the sentences
#' lose the clause with it and the list loses the column. The round clause
#' ("nel giro del ... alle ...") is read in Italian time with
#' `mail_round_moment()`, and is left out when `at` is not known.
#'
#' @param keys A data frame with one row per person and the columns
#'   `first_name`, `last_name`, `upn`, `credential` and `deadline`, the last
#'   one a character `"YYYY-MM-DD"`, or `""` (or `NA`) when it is not known;
#'   a value that is not a real day in that form counts as not known.
#'   Other columns are ignored and never reach the mail.
#' @param at The time of the round, UTC, `"%Y-%m-%d %H:%M"`; `NULL`, `NA` or
#'   unparseable leaves the round clause out.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
mail_keys_message <- function(keys, at = NULL) {
  campi <- c("first_name", "last_name", "upn", "credential", "deadline")
  stopifnot(
    is.data.frame(keys), all(campi %in% names(keys)), nrow(keys) > 0L,
    is.character(keys[["upn"]]), !anyNA(keys[["upn"]]),
    all(nzchar(keys[["upn"]])),
    is.character(keys[["credential"]]), !anyNA(keys[["credential"]]),
    all(nzchar(keys[["credential"]])),
    is.character(keys[["deadline"]])
  )

  k <- nrow(keys)
  uno <- k == 1L
  # Up to three people each get their own compiled text, from four on one
  # text with placeholders is shorter to read and to keep right.
  compilato <- k <= 3L

  nome <- function(x) as.character(x)
  nomi_propri <- vapply(
    nome(keys[["first_name"]]), mail_said_or, character(1L), absent = "",
    USE.NAMES = FALSE
  )
  cognomi <- vapply(
    nome(keys[["last_name"]]), mail_said_or, character(1L), absent = "",
    USE.NAMES = FALSE
  )
  # The username breaks the tie between namesakes, so the order does not
  # depend on the order of the births.
  ordine <- order(
    tolower(cognomi), tolower(nomi_propri), keys[["upn"]], method = "radix"
  )

  # The name as the list shows it, whitespace collapsed; the username when
  # the row has no name at all.
  esteso <- trimws(gsub("[[:space:]]+", " ", paste(nomi_propri, cognomi)))
  esteso <- ifelse(nzchar(esteso), esteso, keys[["upn"]])
  # Only a real day written `YYYY-MM-DD` is a date the mail says: `min()`
  # compares the dates as text, and one in another form would pick the
  # wrong nearest one. Anything else counts as a date not known.
  scadenze <- vapply(
    keys[["deadline"]],
    function(d) {
      valida <- mail_has_deadline(d) &&
        grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", d) &&
        !is.na(as.Date(d, format = "%Y-%m-%d"))
      if (valida) d else ""
    },
    character(1L), USE.NAMES = FALSE
  )
  c_e_data <- any(nzchar(scadenze))
  prima <- if (c_e_data) min(scadenze[nzchar(scadenze)]) else ""

  ora <- mail_round_moment(at)
  subject <- paste0(
    "[REDCap] ",
    if (uno) "Chiave d'ingresso da consegnare: " else
      "Chiavi d'ingresso da consegnare: ",
    k, " // ",
    if (uno) "Sign-in key to hand over: " else "Sign-in keys to hand over: ",
    k
  )

  # --- TL;DR ---
  tldr <- list(
    c(
      it = paste0(
        k, if (uno) " account nuovo" else " account nuovi",
        " per le tue richieste: consegna subito ",
        if (uno) "alla persona" else "a ciascuno", " la sua chiave",
        if (c_e_data) paste0(", il primo accesso va fatto entro il ", prima),
        "."
      ),
      en = paste0(
        k, if (uno) " new account" else " new accounts",
        " for your requests: hand ",
        if (uno) "the person" else "each person", " their key now",
        if (c_e_data) paste0(", the first sign-in is due by ", prima),
        "."
      )
    ),
    c(
      it = paste0(
        "Non inoltrare questa mail: scrivi ",
        if (uno) {
          "alla persona una mail nuova con il testo pronto"
        } else if (compilato) {
          "a ciascuno una mail nuova con il suo testo pronto"
        } else {
          paste0(
            "a ciascuno una mail nuova con il testo pronto, completato con ",
            "nome e chiave"
          )
        },
        "."
      ),
      en = paste0(
        "Don't forward this e-mail: write ",
        if (uno) {
          "the person a new one with the ready text"
        } else if (compilato) {
          "each person a new one with their ready text"
        } else {
          paste0(
            "each person a new one with the ready text, filled in with ",
            "their name and key"
          )
        },
        "."
      )
    )
  )

  # --- the lines on how to hand the keys over ---
  chiavi <- c(it = if (uno) "la chiave" else "le chiavi",
              en = if (uno) "the key" else "the keys")
  consegna <- list(
    it = c(
      paste0(
        "Ecco ",
        if (uno) "la chiave d'ingresso dell'account nato"
        else "le chiavi d'ingresso degli account nati",
        " per le tue richieste",
        if (!is.null(ora)) {
          paste0(" nel giro del ", ora[["date"]], " alle ", ora[["time"]])
        },
        "."
      ),
      "",
      if (uno) "Come consegnarla:" else "Come consegnarle:",
      "",
      paste0(
        "- Se hai un canale diverso dalla posta, usa quello. Altrimenti ",
        "scrivi ", if (uno) "alla persona" else "a ciascuno",
        " una mail nuova e copiaci ",
        if (compilato && !uno) "il suo testo pronto" else "il testo pronto",
        ", solo ci\u00f2 che sta fra le due righe di trattini. ",
        if (!compilato) {
          paste0(
            "Al posto di <<NOME>> metti il nome della persona, al posto di ",
            "<<CHIAVE>> la sua chiave, dall'elenco in fondo. "
          )
        },
        "Il testo porta la chiave senza il nome utente, che la persona ha ",
        "gi\u00e0 ricevuto nella mail di benvenuto."
      ),
      paste0(
        "- Scrivi all'indirizzo che conosci dalla tua corrispondenza con la ",
        "persona, non a quello della richiesta. Se i due sono diversi, non ",
        "consegnare la chiave e rispondi a questa mail senza ", chiavi[["it"]],
        " (togli il testo citato): il benvenuto \u00e8 andato all'indirizzo ",
        "della richiesta."
      ),
      paste0(
        "- Non aggiungere al testo pronto il nome utente, l'indirizzo di ",
        "REDCap o il progetto."
      ),
      paste0(
        "- Chi usa la chiave per primo si prende l'account. ",
        if (c_e_data) {
          paste0("Dopo il ", prima, " la chiave non vale pi\u00f9: per una ")
        } else {
          "Se la chiave non vale pi\u00f9, per una "
        },
        "nuova rispondi a questa mail, sempre senza ", chiavi[["it"]], "."
      )
    ),
    en = c(
      paste0(
        "Here ",
        if (uno) "is the sign-in key of the account created"
        else "are the sign-in keys of the accounts created",
        " for your requests",
        if (!is.null(ora)) {
          paste0(" in the round of ", ora[["date"]], " at ", ora[["time"]])
        },
        "."
      ),
      "",
      if (uno) "How to hand it over:" else "How to hand them over:",
      "",
      paste0(
        "- If you have a channel other than e-mail, use it. Otherwise write ",
        if (uno) "the person" else "each person",
        " a new e-mail and copy ",
        if (compilato && !uno) "their ready text" else "the ready text",
        " into it, only what's between the two dashed lines. ",
        if (!compilato) {
          paste0(
            "Replace <<NAME>> with the person's first name and <<KEY>> with ",
            "their key, from the list at the end. "
          )
        },
        "The text carries the key without the username, which the person ",
        "already got in the welcome e-mail."
      ),
      paste0(
        "- Write to the address you know from your own correspondence with ",
        "the person, not to the one in the request. If the two differ, ",
        "don't hand over the key and reply to this e-mail without ",
        chiavi[["en"]], " (delete the quoted text): the welcome went to the ",
        "address in the request."
      ),
      paste0(
        "- Don't add the username, the REDCap address or the project to the ",
        "ready text."
      ),
      paste0(
        "- Whoever uses the key first takes the account. ",
        if (c_e_data) {
          paste0("After ", prima, " the key no longer works: for a new one, ")
        } else {
          "If the key no longer works, for a new one, "
        },
        "reply to this e-mail, again without ", chiavi[["en"]], "."
      )
    )
  )

  # --- the texts and the list ---
  if (compilato) {
    voce <- function(lingua) {
      pezzi <- lapply(seq_along(ordine), function(n) {
        i <- ordine[[n]]
        pronto <- mail_credential_ready_text(
          keys[["first_name"]][[i]], keys[["credential"]][[i]], scadenze[[i]]
        )
        c(
          paste0(
            n, ") ", esteso[[i]], ", ",
            if (lingua == "it") "nome utente " else "username ",
            keys[["upn"]][[i]]
          ),
          "",
          pronto[[lingua]]
        )
      })
      # A blank line between the entries.
      unlist(
        Map(function(x, n) if (n > 1L) c("", x) else x, pezzi,
            seq_along(pezzi)),
        use.names = FALSE
      )
    }
    coda <- list(it = voce("it"), en = voce("en"))
  } else {
    riga_elenco <- vapply(ordine, function(i) {
      paste0(
        "- ", paste(
          c(esteso[[i]], keys[["upn"]][[i]], keys[["credential"]][[i]],
            if (nzchar(scadenze[[i]])) scadenze[[i]]),
          collapse = ", "
        )
      )
    }, character(1L))
    coda <- list(
      it = c(
        mail_credential_ready_text("<<NOME>>", "<<CHIAVE>>", prima)[["it"]],
        "",
        paste0(
          "Le chiavi (nome e cognome, nome utente, chiave",
          if (c_e_data) ", primo accesso entro", "):"
        ),
        "",
        riga_elenco
      ),
      en = c(
        mail_credential_ready_text("<<NAME>>", "<<KEY>>", prima)[["en"]],
        "",
        paste0(
          "The keys (first and last name, username, key",
          if (c_e_data) ", first sign-in by", "):"
        ),
        "",
        riga_elenco
      )
    )
  }

  corpo <- function(lingua) {
    paste(c(consegna[[lingua]], "", coda[[lingua]]), collapse = "\n")
  }

  list(
    subject = subject,
    body = mail_frame(corpo("it"), corpo("en"), tldr = tldr)
  )
}
