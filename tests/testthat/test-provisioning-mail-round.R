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
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "access granted."
    )
  )
})


test_that("round line: a row with no earlier outcome field counts as worked", { # nolint: line_length_linter.
  # eval
  # A caller that does not pass `outcome_before` at all must not make the
  # line say that no key comes: only an explicit "" or NA means never worked.
  riga <- riga_giro()
  riga[["outcome_before"]] <- NULL
  x <- mail_round_line(riga)

  # test
  expect_false("outcome_before" %in% names(riga))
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


test_that("round line: an empty name leaves no stray comma in the header", {
  # eval
  x <- mail_round_line(riga_giro(first_name = "", last_name = NA))

  # test
  expect_identical(
    x$it,
    "- Richiesta 16: edc11 progetto 43, Data entry: accesso concesso."
  )
  expect_identical(
    x$en, "- Request 16: edc11 project 43, Data entry: access granted."
  )
})


test_that("round line: an empty server leaves no double space in the header", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_giro(server = ""))

  # test
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, progetto 43, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    "- Request 16: Sara Bianchi, project 43, Data entry: access granted."
  )
})


test_that("round line: a header with nothing but the request still reads", {
  # eval
  x <- mail_round_line(riga_giro(
    first_name = "", last_name = "", server = "", project_id = "",
    role_name = ""
  ))

  # test
  expect_identical(x$it, "- Richiesta 16: accesso concesso.")
  expect_identical(x$en, "- Request 16: access granted.")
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
      paste0(
        "  Al giro dopo il canale crea l'account e ti manda la chiave. Se ",
        "\u00e8 la persona che aveva quel nome, con il nome nuovo non ",
        "ritrova i progetti del vecchio login: chiedili di nuovo per il nome ",
        "nuovo."
      )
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
      paste0(
        "  On the next round the channel creates the account and sends you ",
        "the key. If it's the person who had that name, with the new name ",
        "they won't find the old login's projects: ask for them again for ",
        "the new name."
      )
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


test_that("round line: an outcome the package never writes asks for a reply", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_giro(outcome = "inventato"))

  # test
  # Not "stopped": the line cannot know, and on a finished row it would lie.
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "il canale non sa dire com'\u00e8 andata: rispondi a questa mail ",
      "indicando la richiesta 16, e IT controlla."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "the channel can't tell how it went: reply to this e-mail and mention ",
      "request 16, and IT checks."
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


# The variants of task 3: every case of `mail_outcome_message()` the drafts
# do not fix. A row stopped on data is never worked before.
riga_dato <- function(codice, ...) {
  riga_giro(
    outcome = "data_error", outcome_detail = codice, outcome_before = "", ...
  )
}
riga_trasporto <- function(codice, ...) {
  riga_giro(outcome = "transport_error", outcome_detail = codice, ...)
}

# A row carried out on edc10, project 9029, that now names another pair.
coppia_giro <- list(
  server = "edc12", executed_server = "edc10", executed_project_id = "9029",
  executed_username = "sara.bianchi@ubep.example", pair_changed = "server",
  edited_by = "bruno.verdi@ubep.example"
)

casi_altri <- list(
  assente = list(row = riga_giro(applied_as = "absent")),
  scaduta = list(row = riga_giro(
    applied_as = "role_name=Data entry; dag_name=; expiration=2026-08-24",
    outcome_at = "2026-08-24 12:04"
  )),
  passata = list(row = riga_giro(passed = TRUE)),
  in_attesa = list(row = riga_giro(
    outcome = "pending", identity = "absent", outcome_before = ""
  )),
  trattenuta_riaperta = list(row = riga_giro(
    outcome = "held", outcome_detail = "SIGILLO_DIVERSO:a1b2c3d4e5f6",
    edited_by = "sandro.galli@ubep.example", seal_now = "a1b2c3d4e5f6",
    closed_reopened = "yes", reopened_undecided = "yes"
  )),
  ambito = list(row = riga_dato("DATO_AMBITO_NON_AUTORIZZATO")),
  cognome = list(row = riga_dato("DATO_COGNOME_ASSENTE")),
  coppia = list(row = do.call(
    riga_dato, c(list("DATO_COPPIA_CAMBIATA"), coppia_giro)
  )),
  duplicata = list(row = riga_dato("DATO_COPPIA_DUPLICATA")),
  nome_divergente = list(row = riga_dato("DATO_NOME_DIVERGENTE")),
  progetto = list(row = riga_dato("DATO_PROGETTO_INESISTENTE")),
  recapito_assente = list(row = riga_dato("DATO_RECAPITO_ASSENTE")),
  interno_divergente = list(
    row = riga_dato("DATO_RECAPITO_INTERNO_DIVERGENTE")
  ),
  interno_inesistente = list(
    row = riga_dato("DATO_RECAPITO_INTERNO_INESISTENTE")
  ),
  non_identifica = list(row = riga_dato("DATO_RECAPITO_NON_IDENTIFICA")),
  non_identifica_chiusa = list(row = riga_dato(
    "DATO_RECAPITO_NON_IDENTIFICA", request_status = "revoked",
    closed_revoked = "yes"
  )),
  scadenza = list(row = riga_dato("DATO_SCADENZA_NON_VALIDA")),
  dichiarato = list(row = riga_dato("DATO_UTENTE_DICHIARATO_DIVERSO")),
  utente_non_valido = list(row = riga_dato("DATO_UTENTE_NON_VALIDO")),
  ruolo = list(row = riga_dato("DATO_RUOLO_INESISTENTE")),
  dato_sconosciuto = list(row = riga_dato("DATO_INVENTATO_ADESSO")),
  dati_insieme = list(row = riga_dato(
    "DATO_COGNOME_ASSENTE,DATO_RECAPITO_ASSENTE"
  )),
  collisione_eseguita = list(row = riga_dato(
    "DATO_IDENTITA_IN_COLLISIONE:marco.rossi.2@ubep.example",
    identity = "collision", username = "marco.rossi.2@ubep.example",
    composed = "marco.rossi@ubep.example", seal_carried = "a1b2c3d4e5f6"
  )),
  collisione_senza_proposta = list(row = riga_dato(
    "DATO_IDENTITA_IN_COLLISIONE", identity = "collision", username = "",
    composed = "marco.rossi@ubep.example"
  )),
  identita = list(row = riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "sara.nuova@ubep.example",
    executed_username = "sara.bianchi@ubep.example"
  )),
  identita_chiusa = list(row = riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "sara.nuova@ubep.example",
    closed_reopened = "yes"
  )),
  identita_indecisa = list(row = riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "sara.bianchi@ubep.example",
    closed_reopened = "yes", reopened_undecided = "yes"
  )),
  identita_indecisa_nessuno = list(row = riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "",
    closed_reopened = "yes", reopened_undecided = "yes"
  )),
  riassegnato = list(row = riga_trasporto("TRASPORTO_NOME_RIASSEGNATO")),
  riassegnato_chiuso = list(row = riga_trasporto(
    "TRASPORTO_NOME_RIASSEGNATO", closed_reopened = "yes"
  )),
  rinominato = list(row = riga_trasporto(
    "TRASPORTO_ACCOUNT_RINOMINATO", entra_now = "sara.nuova@ubep.example"
  )),
  rinominato_chiuso = list(row = riga_trasporto(
    "TRASPORTO_ACCOUNT_RINOMINATO", entra_now = "sara.nuova@ubep.example",
    closed_reopened = "yes"
  )),
  diverso = list(row = riga_trasporto(
    "TRASPORTO_ACCOUNT_DIVERSO", request_status = "revoked"
  )),
  giorno = list(row = riga_trasporto("TRASPORTO_GIORNO_CAMBIATO")),
  trasporto_con_dato = list(row = riga_trasporto(
    "TRASPORTO_NON_RAGGIUNGIBILE,DATO_RUOLO_INESISTENTE"
  )),
  simulata = list(row = riga_giro(outcome = "simulated")),
  sconosciuto = list(row = riga_giro(outcome = "inventato"))
)

