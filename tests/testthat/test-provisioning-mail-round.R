# The rows of the drafts (bozze.md of the 0.32.0 thread): names and values
# are the invented ones of the drafts, so each line can be compared with the
# draft text as it stands.
riga_giro <- function(...) {
  utils::modifyList(
    riga_di_prova(
      record_id = "16", first_name = "Sara", last_name = "Bianchi",
      server = "edc11", project_id = "43", role_name = "Data entry",
      identity = "existing", request_status = "active",
      outcome = "applied", outcome_detail = "", applied_as = "",
      outcome_before = "applied"
    ),
    list(...)
  )
}


# The cases of the table of task 2, as rows and arguments.
casi_giro <- list(
  concesso = list(row = riga_giro(
    record_id = "1012", first_name = "Alessandro", last_name = "Bassi",
    server = "mst01", project_id = "812", role_name = "Studente",
    outcome_before = "pending"
  )),
  concesso_esistente = list(row = riga_giro(outcome_before = "")),
  tolto = list(row = riga_giro(
    record_id = "198", first_name = "Roberto", last_name = "Gallo",
    request_status = "revoked"
  )),
  nato = list(
    row = riga_giro(
      record_id = "1012", first_name = "Alessandro", last_name = "Bassi",
      server = "mst01", project_id = "812", role_name = "Studente",
      outcome = "pending", identity = "created", outcome_before = ""
    ),
    born_with = "1012"
  ),
  nato_altrove = list(
    row = riga_giro(
      record_id = "1013", first_name = "Alessandro", last_name = "Bassi",
      server = "mst01", project_id = "813", role_name = "Studente",
      outcome = "pending", identity = "created", outcome_before = ""
    ),
    born_with = "1012"
  ),
  trasporto = list(row = riga_giro(
    record_id = "225", first_name = "Davide", last_name = "Ricci",
    outcome = "transport_error",
    outcome_detail = "TRASPORTO_NON_RAGGIUNGIBILE"
  )),
  senza_autore = list(row = riga_giro(
    record_id = "305", first_name = "Lucia", last_name = "Ferraro",
    project_id = "61", owner = "", outcome = "transport_error",
    outcome_detail = "TRASPORTO_AUTORE_NON_LEGGIBILE", outcome_before = ""
  )),
  disattivato = list(row = riga_giro(
    record_id = "241", first_name = "Elena", last_name = "Conti",
    project_id = "57", outcome = "transport_error",
    outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO"
  )),
  relay = list(
    row = riga_giro(
      record_id = "230", first_name = "Franco", last_name = "Moretti",
      project_id = "57", role_name = "Data manager",
      expiration = "2027-06-30"
    ),
    url = "https://edc11.ubep.example/", relay = TRUE
  ),
  trattenuta = list(row = riga_giro(
    record_id = "214", first_name = "Paola", last_name = "Neri",
    outcome = "held", outcome_detail = "SIGILLO_DIVERSO:a1b2c3d4e5f6",
    edited_by = "sandro.galli@ubep.example", seal_now = "a1b2c3d4e5f6"
  )),
  collisione = list(row = riga_giro(
    record_id = "1088", first_name = "Marco", last_name = "Rossi",
    server = "mst01", project_id = "812", role_name = "Studente",
    outcome = "data_error", identity = "collision",
    username = "marco.rossi.2@ubep.example",
    composed = "marco.rossi@ubep.example",
    outcome_detail =
      "DATO_IDENTITA_IN_COLLISIONE:marco.rossi.2@ubep.example",
    outcome_before = ""
  )),
  collisione_ricordata = list(row = riga_giro(
    record_id = "1088", first_name = "Marco", last_name = "Rossi",
    server = "mst01", project_id = "812", role_name = "Studente",
    outcome = "data_error", identity = "collision",
    username = "marco.rossi.2@ubep.example",
    composed = "marco.rossi@ubep.example", known_to_redcap = TRUE,
    outcome_detail =
      "DATO_IDENTITA_IN_COLLISIONE:marco.rossi.2@ubep.example",
    outcome_before = ""
  )),
  gruppo = list(row = riga_giro(
    record_id = "1047", first_name = "Giulia", last_name = "Ferri",
    server = "mst01", project_id = "812", role_name = "Studente",
    dag_name = "Laboratorio B", outcome = "data_error",
    outcome_detail = "DATO_DAG_INESISTENTE", outcome_before = ""
  ))
)

riga_del_caso <- function(nome) {
  caso <- casi_giro[[nome]]
  mail_round_line(
    caso[["row"]], url = caso[["url"]], relay = isTRUE(caso[["relay"]]),
    born_with = caso[["born_with"]] %||% ""
  )
}


