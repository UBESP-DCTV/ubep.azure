# The rows of the drafts (bozze.md of the 0.32.0 thread): names and values
# are the invented ones of the drafts, so each line can be compared with the
# draft text as it stands.
# nolint start: object_usage_linter. The helper lives in helper-finti.R.
riga_giro <- function(...) {
  utils::modifyList(
    riga_di_prova(
      record_id = "16", first_name = "Sara", last_name = "Bianchi",
      server = "edc11", project_id = "9043", role_name = "Data entry",
      identity = "existing", request_status = "active",
      outcome = "applied", outcome_detail = "", applied_as = "",
      outcome_before = "applied", identity_before = ""
    ),
    list(...)
  )
}
# nolint end


# The cases of the table of task 2, as rows and arguments.
casi_giro <- list(
  concesso = list(row = riga_giro(
    record_id = "1012", first_name = "Alessandro", last_name = "Bassi",
    server = "mst01", project_id = "9812", role_name = "Studente",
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
      server = "mst01", project_id = "9812", role_name = "Studente",
      outcome = "pending", identity = "created", outcome_before = ""
    ),
    born_with = "1012"
  ),
  nato_altrove = list(
    row = riga_giro(
      record_id = "1013", first_name = "Alessandro", last_name = "Bassi",
      server = "mst01", project_id = "9813", role_name = "Studente",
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
    project_id = "9061", owner = "", outcome = "transport_error",
    outcome_detail = "TRASPORTO_AUTORE_NON_LEGGIBILE", outcome_before = ""
  )),
  disattivato = list(row = riga_giro(
    record_id = "241", first_name = "Elena", last_name = "Conti",
    project_id = "9057", outcome = "transport_error",
    outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO"
  )),
  relay = list(
    row = riga_giro(
      record_id = "230", first_name = "Franco", last_name = "Moretti",
      project_id = "9057", role_name = "Data manager",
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
    server = "mst01", project_id = "9812", role_name = "Studente",
    outcome = "data_error", identity = "collision",
    username = "marco.rossi.2@ubep.example",
    composed = "marco.rossi@ubep.example",
    outcome_detail =
      "DATO_IDENTITA_IN_COLLISIONE:marco.rossi.2@ubep.example",
    outcome_before = ""
  )),
  collisione_ricordata = list(row = riga_giro(
    record_id = "1088", first_name = "Marco", last_name = "Rossi",
    server = "mst01", project_id = "9812", role_name = "Studente",
    outcome = "data_error", identity = "collision",
    username = "marco.rossi.2@ubep.example",
    composed = "marco.rossi@ubep.example", known_to_redcap = TRUE,
    outcome_detail =
      "DATO_IDENTITA_IN_COLLISIONE:marco.rossi.2@ubep.example",
    outcome_before = ""
  )),
  gruppo = list(row = riga_giro(
    record_id = "1047", first_name = "Giulia", last_name = "Ferri",
    server = "mst01", project_id = "9812", role_name = "Studente",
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
      "- Richiesta 1012: Alessandro Bassi, mst01 progetto 9812, Studente: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1012: Alessandro Bassi, mst01 project 9812, Studente: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
    "- Richiesta 16: edc11 progetto 9043, Data entry: accesso concesso."
  )
  expect_identical(
    x$en, "- Request 16: edc11 project 9043, Data entry: access granted."
  )
})


test_that("round line: an empty server leaves no double space in the header", { # nolint: line_length_linter.
  # eval
  x <- mail_round_line(riga_giro(server = ""))

  # test
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, progetto 9043, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    "- Request 16: Sara Bianchi, project 9043, Data entry: access granted."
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


test_that("round line: an account the register already had as created says nothing about it", { # nolint: line_length_linter.
  # eval
  # The channel made the account in an earlier round, and the round mail of
  # that round failed: the register kept no outcome, but its identity says
  # `created`, so the key went out and the sentence would be false.
  x <- mail_round_line(
    riga_giro(outcome_before = "", identity_before = "created")
  )

  # test
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
      "access granted."
    )
  )
})