riga_altra <- function(nome) {
  caso <- casi_altri[[nome]]
  mail_round_line(
    caso[["row"]], url = caso[["url"]], relay = isTRUE(caso[["relay"]]),
    born_with = caso[["born_with"]] %||% ""
  )
}
testo_it <- function(x) paste(x$it, collapse = "\n")
testo_en <- function(x) paste(x$en, collapse = "\n")


test_that("round line: applied on a person no longer on the project", {
  # eval
  x <- riga_altra("assente")

  # test
  expect_identical(x$group, "fatto")
  expect_match(
    testo_it(x),
    paste0(
      "l'ultimo giorno di accesso \u00e8 passato e la persona non \u00e8 ",
      "pi\u00f9 sul progetto"
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "the person is no longer on the project", fixed = TRUE
  )
  expect_no_match(testo_it(x), "concesso", fixed = TRUE)
  expect_no_match(testo_en(x), "granted", fixed = TRUE)
})


test_that("round line: applied with the last day passed is done", {
  # eval
  x <- riga_altra("scaduta")

  # test
  # Today's text does not ask to move the last day: the row is done.
  expect_identical(x$group, "fatto")
  expect_match(testo_it(x), "REDCap non la fa entrare", fixed = TRUE)
  expect_match(testo_en(x), "REDCap doesn't let them in", fixed = TRUE)
  expect_no_match(testo_it(x), "concesso", fixed = TRUE)
  expect_no_match(testo_en(x), "granted", fixed = TRUE)
})


test_that("round line: a row handed over tells the new owner", {
  # eval
  x <- riga_altra("passata")
  tolta <- mail_round_line(riga_giro(passed = TRUE, request_status = "revoked"))
  ferma <- mail_round_line(riga_giro(
    outcome = "held", passed = TRUE, seal_now = "a1b2c3d4e5f6"
  ))

  # test
  expect_identical(x$group, "fatto")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "accesso concesso. Da ora la richiesta \u00e8 tua: le modifiche di ",
      "altri referenti aspettano la tua approvazione, oppure quella di IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "access granted. From now on the request is yours: changes by other ",
      "referents wait for your approval, or IT's."
    )
  )
  expect_match(testo_it(tolta), "accesso tolto. Da ora", fixed = TRUE)
  # Only an executed row says it: a held one changed hands with nothing.
  expect_no_match(testo_it(ferma), "\u00e8 tua", fixed = TRUE)
  expect_no_match(
    testo_it(mail_round_line(riga_giro())), "\u00e8 tua", fixed = TRUE
  )
})


test_that("round line: a pending row with no birth in the round waits", {
  # eval
  x <- riga_altra("in_attesa")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "in attesa: il canale la riprende al prossimo giro. Se fra un giorno ",
      "\u00e8 ancora in attesa, scrivi a IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "waiting: the channel takes it up again in the next round. If it's ",
      "still waiting in a day, write to IT."
    )
  )
})


test_that("round line: a held row set back to active is held like any other", {
  # eval
  x <- riga_altra("trattenuta_riaperta")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(x$it[-1L], riga_del_caso("trattenuta")$it[-1L])
  expect_match(
    x$it[[1L]], "la modifica aspetta la tua approvazione", fixed = TRUE
  )
})


# The data codes: group, the key phrase and the form label of the field.
test_that("round line: each data code says what to correct, and where", {
  attesi <- list(
    ambito = c(
      "non ha User Rights con Full Access sul progetto",
      "Se il campo Project PID \u00e8 sbagliato, correggilo.",
      "doesn't hold User Rights with Full Access on the project",
      "If the Project PID field is wrong, correct it."
    ),
    cognome = c(
      "manca il cognome", "nel campo Last name",
      "the last name is missing", "in the Last name field"
    ),
    duplicata = c(
      "una richiesta pi\u00f9 vecchia per la stessa persona sullo stesso",
      "usa la richiesta pi\u00f9 vecchia",
      "an older request for the same person on the same project",
      "use the older request"
    ),
    nome_divergente = c(
      "ha un altro nome o cognome", "Correggi First name e Last name",
      "has a different first or last name", "Correct First name and Last name"
    ),
    progetto = c(
      "il numero del progetto non \u00e8 valido",
      "Nel campo Project PID scrivi il numero intero del progetto.",
      "the project number is not valid",
      "In the Project PID field, enter the project's whole number."
    ),
    recapito_assente = c(
      "manca il recapito della persona", "nel campo Contact e-mail",
      "the person's contact address is missing", "Contact e-mail field"
    ),
    interno_divergente = c(
      "indicano due persone diverse",
      "nel dubbio svuota Username (UPN)",
      "point to two different people",
      "if in doubt, empty Username (UPN)"
    ),
    interno_inesistente = c(
      "non \u00e8 di nessun account, di solito per un refuso",
      "Correggilo nel campo Contact e-mail.",
      "belongs to no account, usually because of a typo",
      "Correct it in the Contact e-mail field."
    ),
    non_identifica = c(
      "qualcuno ha gi\u00e0 lo stesso nome e cognome",
      "scrivi il suo indirizzo UBEP nel campo Contact e-mail",
      "someone already has the same first and last name",
      "enter their UBEP address in the Contact e-mail field"
    ),
    scadenza = c(
      "la data dell'ultimo giorno di accesso non \u00e8 valida",
      "Nel campo Last day of access scrivi una data valida",
      "the last day of access is not a valid date",
      "In the Last day of access field, enter a valid date"
    ),
    dichiarato = c(
      "il nome utente scritto non corrisponde all'account trovato",
      "Correggi il campo Username (UPN), oppure svuotalo.",
      "the username written doesn't match the account found",
      "Correct the Username (UPN) field, or empty it."
    ),
    utente_non_valido = c(
      "il nome utente non ha la forma di un indirizzo",
      "Correggi il campo Username (UPN), oppure svuotalo.",
      "the username is not in the form of an address",
      "Correct the Username (UPN) field, or empty it."
    ),
    ruolo = c(
      "il ruolo \"Data entry\" non c'\u00e8 nel progetto",
      "Nel campo Role name copia il nome di un ruolo da User Rights",
      "the role \"Data entry\" is not in the project",
      "In the Role name field, copy a role's name from the project's User"
    )
  )
  for (nome in names(attesi)) {
    # eval
    x <- riga_altra(nome)

    # test
    expect_identical(x$group, "intervento", label = nome)
    expect_match(x$it[[1L]], "ferma, perch\u00e9 ", fixed = TRUE, label = nome)
    expect_match(x$en[[1L]], "stopped, because ", fixed = TRUE, label = nome)
    expect_match(testo_it(x), attesi[[nome]][[1L]], fixed = TRUE, label = nome)
    expect_match(testo_it(x), attesi[[nome]][[2L]], fixed = TRUE, label = nome)
    expect_match(testo_en(x), attesi[[nome]][[3L]], fixed = TRUE, label = nome)
    expect_match(testo_en(x), attesi[[nome]][[4L]], fixed = TRUE, label = nome)
    # The action is on a line of its own, indented.
    expect_match(x$it[[2L]], "^  [^ ]", label = nome)
    expect_match(x$en[[2L]], "^  [^ ]", label = nome)
  }
})