test_that("round line: applied, access granted", {
  # eval
  x <- riga_del_caso("concesso")

  # test
  expect_identical(x$group, "fatto")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 1012: Alessandro Bassi, mst01 progetto 812, Studente: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1012: Alessandro Bassi, mst01 project 812, Studente: ",
      "access granted."
    )
  )
})


test_that("round line: applied, account already there on a row never worked", { # nolint: line_length_linter.
  # eval
  x <- riga_del_caso("concesso_esistente")

  # test
  expect_identical(x$group, "fatto")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "access granted. The account already existed, so no key."
    )
  )
})


test_that("round line: existing account after an earlier creation says nothing about it", { # nolint: line_length_linter.
  # eval
  # The channel made the account in an earlier round, a transport error
  # followed, and now the verdict is `existing`: the key did go out then.
  x <- mail_round_line(riga_giro(outcome_before = "transport_error"))

  # test
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "access granted."
    )
  )
})


test_that("round line: existing account on a pending row says nothing about it", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_giro(outcome_before = "pending"))

  # test
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "accesso concesso."
    )
  )
})


test_that("round line: an NA earlier outcome counts as a row never worked", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_giro(outcome_before = NA_character_))

  # test
  expect_match(x$it, "L'account c'era gi\u00e0", fixed = TRUE)
})


test_that("round line: applied, access removed", {
  # eval
  x <- riga_del_caso("tolto")

  # test
  expect_identical(x$group, "fatto")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 198: Roberto Gallo, edc11 progetto 43, Data entry: ",
      "accesso tolto."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 198: Roberto Gallo, edc11 project 43, Data entry: ",
      "access removed."
    )
  )
})


test_that("round line: pending, account born from this row", {
  # eval
  x <- riga_del_caso("nato")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 1012: Alessandro Bassi, mst01 progetto 812, Studente: ",
      "account creato, l'accesso arriva al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1012: Alessandro Bassi, mst01 project 812, Studente: ",
      "account created, access follows in the next round."
    )
  )
})


test_that("round line: pending, account born from another row", {
  # eval
  x <- riga_del_caso("nato_altrove")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 1013: Alessandro Bassi, mst01 progetto 813, Studente: ",
      "account creato con la richiesta 1012; la chiave va al proprietario ",
      "di quella richiesta, l'accesso arriva al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1013: Alessandro Bassi, mst01 project 813, Studente: ",
      "account created with request 1012; the key goes to the owner of ",
      "that request, access follows in the next round."
    )
  )
})


test_that("round line: transport error the channel retries", {
  # eval
  x <- riga_del_caso("trasporto")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 225: Davide Ricci, edc11 progetto 43, Data entry: ",
      "problema tecnico, il canale riprova da solo al prossimo giro. Se fra ",
      "un giorno \u00e8 ancora ferma, scrivi a IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 225: Davide Ricci, edc11 project 43, Data entry: ",
      "technical problem, the channel tries again by itself in the next ",
      "round. If it's still stopped in a day, write to IT."
    )
  )
})


test_that("round line: no owner because the author is not readable", {
  # eval
  x <- riga_del_caso("senza_autore")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 305: Lucia Ferraro, edc11 progetto 61, Data entry: ",
      "il registro degli eventi non dice chi \u00e8 il proprietario. Il ",
      "canale non ha fatto niente e riprova al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 305: Lucia Ferraro, edc11 project 61, Data entry: ",
      "the event log doesn't say who owns the request. The channel did ",
      "nothing and tries again in the next round."
    )
  )
})


test_that("round line: deactivated account", {
  # eval
  x <- riga_del_caso("disattivato")

  # test
  # The draft says "non e' mai entrata", which tells the person's gender;
  # the drafts' own rule says the sentences to the referent do not, and the
  # English says "the person". So "la persona" carries the agreement.
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 241: Elena Conti, edc11 progetto 57, Data entry: ",
        "ferma, perch\u00e9 il suo account \u00e8 disattivato (di solito ",
        "perch\u00e9 la persona non \u00e8 mai entrata)."
      ),
      paste0(
        "  Se l'accesso serve ancora, rispondi a questa mail indicando la ",
        "richiesta 241: IT riattiva l'account e ti manda una chiave nuova."
      )
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 241: Elena Conti, edc11 project 57, Data entry: ",
        "stopped, because the account is deactivated (usually because the ",
        "person never signed in)."
      ),
      paste0(
        "  If the access is still needed, reply to this e-mail and mention ",
        "request 241: IT reactivates the account and sends you a new key."
      )
    )
  )
})