test_that("round line: a row with no earlier identity field says nothing about it", { # nolint: line_length_linter.
  # eval
  riga <- riga_giro(outcome_before = "")
  riga[["identity_before"]] <- NULL
  x <- mail_round_line(riga)

  # test
  expect_false("identity_before" %in% names(riga))
  expect_no_match(x$it, "c'era gi\u00e0", fixed = TRUE)
  expect_no_match(x$en, "already existed", fixed = TRUE)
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
      "- Richiesta 198: Roberto Gallo, edc11 progetto 9043, Data entry: ",
      "accesso tolto."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 198: Roberto Gallo, edc11 project 9043, Data entry: ",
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
      "- Richiesta 1012: Alessandro Bassi, mst01 progetto 9812, Studente: ",
      "account creato, l'accesso arriva al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1012: Alessandro Bassi, mst01 project 9812, Studente: ",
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
      "- Richiesta 1013: Alessandro Bassi, mst01 progetto 9813, Studente: ",
      "account creato con la richiesta 1012; la chiave va al proprietario ",
      "di quella richiesta, l'accesso arriva al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 1013: Alessandro Bassi, mst01 project 9813, Studente: ",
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
      "- Richiesta 225: Davide Ricci, edc11 progetto 9043, Data entry: ",
      "problema tecnico, il canale riprova da solo al prossimo giro. Se fra ",
      "un giorno \u00e8 ancora ferma, scrivi a IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 225: Davide Ricci, edc11 project 9043, Data entry: ",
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
      "- Richiesta 305: Lucia Ferraro, edc11 progetto 9061, Data entry: ",
      "il registro degli eventi non dice chi \u00e8 il proprietario. Il ",
      "canale non ha fatto niente e riprova al prossimo giro."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 305: Lucia Ferraro, edc11 project 9061, Data entry: ",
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
        "- Richiesta 241: Elena Conti, edc11 progetto 9057, Data entry: ",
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
        "- Request 241: Elena Conti, edc11 project 9057, Data entry: ",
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
        "- Richiesta 230: Franco Moretti, edc11 progetto 9057, Data manager: ",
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
        "- Request 230: Franco Moretti, edc11 project 9057, Data manager: ",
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


test_that("round line: a relay always says it, whatever the row reads", {
  # eval
  # The access was granted this round (`mail_round()` passes `relay` only for
  # a row in `granted`) and counted in `accessi_*`: the line has to ask the
  # referent to tell the person even when the read-back already says the
  # last day has passed, and even on a row composed from the register as
  # read, whose outcome may still be an older one.
  scaduta <- riga_giro(
    expiration = "2026-11-01",
    applied_as = "role_name=Data entry; dag_name=; expiration=2026-11-02",
    outcome_at = "2026-11-12 03:00"
  )
  vecchia <- riga_giro(
    expiration = "2027-06-30", outcome = "data_error",
    outcome_detail = "DATO_RUOLO_INESISTENTE"
  )

  # test
  for (riga in list(scaduta, vecchia)) {
    x <- mail_round_line(
      riga, url = "https://edc11.ubep.example/", relay = TRUE
    )
    expect_identical(x$group, "intervento")
    expect_match(
      x$it[[1L]], "accesso concesso, ma il suo account", fixed = TRUE
    )
    expect_match(x$it[[2L]], "^  Avvisa tu la persona: REDCap si apre da ")
    expect_match(x$it[[2L]], "ultimo giorno di accesso ", fixed = TRUE)
    expect_match(x$en[[2L]], "^  Please tell the person yourself: ")
  }
  # Without `relay` the expired row still says what it said.
  expect_match(
    mail_round_line(scaduta)$it[[1L]], "REDCap non la fa entrare",
    fixed = TRUE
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
        "- Richiesta 214: Paola Neri, edc11 progetto 9043, Data entry: ferma, ",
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
        "- Request 214: Paola Neri, edc11 project 9043, Data entry: stopped, ",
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
        "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
        "ferma, perch\u00e9 la richiesta \u00e8 stata modificata (il registro ",
        "degli ",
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
        "- Richiesta 1088: Marco Rossi, mst01 progetto 9812, Studente: ",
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
        "- Request 1088: Marco Rossi, mst01 project 9812, Studente: ",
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
        "- Richiesta 1088: Marco Rossi, mst01 progetto 9812, Studente: ",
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
        "- Request 1088: Marco Rossi, mst01 project 9812, Studente: ",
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
      "- Richiesta 1088: Marco Rossi, mst01 progetto 9812, Studente: ",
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
        "- Richiesta 1047: Giulia Ferri, mst01 progetto 9812, Studente: ",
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
        "- Request 1047: Giulia Ferri, mst01 project 9812, Studente: ",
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


test_that("round line: a group not in the project with no name still reads", {
  # eval
  riga <- casi_giro[["gruppo"]][["row"]]
  x <- lapply(list("", NA_character_, "  "), function(gruppo) {
    riga[["dag_name"]] <- gruppo
    mail_round_line(riga)
  })

  # test
  for (voce in x) {
    expect_identical(
      voce$it[[1L]],
      paste0(
        "- Richiesta 1047: Giulia Ferri, mst01 progetto 9812, Studente: ",
        "ferma, perch\u00e9 il gruppo della richiesta non c'\u00e8 nel ",
        "progetto."
      )
    )
    expect_identical(
      voce$en[[1L]],
      paste0(
        "- Request 1047: Giulia Ferri, mst01 project 9812, Studente: ",
        "stopped, because the request's group is not in the project."
      )
    )
    expect_no_match(paste(voce$it, collapse = "\n"), "\"\"", fixed = TRUE)
  }
})


test_that("round line: a name REDCap remembers with no proposal asks IT, and keeps the warning", { # nolint: line_length_linter.
  # eval
  riga <- casi_giro[["collisione_ricordata"]][["row"]]
  riga[["outcome_detail"]] <- "DATO_IDENTITA_IN_COLLISIONE"
  riga[["username"]] <- ""
  x <- mail_round_line(riga)

  # test
  # No empty value to paste: IT gives the name, and the warning on the old
  # login's projects stays.
  expect_identical(x$group, "intervento")
  expect_identical(
    x$it[-1L],
    paste0(
      "  Rispondi a questa mail indicando la richiesta 1088: IT ti dice il ",
      "nome da incollare nel campo Another person: create this username. ",
      "Se \u00e8 la persona che aveva quel nome, con il nome nuovo non ",
      "ritrova i progetti del vecchio login: chiedili di nuovo per il nome ",
      "nuovo."
    )
  )
  expect_identical(
    x$en[-1L],
    paste0(
      "  Reply to this e-mail and mention request 1088: IT tells you the ",
      "name to paste into the Another person: create this username field. ",
      "If it's the person who had that name, with the new name they won't ",
      "find the old login's projects: ask for them again for the new name."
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "il canale non sa dire com'\u00e8 andata: rispondi a questa mail ",
      "indicando la richiesta 16, e IT controlla."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      server = "mst01", project_id = 9812L,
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "accesso concesso. Da ora la richiesta \u00e8 tua: le modifiche di ",
      "altri referenti aspettano la tua approvazione, oppure quella di IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "in attesa: il canale la riprende al prossimo giro. Se fra un giorno ",
      "\u00e8 ancora in attesa, scrivi a IT."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc12 progetto 9043, Data entry: ferma, ",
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


test_that("round line: a collision among more causes names the username to look up", { # nolint: line_length_linter.
  # eval
  riga <- casi_giro[["collisione"]][["row"]]
  riga[["outcome_detail"]] <- paste0(
    riga[["outcome_detail"]], ",DATO_SCADENZA_NON_VALIDA"
  )
  x <- mail_round_line(riga)
  sola <- riga_del_caso("collisione")

  # test
  # With one cause the pronoun follows the username at once; among more the
  # line names it again.
  expect_match(
    x$it[[2L]],
    paste0(
      "^  Cerca in rubrica il nome utente marco.rossi@ubep.example\\. Se ",
      "\u00e8 un'altra persona, incolla questo nome"
    )
  )
  expect_match(
    x$en[[2L]],
    paste0(
      "^  Look up the username marco.rossi@ubep.example in the directory\\. ",
      "If it's another person, paste this name"
    )
  )
  expect_no_match(testo_it(x), "Cercalo", fixed = TRUE)
  expect_no_match(testo_en(x), "Look it up", fixed = TRUE)
  expect_match(sola$it[[2L]], "^  Cercalo in rubrica\\. ")
  expect_match(sola$en[[2L]], "^  Look it up in the directory\\. ")
})


test_that("round line: a collision with no proposal among more causes names the username too", { # nolint: line_length_linter.
  # eval
  riga <- casi_giro[["collisione"]][["row"]]
  riga[["outcome_detail"]] <- "DATO_IDENTITA_IN_COLLISIONE,DATO_COGNOME_ASSENTE"
  riga[["username"]] <- ""
  x <- mail_round_line(riga)

  # test
  expect_match(
    testo_it(x),
    paste0(
      "  Cerca in rubrica il nome utente marco.rossi@ubep.example. Se \u00e8 ",
      "un'altra persona, rispondi a questa mail indicando la richiesta 1088"
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x),
    paste0(
      "  Look up the username marco.rossi@ubep.example in the directory. If ",
      "it's another person, reply to this e-mail and mention request 1088"
    ),
    fixed = TRUE
  )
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso (rinominato, cancellato, o con un altro ",
      "nome o cognome): IT verifica l'account, e fino ad allora la ",
      "richiesta resta ferma."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
  # The revocation comes only after IT's check: for now nothing changes, and
  # the later instruction names the field and its value.
  expect_match(
    testo_it(chiusa),
    paste0(
      "Per ora non cambiare la richiesta: IT verifica l'account. Se IT ",
      "conclude che l'account non \u00e8 quello di allora, porta Requested ",
      "state a revoked e compila una richiesta nuova; il vecchio login e la ",
      "richiesta vecchia li toglie IT."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(chiusa),
    paste0(
      "For now, don't change the request: IT is checking the account. If IT ",
      "concludes that the account is not the one of then, set Requested ",
      "state to revoked and file a new request; IT removes the old login ",
      "and the old request."
    ),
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
  # To be revoked now: the field and the value, and nothing else changes.
  expect_match(
    testo_it(indecisa),
    paste0(
      "Non cambiare gli altri campi: porta solo Requested state a revoked. ",
      "Poi compila una richiesta nuova."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_it(indecisa), "toglie il vecchio login e cancella la richiesta",
    fixed = TRUE
  )
  expect_match(
    testo_en(indecisa),
    paste0(
      "Don't change the other fields: only set Requested state to revoked. ",
      "Then file a new request."
    ),
    fixed = TRUE
  )
  # Nobody found: revoked, the row closes again, and there is no old row.
  expect_match(
    testo_it(nessuno),
    "Non cambiare gli altri campi: porta solo Requested state a revoked.",
    fixed = TRUE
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
    testo_it(x),
    paste0(
      "Non cambiare gli altri campi: porta solo Requested state a revoked, ",
      "perch\u00e9 con quel nome l'accesso ora \u00e8 di un altro account."
    ),
    fixed = TRUE
  )
  expect_no_match(testo_it(x), "Non modificare la richiesta", fixed = TRUE)
  expect_match(
    testo_it(x),
    "Se alla persona l'accesso serve ancora, compila poi una richiesta nuova.",
    fixed = TRUE
  )
  expect_match(
    testo_en(x),
    paste0(
      "Don't change the other fields: only set Requested state to revoked, ",
      "since with that name the access now belongs to another account."
    ),
    fixed = TRUE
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
      "Per ora non cambiare la richiesta: IT verifica l'account. Se il ",
      "nome nuovo resta, porta Requested state a revoked, che toglie ",
      "l'accesso al nome di prima, e compila una richiesta nuova, che trova ",
      "il nome nuovo."
    ),
    fixed = TRUE
  )
  expect_match(
    testo_en(x),
    paste0(
      "For now, don't change the request: IT is checking the account. If ",
      "the new name stays, set Requested state to revoked, which removes ",
      "the access from the old name, and file a new request, which finds ",
      "the new name."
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
  # Two sentences, at most one colon, and no "di nuovo" without an
  # antecedent (D3): what happened, then what IT does and the prohibition.
  expect_identical(
    x$it[[1L]],
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: la ",
      "richiesta era stata chiusa quando la persona non era pi\u00f9 su ",
      "Entra, e la persona scritta ora corrisponde a un altro account con ",
      "lo stesso nome utente, di solito un omonimo. IT verifica l'account, ",
      "toglie a mano il vecchio login dal progetto e cancella la richiesta; ",
      "nel frattempo la richiesta resta ferma, e il campo Contact e-mail ",
      "non va cambiato, perch\u00e9 la revoca potrebbe togliere l'accesso a ",
      "un omonimo."
    )
  )
  expect_identical(
    x$en[[1L]],
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: the ",
      "request had been closed when the person was no longer on Entra, and ",
      "the person written now matches another account with the same ",
      "username, usually a namesake. IT is checking the account, will take ",
      "the old login off the project by hand and delete the request; ",
      "meanwhile the request stays stopped, and the Contact e-mail field ",
      "must not be changed, since the revocation could take the access ",
      "away from a namesake."
    )
  )
  for (lingua in c("it", "en")) {
    # what follows the header, which has its own colons
    testo <- sub("^.*(Data entry): ", "", x[[lingua]][[1L]])
    expect_lte(nchar(gsub("[^:]", "", testo)), 1L)
    expect_length(strsplit(testo, "\\. (?=[A-Z])", perl = TRUE)[[1L]], 2L)
  }
  expect_no_match(x$it[[1L]], "di nuovo", fixed = TRUE)
  expect_no_match(x$en[[1L]], "again", fixed = TRUE)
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
      expect_match(
        x$it[[2L]],
        "^  (Non cambiare gli altri campi|Per ora non cambiare la richiesta)",
        label = nome
      )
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


test_that("round line: the new request waits for IT to delete the old one", {
  frase_it <- paste0(
    "La richiesta nuova parte quando IT ha cancellato quella vecchia; fino ",
    "ad allora resta ferma, ed \u00e8 normale."
  )
  frase_en <- paste0(
    "The new request starts once IT has deleted the old one; until then it ",
    "stays stopped, and that is expected."
  )
  # The cases whose text of 0.31.1 says the revoked row keeps the pair until
  # IT deletes it: a closed row set back to active with the account found,
  # the same with the account undecided and found, a renamed account on a
  # closed row.
  dovuti <- c("identita_chiusa", "identita_indecisa", "rinominato_chiuso")

  for (nome in names(casi_altri)) {
    # eval
    x <- riga_altra(nome)

    # test
    if (nome %in% dovuti) {
      expect_match(testo_it(x), frase_it, fixed = TRUE, label = nome)
      expect_match(testo_en(x), frase_en, fixed = TRUE, label = nome)
      # after the instruction to file a new request, in the action line
      expect_match(
        x$it[[2L]], paste0("richiesta nuova.*", frase_it), label = nome
      )
      expect_match(
        x$en[[2L]], paste0("new request.*", frase_en), label = nome
      )
    } else {
      expect_no_match(
        testo_it(x), "parte quando IT", fixed = TRUE, label = nome
      )
      expect_no_match(
        testo_en(x), "starts once IT", fixed = TRUE, label = nome
      )
    }
  }
  for (nome in names(casi_giro)) {
    x <- riga_del_caso(nome)
    expect_no_match(testo_it(x), "parte quando IT", fixed = TRUE, label = nome)
  }
  # Revoked with nobody found, the row closes again and holds no pair.
  expect_no_match(
    testo_it(riga_altra("identita_indecisa_nessuno")), "cancellato",
    fixed = TRUE
  )
  # A username given again: the pair holds only if the account was made
  # again by hand, so the line does not say it holds.
  expect_no_match(
    testo_it(riga_altra("riassegnato_chiuso")), "ferma, ed", fixed = TRUE
  )
})


test_that("round line: only the entries whose action is IT's wait on IT", {
  # eval
  attese <- c("identita", "diverso")
  nessuno <- mail_round_line(riga_trasporto(
    "TRASPORTO_IDENTITA_CAMBIATA", username = "", closed_reopened = "yes"
  ))

  # test
  expect_true(riga_altra("identita")$waits_on_it)
  expect_true(riga_altra("diverso")$waits_on_it)
  # in progress with no account found, on a closed row: IT looks for it
  expect_identical(nessuno$group, "in_corso")
  expect_true(nessuno$waits_on_it)
  # the event log that does not name the owner: nobody has to do anything,
  # the next round tries again and today's text sends to IT only a request
  # that lasts more than a day
  expect_identical(riga_del_caso("senza_autore")$group, "in_corso")
  expect_false(riga_del_caso("senza_autore")$waits_on_it)
  for (nome in setdiff(names(casi_altri), attese)) {
    x <- riga_altra(nome)
    expect_type(x$waits_on_it, "logical")
    expect_length(x$waits_on_it, 1L)
    expect_false(x$waits_on_it, label = nome)
  }
  for (nome in names(casi_giro)) {
    expect_false(riga_del_caso(nome)$waits_on_it, label = nome)
  }
  # the other in-progress entries do not wait on IT
  expect_false(riga_altra("giorno")$waits_on_it)
  expect_false(riga_altra("simulata")$waits_on_it)
  expect_false(riga_altra("in_attesa")$waits_on_it)
})



test_that("round line: a round stopped on the day turning says the channel did nothing", { # nolint: line_length_linter.
  # eval
  x <- riga_altra("giorno")

  # test
  expect_identical(x$group, "in_corso")
  expect_identical(
    x$it,
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "la data di Roma \u00e8 cambiata mentre il giro girava: il canale non ",
      "ha fatto niente, e il giro dopo giudica la richiesta sul suo giorno."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
      "giro di prova: il canale non ha scritto niente, e la richiesta si ",
      "esegue in un giro vero."
    )
  )
  expect_identical(
    x$en,
    paste0(
      "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: ",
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
        "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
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


test_that("round line: no line asks to revoke without naming the field", {
  for (x in righe_tutte()) {
    testo <- c(x$it, x$en)

    # test
    expect_false(any(grepl("revocala|revoke it", testo)))
    # "Non modificare la richiesta" and an instruction to revoke do not go
    # together: the referent edits one field.
    if (any(grepl("Non modificare la richiesta", testo, fixed = TRUE))) {
      expect_false(any(grepl("revoked", testo, fixed = TRUE)))
    }
  }
  # The lines that ask for a revocation say which field and which value.
  for (nome in c(
    "identita_chiusa", "identita_indecisa", "identita_indecisa_nessuno",
    "riassegnato", "riassegnato_chiuso", "rinominato", "rinominato_chiuso"
  )) {
    x <- riga_altra(nome)
    expect_match(
      testo_it(x), "Requested state a revoked", fixed = TRUE, label = nome
    )
    expect_match(
      testo_en(x), "Requested state to revoked", fixed = TRUE, label = nome
    )
  }
  # Now or after IT's check, and the opening says which.
  for (nome in c("identita_indecisa", "identita_indecisa_nessuno",
                 "riassegnato", "riassegnato_chiuso")) {
    expect_match(
      riga_altra(nome)$it[[2L]],
      "^  Non cambiare gli altri campi: porta solo Requested state a revoked",
      label = nome
    )
    expect_match(
      riga_altra(nome)$en[[2L]],
      "^  Don't change the other fields: only set Requested state to revoked",
      label = nome
    )
  }
  for (nome in c("identita_chiusa", "rinominato", "rinominato_chiuso")) {
    expect_match(
      riga_altra(nome)$it[[2L]],
      "^  Per ora non cambiare la richiesta: IT verifica l'account\\. Se ",
      label = nome
    )
    expect_match(
      riga_altra(nome)$en[[2L]],
      "^  For now, don't change the request: IT is checking the account\\. If ",
      label = nome
    )
  }
  # A line that says "Non modificare la richiesta" and asks no revocation
  # keeps the words.
  expect_match(
    testo_it(riga_altra("collisione_eseguita")),
    "Non modificare la richiesta: rispondi a questa mail", fixed = TRUE
  )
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
        "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: ",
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
        "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: access ",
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
        "- Richiesta 214: Paola Neri, edc11 progetto 9043, Data entry: ferma, ",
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
        "- Richiesta 241: Elena Conti, edc11 progetto 9057, Data entry: ",
        "ferma, perch\u00e9 il suo account \u00e8 disattivato (di solito ",
        "perch\u00e9 la persona non \u00e8 mai entrata)."
      ),
      paste0(
        "  Se l'accesso serve ancora, rispondi a questa mail indicando la ",
        "richiesta 241: IT riattiva l'account e ti manda una chiave nuova."
      ),
      "",
      paste0(
        "- Richiesta 230: Franco Moretti, edc11 progetto 9057, Data manager: ",
        "accesso concesso, ma il suo account non ha una casella di posta, e ",
        "la mail di accesso non pu\u00f2 partire."
      ),
      paste0(
        "  Avvisa tu la persona: REDCap si apre da ",
        "https://edc11.ubep.example/, ultimo giorno di accesso 2027-06-30."
      ),
      "",
      "IN CORSO (1)",
      "Non serve fare niente da parte tua: ci pensano il canale o IT.",
      "",
      paste0(
        "- Richiesta 225: Davide Ricci, edc11 progetto 9043, Data entry: ",
        "problema tecnico, il canale riprova da solo al prossimo giro. Se ",
        "fra un giorno \u00e8 ancora ferma, scrivi a IT."
      ),
      "",
      "FATTO (1)",
      "",
      paste0(
        "- Richiesta 198: Roberto Gallo, edc11 progetto 9043, Data entry: ",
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
        "- Request 214: Paola Neri, edc11 project 9043, Data entry: stopped, ",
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
        "- Request 241: Elena Conti, edc11 project 9057, Data entry: stopped, ",
        "because the account is deactivated (usually because the person ",
        "never signed in)."
      ),
      paste0(
        "  If the access is still needed, reply to this e-mail and mention ",
        "request 241: IT reactivates the account and sends you a new key."
      ),
      "",
      paste0(
        "- Request 230: Franco Moretti, edc11 project 9057, Data manager: ",
        "access granted, but the account has no mailbox, so the access ",
        "e-mail can't be sent."
      ),
      paste0(
        "  Please tell the person yourself: REDCap opens at ",
        "https://edc11.ubep.example/, last day of access 2027-06-30."
      ),
      "",
      "IN PROGRESS (1)",
      "Nothing for you to do: the channel or IT takes care of it.",
      "",
      paste0(
        "- Request 225: Davide Ricci, edc11 project 9043, Data entry: ",
        "technical problem, the channel tries again by itself in the next ",
        "round. If it's still stopped in a day, write to IT."
      ),
      "",
      "DONE (1)",
      "",
      paste0(
        "- Request 198: Roberto Gallo, edc11 project 9043, Data entry: ",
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
    project_id = "9061", owner = "", outcome = "transport_error",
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
      "Non serve fare niente da parte tua: ci pensano il canale o IT.",
      "",
      paste0(
        "- Richiesta 305: Lucia Ferraro, edc11 progetto 9061, Data entry: il ",
        "registro degli eventi non dice chi \u00e8 il proprietario. Il ",
        "canale non ha fatto niente e riprova al prossimo giro."
      ),
      paste0(
        "- Richiesta 306: Matteo Greco, edc11 progetto 9061, Data entry: il ",
        "registro degli eventi non dice chi \u00e8 il proprietario. Il ",
        "canale non ha fatto niente e riprova al prossimo giro."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "IN PROGRESS (2)",
      "Nothing for you to do: the channel or IT takes care of it.",
      "",
      paste0(
        "- Request 305: Lucia Ferraro, edc11 project 9061, Data entry: the ",
        "event log doesn't say who owns the request. The channel did ",
        "nothing and tries again in the next round."
      ),
      paste0(
        "- Request 306: Matteo Greco, edc11 project 9061, Data entry: the ",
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


test_that("round message: a line when some request waits on IT", {
  at <- "2026-12-19 12:00"
  attesa <- function() riga_altra("identita")
  forma <- function(linee, ...) {
    righe_tldr(mail_round_message(linee, at = at, ...)$body)
  }
  una <- paste0(
    "- 1 richiesta aspetta un controllo di IT. // 1 request is waiting for ",
    "a check by IT."
  )
  due <- paste0(
    "- 2 richieste aspettano un controllo di IT. // 2 requests are ",
    "waiting for a check by IT."
  )

  # w = 0: no line, and the subject is the same
  zero <- forma(c(linee_gruppo("in_corso", 2L), linee_gruppo("fatto", 1L)))
  expect_length(zero, 1L)
  expect_false(any(grepl("controllo di IT", zero, fixed = TRUE)))

  # w = 1, w = 2: right after the round line, with the lines as they stand
  uno <- forma(c(list(attesa()), linee_gruppo("fatto", 1L)))
  expect_identical(
    uno,
    c(
      paste0(
        "- Giro del 2026-12-19 alle 13:00 (ora italiana): 2 richieste, 1 in ",
        "corso e 1 fatta. Non serve fare niente. // Round of 2026-12-19 at ",
        "13:00 (Italian time): 2 requests, 1 in progress and 1 done. ",
        "Nothing to do."
      ),
      una
    )
  )
  piu <- forma(c(
    list(attesa(), riga_altra("diverso")), linee_gruppo("fatto", 1L)
  ))
  expect_identical(piu[[2L]], due)
  expect_length(piu, 2L)
  # an entry in progress that waits on nobody does not count
  misto <- forma(c(list(attesa()), linee_gruppo("in_corso", 3L)))
  expect_identical(misto[[2L]], una)

  # the subject does not change
  con <- c(list(attesa()), linee_gruppo("fatto", 1L))
  senza <- c(linee_gruppo("in_corso", 1L), linee_gruppo("fatto", 1L))
  expect_identical(
    mail_round_message(con, at = at)$subject,
    mail_round_message(senza, at = at)$subject
  )

  # with action needed too, and with the keys line after it
  con_chiavi <- forma(
    c(list(attesa()), linee_gruppo("intervento", 1L)), keys = 2L
  )
  expect_length(con_chiavi, 3L)
  expect_identical(con_chiavi[[2L]], una)
  expect_match(con_chiavi[[3L]], "^- 2 account creati", perl = TRUE)

  # the mail to IT with no owner: after the round line, which follows the
  # line on who owns the requests
  it <- forma(c(list(attesa()), linee_gruppo("fatto", 1L)), owner = FALSE)
  expect_length(it, 3L)
  expect_match(it[[1L]], "^- Il canale non ha stabilito il proprietario")
  expect_match(it[[2L]], "^- Giro del 2026-12-19")
  expect_identical(it[[3L]], una)
  # and the owner of the mail reads the line in the Italian and the English
  # halves of the body
  corpo <- mail_round_message(con, at = at)$body
  expect_match(corpo, una, fixed = TRUE)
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


test_that("round message: project 9057 sorts before 9812", {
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
      riga("1", "9812", "Bianchi", "Sara"),
      riga("2", "9057", "rossi", "Anna"),
      riga("3", "9057", "Rossi", "Aldo"),
      riga("4", "9057", "Bianchi", "Zeno")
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
  # A missing time printed as such would read "NA" as a word of its own.
  for (corpo in c(senza$body, nota$body, con_chiavi$body)) {
    expect_false(grepl("Giro del|Round of", corpo))
    expect_false(grepl("\\bNA\\b", corpo))
  }
})


test_that("round message: an entry outside the three groups stops the mail", {
  # eval
  linee <- linee_gruppo("fatto", 2L)
  linee[[2L]][["group"]] <- "altro"

  # test
  # An entry of an unknown group would fall out of every section unseen.
  expect_error(mail_round_message(linee))
})


# --- The mail of the keys (drafts 6 and 7 of bozze.md) ---------------------
# The ready text is typed out here, as the draft has it, with three tokens for
# what changes from one person to the next. The code under test never renders
# the expected value.

bozza_pronto <- function(lingua, nome, chiave, data) {
  testo <- if (lingua == "it") {
    c(
      "----- INIZIO DEL TESTO DA COPIARE -----",
      "Ciao @NOME@,",
      "",
      paste0(
        "ecco la chiave d'ingresso del tuo account UBEP, la password ",
        "temporanea per il primo accesso a REDCap:"
      ),
      "",
      "@CHIAVE@",
      "",
      paste0(
        "Fai il primo accesso entro il @DATA@: dopo, la chiave non vale pi",
        "\u00f9. Il nome utente e l'indirizzo di REDCap sono nella mail ",
        "\"[REDCap] Il tuo account UBEP\" (se non la trovi, nemmeno nella ",
        "posta indesiderata, scrivimi)."
      ),
      "",
      paste0(
        "Ti servono un computer e il tuo smartphone con l'app Microsoft ",
        "Authenticator, da Google Play o dall'App Store."
      ),
      "",
      paste0(
        "1. Sul computer apri una finestra privata (anonima) del browser e ",
        "vai all'indirizzo di REDCap della mail di benvenuto."
      ),
      paste0(
        "2. Scrivi il nome utente e premi Avanti (Next); poi la chiave, e ",
        "premi Sign in."
      ),
      paste0(
        "3. Scegli una password nuova: in Current password scrivi la ",
        "chiave, poi due volte la password nuova."
      ),
      paste0(
        "4. Microsoft ti chiede di proteggere l'account. Non premere Skip ",
        "for now. Premi Avanti (Next) finch\u00e9 compare un codice QR. Sul ",
        "telefono apri Authenticator, tocca Verified IDs (in basso a ",
        "destra), poi Scan QR code, e inquadra il codice. Sul computer ",
        "premi Avanti (Next) e approva la notifica sul telefono; se l'app ",
        "chiede un numero, scrivi quello che vedi sul computer. Chiudi con ",
        "Fine (Done)."
      ),
      paste0(
        "5. A \"Metodo 2 di 2\" (\"Method 2 of 2\") scrivi un tuo indirizzo ",
        "di posta, che serve a recuperare la password, poi il codice che ti ",
        "arriva l\u00ec, e premi Avanti (Next). Se il codice non arriva, ",
        "nemmeno nella posta indesiderata, chiudi la finestra privata, ",
        "aprine una nuova con l'indirizzo di REDCap, rientra con la ",
        "password nuova e scrivi un altro tuo indirizzo, anche personale."
      ),
      "6. A \"Stay signed in?\" rispondi Yes: si apre REDCap.",
      paste0(
        "7. Compila il modulo con nome, cognome e l'indirizzo a cui ti ",
        "\u00e8 arrivata la mail di benvenuto. Poi apri la mail di ",
        "conferma di REDCap (guarda anche nella posta indesiderata) e ",
        "segui il link."
      ),
      paste0(
        "8. In My Projects apri il progetto. Se non c'\u00e8 ancora, ",
        "aspetta la mail \"[REDCap] Hai accesso al progetto\": arriva ",
        "quando l'accesso \u00e8 pronto."
      ),
      "",
      "Se qualcosa non va, scrivimi.",
      "----- FINE DEL TESTO DA COPIARE -----"
    )
  } else {
    c(
      "----- START OF THE TEXT TO COPY -----",
      "Hi @NOME@,",
      "",
      paste0(
        "here is the sign-in key of your UBEP account, the temporary ",
        "password for your first sign-in to REDCap:"
      ),
      "",
      "@CHIAVE@",
      "",
      paste0(
        "Sign in for the first time by @DATA@: after that, the key no ",
        "longer works. Your username and the REDCap address are in the ",
        "e-mail \"[REDCap] Your UBEP account\" (if you can't find it, not ",
        "even in your junk folder, write to me)."
      ),
      "",
      paste0(
        "You need a computer and your smartphone with the Microsoft ",
        "Authenticator app, from Google Play or the App Store."
      ),
      "",
      paste0(
        "1. On the computer, open a private (incognito) browser window and ",
        "go to the REDCap address in the welcome e-mail."
      ),
      "2. Enter your username and press Next; then the key, and press Sign in.",
      paste0(
        "3. Choose a new password: in Current password enter the key, then ",
        "your new password twice."
      ),
      paste0(
        "4. Microsoft asks you to protect your account. Don't press Skip ",
        "for now. Press Next until a QR code appears. On your phone, open ",
        "Authenticator, tap Verified IDs (bottom right), then Scan QR code, ",
        "and scan the code. On the computer, press Next and approve the ",
        "notification on your phone; if the app asks for a number, enter ",
        "the one you see on the computer. Finish with Done."
      ),
      paste0(
        "5. At \"Method 2 of 2\", enter an e-mail address of yours, used ",
        "to recover your password, then the code you get there, and press ",
        "Next. If the code doesn't arrive, not even in your junk folder, ",
        "close the private window, open a new one with the REDCap address, ",
        "sign in again with your new password and enter another address of ",
        "yours, even a personal one."
      ),
      "6. At \"Stay signed in?\" answer Yes: REDCap opens.",
      paste0(
        "7. Fill in the form with your first name, last name and the ",
        "address the welcome e-mail was sent to. Then open REDCap's ",
        "confirmation e-mail (check your junk folder too) and follow the ",
        "link."
      ),
      paste0(
        "8. In My Projects, open the project. If it isn't there yet, wait ",
        "for the e-mail \"[REDCap] You have access to project\": it arrives ",
        "when your access is ready."
      ),
      "",
      "If anything goes wrong, write to me.",
      "----- END OF THE TEXT TO COPY -----"
    )
  }
  testo <- gsub("@NOME@", nome, testo, fixed = TRUE)
  testo <- gsub("@CHIAVE@", chiave, testo, fixed = TRUE)
  gsub("@DATA@", data, testo, fixed = TRUE)
}

# The characters of a body outside ASCII that are not one of the six accented
# letters of the Italian text: a dash U+2013 or U+2014, a typographic quote or
# a letter come out wrong would show up here.
fuori_dalle_lettere <- function(corpo) {
  lettere <- strsplit(corpo, "")[[1L]]
  fuori <- lettere[utf8ToInt(paste(lettere, collapse = "")) > 127L]
  unique(setdiff(
    fuori, c("\u00e0", "\u00e8", "\u00e9", "\u00ec", "\u00f2", "\u00f9")
  ))
}


chiavi_di_prova <- function(...) {
  utils::modifyList(
    data.frame(
      first_name = c("Paolo", "Anna"),
      last_name = c("Serra", "Marini"),
      upn = c("paolo.serra@ubep.example", "anna.marini@ubep.example"),
      credential = c("CHIAVE-DI-PROVA-0002", "CHIAVE-DI-PROVA-0001"),
      deadline = c("2027-02-16", "2027-02-16"),
      stringsAsFactors = FALSE
    ),
    list(...)
  )
}


test_that("keys message: two people is the sixth draft", {
  # eval
  x <- mail_keys_message(chiavi_di_prova(), at = "2026-12-19 08:00")
  data <- "2027-02-16"
  atteso <- c(
    "Ciao // Hi (English below)",
    "",
    "-- TL;DR --",
    "",
    paste0(
      "- 2 account nuovi per le tue richieste: consegna subito a ciascuno ",
      "la sua chiave, il primo accesso va fatto entro il 2027-02-16. // 2 ",
      "new accounts for your requests: hand each person their key now, the ",
      "first sign-in is due by 2027-02-16."
    ),
    paste0(
      "- Non inoltrare questa mail: scrivi a ciascuno una mail nuova con il ",
      "suo testo pronto. // Don't forward this e-mail: write each person a ",
      "new one with their ready text."
    ),
    "",
    "------------",
    "",
    paste0(
      "Ecco le chiavi d'ingresso degli account nati per le tue richieste ",
      "nel giro del 2026-12-19 alle 09:00."
    ),
    "",
    "Come consegnarle:",
    "",
    paste0(
      "- Se hai un canale diverso dalla posta, usa quello. Altrimenti ",
      "scrivi a ciascuno una mail nuova e copiaci il suo testo pronto, solo ",
      "ci\u00f2 che sta fra le due righe di trattini. Il testo porta la ",
      "chiave senza il nome utente, che la persona ha gi\u00e0 ricevuto ",
      "nella mail di benvenuto."
    ),
    paste0(
      "- Scrivi all'indirizzo che conosci dalla tua corrispondenza con la ",
      "persona, non a quello della richiesta. Se i due sono diversi, non ",
      "consegnare la chiave e rispondi a questa mail senza le chiavi (togli ",
      "il testo citato): il benvenuto \u00e8 andato all'indirizzo della ",
      "richiesta."
    ),
    paste0(
      "- Non aggiungere al testo pronto il nome utente, l'indirizzo di ",
      "REDCap o il progetto."
    ),
    paste0(
      "- Chi usa la chiave per primo si prende l'account. Dopo il ",
      "2027-02-16 la chiave non vale pi\u00f9: per una nuova rispondi a ",
      "questa mail, sempre senza le chiavi."
    ),
    "",
    "1) Anna Marini, nome utente anna.marini@ubep.example",
    "",
    bozza_pronto("it", "Anna", "CHIAVE-DI-PROVA-0001", data),
    "",
    "2) Paolo Serra, nome utente paolo.serra@ubep.example",
    "",
    bozza_pronto("it", "Paolo", "CHIAVE-DI-PROVA-0002", data),
    "",
    "",
    "=== ENGLISH START ===",
    "",
    "",
    paste0(
      "Here are the sign-in keys of the accounts created for your requests ",
      "in the round of 2026-12-19 at 09:00."
    ),
    "",
    "How to hand them over:",
    "",
    paste0(
      "- If you have a channel other than e-mail, use it. Otherwise write ",
      "each person a new e-mail and copy their ready text into it, only ",
      "what's between the two dashed lines. The text carries the key ",
      "without the username, which the person already got in the welcome ",
      "e-mail."
    ),
    paste0(
      "- Write to the address you know from your own correspondence with ",
      "the person, not to the one in the request. If the two differ, don't ",
      "hand over the key and reply to this e-mail without the keys (delete ",
      "the quoted text): the welcome went to the address in the request."
    ),
    paste0(
      "- Don't add the username, the REDCap address or the project to the ",
      "ready text."
    ),
    paste0(
      "- Whoever uses the key first takes the account. After 2027-02-16 ",
      "the key no longer works: for a new one, reply to this e-mail, again ",
      "without the keys."
    ),
    "",
    "1) Anna Marini, username anna.marini@ubep.example",
    "",
    bozza_pronto("en", "Anna", "CHIAVE-DI-PROVA-0001", data),
    "",
    "2) Paolo Serra, username paolo.serra@ubep.example",
    "",
    bozza_pronto("en", "Paolo", "CHIAVE-DI-PROVA-0002", data),
    "",
    "",
    "=== ENGLISH END ===",
    "",
    "",
    "Ciao, cheers,",
    "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
  )

  # test
  expect_identical(
    x$subject,
    paste0(
      "[REDCap] Chiavi d'ingresso da consegnare: 2 // Sign-in keys to hand ",
      "over: 2"
    )
  )
  expect_identical(x$body, paste(atteso, collapse = "\n"))
})


# Eighty-nine people: the three of the draft, then the rest in reverse order
# so that the sorting has something to do.
chiavi_89 <- function() {
  resto <- 4:89
  rbind(
    data.frame(
      first_name = rev(c("Alessandro", "Chiara", "Federico")),
      last_name = rev(c("Bassi", "Benetti", "Bianco")),
      upn = rev(c(
        "alessandro.bassi@ubep.example", "chiara.benetti@ubep.example",
        "federico.bianco@ubep.example"
      )),
      credential = rev(sprintf("CHIAVE-DI-PROVA-%04d", 1:3)),
      deadline = "2027-02-15",
      stringsAsFactors = FALSE
    ),
    data.frame(
      first_name = "Persona",
      last_name = sprintf("Zeta%02d", rev(resto)),
      upn = sprintf("persona.zeta%02d@ubep.example", rev(resto)),
      credential = sprintf("CHIAVE-DI-PROVA-%04d", rev(resto)),
      deadline = "2027-02-15",
      stringsAsFactors = FALSE
    )
  )
}


test_that("keys message: from four people on, one text and a list", {
  # eval
  quattro <- mail_keys_message(chiavi_89()[c(1L, 2L, 3L, 4L), ])
  x <- mail_keys_message(chiavi_89(), at = "2026-12-18 16:00")
  righe <- strsplit(x$body, "\n", fixed = TRUE)[[1L]]
  data <- "2027-02-15"
  elenco_it <- c(
    paste0(
      "- Alessandro Bassi, alessandro.bassi@ubep.example, ",
      "CHIAVE-DI-PROVA-0001, 2027-02-15"
    ),
    paste0(
      "- Chiara Benetti, chiara.benetti@ubep.example, ",
      "CHIAVE-DI-PROVA-0002, 2027-02-15"
    ),
    paste0(
      "- Federico Bianco, federico.bianco@ubep.example, ",
      "CHIAVE-DI-PROVA-0003, 2027-02-15"
    ),
    sprintf(
      paste0(
        "- Persona Zeta%02d, persona.zeta%02d@ubep.example, ",
        "CHIAVE-DI-PROVA-%04d, 2027-02-15"
      ),
      4:89, 4:89, 4:89
    )
  )
  atteso <- c(
    "Ciao // Hi (English below)",
    "",
    "-- TL;DR --",
    "",
    paste0(
      "- 89 account nuovi per le tue richieste: consegna subito a ciascuno ",
      "la sua chiave, il primo accesso va fatto entro il 2027-02-15. // 89 ",
      "new accounts for your requests: hand each person their key now, the ",
      "first sign-in is due by 2027-02-15."
    ),
    paste0(
      "- Non inoltrare questa mail: scrivi a ciascuno una mail nuova con il ",
      "testo pronto, completato con nome e chiave. // Don't forward this ",
      "e-mail: write each person a new one with the ready text, filled in ",
      "with their name and key."
    ),
    "",
    "------------",
    "",
    paste0(
      "Ecco le chiavi d'ingresso degli account nati per le tue richieste ",
      "nel giro del 2026-12-18 alle 17:00."
    ),
    "",
    "Come consegnarle:",
    "",
    paste0(
      "- Se hai un canale diverso dalla posta, usa quello. Altrimenti ",
      "scrivi a ciascuno una mail nuova e copiaci il testo pronto, solo ",
      "ci\u00f2 che sta fra le due righe di trattini. Al posto di <<NOME>> ",
      "metti il nome della persona, al posto di <<CHIAVE>> la sua chiave, ",
      "dall'elenco in fondo. Il testo porta la chiave senza il nome utente, ",
      "che la persona ha gi\u00e0 ricevuto nella mail di benvenuto."
    ),
    paste0(
      "- Scrivi all'indirizzo che conosci dalla tua corrispondenza con la ",
      "persona, non a quello della richiesta. Se i due sono diversi, non ",
      "consegnare la chiave e rispondi a questa mail senza le chiavi (togli ",
      "il testo citato): il benvenuto \u00e8 andato all'indirizzo della ",
      "richiesta."
    ),
    paste0(
      "- Non aggiungere al testo pronto il nome utente, l'indirizzo di ",
      "REDCap o il progetto."
    ),
    paste0(
      "- Chi usa la chiave per primo si prende l'account. Dopo il ",
      "2027-02-15 la chiave non vale pi\u00f9: per una nuova rispondi a ",
      "questa mail, sempre senza le chiavi."
    ),
    "",
    bozza_pronto("it", "<<NOME>>", "<<CHIAVE>>", data),
    "",
    "Le chiavi (nome e cognome, nome utente, chiave, primo accesso entro):",
    "",
    elenco_it,
    "",
    "",
    "=== ENGLISH START ===",
    "",
    ""
  )

  # test
  expect_identical(
    x$subject,
    paste0(
      "[REDCap] Chiavi d'ingresso da consegnare: 89 // Sign-in keys to hand ",
      "over: 89"
    )
  )
  expect_identical(righe[seq_along(atteso)], atteso)
  # The English half: same shape, the placeholders in English, the list last.
  en <- righe[(length(atteso) + 1L):length(righe)]
  expect_identical(
    en[1:11],
    c(
      paste0(
        "Here are the sign-in keys of the accounts created for your ",
        "requests in the round of 2026-12-18 at 17:00."
      ),
      "",
      "How to hand them over:",
      "",
      paste0(
        "- If you have a channel other than e-mail, use it. Otherwise ",
        "write each person a new e-mail and copy the ready text into it, ",
        "only what's between the two dashed lines. Replace <<NAME>> with ",
        "the person's first name and <<KEY>> with their key, from the list ",
        "at the end. The text carries the key without the username, which ",
        "the person already got in the welcome e-mail."
      ),
      paste0(
        "- Write to the address you know from your own correspondence ",
        "with the person, not to the one in the request. If the two ",
        "differ, don't hand over the key and reply to this e-mail without ",
        "the keys (delete the quoted text): the welcome went to the ",
        "address in the request."
      ),
      paste0(
        "- Don't add the username, the REDCap address or the project to ",
        "the ready text."
      ),
      paste0(
        "- Whoever uses the key first takes the account. After ",
        "2027-02-15 the key no longer works: for a new one, reply to ",
        "this e-mail, again without the keys."
      ),
      "",
      bozza_pronto("en", "<<NAME>>", "<<KEY>>", data)[1:2]
    )
  )
  fine_en <- which(en == "----- END OF THE TEXT TO COPY -----")
  expect_identical(
    en[12:fine_en],
    bozza_pronto("en", "<<NAME>>", "<<KEY>>", data)[-(1:2)]
  )
  expect_identical(
    en[(fine_en + 1L):length(en)],
    c(
      "",
      "The keys (first and last name, username, key, first sign-in by):",
      "",
      elenco_it,
      "",
      "",
      "=== ENGLISH END ===",
      "",
      "",
      "Ciao, cheers,",
      "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
    )
  )
  # Exactly one text to copy per language, and the list in both.
  expect_identical(sum(righe == "----- INIZIO DEL TESTO DA COPIARE -----"), 1L)
  expect_identical(sum(righe == "----- START OF THE TEXT TO COPY -----"), 1L)
  expect_identical(sum(startsWith(righe, "- ") &
                         grepl("CHIAVE-DI-PROVA", righe)), 178L)
  # Four people already switch to the placeholder form.
  expect_identical(
    sum(strsplit(quattro$body, "\n", fixed = TRUE)[[1L]] ==
          "----- INIZIO DEL TESTO DA COPIARE -----"),
    1L
  )
  expect_match(quattro$body, "<<NOME>>", fixed = TRUE)
  expect_match(quattro$body, "<<CHIAVE>>", fixed = TRUE)
})


test_that("keys message: the list is sorted by last name, then first name", {
  # eval
  chiavi <- data.frame(
    first_name = c("Zoe", "anna", "Bruno", "Carlo"),
    last_name = c("Rossi", "rossi", "Rossi", "Abati"),
    upn = c("z@ubep.example", "a@ubep.example", "b@ubep.example",
            "c@ubep.example"),
    credential = c("K1", "K2", "K3", "K4"),
    deadline = "2027-02-15",
    stringsAsFactors = FALSE
  )

  # test
  righe <- strsplit(mail_keys_message(chiavi)$body, "\n", fixed = TRUE)[[1L]]
  elenco <- righe[grepl("^- [A-Za-z]+ [A-Za-z]+, ", righe)]
  expect_identical(
    sub(",.*$", "", elenco[1:4]),
    c("- Carlo Abati", "- anna rossi", "- Bruno Rossi", "- Zoe Rossi")
  )
})


test_that("keys message: three people, three compiled texts", {
  # eval
  chiavi <- data.frame(
    first_name = c("Carla", "Anna", "Bruno"),
    last_name = c("Rossi", "Marini", "Neri"),
    upn = c("carla.rossi@ubep.example", "anna.marini@ubep.example",
            "bruno.neri@ubep.example"),
    credential = c("K-CARLA", "K-ANNA", "K-BRUNO"),
    deadline = c("2027-02-16", "2027-02-20", "2027-02-18"),
    stringsAsFactors = FALSE
  )
  x <- mail_keys_message(chiavi, at = "2026-12-19 08:00")
  righe <- strsplit(x$body, "\n", fixed = TRUE)[[1L]]

  # test
  expect_identical(sum(righe == "----- INIZIO DEL TESTO DA COPIARE -----"), 3L)
  expect_identical(sum(righe == "----- START OF THE TEXT TO COPY -----"), 3L)
  expect_false(grepl("<<", x$body, fixed = TRUE))
  # Ordered by last name, each with the text of its own person and date.
  i <- grep("^[0-9]\\) ", righe)
  expect_identical(
    righe[i[1:3]],
    c(
      "1) Anna Marini, nome utente anna.marini@ubep.example",
      "2) Bruno Neri, nome utente bruno.neri@ubep.example",
      "3) Carla Rossi, nome utente carla.rossi@ubep.example"
    )
  )
  expect_identical(
    righe[i[1:3] + 2L],
    c(
      "----- INIZIO DEL TESTO DA COPIARE -----",
      "----- INIZIO DEL TESTO DA COPIARE -----",
      "----- INIZIO DEL TESTO DA COPIARE -----"
    )
  )
  expect_identical(
    righe[i[1:3] + 3L], c("Ciao Anna,", "Ciao Bruno,", "Ciao Carla,")
  )
  expect_identical(righe[i[1:3] + 4L], rep("", 3L))
  expect_identical(righe[i[1:3] + 7L], c("K-ANNA", "K-BRUNO", "K-CARLA"))
  expect_identical(
    sub(
      "^(Fai il primo accesso entro il [0-9-]+):.*$", "\\1",
      righe[i[1:3] + 9L]
    ),
    paste(
      "Fai il primo accesso entro il",
      c("2027-02-20", "2027-02-18", "2027-02-16")
    )
  )
  # The nearest date speaks for the round in the sentences of the referent.
  expect_match(
    x$body, "il primo accesso va fatto entro il 2027-02-16.", fixed = TRUE
  )
  expect_match(
    x$body, "Dopo il 2027-02-16 la chiave non vale pi\u00f9", fixed = TRUE
  )
})


test_that("keys message: one person, singular forms", {
  # eval
  uno <- chiavi_di_prova()[2L, ]
  x <- mail_keys_message(uno, at = "2026-12-19 08:00")
  righe <- strsplit(x$body, "\n", fixed = TRUE)[[1L]]

  # test
  expect_identical(
    x$subject,
    paste0(
      "[REDCap] Chiave d'ingresso da consegnare: 1 // Sign-in key to hand ",
      "over: 1"
    )
  )
  expect_identical(
    righe[5:6],
    c(
      paste0(
        "- 1 account nuovo per le tue richieste: consegna subito alla ",
        "persona la sua chiave, il primo accesso va fatto entro il ",
        "2027-02-16. // 1 new account for your requests: hand the person ",
        "their key now, the first sign-in is due by 2027-02-16."
      ),
      paste0(
        "- Non inoltrare questa mail: scrivi alla persona una mail nuova ",
        "con il testo pronto. // Don't forward this e-mail: write the ",
        "person a new one with the ready text."
      )
    )
  )
  expect_true("Come consegnarla:" %in% righe)
  expect_true("How to hand it over:" %in% righe)
  expect_match(x$body, "senza la chiave (togli il testo citato)", fixed = TRUE)
  expect_match(x$body, "without the key (delete the quoted text)", fixed = TRUE)
  expect_match(x$body, "sempre senza la chiave.", fixed = TRUE)
  expect_match(x$body, "again without the key.", fixed = TRUE)
  expect_false(grepl("le chiavi|the keys|ciascuno|each person", x$body))
  expect_identical(sum(righe == "----- INIZIO DEL TESTO DA COPIARE -----"), 1L)
  expect_false(grepl("<<", x$body, fixed = TRUE))
  # No draft gives this body whole: its characters are checked here.
  expect_identical(fuori_dalle_lettere(x$body), character())
})


test_that("keys message: no date, no NA and no dangling clause", {
  # eval
  senza <- chiavi_di_prova(deadline = c("", ""))
  x <- mail_keys_message(senza, at = "2026-12-19 08:00")
  senza_89 <- chiavi_89()
  senza_89$deadline <- ""
  y <- mail_keys_message(senza_89)
  z <- mail_keys_message(senza[1L, ])
  w <- mail_keys_message(senza)
  righe <- strsplit(x$body, "\n", fixed = TRUE)[[1L]]

  # test
  for (corpo in c(x$body, y$body, z$body, w$body)) {
    expect_identical(fuori_dalle_lettere(corpo), character())
    expect_false(grepl("\\bNA\\b", corpo))
    for (monca in c(
      "entro il ,", "entro il .", "entro il:", "Dopo il  ", "Dopo il ",
      "by ,", "by .", "by:", "After  ", "primo accesso entro",
      "first sign-in by", "primo accesso va fatto", "first sign-in is due"
    )) {
      expect_false(grepl(monca, corpo, fixed = TRUE), info = monca)
    }
    expect_false(grepl("[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]", corpo))
  }
  # The list loses the column, and so does its header.
  expect_true(
    "Le chiavi (nome e cognome, nome utente, chiave):" %in%
      strsplit(y$body, "\n", fixed = TRUE)[[1L]]
  )
  expect_true(
    "The keys (first and last name, username, key):" %in%
      strsplit(y$body, "\n", fixed = TRUE)[[1L]]
  )
  expect_true(
    paste0(
      "- Alessandro Bassi, alessandro.bassi@ubep.example, ",
      "CHIAVE-DI-PROVA-0001"
    ) %in% strsplit(y$body, "\n", fixed = TRUE)[[1L]]
  )
  # The ready text takes the branch with no date.
  expect_true(
    paste0(
      "Il nome utente e l'indirizzo di REDCap sono nella mail \"[REDCap] Il ",
      "tuo account UBEP\" (se non la trovi, nemmeno nella posta ",
      "indesiderata, scrivimi)."
    ) %in% righe
  )
  # And no round time: no "nel giro del" either.
  expect_false(grepl("nel giro del|in the round of", w$body))
  expect_match(
    w$body,
    "Ecco le chiavi d'ingresso degli account nati per le tue richieste.",
    fixed = TRUE
  )
})


test_that("keys message carries no server, project, role or request", {
  # eval
  chiavi <- chiavi_di_prova()
  chiavi$server <- "edc11"
  chiavi$project_id <- "4321"
  chiavi$role_name <- "Data entry"
  chiavi$record_id <- "9876"
  chiavi$contact_email <- "contatto@ubep.example"
  x <- mail_keys_message(chiavi, at = "2026-12-19 08:00")
  grande <- chiavi_89()
  grande$server <- "edc11"
  grande$project_id <- "4321"
  grande$role_name <- "Data entry"
  grande$record_id <- "9876"
  y <- mail_keys_message(grande, at = "2026-12-19 08:00")

  # test
  for (corpo in c(x$body, y$body, x$subject, y$subject)) {
    for (contesto in c(
      "edc11", "4321", "Data entry", "9876", "contatto@ubep.example",
      "https://", "http://"
    )) {
      expect_false(grepl(contesto, corpo, fixed = TRUE), info = contesto)
    }
  }
  expect_identical(names(x), c("subject", "body"))
})


test_that("keys message: only a data frame with the five columns", {
  # test
  expect_error(mail_keys_message(list(first_name = "Anna")))
  expect_error(mail_keys_message(chiavi_di_prova()[0L, ]))
  expect_error(mail_keys_message(chiavi_di_prova()[, -4L]))
  expect_error(mail_keys_message(chiavi_di_prova(deadline = c(1, 2))))
})


test_that("round moment: Italian date and hour, or nothing", {
  # test
  expect_identical(
    mail_round_moment("2026-12-19 08:00"),
    c(date = "2026-12-19", time = "09:00")
  )
  expect_identical(
    mail_round_moment("2026-07-19 08:00"),
    c(date = "2026-07-19", time = "10:00")
  )
  for (nota in list(NULL, NA_character_, "not a time", c("a", "b"), 1)) {
    expect_null(mail_round_moment(nota))
  }
})


test_that("keys message: a person with no date gets no trailing field", {
  # eval
  chiavi <- chiavi_89()
  chiavi$deadline[chiavi$last_name == "Bassi"] <- ""

  # test
  righe <- strsplit(mail_keys_message(chiavi)$body, "\n", fixed = TRUE)[[1L]]
  expect_true(
    paste0(
      "- Alessandro Bassi, alessandro.bassi@ubep.example, ",
      "CHIAVE-DI-PROVA-0001"
    ) %in% righe
  )
  expect_true(
    paste0(
      "- Chiara Benetti, chiara.benetti@ubep.example, CHIAVE-DI-PROVA-0002, ",
      "2027-02-15"
    ) %in% righe
  )
})


test_that("keys message: a date not in the YYYY-MM-DD form counts as not known", { # nolint: line_length_linter.
  # eval
  # Compared as text, "16/02/2027" would come before "2027-02-20" and make
  # the TL;DR say the wrong nearest date.
  x <- mail_keys_message(
    chiavi_di_prova(deadline = c("16/02/2027", "2027-02-20"))
  )
  y <- mail_keys_message(
    chiavi_di_prova(deadline = c("2027-13-45", "2027-02-30"))
  )

  # test
  expect_match(x$body, "va fatto entro il 2027-02-20.", fixed = TRUE)
  expect_match(x$body, "is due by 2027-02-20.", fixed = TRUE)
  expect_false(grepl("16/02/2027", x$body, fixed = TRUE))
  for (monca in c("2027-13-45", "2027-02-30", "entro il", "due by")) {
    expect_false(grepl(monca, y$body, fixed = TRUE), info = monca)
  }
})


test_that("keys message: namesakes are sorted by username", {
  # eval
  chiavi <- data.frame(
    first_name = c("Mario", "Mario"),
    last_name = c("Rossi", "Rossi"),
    upn = c("b.rossi@ubep.example", "a.rossi@ubep.example"),
    credential = c("K-B", "K-A"),
    deadline = "2027-02-15",
    stringsAsFactors = FALSE
  )

  # test
  # The order does not follow the order of the births.
  for (dati in list(chiavi, chiavi[2:1, ])) {
    righe <- strsplit(
      mail_keys_message(dati)$body, "\n", fixed = TRUE
    )[[1L]]
    expect_identical(
      righe[grepl("^[0-9]\\) Mario Rossi, nome utente ", righe)],
      c(
        "1) Mario Rossi, nome utente a.rossi@ubep.example",
        "2) Mario Rossi, nome utente b.rossi@ubep.example"
      )
    )
  }
})


test_that("keys message: a person with no name is named by the username", {
  # eval
  chiavi <- chiavi_di_prova(first_name = c("", "Anna"), last_name = c(NA, ""))
  elenco <- chiavi_89()
  elenco$first_name[[1L]] <- ""
  elenco$last_name[[1L]] <- " "

  # test
  righe <- strsplit(mail_keys_message(chiavi)$body, "\n", fixed = TRUE)[[1L]]
  # Sorted on the empty last names, then on the first names: the empty one
  # comes first.
  expect_true(
    "1) paolo.serra@ubep.example, nome utente paolo.serra@ubep.example" %in%
      righe
  )
  expect_true(
    "1) paolo.serra@ubep.example, username paolo.serra@ubep.example" %in%
      righe
  )
  expect_true("2) Anna, nome utente anna.marini@ubep.example" %in% righe)
  expect_true("2) Anna, username anna.marini@ubep.example" %in% righe)
  righe <- strsplit(mail_keys_message(elenco)$body, "\n", fixed = TRUE)[[1L]]
  expect_true(
    paste0(
      "- federico.bianco@ubep.example, federico.bianco@ubep.example, ",
      "CHIAVE-DI-PROVA-0003, 2027-02-15"
    ) %in% righe
  )
  expect_false(any(grepl("^- , |^[0-9]\\) , ", righe)))
})