test_that("round line: a role-less row says which role is missing in words", {
  # eval
  x <- mail_round_line(riga_dato("DATO_RUOLO_INESISTENTE", role_name = ""))

  # test
  expect_match(
    x$it[[1L]], "il ruolo della richiesta non c'\u00e8 nel progetto",
    fixed = TRUE
  )
  expect_match(
    x$en[[1L]], "the request's role is not in the project", fixed = TRUE
  )
})


test_that("round line: a changed pair says what it asks and how it was", {
  # eval
  x <- riga_altra("coppia")

  # test
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it[[1L]],
    paste0(
      "- Richiesta 16: Sara Bianchi, edc12 progetto 43, Data entry: ferma, ",
      "perch\u00e9 la richiesta, gi\u00e0 eseguita, ora chiede un'altra ",
      "istanza, e una richiesta eseguita non cambia istanza, progetto o ",
      "persona."
    )
  )
  expect_identical(
    x$it[-1L],
    c(
      paste0(
        "  Se \u00e8 un errore, riporta REDCap instance, Project PID, First ",
        "name, Last name e Contact e-mail ai valori eseguiti (edc10, ",
        "progetto 9029, per sara.bianchi@ubep.example): al giro dopo la ",
        "richiesta torna com'era."
      ),
      paste0(
        "  Se serve un'altra persona o un altro progetto, riporta i campi ai ",
        "valori eseguiti, porta Requested state a revoked se l'accesso ",
        "eseguito non serve pi\u00f9, e crea una richiesta nuova. Revocata ",
        "senza riportare i campi, la richiesta resta ferma."
      )
    )
  )
  expect_match(
    testo_en(x),
    paste0(
      "the request, already carried out, now asks for another instance, ",
      "and a request carried out does not change instance, project or ",
      "person."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "(edc10, project 9029, for sara.bianchi@ubep.example)",
    fixed = TRUE
  )
  expect_match(
    testo_en(x),
    "Revoked without setting the fields back, the request stays stopped.",
    fixed = TRUE
  )
})


test_that("round line: a changed pair follows the round on whether a revocation stays", { # nolint: line_length_linter.
  # eval
  riga <- function(...) {
    mail_round_line(do.call(
      riga_dato,
      utils::modifyList(
        c(list("DATO_COPPIA_CAMBIATA"), coppia_giro), list(...)
      )
    ))
  }
  persona <- riga(pair_changed = "person")
  tutto <- riga(pair_changed = "project_id,person")
  resta <- riga(pair_changed = "person", revocation_stays = "yes")
  esce <- riga(pair_changed = "server", revocation_stays = "no")
  ignoto <- riga(pair_changed = "")

  # test
  expect_no_match(testo_it(persona), "resta ferma", fixed = TRUE)
  expect_no_match(testo_en(persona), "stays stopped", fixed = TRUE)
  expect_match(testo_it(persona), "ora chiede un'altra persona,", fixed = TRUE)
  expect_match(
    testo_it(tutto), "ora chiede un altro progetto e un'altra persona,",
    fixed = TRUE
  )
  expect_match(
    testo_en(tutto), "now asks for another project and another person,",
    fixed = TRUE
  )
  expect_match(testo_it(tutto), "resta ferma", fixed = TRUE)
  expect_match(testo_it(resta), "resta ferma", fixed = TRUE)
  expect_match(testo_en(resta), "stays stopped", fixed = TRUE)
  expect_no_match(testo_it(esce), "resta ferma", fixed = TRUE)
  expect_match(
    testo_it(ignoto),
    "un'altra istanza, un altro progetto e un'altra persona,",
    fixed = TRUE
  )
  expect_match(testo_it(ignoto), "resta ferma", fixed = TRUE)
})


test_that("round line: a changed pair with nothing known of the execution reads", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_dato("DATO_COPPIA_CAMBIATA"))

  # test
  expect_match(
    x$it[[2L]], "Contact e-mail ai valori eseguiti: al giro dopo",
    fixed = TRUE
  )
  expect_match(
    x$en[[2L]], "back to the values carried out: on the next round",
    fixed = TRUE
  )
  expect_no_match(testo_it(x), "()", fixed = TRUE)
})


test_that("round line: a closed row revoked whose contact does not identify goes to IT", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("non_identifica_chiusa")

  # test
  # Correcting the contact could revoke a namesake's own access: the line
  # says not to, and sends the referent to IT.
  expect_identical(x$group, "intervento")
  expect_match(
    x$it[[1L]],
    paste0(
      "ferma, perch\u00e9 la richiesta era stata chiusa quando la persona ",
      "non era pi\u00f9 su Entra, e il recapito non dice quale account ",
      "revocare"
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(x), "Non cambiare il campo Contact e-mail", fixed = TRUE
  )
  expect_match(
    testo_it(x), "rispondi a questa mail indicando la richiesta 16",
    ignore.case = TRUE
  )
  expect_match(
    testo_en(x), "Don't change the Contact e-mail field", fixed = TRUE
  )
  expect_match(
    testo_en(x), "reply to this e-mail and mention request 16",
    ignore.case = TRUE
  )
  expect_no_match(
    testo_it(x), "scrivi il suo indirizzo UBEP nel campo", fixed = TRUE
  )
})


test_that("round line: an unknown data code gets a generic line, with no code", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("dato_sconosciuto")

  # test
  expect_identical(x$group, "intervento")
  expect_match(
    x$it[[1L]], "ferma, perch\u00e9 un dato della richiesta non va bene.",
    fixed = TRUE
  )
  expect_match(
    x$it[[2L]], "rispondi a questa mail indicando la richiesta 16",
    fixed = TRUE
  )
  expect_match(
    x$en[[1L]], "stopped, because a field of the request is not right.",
    fixed = TRUE
  )
  expect_no_match(testo_it(x), "INVENTATO", fixed = TRUE)
})