test_that("round line: access to relay to a person without a mailbox", {
  # eval
  x <- riga_del_caso("relay")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 230: Franco Moretti, edc11 progetto 57, Data manager: ",
        "accesso concesso, ma il suo account non ha una casella di posta, e ",
        "la mail di accesso non pu\u00f2 partire."
      ),
      paste0(
        "  Avvisa tu la persona: REDCap si apre da ",
        "https://edc11.ubep.example/, ultimo giorno di accesso 2027-06-30."
      )
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 230: Franco Moretti, edc11 project 57, Data manager: ",
        "access granted, but the account has no mailbox, so the access ",
        "e-mail can't be sent."
      ),
      paste0(
        "  Please tell the person yourself: REDCap opens at ",
        "https://edc11.ubep.example/, last day of access 2027-06-30."
      )
    )
  )
})


test_that("round line: relay without address and without last day", {
  # eval
  x <- mail_round_line(riga_giro(expiration = ""), url = NULL, relay = TRUE)

  # test
  expect_identical(
    x$it[[2L]], "  Avvisa tu la persona: l'accesso non scade."
  )
  expect_identical(
    x$en[[2L]], "  Please tell the person yourself: the access does not expire."
  )
})


test_that("round line: held change waiting for approval", {
  # eval
  x <- riga_del_caso("trattenuta")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 214: Paola Neri, edc11 progetto 43, Data entry: ferma, ",
        "perch\u00e9 sandro.galli@ubep.example ha modificato la richiesta e ",
        "la modifica aspetta la tua approvazione."
      ),
      paste0(
        "  Se la modifica \u00e8 giusta, incolla questo sigillo nel campo ",
        "Approve this change:"
      ),
      "",
      "      a1b2c3d4e5f6",
      "",
      paste0(
        "  Se non \u00e8 giusta, riporta i campi ai valori di prima. ",
        "Approvata, la richiesta passa a chi l'ha modificata, salvo che la ",
        "modifica sia solo una revoca."
      )
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 214: Paola Neri, edc11 project 43, Data entry: stopped, ",
        "because sandro.galli@ubep.example changed the request and the ",
        "change is waiting for your approval."
      ),
      paste0(
        "  If the change is right, paste this seal into the Approve this ",
        "change field:"
      ),
      "",
      "      a1b2c3d4e5f6",
      "",
      paste0(
        "  If it's wrong, set the fields back to what they were. Once ",
        "approved, the request passes to whoever made the change, unless ",
        "the change is only a revocation."
      )
    )
  )
})


test_that("round line: held change with no author and no seal", {
  # eval
  x <- mail_round_line(riga_giro(
    outcome = "held", edited_by = "", seal_now = ""
  ))

  # test
  # No empty name in the sentence and no empty value to paste.
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ferma, ",
        "perch\u00e9 la richiesta \u00e8 stata modificata (il registro degli ",
        "eventi non dice da chi) e la modifica aspetta la tua approvazione."
      ),
      paste0(
        "  Se la modifica \u00e8 giusta, chiedi a IT il sigillo da incollare ",
        "nel campo Approve this change. Se non \u00e8 giusta, riporta i campi ",
        "ai valori di prima. Approvata, la richiesta passa a chi l'ha ",
        "modificata, salvo che la modifica sia solo una revoca."
      )
    )
  )
  expect_identical(
    x$en[[2L]],
    paste0(
      "  If the change is right, ask IT for the seal to paste into the ",
      "Approve this change field. If it's wrong, set the fields back to ",
      "what they were. Once approved, the request passes to whoever made ",
      "the change, unless the change is only a revocation."
    )
  )
})


test_that("round line: identity collision", {
  # eval
  x <- riga_del_caso("collisione")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 1088: Marco Rossi, mst01 progetto 812, Studente: ",
        "ferma, perch\u00e9 il nome utente marco.rossi@ubep.example \u00e8 ",
        "gi\u00e0 di un account con un altro nome o cognome."
      ),
      paste0(
        "  Cercalo in rubrica. Se \u00e8 un'altra persona, incolla questo ",
        "nome nel campo Another person: create this username:"
      ),
      "",
      "      marco.rossi.2@ubep.example",
      "",
      paste0(
        "  Al giro dopo il canale crea l'account e ti manda la chiave. Se ",
        "\u00e8 la stessa persona, lascia vuoto il campo: correggi nome o ",
        "cognome nella richiesta, oppure scrivi a IT se \u00e8 sbagliato ",
        "l'account."
      )
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 1088: Marco Rossi, mst01 project 812, Studente: ",
        "stopped, because the username marco.rossi@ubep.example belongs to ",
        "an account with a different first or last name."
      ),
      paste0(
        "  Look it up in the directory. If it's another person, paste this ",
        "name into the Another person: create this username field:"
      ),
      "",
      "      marco.rossi.2@ubep.example",
      "",
      paste0(
        "  On the next round the channel creates the account and sends you ",
        "the key. If it's the same person, leave the field blank: correct ",
        "the first or last name in the request, or write to IT if the ",
        "account is wrong."
      )
    )
  )
})