test_that("round line: more data codes join the causes and list the actions", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("dati_insieme")

  # test
  expect_identical(x$group, "intervento")
  expect_length(x$it, 3L)
  expect_length(x$en, 3L)
  expect_match(
    x$it[[1L]],
    paste0(
      "ferma, perch\u00e9 manca il cognome e manca il recapito della ",
      "persona."
    ),
    fixed = TRUE
  )
  expect_match(
    x$en[[1L]],
    paste0(
      "stopped, because the last name is missing and the person's contact ",
      "address is missing."
    ),
    fixed = TRUE
  )
  expect_match(x$it[[2L]], "^  .*Last name")
  expect_match(x$it[[3L]], "^  .*Contact e-mail")
})


test_that("round line: a collision on a row carried out sends to IT, with nothing to paste", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("collisione_eseguita")

  # test
  expect_identical(x$group, "intervento")
  expect_match(
    x$it[[1L]],
    paste0(
      "ferma, perch\u00e9 il nome utente marco.rossi@ubep.example \u00e8 ",
      "gi\u00e0 di un account con un altro nome o cognome, e la richiesta ",
      "\u00e8 gi\u00e0 stata eseguita."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(x), "Non modificare la richiesta: rispondi a questa mail",
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "Don't edit the request: reply to this e-mail", fixed = TRUE
  )
  expect_no_match(testo_it(x), "Another person", fixed = TRUE)
  expect_no_match(testo_it(x), "marco.rossi.2", fixed = TRUE)
  expect_no_match(testo_en(x), "paste", ignore.case = TRUE)
})


test_that("round line: a collision with no proposal asks IT for one", {
  # eval
  x <- riga_altra("collisione_senza_proposta")

  # test
  # No empty value to paste: IT gives the name.
  expect_identical(x$group, "intervento")
  expect_match(x$it[[1L]], "\u00e8 gi\u00e0 di un account", fixed = TRUE)
  expect_match(
    testo_it(x),
    paste0(
      "rispondi a questa mail indicando la richiesta 16: IT ti dice il nome ",
      "da incollare nel campo Another person: create this username."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "IT tells you the name to paste into the Another person",
    fixed = TRUE
  )
  expect_false(any(grepl("^      ", x$it)))
})


test_that("round line: an account changed on Entra that IT checks is in progress", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("identita")

  # test
  # Today's text asks the referent nothing: IT, in copy, checks the account.
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso (rinominato, cancellato, o con un altro ",
      "nome o cognome): IT verifica l'account, e fino ad allora la ",
      "richiesta resta ferma."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "on Entra the account no longer matches the one the channel had given ",
      "the access to (renamed, deleted, or with another first or last ",
      "name): IT is checking the account, and the request stays stopped ",
      "until then."
    )
  )
  # A closed row set back to active with no account found asks nothing
  # either: the revocation hangs on an account IT has to find first.
  nessuno <- mail_round_line(riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "", closed_reopened = "yes"
  ))
  expect_identical(nessuno$group, "in_corso")
})


test_that("round line: an account changed on a closed row set back to active", { # nolint: line_length_linter.
  # eval
  chiusa <- riga_altra("identita_chiusa")
  indecisa <- riga_altra("identita_indecisa")
  nessuno <- riga_altra("identita_indecisa_nessuno")

  # test
  expect_identical(chiusa$group, "intervento")
  expect_match(
    testo_it(chiusa),
    paste0(
      "Se IT conclude che l'account non \u00e8 quello di allora, revocala e ",
      "compila una richiesta nuova; il vecchio login e la richiesta ",
      "vecchia li toglie IT."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(chiusa), "IT removes the old login and the old request",
    fixed = TRUE
  )

  expect_identical(indecisa$group, "intervento")
  expect_match(
    indecisa$it[[1L]],
    paste0(
      "ferma, perch\u00e9 la richiesta, chiusa quando la persona non era ",
      "pi\u00f9 su Entra, \u00e8 stata riattivata, e il canale non sa se ",
      "l'account che ha ora il nome utente \u00e8 quello a cui aveva dato ",
      "l'accesso."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(indecisa),
    "Non modificare la richiesta: revocala e compila una richiesta nuova.",
    fixed = TRUE
  )
  expect_match(
    testo_it(indecisa), "toglie il vecchio login e cancella la richiesta",
    fixed = TRUE
  )
  expect_match(
    testo_en(indecisa),
    "Don't edit the request: revoke it and file a new request.",
    fixed = TRUE
  )
  # Nobody found: revoked, the row closes again, and there is no old row.
  expect_match(
    testo_it(nessuno), "revocala e compila una richiesta nuova", fixed = TRUE
  )
  expect_no_match(testo_it(nessuno), "vecchio login", fixed = TRUE)
})


test_that("round line: a username given again asks for a revocation", {
  # eval
  x <- riga_altra("riassegnato")
  chiuso <- riga_altra("riassegnato_chiuso")

  # test
  expect_identical(x$group, "intervento")
  expect_match(
    x$it[[1L]],
    paste0(
      "ferma, perch\u00e9 il nome utente a cui il canale aveva dato ",
      "l'accesso ora \u00e8 di un altro account su Entra."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(x), "Non modificare la richiesta: revocala", fixed = TRUE
  )
  expect_match(
    testo_it(x),
    "Se alla persona l'accesso serve ancora, compila poi una richiesta nuova.",
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "Don't edit the request: revoke it", fixed = TRUE
  )
  expect_no_match(testo_it(x), "pu\u00f2 non togliere", fixed = TRUE)
  expect_match(
    testo_it(chiuso), "la revoca pu\u00f2 non togliere l'accesso",
    fixed = TRUE
  )
  expect_match(
    testo_en(chiuso), "the revocation may not remove the access",
    fixed = TRUE
  )
})


test_that("round line: an account renamed on Entra names the new name", {
  # eval
  x <- riga_altra("rinominato")
  chiuso <- riga_altra("rinominato_chiuso")
  senza <- mail_round_line(riga_trasporto("TRASPORTO_ACCOUNT_RINOMINATO"))

  # test
  expect_identical(x$group, "intervento")
  expect_match(
    x$it[[1L]],
    paste0(
      "ora ha un altro nome utente su Entra, sara.nuova@ubep.example. ",
      "Sull'istanza non \u00e8 cambiato niente."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(x),
    paste0(
      "Se il nome nuovo resta, revocala, che toglie l'accesso al nome di ",
      "prima, e compila una richiesta nuova, che trova il nome nuovo."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x), "another username on Entra, sara.nuova@ubep.example.",
    fixed = TRUE
  )
  expect_match(
    testo_it(chiuso), "il vecchio login e la richiesta vecchia li toglie IT",
    fixed = TRUE
  )
  expect_match(
    senza$it[[1L]], "ora ha un altro nome utente su Entra. Sull'istanza",
    fixed = TRUE
  )
})


test_that("round line: an account other than the one granted on a closed row is IT's, in progress", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("diverso")

  # test
  # Today's text asks the referent only to leave the row alone: IT checks
  # the account, takes the old login off and deletes the row.
  expect_identical(x$group, "in_corso")
  expect_length(x$it, 1L)
  expect_match(x$it[[1L]], "di solito un omonimo", fixed = TRUE)
  expect_match(
    x$it[[1L]],
    paste0(
      "IT verifica l'account, toglie a mano il vecchio login dal progetto ",
      "e cancella la richiesta, e fino ad allora la richiesta resta ferma"
    ),
    fixed = TRUE
  )
  expect_match(
    x$en[[1L]], "IT is checking the account", fixed = TRUE
  )
  # The one prohibition of today's text stays, in the same sentence: changing
  # the contact again could revoke a namesake's own access.
  expect_match(
    x$it[[1L]],
    paste0(
      "e fino ad allora la richiesta resta ferma: non cambiare di nuovo il ",
      "campo Contact e-mail, perch\u00e9 la revoca potrebbe togliere ",
      "l'accesso a un omonimo."
    ),
    fixed = TRUE
  )
  expect_match(
    x$en[[1L]],
    paste0(
      "and the request stays stopped until then: don't change the Contact ",
      "e-mail field again, since the revocation could take the access away ",
      "from a namesake."
    ),
    fixed = TRUE
  )
})


test_that("round line: the account-changed lines ask only what today's text asks", { # nolint: line_length_linter.
  for (nome in c(
    "identita", "identita_chiusa", "identita_indecisa",
    "identita_indecisa_nessuno", "riassegnato", "riassegnato_chiuso",
    "rinominato", "rinominato_chiuso", "diverso"
  )) {
    # eval
    x <- riga_altra(nome)

    # test
    # Today's text never asks the referent to write to IT for these codes.
    expect_no_match(testo_it(x), "rispondi a questa mail", label = nome)
    expect_no_match(testo_en(x), "reply to this e-mail", label = nome)
    # An entry in progress has no line of what to do.
    if (identical(x$group, "in_corso")) {
      expect_length(x$it, 1L)
    } else {
      expect_match(x$it[[2L]], "^  Non modificare la richiesta", label = nome)
    }
  }
  gruppi <- vapply(
    c("identita", "diverso", "identita_chiusa", "identita_indecisa",
      "riassegnato", "rinominato"),
    function(nome) riga_altra(nome)$group, character(1L)
  )
  expect_identical(
    unname(gruppi),
    c("in_corso", "in_corso", rep("intervento", 4L))
  )
})


test_that("round line: a round stopped on the day turning says the channel did nothing", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("giorno")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "la data di Roma \u00e8 cambiata mentre il giro girava: il canale non ",
      "ha fatto niente, e il giro dopo giudica la richiesta sul suo giorno."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "the date in Rome changed while the round was running: the channel ",
      "did nothing, and the next round judges the request on its own day."
    )
  )
})


test_that("round line: a data code travelling with a transport one asks the correction", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("trasporto_con_dato")

  # test
  expect_identical(x$group, "intervento")
  expect_match(testo_it(x), "Role name", fixed = TRUE)
  expect_no_match(testo_it(x), "problema tecnico", fixed = TRUE)
})


test_that("round line: a simulated row is in progress", {
  # eval
  x <- riga_altra("simulata")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
      "giro di prova: il canale non ha scritto niente, e la richiesta si ",
      "esegue in un giro vero."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 43, Data entry: ",
      "trial round: the channel wrote nothing, and the request is carried ",
      "out in a real round."
    )
  )
})


test_that("round line: only an outcome the package never writes takes the last-resort line", { # nolint: line_length_linter.
  ultima <- "il canale non sa dire com'\u00e8 andata"
  for (nome in setdiff(names(casi_altri), "sconosciuto")) {
    expect_no_match(
      testo_it(riga_altra(nome)), ultima, fixed = TRUE, label = nome
    )
  }
  for (nome in names(casi_giro)) {
    expect_no_match(
      testo_it(riga_del_caso(nome)), ultima, fixed = TRUE, label = nome
    )
  }
  for (esito in outcome_vocabulary()) {
    expect_no_match(
      testo_it(mail_round_line(riga_giro(outcome = esito))), ultima,
      fixed = TRUE, label = esito
    )
  }
})


# Ported from the tests of `mail_outcome_message()`, on the cases the tests
# above do not pin yet.
test_that("round line: the seal of the register marks a collision as carried out, unless the round says otherwise", { # nolint: line_length_linter.
  # eval
  collisione <- casi_giro[["collisione"]][["row"]]
  riga <- function(...) {
    mail_round_line(utils::modifyList(collisione, list(...)))
  }
  dal_campo <- riga(applied_seal = "a1b2c3d4e5f6")
  dal_campo_altrui <- riga(applied_seal = "a1b2c3d4e5f6", seal_carried = "")
  ricordata <- riga(known_to_redcap = TRUE, seal_carried = "a1b2c3d4e5f6")

  # test
  # The seal the round believes comes as `seal_carried`; the field of the
  # register stands only when the round did not say.
  expect_match(
    testo_it(dal_campo), "la richiesta \u00e8 gi\u00e0 stata eseguita",
    fixed = TRUE
  )
  expect_no_match(testo_it(dal_campo), "Another person", fixed = TRUE)
  expect_match(testo_it(dal_campo_altrui), "Another person", fixed = TRUE)
  expect_match(
    testo_it(dal_campo_altrui), "      marco.rossi.2@ubep.example",
    fixed = TRUE
  )
  # A name REDCap remembers, on a row carried out, is still a row for IT.
  expect_match(
    testo_it(ricordata), "la richiesta \u00e8 gi\u00e0 stata eseguita",
    fixed = TRUE
  )
  expect_no_match(testo_it(ricordata), "REDCap lo ricorda", fixed = TRUE)
  expect_no_match(testo_it(ricordata), "ncolla", fixed = TRUE)
})


test_that("round line: a collision code with no proposal falls back on the row's username", { # nolint: line_length_linter.
  # eval
  collisione <- casi_giro[["collisione"]][["row"]]
  collisione[["composed"]] <- NULL
  collisione[["outcome_detail"]] <- "DATO_IDENTITA_IN_COLLISIONE"
  x <- mail_round_line(collisione)
  su_entra <- mail_round_line(utils::modifyList(
    casi_giro[["collisione"]][["row"]], list(known_to_redcap = FALSE)
  ))

  # test
  expect_match(
    x$it[[1L]], "il nome utente composto da nome e cognome \u00e8 gi\u00e0",
    fixed = TRUE
  )
  expect_identical(x$it[[4L]], "      marco.rossi.2@ubep.example")
  expect_identical(su_entra$it, riga_del_caso("collisione")$it)
})