test_that("round line: collision on a name REDCap remembers", {
  # eval
  x <- riga_del_caso("collisione_ricordata")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 1088: Marco Rossi, mst01 progetto 812, Studente: ",
        "ferma, perch\u00e9 il nome utente marco.rossi@ubep.example \u00e8 ",
        "stato di un account che non c'\u00e8 pi\u00f9, e REDCap lo ricorda."
      ),
      paste0(
        "  Incolla questo nome nel campo Another person: create this ",
        "username:"
      ),
      "",
      "      marco.rossi.2@ubep.example",
      "",
      "  Al giro dopo il canale crea l'account e ti manda la chiave."
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 1088: Marco Rossi, mst01 project 812, Studente: ",
        "stopped, because the username marco.rossi@ubep.example belonged to ",
        "an account that no longer exists, and REDCap remembers it."
      ),
      paste0(
        "  Paste this name into the Another person: create this username ",
        "field:"
      ),
      "",
      "      marco.rossi.2@ubep.example",
      "",
      "  On the next round the channel creates the account and sends you the key." # nolint: line_length_linter.
    )
  )
})


test_that("round line: collision without the name taken still reads", {
  # eval
  caso <- casi_giro[["collisione"]][["row"]]
  caso[["composed"]] <- ""
  x <- mail_round_line(caso)

  # test
  expect_identical(
    x$it[[1L]],
    paste0(
      "- Richiesta 1088: Marco Rossi, mst01 progetto 812, Studente: ",
      "ferma, perch\u00e9 il nome utente composto da nome e cognome \u00e8 ",
      "gi\u00e0 di un account con un altro nome o cognome."
    )
  )
  expect_identical(x$it[[4L]], "      marco.rossi.2@ubep.example")
})


test_that("round line: group not in the project", {
  # eval
  x <- riga_del_caso("gruppo")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    c(
      paste0(
        "- Richiesta 1047: Giulia Ferri, mst01 progetto 812, Studente: ",
        "ferma, perch\u00e9 il gruppo \"Laboratorio B\" non c'\u00e8 nel ",
        "progetto."
      ),
      paste0(
        "  Nel campo Data access group scrivi un gruppo del progetto, con il ",
        "nome che il progetto mostra, oppure lascialo vuoto. Al giro dopo la ",
        "richiesta riparte."
      )
    )
  )
  expect_identical(
    x$en,
    c(
      paste0(
        "- Request 1047: Giulia Ferri, mst01 project 812, Studente: ",
        "stopped, because the group \"Laboratorio B\" is not in the project."
      ),
      paste0(
        "  In the Data access group field, enter a group of the project, ",
        "with the name the project shows, or leave the field blank. On the ",
        "next round the request starts again."
      )
    )
  )
})


test_that("round line: a case not covered yet asks for a reply", {
  # eval
  x <- mail_round_line(riga_giro(outcome = "simulated"))

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "ferma: rispondi a questa mail indicando la richiesta 16."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "stopped: reply to this e-mail and mention request 16."
    )
  )
})


test_that("round line: the order key is server, project, last, first name", {
  # eval
  x <- riga_del_caso("concesso")

  # test
  expect_identical(
    x$order,
    list(
      server = "mst01", project_id = 812L,
      last_name = "Bassi", first_name = "Alessandro"
    )
  )
})


test_that("round line: no code, no raw outcome word, no field=value", {
  for (nome in names(casi_giro)) {
    # eval
    x <- riga_del_caso(nome)
    testo <- paste(c(x$it, x$en))

    # test
    expect_false(
      any(grepl("(DATO|TRASPORTO|POSTA|SIGILLO)_", testo)), label = nome
    )
    expect_false(
      any(grepl(
        "\\((pending|applied|data_error|transport_error|held|simulated)\\)",
        testo
      )),
      label = nome
    )
    expect_false(any(grepl("[a-z_]+=", testo)), label = nome)
  }
})