test_that("round line: only an existing account on a row never worked says no key comes", { # nolint: line_length_linter.
  for (identita in c(
    "created", "collision", "ambiguous", "disabled", "absent", "", NA
  )) {
    # eval
    x <- mail_round_line(riga_giro(identity = identita, outcome_before = ""))

    # test
    # `created` is "absent at the previous run, found now": the line does not
    # say the channel made it, nor that a key left.
    expect_identical(
      x$it,
      paste0(
        "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
        "accesso concesso."
      ),
      label = identita
    )
  }
  codici <- c(
    "TRASPORTO_IDENTITA_CAMBIATA", "TRASPORTO_NOME_RIASSEGNATO",
    "TRASPORTO_ACCOUNT_RINOMINATO", "TRASPORTO_ACCOUNT_DIVERSO"
  )
  for (codice in codici) {
    # eval
    x <- mail_round_line(riga_trasporto(
      codice, identity = "existing", outcome_before = ""
    ))

    # test
    # The account under the name changed: none of this clears by itself,
    # and the line says nothing about whose account it is.
    expect_no_match(testo_it(x), "c'era gi\u00e0", fixed = TRUE, label = codice)
    expect_no_match(testo_it(x), "riprova", fixed = TRUE, label = codice)
    expect_no_match(testo_en(x), "tries again", fixed = TRUE, label = codice)
    expect_no_match(testo_it(x), "da sol", fixed = TRUE, label = codice)
  }
})


test_that("round line: only a held row talks of seals", {
  for (nome in setdiff(names(casi_altri), "trattenuta_riaperta")) {
    # eval
    caso <- casi_altri[[nome]][["row"]]
    caso[["seal_now"]] <- "a1b2c3d4e5f6"
    x <- mail_round_line(caso)

    # test
    expect_no_match(testo_it(x), "sigillo", fixed = TRUE, label = nome)
    expect_no_match(testo_en(x), "seal", fixed = TRUE, label = nome)
    expect_no_match(testo_it(x), "a1b2c3d4e5f6", fixed = TRUE, label = nome)
  }
})


test_that("round line: no line carries a sign-in key", {
  for (esito in outcome_vocabulary()) {
    # eval
    x <- mail_round_line(riga_di_prova(outcome = esito))

    # test
    expect_no_match(
      paste(c(x$it, x$en), collapse = "\n"), finti[["parola"]],
      fixed = TRUE, label = esito
    )
  }
})


# Every case, the fallbacks of task 2 included, with their arguments.
righe_tutte <- function() {
  c(
    lapply(names(casi_giro), riga_del_caso),
    lapply(names(casi_altri), riga_altra),
    list(
      mail_round_line(riga_giro(
        outcome = "held", edited_by = "", seal_now = ""
      )),
      mail_round_line(riga_giro(expiration = ""), url = NULL, relay = TRUE),
      mail_round_line(utils::modifyList(
        casi_giro[["collisione"]][["row"]], list(composed = "")
      )),
      mail_round_line(riga_dato("DATO_COPPIA_CAMBIATA"))
    )
  )
}


test_that("round line: no code, no raw outcome word, no field=value", {
  righe <- righe_tutte()
  expect_gte(length(righe), length(casi_giro) + length(casi_altri) + 4L)
  for (i in seq_along(righe)) {
    # eval
    x <- righe[[i]]
    testo <- c(x$it, x$en)

    # test
    expect_false(
      any(grepl("(DATO|TRASPORTO|POSTA|SIGILLO|INTERNO)_", testo)), label = i
    )
    expect_false(any(grepl("\\bINTERNO\\b", testo)), label = i)
    expect_false(
      any(grepl(
        "\\((pending|applied|data_error|transport_error|held|simulated)\\)",
        testo
      )),
      label = i
    )
    expect_false(any(grepl("[a-z_]+=", testo)), label = i)
    expect_true(x$group %in% c("intervento", "in_corso", "fatto"), label = i)
  }
})


test_that("round line: the two languages have the same shape in every case", {
  for (x in righe_tutte()) {
    valore_it <- grepl("^      ", x$it)
    valore_en <- grepl("^      ", x$en)
    expect_identical(length(x$it), length(x$en))
    expect_identical(valore_it, valore_en)
    expect_identical(x$it[valore_it], x$en[valore_en])
  }
})


test_that("round line: no text says the person's gender", {
  for (x in righe_tutte()) {
    expect_false(any(grepl(
      "\\b(lui|lei|his|her|him|she|he)\\b", c(x$it, x$en)
    )))
  }
})


# The mail of a round: the entries of an owner assembled in the drafts' form.
# The lines come from `mail_round_line()` on the drafts' rows, never typed by
# hand, so the mail is compared with the draft text as it stands.
linee_giro <- function(...) {
  lapply(c(...), riga_del_caso)
}

# One line per group, on the row of draft 1, as many times as asked.
linee_gruppo <- function(gruppo, n) {
  riga <- switch(gruppo,
    intervento = riga_giro(
      outcome = "transport_error",
      outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO"
    ),
    in_corso = riga_giro(
      outcome = "transport_error",
      outcome_detail = "TRASPORTO_NON_RAGGIUNGIBILE"
    ),
    fatto = riga_giro()
  )
  rep(list(mail_round_line(riga)), n)
}

# The TL;DR lines of a body: those between the heading and the rule.
righe_tldr <- function(body) {
  righe <- strsplit(body, "\n", fixed = TRUE)[[1L]]
  righe[seq.int(5L, which(righe == "------------") - 2L)]
}

mail_testo <- function(...) paste(c(...), collapse = "\n")

test_that("round message: one request done is the first draft", {
  # eval
  x <- mail_round_message(
    list(riga_del_caso("concesso_esistente")), at = "2026-12-19 08:00"
  )

  # test
  expect_identical(
    x$subject, "[REDCap] Fatto: 1 richiesta // Done: 1 request"
  )
  expect_identical(
    x$body,
    mail_testo(
      "Ciao // Hi (English below)",
      "",
      "-- TL;DR --",
      "",
      paste0(
        "- Giro del 2026-12-19 alle 09:00 (ora italiana): 1 richiesta, ",
        "fatta. Non serve fare niente. // Round of 2026-12-19 at 09:00 ",
        "(Italian time): 1 request, done. Nothing to do."
      ),
      "",
      "------------",
      "",
      "FATTO (1)",
      "",
      paste0(
        "- Richiesta 16: Sara Bianchi, edc11 progetto 43, Data entry: ",
        "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "DONE (1)",
      "",
      paste0(
        "- Request 16: Sara Bianchi, edc11 project 43, Data entry: access ",
        "granted. The account already existed, so no key."
      ),
      "",
      "",
      "=== ENGLISH END ===",
      "",
      "",
      paste0(
        "Per domande rispondi a questa mail: arriva a IT. // For questions, ",
        "reply to this e-mail: it reaches IT."
      ),
      "",
      "Ciao, cheers,",
      paste0(
        "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic ",
        "message"
      )
    )
  )
})


test_that("round message: the edge cases are the fourth draft", {
  # eval: the five rows in scattered order
  x <- mail_round_message(
    linee_giro(
      "tolto", "relay", "trasporto", "disattivato", "trattenuta"
    )[c(5L, 1L, 4L, 3L, 2L)],
    at = "2026-12-19 12:00"
  )

  # test
  expect_identical(
    x$subject,
    paste0(
      "[REDCap] Serve un tuo intervento: 3 richieste su 5 // Action ",
      "needed: 3 requests of 5"
    )
  )
  expect_identical(
    x$body,
    mail_testo(
      "Ciao // Hi (English below)",
      "",
      "-- TL;DR --",
      "",
      paste0(
        "- Giro del 2026-12-19 alle 13:00 (ora italiana): 5 richieste, 3 ",
        "chiedono un tuo intervento. // Round of 2026-12-19 at 13:00 ",
        "(Italian time): 5 requests, 3 need your action."
      ),
      "",
      "------------",
      "",
      "SERVE UN TUO INTERVENTO (3)",
      "",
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
      ),
      "",
      # The draft says "perch\u00e9 non \u00e8 mai entrata"; the line of the
      # row says "la persona" (no gender), so the mail does.
      paste0(
        "- Richiesta 241: Elena Conti, edc11 progetto 57, Data entry: ",
        "ferma, perch\u00e9 il suo account \u00e8 disattivato (di solito ",
        "perch\u00e9 la persona non \u00e8 mai entrata)."
      ),
      paste0(
        "  Se l'accesso serve ancora, rispondi a questa mail indicando la ",
        "richiesta 241: IT riattiva l'account e ti manda una chiave nuova."
      ),
      "",
      paste0(
        "- Richiesta 230: Franco Moretti, edc11 progetto 57, Data manager: ",
        "accesso concesso, ma il suo account non ha una casella di posta, e ",
        "la mail di accesso non pu\u00f2 partire."
      ),
      paste0(
        "  Avvisa tu la persona: REDCap si apre da ",
        "https://edc11.ubep.example/, ultimo giorno di accesso 2027-06-30."
      ),
      "",
      "IN CORSO (1)",
      "Non serve fare niente: il canale va avanti da solo.",
      "",
      paste0(
        "- Richiesta 225: Davide Ricci, edc11 progetto 43, Data entry: ",
        "problema tecnico, il canale riprova da solo al prossimo giro. Se ",
        "fra un giorno \u00e8 ancora ferma, scrivi a IT."
      ),
      "",
      "FATTO (1)",
      "",
      paste0(
        "- Richiesta 198: Roberto Gallo, edc11 progetto 43, Data entry: ",
        "accesso tolto."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "ACTION NEEDED (3)",
      "",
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
      ),
      "",
      paste0(
        "- Request 241: Elena Conti, edc11 project 57, Data entry: stopped, ",
        "because the account is deactivated (usually because the person ",
        "never signed in)."
      ),
      paste0(
        "  If the access is still needed, reply to this e-mail and mention ",
        "request 241: IT reactivates the account and sends you a new key."
      ),
      "",
      paste0(
        "- Request 230: Franco Moretti, edc11 project 57, Data manager: ",
        "access granted, but the account has no mailbox, so the access ",
        "e-mail can't be sent."
      ),
      paste0(
        "  Please tell the person yourself: REDCap opens at ",
        "https://edc11.ubep.example/, last day of access 2027-06-30."
      ),
      "",
      "IN PROGRESS (1)",
      "Nothing to do: the channel carries on by itself.",
      "",
      paste0(
        "- Request 225: Davide Ricci, edc11 project 43, Data entry: ",
        "technical problem, the channel tries again by itself in the next ",
        "round. If it's still stopped in a day, write to IT."
      ),
      "",
      "DONE (1)",
      "",
      paste0(
        "- Request 198: Roberto Gallo, edc11 project 43, Data entry: ",
        "access removed."
      ),
      "",
      "",
      "=== ENGLISH END ===",
      "",
      "",
      paste0(
        "Per domande rispondi a questa mail: arriva a IT. // For questions, ",
        "reply to this e-mail: it reaches IT."
      ),
      "",
      "Ciao, cheers,",
      paste0(
        "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic ",
        "message"
      )
    )
  )
})


test_that("round message: no owner is the fifth draft", {
  # eval
  seconda <- mail_round_line(riga_giro(
    record_id = "306", first_name = "Matteo", last_name = "Greco",
    project_id = "61", owner = "", outcome = "transport_error",
    outcome_detail = "TRASPORTO_AUTORE_NON_LEGGIBILE", outcome_before = ""
  ))
  x <- mail_round_message(
    list(seconda, riga_del_caso("senza_autore")),
    at = "2026-12-19 12:00", owner = FALSE
  )

  # test
  expect_identical(
    x$subject,
    paste0(
      "[REDCap] Senza proprietario, in corso: 2 richieste // No owner, ",
      "in progress: 2 requests"
    )
  )
  expect_identical(
    x$body,
    mail_testo(
      "Ciao // Hi (English below)",
      "",
      "-- TL;DR --",
      "",
      paste0(
        "- Il canale non ha stabilito il proprietario di queste ",
        "richieste: questa mail va solo a IT. // The channel couldn't ",
        "establish who owns these requests: this e-mail goes to IT only."
      ),
      paste0(
        "- Giro del 2026-12-19 alle 13:00 (ora italiana): 2 richieste, in ",
        "corso. // Round of 2026-12-19 at 13:00 (Italian time): 2 requests, ",
        "in progress."
      ),
      "",
      "------------",
      "",
      "IN CORSO (2)",
      "Non serve fare niente: il canale va avanti da solo.",
      "",
      paste0(
        "- Richiesta 305: Lucia Ferraro, edc11 progetto 61, Data entry: il ",
        "registro degli eventi non dice chi \u00e8 il proprietario. Il ",
        "canale non ha fatto niente e riprova al prossimo giro."
      ),
      paste0(
        "- Richiesta 306: Matteo Greco, edc11 progetto 61, Data entry: il ",
        "registro degli eventi non dice chi \u00e8 il proprietario. Il ",
        "canale non ha fatto niente e riprova al prossimo giro."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "IN PROGRESS (2)",
      "Nothing to do: the channel carries on by itself.",
      "",
      paste0(
        "- Request 305: Lucia Ferraro, edc11 project 61, Data entry: the ",
        "event log doesn't say who owns the request. The channel did ",
        "nothing and tries again in the next round."
      ),
      paste0(
        "- Request 306: Matteo Greco, edc11 project 61, Data entry: the ",
        "event log doesn't say who owns the request. The channel did ",
        "nothing and tries again in the next round."
      ),
      "",
      "",
      "=== ENGLISH END ===",
      "",
      "",
      "Ciao, cheers,",
      paste0(
        "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic ",
        "message"
      )
    )
  )
})


test_that("round message: subject and TL;DR forms", {
  at <- "2026-12-19 12:00"
  giro <- "Giro del 2026-12-19 alle 13:00 (ora italiana): "
  round <- "Round of 2026-12-19 at 13:00 (Italian time): "
  forma <- function(a, p, d, ...) {
    x <- mail_round_message(
      c(
        linee_gruppo("intervento", a), linee_gruppo("in_corso", p),
        linee_gruppo("fatto", d)
      ),
      at = at, ...
    )
    list(subject = x$subject, tldr = righe_tldr(x$body))
  }

  # action needed, plural and singular
  x <- forma(2L, 1L, 1L)
  expect_identical(
    x$subject,
    "[REDCap] Serve un tuo intervento: 2 richieste su 4 // Action needed: 2 requests of 4" # nolint: line_length_linter.
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "4 richieste, 2 chiedono un tuo intervento. // ", round,
      "4 requests, 2 need your action."
    )
  )
  x <- forma(1L, 0L, 2L)
  expect_identical(
    x$subject,
    "[REDCap] Serve un tuo intervento: 1 richiesta su 3 // Action needed: 1 request of 3" # nolint: line_length_linter.
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "3 richieste, 1 chiede un tuo intervento. // ", round,
      "3 requests, 1 needs your action."
    )
  )
  x <- forma(1L, 0L, 0L)
  expect_identical(
    x$subject,
    "[REDCap] Serve un tuo intervento: 1 richiesta su 1 // Action needed: 1 request of 1" # nolint: line_length_linter.
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "1 richiesta, 1 chiede un tuo intervento. // ", round,
      "1 request, 1 needs your action."
    )
  )

  # all in progress
  x <- forma(0L, 2L, 0L)
  expect_identical(
    x$subject, "[REDCap] In corso: 2 richieste // In progress: 2 requests"
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "2 richieste, in corso. // ", round,
      "2 requests, in progress."
    )
  )
  x <- forma(0L, 1L, 0L)
  expect_identical(
    x$subject, "[REDCap] In corso: 1 richiesta // In progress: 1 request"
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "1 richiesta, in corso. // ", round,
      "1 request, in progress."
    )
  )

  # in progress and done, nothing to do
  x <- forma(0L, 2L, 3L)
  expect_identical(
    x$subject, "[REDCap] In corso: 5 richieste // In progress: 5 requests"
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "5 richieste, 2 in corso e 3 fatte. Non serve fare ",
      "niente. // ", round, "5 requests, 2 in progress and 3 done. Nothing ",
      "to do."
    )
  )
  x <- forma(0L, 1L, 1L)
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "2 richieste, 1 in corso e 1 fatta. Non serve fare ",
      "niente. // ", round, "2 requests, 1 in progress and 1 done. Nothing ",
      "to do."
    )
  )

  # all done
  x <- forma(0L, 0L, 3L)
  expect_identical(
    x$subject, "[REDCap] Fatto: 3 richieste // Done: 3 requests"
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "3 richieste, tutte fatte. Non serve fare niente. // ",
      round, "3 requests, all done. Nothing to do."
    )
  )
  x <- forma(0L, 0L, 1L)
  expect_identical(
    x$subject, "[REDCap] Fatto: 1 richiesta // Done: 1 request"
  )
  expect_identical(
    x$tldr,
    paste0(
      "- ", giro, "1 richiesta, fatta. Non serve fare niente. // ", round,
      "1 request, done. Nothing to do."
    )
  )

  # the keys line: none with 0, singular with 1, plural with 89
  expect_length(forma(0L, 0L, 1L, keys = 0L)$tldr, 1L)
  expect_identical(
    forma(0L, 0L, 1L, keys = 1L)$tldr[[2L]],
    paste0(
      "- 1 account creato: l'accesso arriva al prossimo giro, la chiave in ",
      "una mail a parte. // 1 account created: access follows in the next ",
      "round, the key in a separate e-mail."
    )
  )
  expect_identical(
    forma(0L, 0L, 1L, keys = 89L)$tldr[[2L]],
    paste0(
      "- 89 account creati: l'accesso arriva al prossimo giro, le chiavi ",
      "in una mail a parte. // 89 accounts created: access follows in the ",
      "next round, the keys in a separate e-mail."
    )
  )
})


test_that("round message: the forms of the mail to IT with no owner", {
  at <- "2026-12-19 12:00"
  uno <- mail_round_message(
    linee_gruppo("intervento", 1L), at = at, owner = FALSE, keys = 5L
  )
  tre <- mail_round_message(
    c(linee_gruppo("fatto", 2L), linee_gruppo("in_corso", 1L)),
    at = at, owner = FALSE
  )
  tutte <- mail_round_message(
    linee_gruppo("fatto", 2L), at = at, owner = FALSE
  )

  # test
  expect_identical(
    uno$subject,
    paste0(
      "[REDCap] Senza proprietario, serve un tuo intervento: 1 richiesta su ",
      "1 // No owner, action needed: 1 request of 1"
    )
  )
  expect_identical(
    tre$subject,
    paste0(
      "[REDCap] Senza proprietario, in corso: 3 richieste // No owner, in ",
      "progress: 3 requests"
    )
  )
  expect_identical(
    tutte$subject,
    paste0(
      "[REDCap] Senza proprietario, fatto: 2 richieste // No owner, done: 2 ",
      "requests"
    )
  )
  # singular first line, no keys line, no line for questions
  expect_identical(
    righe_tldr(uno$body)[[1L]],
    paste0(
      "- Il canale non ha stabilito il proprietario di questa richiesta: ",
      "questa mail va solo a IT. // The channel couldn't establish who ",
      "owns this request: this e-mail goes to IT only."
    )
  )
  expect_length(righe_tldr(uno$body), 2L)
  expect_false(grepl("Per domande", uno$body, fixed = TRUE))
})


test_that("round message: project 57 sorts before 812", {
  # eval: same server, so the project, as a number, decides; then the last
  # name and the first name, whatever the case
  riga <- function(id, project, last, first) {
    mail_round_line(riga_giro(
      record_id = id, project_id = project, last_name = last,
      first_name = first
    ))
  }
  x <- mail_round_message(
    list(
      riga("1", "812", "Bianchi", "Sara"),
      riga("2", "57", "rossi", "Anna"),
      riga("3", "57", "Rossi", "Aldo"),
      riga("4", "57", "Bianchi", "Zeno")
    ),
    at = "2026-12-19 12:00"
  )

  # test
  ids <- regmatches(x$body, gregexpr("(?<=- Richiesta )[0-9]+", x$body,
    perl = TRUE
  ))[[1L]]
  expect_identical(ids, c("4", "3", "2", "1"))
})


test_that("round message: the server comes before the project", {
  # eval
  riga <- function(id, server) {
    mail_round_line(riga_giro(record_id = id, server = server))
  }
  x <- mail_round_message(
    list(riga("1", "mst01"), riga("2", "edc11"), riga("3", "EDC02")),
    at = "2026-12-19 12:00"
  )

  # test
  ids <- regmatches(x$body, gregexpr("(?<=- Richiesta )[0-9]+", x$body,
    perl = TRUE
  ))[[1L]]
  expect_identical(ids, c("3", "2", "1"))
})


test_that("round message: no time, no round clause", {
  # eval
  senza <- mail_round_message(linee_gruppo("fatto", 2L))
  nota <- mail_round_message(linee_gruppo("fatto", 2L), at = "not a time")
  con_chiavi <- mail_round_message(linee_gruppo("fatto", 2L), keys = 2L)

  # test
  expect_identical(
    righe_tldr(senza$body),
    paste0(
      "- 2 richieste, tutte fatte. Non serve fare niente. // 2 requests, ",
      "all done. Nothing to do."
    )
  )
  expect_identical(righe_tldr(nota$body), righe_tldr(senza$body))
  expect_length(righe_tldr(con_chiavi$body), 2L)
  expect_false(grepl("Giro del|Round of|NA", senza$body))
})
