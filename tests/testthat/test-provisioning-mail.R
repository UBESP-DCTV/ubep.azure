

test_that("l'ora del registro e' UTC e quella della mail e' italiana", {
  # eval
  detto <- mail_local_time("2026-08-24 12:04")

  # test
  expect_equal(detto, "2026-08-24 14:04")
})


test_that("un `outcome_at` che non e' una data non diventa un'ora sbagliata", {
  expect_true(is.na(mail_local_time("")))
  expect_true(is.na(mail_local_time("mai")))
})


test_that("la data limite e' la creazione a Roma piu' 59 giorni", {
  # test
  # 59 and not 60: the person reads "entro il" as "up to that day included",
  # while the key can stop working at any hour of the sixtieth day.
  expect_equal(
    mail_first_signin_deadline("2026-10-23T10:00:00Z"), "2026-12-21"
  )
  expect_equal(
    mail_first_signin_deadline("2027-12-31T12:00:00Z"), "2028-02-28"
  )
})


test_that("la data limite conta il giorno di Roma, non quello UTC", {
  # test
  # At 23:30 UTC it is already the next day in Rome, and the day the account
  # was born is the one the person lives in. Counted from the UTC day the
  # deadline would fall one day before; the opposite mistake, on an account
  # born just after midnight in Rome, would promise a day the key may not have.
  expect_equal(
    mail_first_signin_deadline("2026-10-23T23:30:00Z"), "2026-12-22"
  )
  expect_equal(
    mail_first_signin_deadline("2026-10-23T21:30:00Z"), "2026-12-21"
  )
})


test_that("la data limite regge le due notti del cambio d'ora", {
  # test
  # Autumn 2026: the clocks go back at 01:00 UTC on 25 October. Before it Rome
  # is two hours ahead, after it one, so 22:30 UTC is past midnight the night
  # before and not the night after.
  expect_equal(
    mail_first_signin_deadline("2026-10-24T22:30:00Z"), "2026-12-23"
  )
  expect_equal(
    mail_first_signin_deadline("2026-10-25T22:30:00Z"), "2026-12-23"
  )
  expect_equal(
    mail_first_signin_deadline("2026-10-25T23:30:00Z"), "2026-12-24"
  )
  # Spring 2027: the clocks go forward at 01:00 UTC on 28 March.
  expect_equal(
    mail_first_signin_deadline("2027-03-27T22:30:00Z"), "2027-05-25"
  )
  expect_equal(
    mail_first_signin_deadline("2027-03-28T22:30:00Z"), "2027-05-27"
  )
})


test_that("la data limite legge le frazioni di secondo di Graph", {
  expect_equal(
    mail_first_signin_deadline("2026-10-23T10:00:00.1234567Z"), "2026-12-21"
  )
})


test_that("un istante illeggibile non diventa una data limite sbagliata", {
  # A wrong deadline is worse than a missing one: the person would plan on it.
  expect_true(is.na(mail_first_signin_deadline("")))
  expect_true(is.na(mail_first_signin_deadline("ieri")))
  expect_true(is.na(mail_first_signin_deadline(NA_character_)))
  expect_true(is.na(mail_first_signin_deadline(NULL)))
})


test_that("la data limite rifiuta un istante che non finisce con Z", {
  # An offset read as if it were UTC moves the birth by hours: 23:30 at +02:00
  # is 21:30 UTC, still the 23rd in Rome, and read as 23:30 UTC it would be
  # the 24th, one day late. Graph writes UTC with a final Z, and anything else
  # gets no date rather than a wrong one.
  expect_true(is.na(mail_first_signin_deadline("2026-10-23T23:30:00+02:00")))
  expect_true(is.na(mail_first_signin_deadline("2026-10-23T23:30:00")))
  expect_true(is.na(mail_first_signin_deadline("2026-10-23T10:00:00Z ieri")))
  expect_true(is.na(mail_first_signin_deadline("2026-10-23T10:00:00ZZ")))
})


test_that("la scadenza uguale al giorno del giro e' raggiunta, quella del giorno dopo no", { # nolint: line_length_linter.
  # The stored day is the one after the last: on it REDCap no longer lets the
  # person in, the same rule as `validate_request()`.
  ogni <- function(giorno) {
    mail_expiration_reached(
      paste0("role_name=x; dag_name=; expiration=", giorno),
      at = "2026-11-12 03:00"
    )
  }
  expect_true(ogni("2026-11-12"))
  expect_true(ogni("2026-11-01"))
  expect_false(ogni("2026-11-13"))
})


test_that("la scadenza si legge sul giorno di Roma del giro, non su quello UTC", { # nolint: line_length_linter.
  # The round is at 23:30 UTC on the 24th, already the 25th in Rome, where
  # REDCap judges: an expiration stored on the 25th no longer lets the
  # person in. At 22:30 UTC Rome is still on the 24th.
  ogni <- function(at) {
    mail_expiration_reached(
      "role_name=x; dag_name=; expiration=2026-11-25", at = at
    )
  }
  expect_true(ogni("2026-11-24 23:30"))
  expect_false(ogni("2026-11-24 22:30"))
  # A bare date is the day itself.
  expect_true(ogni("2026-11-25"))
  expect_false(ogni("2026-11-24"))
})


test_that("senza una scadenza leggibile o senza data del giro la scadenza non e' raggiunta", { # nolint: line_length_linter.
  at <- "2026-11-12 03:00"
  expect_false(
    mail_expiration_reached("role_name=x; dag_name=; expiration=", at)
  )
  expect_false(mail_expiration_reached("", at))
  expect_false(mail_expiration_reached("role_name=x", at))
  expect_false(mail_expiration_reached("absent", at))
  expect_false(mail_expiration_reached(NA_character_, at))
  expect_false(mail_expiration_reached("expiration=2026-11-01", at = ""))
  expect_false(mail_expiration_reached("expiration=2026-11-01", NA))
})


test_that("le istruzioni di primo accesso non portano nessun segreto", {
  # eval
  detto <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]

  # test
  expect_match(detto, "sara.collaudozeta@ubep.unipd.it", fixed = TRUE)
  expect_match(detto, "cinzia@ubep.unipd.it", fixed = TRUE)
  expect_match(detto, "authentication factor", fixed = TRUE)
  expect_false(grepl(finti[["parola"]], detto, fixed = TRUE))
})


test_that("la prima voce del benvenuto dice anche l'indirizzo di recupero, e le voci restano tre", { # nolint: line_length_linter.
  # eval
  detto <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]
  # The first "- " line is the one of the TL;DR, which is not a step.
  righe <- strsplit(detto, "\n", fixed = TRUE)[[1L]]
  voci <- grep("^- ", righe, value = TRUE)[-1L]

  # test
  # Decided on 2026-11-25: the recovery address Entra asks for after
  # Authenticator is named before the person starts, in the first item, so
  # the three steps of the work instruction on the first sign-in stay three.
  expect_length(voci, 6L)
  expect_identical(
    voci[[1L]],
    paste0(
      "- un secondo fattore di autenticazione, con un tuo dispositivo, e un ",
      "tuo indirizzo di posta per recuperare la password;"
    )
  )
  expect_identical(
    voci[[4L]],
    paste0(
      "- a second authentication factor, with a device of your own, and an ",
      "e-mail address of yours to recover your password;"
    )
  )
  # With two addresses in the list, the one confirmed by a link is said to
  # be REDCap's, not the recovery address, which Entra confirms with a code.
  expect_identical(
    voci[[3L]],
    "- la conferma del tuo indirizzo di posta, con un link di REDCap."
  )
  expect_identical(
    voci[[6L]],
    "- confirmation of your e-mail address, through a link from REDCap."
  )
  expect_match(detto, "Al primo accesso ti verranno chiesti", fixed = TRUE)
  expect_match(detto, "At your first sign-in you'll be asked", fixed = TRUE)
})


test_that("il benvenuto nomina il proprietario, non chi la riga nomina", {
  # eval
  importata <- mail_welcome_message(
    riga_di_prova(
      requested_by = "nominato.da.import@example.org",
      owner = "proprietaria.riga@example.org"
    ),
    upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]
  senza_proprietario <- mail_welcome_message(
    riga_di_prova(owner = ""), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]

  # test
  # The welcome tells the person who will hand them the key, and the key goes
  # to the row's owner: naming the address the CSV carried would send the
  # person to wait for somebody who never receives it.
  expect_match(
    importata,
    "te la manda proprietaria.riga@example.org, che ha chiesto l'account",
    fixed = TRUE
  )
  expect_match(
    importata,
    paste0(
      "proprietaria.riga@example.org, who requested the account for you, ",
      "will send it to you"
    ),
    fixed = TRUE
  )
  expect_no_match(importata, "nominato.da.import@example.org", fixed = TRUE)
  expect_match(
    senza_proprietario,
    "te la manda il referente che ha chiesto l'account per te.",
    fixed = TRUE
  )
  expect_match(
    senza_proprietario,
    "the referent who requested the account for you will send it to you.",
    fixed = TRUE
  )
  expect_no_match(senza_proprietario, "cinzia@ubep.unipd.it", fixed = TRUE)
})


test_that("il benvenuto dice da dove si apre REDCap, nelle due lingue", {
  # eval
  detto <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it",
    url = "https://edc10.example.org/redcap/"
  )[["body"]]

  # test
  expect_match(
    detto, "REDCap si apre da: https://edc10.example.org/redcap/",
    fixed = TRUE
  )
  expect_match(
    detto, "REDCap opens at: https://edc10.example.org/redcap/", fixed = TRUE
  )
  expect_match(detto, "di norma entro quattro ore.", fixed = TRUE)
  expect_match(detto, "normally within four hours.", fixed = TRUE)
})


test_that("l'indirizzo dell'istanza segue il nome utente, non la chiave", {
  # eval
  righe <- strsplit(mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it",
    url = "https://edc10.example.org/"
  )[["body"]], "\n", fixed = TRUE)[[1]]
  dove <- function(testo) grep(testo, righe, fixed = TRUE)

  # test
  # In each language: the user name, the address, who sends the key, and the
  # four hours after the steps.
  expect_true(dove("Nome utente:")[[1]] < dove("REDCap si apre da")[[1]])
  expect_true(dove("REDCap si apre da")[[1]] < dove("in questa mail")[[1]])
  expect_true(dove("in questa mail")[[1]] < dove("quattro ore")[[1]])
  expect_true(dove("Username:")[[1]] < dove("REDCap opens at")[[1]])
  expect_true(dove("REDCap opens at")[[1]] < dove("not in this e-mail")[[1]])
  expect_true(dove("not in this e-mail")[[1]] < dove("four hours")[[1]])
})


test_that("senza indirizzo dell'istanza il benvenuto parte com'era", {
  # eval
  riga <- riga_di_prova()
  upn <- "sara.collaudozeta@ubep.unipd.it"
  com_era <- mail_welcome_message(riga, upn = upn)

  # test
  # A missing address is not a reason to lose the message: it leaves without
  # the two lines, and otherwise exactly as it did before they existed.
  for (url in list(NULL, NA_character_, "")) {
    detto <- mail_welcome_message(riga, upn = upn, url = url)
    expect_identical(detto, com_era)
    expect_false(grepl("REDCap si apre da", detto[["body"]], fixed = TRUE))
    expect_false(grepl("quattro ore", detto[["body"]], fixed = TRUE))
    expect_false(grepl("REDCap opens at", detto[["body"]], fixed = TRUE))
    expect_match(detto[["body"]], upn, fixed = TRUE)
  }
})


test_that("il benvenuto promette un'altra mail e manda prima al referente", {
  con <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it",
    url = "https://edc10.example.org/"
  )[["body"]]
  senza_url <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]
  senza_referente <- mail_welcome_message(
    riga_di_prova(owner = ""), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]

  expect_match(con, paste0(
    "Quando l'accesso al progetto sar\u00e0 pronto ti arriver\u00e0 ",
    "un'altra mail, di norma entro quattro ore."
  ), fixed = TRUE)
  expect_match(con, paste0(
    "When your access to the project is ready, you'll get another ",
    "e-mail, normally within four hours."
  ), fixed = TRUE)
  expect_no_match(senza_url, "quattro ore", fixed = TRUE)
  expect_no_match(senza_url, "four hours", fixed = TRUE)
  expect_match(senza_url, paste0(
    "Per qualunque problema scrivi prima a cinzia@ubep.unipd.it. Se non ",
    "ricevi risposta, rispondi a questa mail: arriva a IT."
  ), fixed = TRUE)
  expect_match(senza_url, paste0(
    "For any problem, write first to cinzia@ubep.unipd.it. If you get no ",
    "answer, reply to this e-mail: it reaches IT."
  ), fixed = TRUE)
  expect_match(senza_referente, paste0(
    "Per qualunque problema scrivi prima al referente che ha chiesto ",
    "l'account per te. Se non ricevi risposta, rispondi a questa mail: ",
    "arriva a IT."
  ), fixed = TRUE)
  expect_match(senza_referente, paste0(
    "For any problem, write first to the referent who requested the ",
    "account for you. If you get no answer, reply to this e-mail: it ",
    "reaches IT."
  ), fixed = TRUE)
  for (corpo in c(con, senza_url, senza_referente)) {
    expect_no_match(corpo, "Se qualcosa non torna", fixed = TRUE)
    expect_no_match(corpo, "If anything looks wrong", fixed = TRUE)
    expect_no_match(corpo, "da questo messaggio.", fixed = TRUE)
  }
})


# The inputs of the eighth and ninth drafts of the 0.32.0 thread.
# nolint start: object_usage_linter. The helper lives in helper-finti.R.
riga_della_bozza <- function(...) {
  utils::modifyList(
    riga_di_prova(
      first_name = "Anna", last_name = "Marini", server = "edc11",
      project_id = "9043", role_name = "Data entry", expiration = "2027-06-30",
      owner = "giorgio.lunardi@ubep.example"
    ),
    list(...)
  )
}
# nolint end

chiusura_della_bozza <- c(
  "",
  "",
  "Ciao, cheers,",
  "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
)


test_that("welcome is the eighth draft", {
  # eval
  detto <- mail_welcome_message(
    riga_della_bozza(), upn = "anna.marini@ubep.example",
    url = "https://mst01.ubep.example/", deadline = "2027-02-15"
  )

  # test
  expect_identical(
    detto[["subject"]],
    paste0(
      "[REDCap] Il tuo account UBEP // Your UBEP account: ",
      "anna.marini@ubep.example"
    )
  )
  expect_identical(
    detto[["body"]],
    paste(c(
      "Ciao Anna // Hi Anna (English below)",
      "",
      "-- TL;DR --",
      "",
      paste0(
        "- La chiave per entrare te la manda giorgio.lunardi@ubep.example: ",
        "primo accesso entro il 2027-02-15. // giorgio.lunardi@ubep.example ",
        "will send you the key: first sign-in by 2027-02-15."
      ),
      "",
      "------------",
      "",
      "\u00c8 stato creato per te un account UBEP, per entrare in REDCap.",
      "",
      "Nome utente: anna.marini@ubep.example",
      "REDCap si apre da: https://mst01.ubep.example/",
      "",
      paste0(
        "La chiave d'ingresso, cio\u00e8 la password per il primo accesso, ",
        "non \u00e8 in questa mail: te la manda ",
        "giorgio.lunardi@ubep.example, che ha chiesto l'account per te."
      ),
      "",
      paste0(
        "Fai il primo accesso entro il 2027-02-15. Dopo quella data la ",
        "chiave non vale pi\u00f9, e senza primo accesso l'account viene ",
        "disattivato (non cancellato): scrivi allora a ",
        "giorgio.lunardi@ubep.example."
      ),
      "",
      "Al primo accesso ti verranno chiesti, in quest'ordine:",
      "",
      paste0(
        "- un secondo fattore di autenticazione, con un tuo dispositivo, e ",
        "un tuo indirizzo di posta per recuperare la password;"
      ),
      "- i tuoi dati di base, in un modulo;",
      "- la conferma del tuo indirizzo di posta, con un link di REDCap.",
      "",
      paste0(
        "I passi sono nelle istruzioni allegate (UBEP-WI_004b), in italiano ",
        "e in inglese."
      ),
      "",
      paste0(
        "Quando l'accesso al progetto sar\u00e0 pronto ti arriver\u00e0 ",
        "un'altra mail, di norma entro quattro ore."
      ),
      "",
      paste0(
        "Per qualunque problema scrivi prima a giorgio.lunardi@ubep.example. ",
        "Se non ricevi risposta, rispondi a questa mail: arriva a IT."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "A UBEP account has been created for you, to use REDCap.",
      "",
      "Username: anna.marini@ubep.example",
      "REDCap opens at: https://mst01.ubep.example/",
      "",
      paste0(
        "The sign-in key, the password for your first sign-in, is not in ",
        "this e-mail: giorgio.lunardi@ubep.example, who requested the ",
        "account for you, will send it to you."
      ),
      "",
      paste0(
        "Sign in for the first time by 2027-02-15. After that date the key ",
        "no longer works, and if you never sign in the account is ",
        "deactivated (not deleted): then write to ",
        "giorgio.lunardi@ubep.example."
      ),
      "",
      "At your first sign-in you'll be asked for these, in this order:",
      "",
      paste0(
        "- a second authentication factor, with a device of your own, and ",
        "an e-mail address of yours to recover your password;"
      ),
      "- your basic details, in a form;",
      "- confirmation of your e-mail address, through a link from REDCap.",
      "",
      paste0(
        "The steps are in the attached instructions (UBEP-WI_004b), in ",
        "Italian and English."
      ),
      "",
      paste0(
        "When your access to the project is ready, you'll get another ",
        "e-mail, normally within four hours."
      ),
      "",
      paste0(
        "For any problem, write first to giorgio.lunardi@ubep.example. If ",
        "you get no answer, reply to this e-mail: it reaches IT."
      ),
      "",
      "",
      "=== ENGLISH END ===",
      chiusura_della_bozza
    ), collapse = "\n")
  )
})


test_that("welcome without a date or an address", {
  # eval
  riga <- riga_della_bozza()
  upn <- "anna.marini@ubep.example"
  sparite <- list(NULL, NA_character_, "")

  # test
  # No date: no sentence on the deadline, and the TL;DR says who sends the key
  # and nothing else; no address: no line with it and no promise of four hours.
  for (scadenza in sparite) {
    corpo <- mail_welcome_message(
      riga, upn = upn, url = "https://mst01.ubep.example/",
      deadline = scadenza
    )[["body"]]
    expect_no_match(corpo, "NA", fixed = TRUE)
    expect_no_match(corpo, "Fai il primo accesso", fixed = TRUE)
    expect_no_match(corpo, "Sign in for the first time", fixed = TRUE)
    expect_no_match(corpo, "[0-9]{4}-[0-9]{2}")
    expect_match(
      corpo,
      paste0(
        "- La chiave per entrare te la manda giorgio.lunardi@ubep.example. ",
        "// giorgio.lunardi@ubep.example will send you the key.\n"
      ),
      fixed = TRUE
    )
    expect_match(corpo, "REDCap si apre da: https://mst01", fixed = TRUE)
  }
  for (url in sparite) {
    corpo <- mail_welcome_message(
      riga, upn = upn, url = url, deadline = "2027-02-15"
    )[["body"]]
    expect_no_match(corpo, "NA", fixed = TRUE)
    expect_no_match(corpo, "REDCap si apre da", fixed = TRUE)
    expect_no_match(corpo, "REDCap opens at", fixed = TRUE)
    expect_no_match(corpo, "quattro ore", fixed = TRUE)
    expect_match(
      corpo, "Fai il primo accesso entro il 2027-02-15.", fixed = TRUE
    )
  }
  # Neither: still a whole message, with the address of the person's account.
  neanche <- mail_welcome_message(riga, upn = upn)[["body"]]
  expect_match(neanche, "Nome utente: anna.marini@ubep.example", fixed = TRUE)
  expect_no_match(neanche, "NA", fixed = TRUE)
})


test_that("welcome without an owner leaves no sentence without a subject", {
  # eval
  corpo <- mail_welcome_message(
    riga_della_bozza(owner = ""), upn = "anna.marini@ubep.example",
    deadline = "2027-02-15"
  )[["body"]]

  # test
  expect_match(
    corpo,
    paste0(
      "- La chiave per entrare te la manda il referente che ha chiesto ",
      "l'account: primo accesso entro il 2027-02-15. // The referent who ",
      "requested the account will send you the key: first sign-in by ",
      "2027-02-15.\n"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    paste0(
      "scrivi allora al referente che ha chiesto l'account per te.\n"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    "then write to the referent who requested the account for you.\n",
    fixed = TRUE
  )
  expect_no_match(corpo, "te la manda \\.", perl = TRUE)
  expect_no_match(corpo, "te la manda :", fixed = TRUE)
})


test_that("access is the ninth draft", {
  # eval
  detto <- mail_access_message(
    riga_della_bozza(), url = "https://edc11.ubep.example/"
  )

  # test
  expect_identical(
    detto[["subject"]],
    paste0(
      "[REDCap] Hai accesso al progetto 9043 su edc11 // You have access to ",
      "project 9043 on edc11"
    )
  )
  expect_identical(
    detto[["body"]],
    paste(c(
      "Ciao Anna // Hi Anna (English below)",
      "",
      "Ora hai accesso in REDCap al progetto 9043 su edc11.",
      "",
      "REDCap si apre da: https://edc11.ubep.example/",
      "Ruolo: Data entry",
      "Ultimo giorno di accesso: 2027-06-30",
      "",
      paste0(
        "Per qualunque problema scrivi prima a giorgio.lunardi@ubep.example, ",
        "che ha chiesto il tuo accesso e risponde del progetto. Se non ",
        "ricevi risposta, rispondi a questa mail: arriva a IT."
      ),
      "",
      "",
      "=== ENGLISH START ===",
      "",
      "",
      "You now have access in REDCap to project 9043 on edc11.",
      "",
      "REDCap opens at: https://edc11.ubep.example/",
      "Role: Data entry",
      "Last day of access: 2027-06-30",
      "",
      paste0(
        "For any problem, write first to giorgio.lunardi@ubep.example, who ",
        "requested your access and is responsible for the project. If you ",
        "get no answer, reply to this e-mail: it reaches IT."
      ),
      "",
      "",
      "=== ENGLISH END ===",
      chiusura_della_bozza
    ), collapse = "\n")
  )
})


test_that("access carries the group under the role, when there is one", {
  # eval
  corpo <- mail_access_message(
    riga_della_bozza(dag_name = "centro-01"),
    url = "https://edc11.ubep.example/"
  )[["body"]]

  # test
  expect_match(
    corpo, "Ruolo: Data entry\nGruppo: centro-01\nUltimo giorno", fixed = TRUE
  )
  expect_match(
    corpo, "Role: Data entry\nGroup: centro-01\nLast day", fixed = TRUE
  )
})


test_that("la mail di accesso dice dove, come e fino a quando", {
  msg <- mail_access_message(
    riga_di_prova(dag_name = "centro-01", expiration = "2027-01-31",
                  applied_as = "role_name=x; dag_name=; expiration=2027-02-01"),
    url = "https://edc10.example.org/"
  )
  corpo <- msg[["body"]]
  expect_equal(
    msg[["subject"]],
    paste0(
      "[REDCap] Hai accesso al progetto 29 su edc10 // You have access to ",
      "project 29 on edc10"
    )
  )
  expect_match(corpo, "Ora hai accesso in REDCap al progetto 29 su edc10.",
               fixed = TRUE)
  expect_match(corpo, "You now have access in REDCap to project 29 on edc10.",
               fixed = TRUE)
  expect_match(corpo, "REDCap si apre da: https://edc10.example.org/",
               fixed = TRUE)
  expect_match(corpo, "Ruolo: collaudo-canale", fixed = TRUE)
  expect_match(corpo, "Gruppo: centro-01", fixed = TRUE)
  expect_match(corpo, "Group: centro-01", fixed = TRUE)
  expect_match(corpo, "Ultimo giorno di accesso: 2027-01-31", fixed = TRUE)
  expect_match(corpo, "Last day of access: 2027-01-31", fixed = TRUE)
  expect_no_match(corpo, "2027-02-01", fixed = TRUE)
  expect_match(corpo, paste0(
    "Per qualunque problema scrivi prima a cinzia@ubep.unipd.it, che ha ",
    "chiesto il tuo accesso e risponde del progetto. Se non ricevi ",
    "risposta, rispondi a questa mail: arriva a IT."
  ), fixed = TRUE)
  expect_match(corpo, paste0(
    "For any problem, write first to cinzia@ubep.unipd.it, who requested ",
    "your access and is responsible for the project. If you get no ",
    "answer, reply to this e-mail: it reaches IT."
  ), fixed = TRUE)
  expect_match(corpo, "=== ENGLISH START ===", fixed = TRUE)
  expect_no_match(corpo, "-- TL;DR --", fixed = TRUE)
})


test_that("senza gruppo, scadenza o indirizzo le righe cambiano o mancano", {
  corpo <- mail_access_message(riga_di_prova())[["body"]]
  expect_no_match(corpo, "Gruppo:", fixed = TRUE)
  expect_no_match(corpo, "REDCap si apre da", fixed = TRUE)
  for (url in list(NULL, NA_character_, "")) {
    detto <- mail_access_message(riga_di_prova(), url = url)[["body"]]
    expect_no_match(detto, "REDCap si apre da", fixed = TRUE)
    expect_no_match(detto, "REDCap opens at", fixed = TRUE)
  }
  expect_match(
    corpo, "Ultimo giorno di accesso: nessuno, l'accesso non scade.",
    fixed = TRUE
  )
  expect_match(
    corpo, "Last day of access: none, the access does not expire.",
    fixed = TRUE
  )
})


test_that("la mail di accesso non porta segreti", {
  # The fake secret sits in the fields it could leak from if the function read
  # the wrong one: what was applied, why a row failed, the unverified address.
  corpo <- mail_access_message(riga_di_prova(
    applied_as = finti[["parola"]], outcome_detail = finti[["parola"]],
    contact_email = finti[["parola"]]
  ))[["body"]]
  expect_false(grepl(finti[["parola"]], corpo, fixed = TRUE))
  expect_no_match(corpo, "Chiave", fixed = TRUE)
})


test_that("senza proprietario la mail di accesso non nomina nessuno", {
  corpo <- mail_access_message(riga_di_prova(owner = ""))[["body"]]
  expect_no_match(corpo, "cinzia@ubep.unipd.it", fixed = TRUE)
  expect_match(corpo, paste0(
    "Per qualunque problema scrivi prima al referente che ha chiesto il ",
    "tuo accesso e risponde del progetto. Se non ricevi risposta, ",
    "rispondi a questa mail: arriva a IT."
  ), fixed = TRUE)
  expect_match(corpo, paste0(
    "For any problem, write first to the referent who requested your ",
    "access and is responsible for the project. If you get no answer, ",
    "reply to this e-mail: it reaches IT."
  ), fixed = TRUE)
})


test_that("l'indirizzo dell'istanza si compone dall'host dell'inventario", {
  # test
  expect_equal(
    mail_instance_url("edc03.example.org"), "https://edc03.example.org/"
  )
  expect_equal(
    mail_instance_url("edc01.example.org/redcap"),
    "https://edc01.example.org/redcap/"
  )
  # The same normalization `module_call()` makes, so a host the instances
  # answer on cannot turn into an address nobody can open.
  expect_equal(
    mail_instance_url("https://edc01.example.org/redcap/"),
    "https://edc01.example.org/redcap/"
  )
  expect_null(mail_instance_url(NULL))
  expect_null(mail_instance_url(NA_character_))
  expect_null(mail_instance_url(""))
})


test_that("nessun altro messaggio puo' nominare la chiave d'ingresso", {
  # eval
  riga <- riga_di_prova()
  altri <- list(
    mail_round_message(list(mail_round_line(
      c(riga, outcome_before = "")
    )))[["body"]],
    mail_access_message(riga)[["body"]],
    mail_welcome_message(riga, upn = "sara@ubep.unipd.it")[["body"]],
    mail_welcome_message(
      riga, upn = "sara@ubep.unipd.it", url = "https://edc10.example.org/"
    )[["body"]]
  )

  # test
  for (corpo in altri) {
    expect_false(grepl(finti[["parola"]], corpo, fixed = TRUE))
  }
})


# The body with the wrapped lines of a list item joined, so a sentence can be
# asserted whole wherever the text breaks it.
disteso <- function(corpo) gsub("\n  ", " ", corpo, fixed = TRUE)


test_that("il benvenuto dice entro quando entrare, nelle due lingue", {
  # eval
  detto <- disteso(mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it",
    deadline = "2026-12-21"
  )[["body"]])

  # test
  for (frase in c(
    paste0(
      "- La chiave per entrare te la manda cinzia@ubep.unipd.it: primo ",
      "accesso entro il 2026-12-21. // cinzia@ubep.unipd.it will send you ",
      "the key: first sign-in by 2026-12-21."
    ),
    paste0(
      "Fai il primo accesso entro il 2026-12-21. Dopo quella data la chiave ",
      "non vale pi\u00f9, e senza primo accesso l'account viene disattivato ",
      "(non cancellato): scrivi allora a cinzia@ubep.unipd.it."
    ),
    paste0(
      "Sign in for the first time by 2026-12-21. After that date the key ",
      "no longer works, and if you never sign in the account is ",
      "deactivated (not deleted): then write to cinzia@ubep.unipd.it."
    )
  )) {
    expect_match(detto, frase, fixed = TRUE, info = frase)
  }
  # One date and one thing to do: the deadline in the TL;DR line and once in
  # each language, and no other date beside it.
  expect_equal(
    regmatches(detto, gregexpr("[0-9]{4}-[0-9]{2}-[0-9]{2}", detto))[[1]],
    rep("2026-12-21", 4L)
  )
})


test_that("la data limite sta fra la chiave e i passi del primo accesso", {
  # eval
  righe <- strsplit(mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it",
    url = "https://edc10.example.org/", deadline = "2026-12-21"
  )[["body"]], "\n", fixed = TRUE)[[1]]
  dove <- function(testo) grep(testo, righe, fixed = TRUE)[[1]]

  # test
  # After the user name and the word that the key comes from the owner,
  # before the steps: the date is about the key, and the steps are what to do
  # with it.
  expect_true(dove("Nome utente:") < dove("Fai il primo accesso entro"))
  expect_true(dove("in questa mail") < dove("Fai il primo accesso entro"))
  expect_true(dove("Fai il primo accesso entro") < dove("Al primo accesso ti"))
  expect_true(dove("Username:") < dove("Sign in for the first time by"))
  expect_true(dove("not in this e-mail") < dove("Sign in for the first time"))
  expect_true(
    dove("Sign in for the first time by") < dove("At your first sign-in")
  )
})


test_that("senza data limite il benvenuto parte com'era", {
  # eval
  riga <- riga_di_prova()
  upn <- "sara.collaudozeta@ubep.unipd.it"
  com_era <- mail_welcome_message(riga, upn = upn)

  # test
  for (scadenza in list(NULL, NA_character_, "")) {
    detto <- mail_welcome_message(riga, upn = upn, deadline = scadenza)
    expect_identical(detto, com_era)
    expect_no_match(detto[["body"]], "primo accesso entro", fixed = TRUE)
    expect_no_match(detto[["body"]], "first sign-in by", fixed = TRUE)
    expect_no_match(detto[["body"]], "Sign in for the first time", fixed = TRUE)
    expect_no_match(detto[["body"]], "[0-9]{4}-[0-9]{2}")
  }
})


# The ready text of one language, the lines between its two delimiters, and
# where the delimiters sit in the body. Decided on 2026-11-19 with the
# proposal of the first sign-in: a text the referent copies into a new
# e-mail to the person, delimited, because the line with the user name sits
# above it in the same message.
testo_pronto <- function(righe, inizio, fine) {
  da <- which(righe == inizio)
  a <- which(righe == fine)
  list(da = da, a = a, righe = righe[seq.int(da[[1L]] + 1L, a[[1L]] - 1L)])
}
delimitatori <- list(
  it = c(
    "----- INIZIO DEL TESTO DA COPIARE -----",
    "----- FINE DEL TESTO DA COPIARE -----"
  ),
  en = c(
    "----- START OF THE TEXT TO COPY -----",
    "----- END OF THE TEXT TO COPY -----"
  )
)


# The lines of the mail of the keys for one person, the form with the ready
# text compiled for them.
righe_delle_chiavi <- function(first_name = "Sara", deadline = "2026-12-21") {
  strsplit(mail_keys_message(data.frame(
    first_name = first_name, last_name = "Collaudozeta",
    upn = "sara.collaudozeta@ubep.unipd.it",
    credential = finti[["parola"]], # nolint: object_usage_linter.
    deadline = deadline, stringsAsFactors = FALSE
  ))[["body"]], "\n", fixed = TRUE)[[1]]
}


test_that("la mail delle chiavi porta un testo pronto per lingua, delimitato", {
  # eval
  upn <- "sara.collaudozeta@ubep.unipd.it"
  righe <- righe_delle_chiavi()
  parti <- lapply(delimitatori, function(d) testo_pronto(righe, d[[1]], d[[2]]))
  dove <- function(testo) grep(testo, righe, fixed = TRUE)[[1]]

  # test
  for (lingua in names(parti)) {
    parte <- parti[[lingua]]
    # Once each, the start before the end, and the line with the user name
    # outside: what the referent copies cannot carry it along.
    expect_length(parte[["da"]], 1L)
    expect_length(parte[["a"]], 1L)
    expect_true(parte[["da"]] < parte[["a"]], info = lingua)
    expect_false(any(grepl(upn, parte[["righe"]], fixed = TRUE)), info = lingua)
    expect_true(finti[["parola"]] %in% parte[["righe"]], info = lingua)
  }
  # Each text in the half of its own language, under the line that names
  # the person and the username.
  inglese <- which(righe == "=== ENGLISH START ===")
  expect_true(parti[["it"]][["a"]] < inglese)
  expect_true(inglese < parti[["en"]][["da"]])
  expect_true(dove(paste0(", nome utente ", upn)) < parti[["it"]][["da"]])
  expect_true(dove(paste0(", username ", upn)) < parti[["en"]][["da"]])
})


test_that("il testo pronto porta nome, chiave, data e i passi del primo accesso", { # nolint: line_length_linter.
  # eval
  righe <- righe_delle_chiavi()
  unito <- function(d) {
    paste(testo_pronto(righe, d[[1]], d[[2]])[["righe"]], collapse = "\n")
  }
  it <- unito(delimitatori[["it"]])
  en <- unito(delimitatori[["en"]])

  # test
  expect_match(it, "^Ciao Sara,\n")
  expect_match(en, "^Hi Sara,\n")
  for (frase in c(
    paste0(
      "Fai il primo accesso entro il 2026-12-21: dopo, la chiave non vale ",
      "pi\u00f9."
    ),
    "finestra privata",
    "Microsoft Authenticator",
    "tocca Verified IDs (in basso a destra), poi Scan QR code",
    "Non premere Skip for now.",
    "A \"Stay signed in?\" rispondi Yes: si apre REDCap.",
    "In My Projects apri il progetto. Se non c'\u00e8 ancora, aspetta la mail",
    "\"[REDCap] Il tuo account UBEP\""
  )) {
    expect_match(it, frase, fixed = TRUE, info = frase)
  }
  # Decided on 2026-11-25: the sentence that says where the welcome is also
  # says what to do if it is not there (lost, in the junk folder, or never
  # arrived), once per language.
  perso <- list(
    it = paste0(
      "Il nome utente e l'indirizzo di REDCap sono nella mail ",
      "\"[REDCap] Il tuo account UBEP\" (se non la trovi, nemmeno nella ",
      "posta indesiderata, scrivimi)."
    ),
    en = paste0(
      "Your username and the REDCap address are in the e-mail ",
      "\"[REDCap] Your UBEP account\" (if you can't find it, not even in ",
      "your junk folder, write to me)."
    )
  )
  expect_match(it, perso[["it"]], fixed = TRUE)
  expect_match(en, perso[["en"]], fixed = TRUE)
  expect_length(gregexpr("se non la trovi", it, fixed = TRUE)[[1]], 1L)
  expect_length(
    gregexpr("if you can't find it", en, fixed = TRUE)[[1]], 1L
  )
  for (frase in c(
    "Sign in for the first time by 2026-12-21: after that, the key no longer",
    "private (incognito) browser window",
    "Microsoft Authenticator",
    "tap Verified IDs (bottom right), then Scan QR code",
    "Don't press Skip for now.",
    "At \"Stay signed in?\" answer Yes: REDCap opens.",
    "In My Projects, open the project. If it isn't there yet, wait for",
    "\"[REDCap] Your UBEP account\""
  )) {
    expect_match(en, frase, fixed = TRUE, info = frase)
  }
  # Authenticator, by the path checked on a current app on 2026-11-20: no
  # SMS, no call, and not the old path through + and Work or school
  # account. Since 0.30.2 the app is an instruction, not a constraint
  # (decision 10 (b) of 0.29.0): Entra also accepts passkeys and software
  # OATH tokens, so the text no longer says "only".
  for (testo in list(it, en)) {
    expect_false(grepl("SMS", testo, fixed = TRUE))
    expect_false(grepl("Work or school", testo, fixed = TRUE))
    expect_false(grepl("**+**", testo, fixed = TRUE))
  }
  expect_false(grepl("solo con l'app", it, fixed = TRUE))
  expect_false(grepl("only with the app", en, fixed = TRUE))
})


test_that("il testo pronto chiede l'indirizzo per recuperare la password", {
  # eval
  righe <- righe_delle_chiavi()
  passo <- list(
    it = paste0(
      "5. A \"Metodo 2 di 2\" (\"Method 2 of 2\") scrivi un tuo indirizzo di ",
      "posta, che serve a recuperare la password, poi il codice che ti ",
      "arriva l\u00ec, e premi Avanti (Next). Se il codice non arriva, ",
      "nemmeno nella posta indesiderata, chiudi la finestra privata, aprine ",
      "una ",
      "nuova con l'indirizzo di REDCap, rientra con la password nuova e ",
      "scrivi un altro tuo indirizzo, anche personale."
    ),
    en = paste0(
      "5. At \"Method 2 of 2\", enter an e-mail address of yours, used to ",
      "recover your password, then the code you get there, and press Next. ",
      "If the code doesn't arrive, not even in your junk folder, close the ",
      "private window, open a new one with the REDCap address, sign in ",
      "again with your new password and enter another address of yours, ",
      "even a personal one."
    )
  )

  # test
  # Decided on 2026-11-24 with the configuration of Entra: the self-service
  # password reset asks for two methods, Authenticator and an e-mail
  # address, and no longer accepts a phone. The step comes after the one of
  # Authenticator and before Stay signed in?, and names no phone. What to do
  # when the code does not arrive was added on 2026-12-02, after a hospital
  # mailbox held back the mail of Microsoft: Entra asks again at every
  # sign-in until the registration is complete.
  for (lingua in names(passo)) {
    d <- delimitatori[[lingua]]
    testo <- testo_pronto(righe, d[[1]], d[[2]])[["righe"]]
    dove <- function(inizio) grep(paste0("^", inizio), testo)
    expect_true(passo[[lingua]] %in% testo, info = lingua)
    expect_equal(dove("4\\. "), which(testo == passo[[lingua]]) - 1L)
    expect_equal(dove("6\\. "), which(testo == passo[[lingua]]) + 1L)
    expect_false(grepl("telefono|phone|SMS", passo[[lingua]]))
  }
  # Done once per language, closing Authenticator, method 1 of 2.
  expect_equal(sum(grepl("Done", righe, fixed = TRUE)), 2L)
})


test_that("il testo pronto chiude Authenticator con Done e la mail con Next", { # nolint: line_length_linter.
  # eval
  righe <- righe_delle_chiavi()
  passi <- lapply(delimitatori, function(d) {
    testo <- testo_pronto(righe, d[[1]], d[[2]])[["righe"]]
    list(
      due = grep("^2\\. ", testo, value = TRUE),
      quattro = grep("^4\\. ", testo, value = TRUE),
      cinque = grep("^5\\. ", testo, value = TRUE)
    )
  })
  # Italian labels where the test of [cl] on 2026-11-24 or WI_004b 00.06
  # shows them, with the English one in brackets; the others stay in English
  # alone.
  attese <- list(
    it = list(
      quattro = c(
        paste0(
          "4. Microsoft ti chiede di proteggere l'account. Non premere Skip ",
          "for now. Premi Avanti (Next) finch\u00e9 compare un codice QR"
        ),
        "Sul computer premi Avanti (Next) e approva la notifica",
        "Chiudi con Fine (Done)."
      ),
      cinque = c(
        "\"Metodo 2 di 2\" (\"Method 2 of 2\")", "e premi Avanti (Next)."
      )
    ),
    en = list(
      quattro = c(
        paste0(
          "4. Microsoft asks you to protect your account. Don't press Skip ",
          "for now. Press Next until a QR code appears"
        ),
        "On the computer, press Next and approve the notification",
        "Finish with Done."
      ),
      cinque = c("\"Method 2 of 2\"", "and press Next.")
    )
  )

  # test
  # As in WI_004b 00.06, step 5. Whether a last page with Done follows the
  # recovery address was not in the test of 2026-11-24.
  for (lingua in names(attese)) {
    for (passo in names(attese[[lingua]])) {
      for (frase in attese[[lingua]][[passo]]) {
        expect_match(
          passi[[lingua]][[passo]], frase, fixed = TRUE,
          info = paste(lingua, passo, frase)
        )
      }
    }
    expect_false(grepl("Done", passi[[lingua]][["cinque"]], fixed = TRUE))
    # The ban on Skip for now stands at the head of step 4, once.
    expect_length(
      gregexpr("Skip for now", passi[[lingua]][["quattro"]], fixed = TRUE)[[1]],
      1L
    )
  }
  # Avanti on the sign-in page, as in WI_004b 00.06, step 2.
  expect_identical(
    passi[["it"]][["due"]],
    paste0(
      "2. Scrivi il nome utente e premi Avanti (Next); poi la chiave, e ",
      "premi Sign in."
    )
  )
  expect_identical(
    passi[["en"]][["due"]],
    "2. Enter your username and press Next; then the key, and press Sign in."
  )
})


test_that("il testo pronto non porta istanza, progetto, ruolo o nome utente", {
  # eval
  upn <- "sara.collaudozeta@ubep.unipd.it"
  righe <- righe_delle_chiavi()
  corpo <- paste(righe, collapse = "\n")

  # test
  # Key and context do not travel together, decided by [cl] on 2026-11-19:
  # the link and the user name reach the person in the welcome, the project
  # in My Projects when the access e-mail arrives.
  for (d in delimitatori) {
    testo <- paste(
      testo_pronto(righe, d[[1]], d[[2]])[["righe"]], collapse = "\n"
    )
    for (contesto in c(upn, "https://", "http://", "Collaudozeta")) {
      expect_false(grepl(contesto, testo, fixed = TRUE), info = contesto)
    }
  }
  # Nor anywhere else in the message, so nothing sits next to the key.
  for (contesto in c("https://", "http://")) {
    expect_false(grepl(contesto, corpo, fixed = TRUE), info = contesto)
  }
})


test_that("senza nome il testo pronto saluta senza lasciare uno spazio", {
  # eval
  primi <- function(nome) {
    righe <- righe_delle_chiavi(first_name = nome, deadline = "")
    vapply(delimitatori, function(d) {
      testo_pronto(righe, d[[1]], d[[2]])[["righe"]][[1L]]
    }, character(1))
  }

  # test
  for (nome in list(NA_character_, "", "  ")) {
    expect_identical(
      primi(nome), c(it = "Ciao,", en = "Hi,"), info = format(nome)
    )
  }
})


test_that("il saluto del testo pronto tiene il nome su una riga", {
  # eval
  primi <- function(nome) {
    righe <- righe_delle_chiavi(first_name = nome, deadline = "")
    vapply(delimitatori, function(d) {
      testo_pronto(righe, d[[1]], d[[2]])[["righe"]][[1L]]
    }, character(1))
  }

  # test
  # The referent fills the field: a line break, a tab or two spaces inside
  # the name become one space, and the greeting stays one line.
  for (nome in c("Anna\nMaria", "Anna\r\nMaria", " Anna \t Maria\n")) {
    expect_identical(
      primi(nome), c(it = "Ciao Anna Maria,", en = "Hi Anna Maria,"),
      info = encodeString(nome)
    )
  }
})


test_that("senza data limite il testo pronto resta, senza la data", {
  # eval
  righe <- righe_delle_chiavi(deadline = "")

  # test
  for (d in delimitatori) {
    testo <- testo_pronto(righe, d[[1]], d[[2]])[["righe"]]
    expect_true(finti[["parola"]] %in% testo)
    expect_false(any(grepl("[0-9]{4}-[0-9]{2}-[0-9]{2}", testo)))
    expect_true(any(grepl("Verified IDs", testo, fixed = TRUE)))
  }
  expect_false(any(grepl("entro il", righe, fixed = TRUE)))
  expect_false(any(grepl("must happen by", righe, fixed = TRUE)))
})


test_that("manda al servizio di posta, col mittente e la chiave che riceve", {
  # eval
  catturata <- NULL
  detto <- httr2::with_mocked_responses(
    function(req) {
      catturata <<- req
      httr2::response(status_code = 202L)
    },
    mail_send(
      api_key = finti[["chiave"]], from = "mittente@example.org",
      to = "destinatario@example.org", subject = "oggetto", body = "corpo",
      cc = "copia@example.org", reply_to = "risposte@example.org"
    )
  )

  # test
  expect_true(detto[["ok"]])
  expect_equal(detto[["errors"]], character())
  expect_match(catturata[["url"]], "api.sendgrid.com", fixed = TRUE)
  expect_equal(catturata[["method"]], "POST")
  # `httr2` redige `Authorization` da se': letto come lista, l'header e' un
  # riferimento debole e non una stringa. `req_get_headers(redact = FALSE)` e'
  # la via pubblica per rivederlo, ed e' anche la prova che la redazione c'e' --
  # cioe' che la chiave non finisce in un `print()` della richiesta.
  expect_equal(
    httr2::req_get_headers(catturata, redacted = "reveal")[["Authorization"]],
    paste("Bearer", finti[["chiave"]])
  )
})


test_that("un rifiuto del servizio non e' un giro rotto, e' un esito", {
  # eval
  # Silenziato di proposito: le parole del servizio hanno i loro test qui
  # sotto, e questo prova che un rifiuto resta un esito e non un giro rotto.
  detto <- suppressMessages(httr2::with_mocked_responses(
    function(req) httr2::response(status_code = 403L),
    mail_send(
      api_key = finti[["chiave"]], from = "m@example.org",
      to = "d@example.org", subject = "o", body = "c"
    )
  ))

  # test
  expect_false(detto[["ok"]])
  expect_equal(detto[["errors"]], "TRASPORTO_POSTA_RIFIUTATA")
})


test_that("il servizio irraggiungibile si distingue dal servizio che rifiuta", {
  # eval
  detto <- httr2::with_mocked_responses(
    function(req) stop("rete assente"),
    mail_send(
      api_key = finti[["chiave"]], from = "m@example.org",
      to = "d@example.org", subject = "o", body = "c"
    )
  )

  # test
  expect_false(detto[["ok"]])
  expect_equal(detto[["errors"]], "TRASPORTO_POSTA_NON_RAGGIUNGIBILE")
})


test_that("un rifiuto riporta le parole del servizio, non solo il suo codice", {
  # eval
  corpo <- paste0(
    '{"errors":[{"message":"The requestor\'s IP Address is not whitelisted",',
    '"field":null,"help":null}]}'
  )

  detto <- NULL
  avviso <- testthat::capture_messages(
    detto <- httr2::with_mocked_responses(
      function(req) {
        httr2::response(status_code = 403L, body = charToRaw(corpo))
      },
      mail_send(
        api_key = finti[["chiave"]], from = "m@example.org",
        to = "d@example.org", subject = "o", body = "c"
      )
    )
  )

  # test
  # Il codice del vocabolario chiuso e' cio' che la telemetria conta, e non
  # cambia. Le parole del servizio sono cio' che dice PERCHE', e vanno sullo
  # standard di errore, cioe' nel journal, dove chi diagnostica un giro sta
  # gia' guardando. Il 2026-08-27 quella stessa condizione ha dato 403 su un
  # endpoint e 401 su un altro, con dentro la stessa frase: senza questa riga
  # si va a cercare un guasto di rete.
  expect_equal(detto[["errors"]], "TRASPORTO_POSTA_RIFIUTATA")
  expect_match(avviso, "not whitelisted", fixed = TRUE, all = FALSE)
  expect_match(avviso, "403", fixed = TRUE, all = FALSE)
})


test_that("le parole del servizio non portano con se' la chiave", {
  # eval
  avviso <- testthat::capture_messages(
    httr2::with_mocked_responses(
      function(req) {
        httr2::response(
          status_code = 401L, body = charToRaw("chiave non valida")
        )
      },
      mail_send(
        api_key = finti[["chiave"]], from = "m@example.org",
        to = "d@example.org", subject = "o", body = "c"
      )
    )
  )

  # test
  # Il corpo della risposta e' del servizio e non nostro, quindi non riecheggia
  # la richiesta. Questa guardia lo verifica invece di darlo per buono, ed e' la
  # sorella di quella sull'header che `httr2` redige.
  expect_false(any(grepl(finti[["chiave"]], avviso, fixed = TRUE)))
})


test_that("un rifiuto senza corpo resta un esito, non un errore", {
  # eval
  detto <- NULL
  avviso <- testthat::capture_messages(
    detto <- httr2::with_mocked_responses(
      function(req) httr2::response(status_code = 500L),
      mail_send(
        api_key = finti[["chiave"]], from = "m@example.org",
        to = "d@example.org", subject = "o", body = "c"
      )
    )
  )

  # test
  # Un corpo assente o illeggibile -- un proxy che risponde HTML, una risposta
  # troncata -- non deve trasformare un esito in un'eccezione: sarebbe un
  # guasto nuovo introdotto dalla diagnosi che doveva renderne leggibile un
  # altro. Lo stato resta, ed e' gia' meta' della risposta.
  expect_equal(detto[["errors"]], "TRASPORTO_POSTA_RIFIUTATA")
  expect_match(avviso, "500", fixed = TRUE, all = FALSE)
})


test_that("i due messaggi nuovi portano le due lingue", {
  # eval
  riga <- riga_di_prova()
  benvenuto <- mail_welcome_message(riga, upn = "sara@ubep.unipd.it")[["body"]]
  chiave <- paste(righe_delle_chiavi(), collapse = "\n")

  # test
  expect_match(benvenuto, "\n=== ENGLISH START ===\n", fixed = TRUE)
  expect_match(chiave, "\n=== ENGLISH START ===\n", fixed = TRUE)
})


raccoglitore <- function(riesce = TRUE) {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list(
        to = to, cc = cc, subject = subject, body = body,
        attachments = attachments
      )
      if (isTRUE(riesce)) {
        list(ok = TRUE, errors = character())
      } else {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      }
    },
    mandate = function() mandate
  )
}


colonne_cambiate <- c("record_id", "outcome", "outcome_detail", "applied_as")


# riga_di_prova() sta in helper-finti.R, che il linter non legge.
# nolint start: object_usage_linter.
registro_di_prova <- function(...) {
  as.data.frame(riga_di_prova(...), stringsAsFactors = FALSE)
}
# nolint end


test_that("la mail per giro va al proprietario, non alla persona nominata", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  # eval
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@example.org"
  )

  # test
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], "cinzia@ubep.unipd.it")
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
})


test_that("un giro che simula non manda niente, e scrive tutto", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  # eval
  detto <- mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = TRUE
  )

  # test
  expect_length(posta[["mandate"]](), 0L)
  expect_equal(nrow(detto[["recapitate"]]), 1L)
})


test_that("una riga la cui mail non parte non si puo' scrivere", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = list(),
    mailer = raccoglitore(riesce = FALSE)[["mailer"]], dry_run = FALSE
  )

  # test
  expect_equal(nrow(detto[["recapitate"]]), 0L)
  expect_equal(detto[["errori"]], "TRASPORTO_POSTA_RIFIUTATA")
  expect_equal(detto[["contatori"]][["posta_fallite"]], 1L)
})


test_that("il messaggio porta l'esito di questo giro, non quello vecchio", {
  # eval
  registro <- registro_di_prova(
    outcome = "data_error", outcome_detail = "DATO_RUOLO_INESISTENTE"
  )
  changed <- registro[, colonne_cambiate, drop = FALSE]
  changed[["outcome"]] <- "applied"
  changed[["outcome_detail"]] <- ""
  posta <- raccoglitore()

  # eval
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE
  )

  # test
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(corpo, "accesso concesso.", fixed = TRUE)
  expect_false(grepl("ruolo", corpo, fixed = TRUE))
})


test_that("il messaggio nomina l'identita' che il giro ha stabilito", {
  # eval
  # A row as a referent files it and the round never worked: the identity is
  # not typed, the round resolves it.
  registro <- registro_di_prova(username = "", identity = "", outcome = "")
  changed <- registro[, colonne_cambiate, drop = FALSE]
  changed[["outcome"]] <- "applied"
  changed[["outcome_detail"]] <- ""
  posta <- raccoglitore()

  # eval
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE,
    identified = data.frame(
      record_id = "16",
      username = "sara.collaudozeta@ubep.unipd.it",
      identity = "existing",
      stringsAsFactors = FALSE
    )
  )

  # test
  # The resolution happens before the mail and is already in the register by
  # the time it leaves, so the message that says it is not established yet is
  # contradicting a value this same round wrote.
  # Only the identity the round settled, `existing` on a row never worked,
  # makes the entry say that no key comes; the register as read has none.
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(
    corpo, "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave.",
    fixed = TRUE
  )
})


test_that("una nascita produce due messaggi, a due destinatari diversi", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]]
  ))

  # eval
  detto <- mail_round(
    changed, registro, born = nati, mailer = posta[["mailer"]],
    dry_run = FALSE
  )

  # test
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 2L)
  expect_setequal(
    vapply(mandate, function(m) m[["to"]], character(1)),
    c("sara.esterna@example.org", "cinzia@ubep.unipd.it")
  )
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 1L)
})


test_that("benvenuto e chiave portano la data limite contata dalla nascita", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()
  # Born at 23:30 UTC, which in Rome is already the next day: the deadline is
  # counted from that day, and from nothing the round knows about itself.
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]], created_at = "2026-10-23T23:30:00Z"
  ))

  # eval
  mail_round(
    changed, registro, born = nati, mailer = posta[["mailer"]],
    dry_run = FALSE
  )
  mandate <- posta[["mandate"]]()
  corpo_a <- function(chi) {
    Filter(function(m) identical(m[["to"]], chi), mandate)[[1]][["body"]]
  }

  # test
  expect_match(
    corpo_a("sara.esterna@example.org"),
    "Fai il primo accesso entro il 2026-12-22.",
    fixed = TRUE
  )
  expect_match(
    corpo_a("cinzia@ubep.unipd.it"), "entro il 2026-12-22.", fixed = TRUE
  )
})


# One round that applies row 16 and makes its account, with `requested_by` and
# the owner the round settled set apart. A row filed through the Data Import
# Tool carries in `requested_by` whatever the CSV had; the owner is who the
# creation log, and the approved changes after it, say the row belongs to,
# which `identified` hands to the post. The key is an argument so the fake
# value keeps coming from `finti`.
giro_con_proprietario <- function(requested_by,
                                  owner,
                                  chiave,
                                  copy_to = NULL) {
  registro <- registro_di_prova(requested_by = requested_by)
  changed <- registro[, colonne_cambiate, drop = FALSE]
  changed[["outcome"]] <- "applied"
  changed[["outcome_detail"]] <- ""
  posta <- raccoglitore()
  detto <- mail_round(
    changed, registro,
    born = list(list(
      record_id = "16", upn = "sara@ubep.unipd.it", credential = chiave
    )),
    mailer = posta[["mailer"]], dry_run = FALSE, copy_to = copy_to,
    identified = data.frame(
      record_id = "16", username = "sara.collaudozeta@ubep.unipd.it",
      identity = "existing", owner = owner, passed = FALSE, edited_by = "",
      stringsAsFactors = FALSE
    )
  )
  mandate <- posta[["mandate"]]()
  a <- function(oggetto) {
    vapply(
      Filter(function(m) grepl(oggetto, m[["subject"]]), mandate),
      function(m) m[["to"]], character(1)
    )
  }
  list(
    detto = detto,
    tutti = vapply(mandate, function(m) m[["to"]], character(1)),
    esito = a("^\\[REDCap\\] (Senza proprietario, )?([Ff]atto|[Ii]n corso)"),
    chiave = a("^\\[REDCap\\] Chiave d'ingresso da consegnare"),
    benvenuto = a("Il tuo account UBEP")
  )
}


test_that("una riga importata per altri manda giro e chiave al proprietario", {
  # eval
  visto <- giro_con_proprietario(
    requested_by = "nominato.da.import@example.org",
    owner = "proprietaria.riga@example.org", chiave = finti[["parola"]]
  )

  # test
  # The key stays with the referent the row belongs to. An import that names
  # somebody else, the person themselves included, does not move it.
  expect_equal(visto[["esito"]], "proprietaria.riga@example.org")
  expect_equal(visto[["chiave"]], "proprietaria.riga@example.org")
  expect_equal(visto[["benvenuto"]], "sara.esterna@example.org")
  expect_false("nominato.da.import@example.org" %in% visto[["tutti"]])
  expect_equal(visto[["detto"]][["contatori"]][["credenziali_recapitate"]], 1L)
})


test_that("una riga importata senza requested_by non perde la chiave", {
  # eval
  visto <- giro_con_proprietario(
    requested_by = "", owner = "proprietaria.riga@example.org",
    chiave = finti[["parola"]]
  )

  # test
  # Sent to the empty field, the key had no recipient: the account was born
  # and nobody could get into it, and the outcome stayed out of the register.
  expect_equal(visto[["esito"]], "proprietaria.riga@example.org")
  expect_equal(visto[["chiave"]], "proprietaria.riga@example.org")
  expect_equal(visto[["detto"]][["contatori"]][["credenziali_recapitate"]], 1L)
  expect_equal(visto[["detto"]][["contatori"]][["credenziali_perse"]], 0L)
  expect_false("POSTA_SENZA_DESTINATARIO" %in% visto[["detto"]][["errori"]])
  expect_false("POSTA_CREDENZIALE_PERSA" %in% visto[["detto"]][["errori"]])
  expect_equal(nrow(visto[["detto"]][["recapitate"]]), 1L)
})


test_that("una riga del modulo, dove i due coincidono, resta com'era", {
  # eval
  visto <- giro_con_proprietario(
    requested_by = "referente.modulo@example.org",
    owner = "referente.modulo@example.org", chiave = finti[["parola"]]
  )

  # test
  expect_equal(visto[["esito"]], "referente.modulo@example.org")
  expect_equal(visto[["chiave"]], "referente.modulo@example.org")
  expect_equal(visto[["benvenuto"]], "sara.esterna@example.org")
})


test_that("la chiave non va a nessuno che non sia il proprietario stabilito", {
  # eval
  visto <- giro_con_proprietario(
    requested_by = "nominato.da.import@example.org", owner = "",
    chiave = finti[["parola"]], copy_to = "it@example.org"
  )

  # test
  expect_length(visto[["chiave"]], 0L)
  expect_false("nominato.da.import@example.org" %in% visto[["tutti"]])
  expect_equal(visto[["detto"]][["contatori"]][["credenziali_perse"]], 1L)
  expect_true("POSTA_CREDENZIALE_PERSA" %in% visto[["detto"]][["errori"]])
})


test_that("il benvenuto porta l'indirizzo dell'istanza della sua riga", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]]
  ))

  # eval
  mail_round(
    changed, registro, born = nati, mailer = posta[["mailer"]],
    dry_run = FALSE,
    hosts = c(edc10 = "edc10.example.org/redcap", edc12 = "edc12.example.org")
  )

  # test
  mandate <- posta[["mandate"]]()
  a <- function(chi) {
    Filter(function(m) identical(m[["to"]], chi), mandate)[[1L]][["body"]]
  }
  benvenuto <- a("sara.esterna@example.org")
  chiave <- a("cinzia@ubep.unipd.it")
  expect_match(
    benvenuto, "REDCap si apre da: https://edc10.example.org/redcap/",
    fixed = TRUE
  )
  expect_false(grepl("edc12", benvenuto, fixed = TRUE))
  # The message with the key carries no context, and an address is context:
  # with it, a key that leaked would come with the door it opens.
  expect_false(grepl("example.org", chiave, fixed = TRUE))
  expect_false(grepl("https://", chiave, fixed = TRUE))
  expect_false(grepl("edc10", chiave, fixed = TRUE))
})


test_that("un'istanza che l'inventario non conosce non ferma il benvenuto", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]]
  ))

  for (hosts in list(NULL, c(edc12 = "edc12.example.org"))) {
    posta <- raccoglitore()

    # eval
    mail_round(
      changed, registro, born = nati, mailer = posta[["mailer"]],
      dry_run = FALSE, hosts = hosts
    )

    # test
    benvenuto <- Filter(
      function(m) identical(m[["to"]], "sara.esterna@example.org"),
      posta[["mandate"]]()
    )
    expect_length(benvenuto, 1L)
    expect_false(
      grepl("REDCap si apre da", benvenuto[[1L]][["body"]], fixed = TRUE)
    )
  }
})


test_that("una chiave d'ingresso non recapitata ha un codice suo", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]]
  ))

  # eval
  detto <- mail_round(
    changed, registro, born = nati,
    mailer = raccoglitore(riesce = FALSE)[["mailer"]], dry_run = FALSE
  )

  # test
  expect_true("POSTA_CREDENZIALE_PERSA" %in% detto[["errori"]])
  expect_equal(detto[["contatori"]][["credenziali_perse"]], 1L)
})


# A mailer that fails for one recipient only, so a test can lose the welcome
# and keep the key, or the other way round.
rifiuta_a <- function(chi) {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list(to = to, subject = subject)
      if (identical(to, chi)) {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      } else {
        list(ok = TRUE, errors = character())
      }
    },
    mandate = function() mandate
  )
}


nascita_di_prova <- function(credential, record_id = "16") {
  list(list(
    record_id = record_id, upn = "sara@ubep.unipd.it", credential = credential
  ))
}


test_that("un benvenuto recapitato si conta, accanto alla chiave", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = raccoglitore()[["mailer"]], dry_run = FALSE
  )

  # test
  conto <- detto[["contatori"]]
  expect_equal(conto[["benvenuti_recapitati"]], 1L)
  expect_equal(conto[["benvenuti_persi"]], 0L)
  expect_equal(conto[["credenziali_recapitate"]], 1L)
  expect_equal(conto[["credenziali_perse"]], 0L)
  # Not added to the outcome messages: those have a next round, and these two
  # do not.
  expect_equal(conto[["posta_partite"]], 0L)
  expect_equal(conto[["posta_fallite"]], 0L)
  expect_equal(detto[["errori"]], character())
})


test_that("un benvenuto non recapitato ha un codice suo", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = rifiuta_a("sara.esterna@example.org")[["mailer"]],
    dry_run = FALSE
  )

  # test
  # The code alone, as for the key: the transport's word is in the journal,
  # and this string reaches the telemetry record.
  conto <- detto[["contatori"]]
  expect_equal(detto[["errori"]], "POSTA_BENVENUTO_PERSO")
  expect_equal(conto[["benvenuti_persi"]], 1L)
  expect_equal(conto[["benvenuti_recapitati"]], 0L)
  expect_equal(conto[["credenziali_recapitate"]], 1L)
  expect_equal(conto[["credenziali_perse"]], 0L)
  expect_equal(conto[["posta_fallite"]], 0L)
})


test_that("un benvenuto senza destinatario e' un benvenuto perso", {
  # eval
  registro <- registro_di_prova(contact_email = "")
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = posta[["mailer"]], dry_run = FALSE
  )

  # test
  expect_length(posta[["mandate"]](), 1L)
  expect_equal(detto[["errori"]], "POSTA_BENVENUTO_PERSO")
  expect_equal(detto[["contatori"]][["benvenuti_persi"]], 1L)
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 1L)
})


test_that("benvenuto e chiave persi insieme si contano tutti e due", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = raccoglitore(riesce = FALSE)[["mailer"]], dry_run = FALSE
  )

  # test
  conto <- detto[["contatori"]]
  expect_equal(
    detto[["errori"]], c("POSTA_BENVENUTO_PERSO", "POSTA_CREDENZIALE_PERSA")
  )
  expect_equal(conto[["benvenuti_persi"]], 1L)
  expect_equal(conto[["credenziali_perse"]], 1L)
  expect_equal(conto[["benvenuti_recapitati"]], 0L)
  expect_equal(conto[["credenziali_recapitate"]], 0L)
})


test_that("una nascita senza riga nel registro perde benvenuto e chiave", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[0, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  # eval
  detto <- mail_round(
    changed, registro,
    born = nascita_di_prova(finti[["parola"]], record_id = "99"),
    mailer = posta[["mailer"]], dry_run = FALSE
  )

  # test
  # Neither message has anybody to go to, and both are lost the same way.
  expect_length(posta[["mandate"]](), 0L)
  expect_equal(
    detto[["errori"]], c("POSTA_BENVENUTO_PERSO", "POSTA_CREDENZIALE_PERSA")
  )
  expect_equal(detto[["contatori"]][["benvenuti_persi"]], 1L)
  expect_equal(detto[["contatori"]][["credenziali_perse"]], 1L)
})


test_that("un benvenuto perso non si ritenta, e non trattiene nessuna riga", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = rifiuta_a("sara.esterna@example.org")[["mailer"]],
    dry_run = FALSE
  )

  # test
  # The account is already born and the round does not create it twice, so
  # the next round has no occasion to send the welcome again. Holding the row
  # back would not bring it back: it would only stop the outcome being written.
  expect_equal(nrow(detto[["recapitate"]]), 1L)
  expect_equal(detto[["errori"]], "POSTA_BENVENUTO_PERSO")
  expect_equal(detto[["contatori"]][["posta_partite"]], 1L)
})


test_that("un giro che simula o non manda porta i sei contatori a zero", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]

  # eval
  detto <- mail_round(
    changed, registro, born = nascita_di_prova(finti[["parola"]]),
    mailer = raccoglitore()[["mailer"]], dry_run = TRUE, granted = "16"
  )

  # test
  for (campo in c(
    "benvenuti_recapitati", "benvenuti_persi",
    "credenziali_recapitate", "credenziali_perse",
    "accessi_recapitati", "accessi_persi"
  )) {
    expect_identical(detto[["contatori"]][[campo]], 0L)
  }
})


test_that("il dirottamento sostituisce i destinatari e lo dichiara nel corpo", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  # eval
  detto <- mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, redirect_to = "corrado@example.org",
    copy_to = "it@example.org"
  )

  # test
  mandata <- posta[["mandate"]]()[[1L]]
  expect_equal(mandata[["to"]], "corrado@example.org")
  expect_null(mandata[["cc"]])
  expect_match(mandata[["body"]], "cinzia@ubep.unipd.it", fixed = TRUE)
  expect_true(detto[["contatori"]][["posta_dirottata"]])
})


test_that("ogni esito va al proprietario, mai a requested_by", {
  # eval
  riga <- list(
    record_id = "42", requested_by = "nominato.da.import@example.org",
    owner = "proprietaria.riga@example.org"
  )

  # test
  # `requested_by` is what `@USERNAME` wrote on the form, and what the CSV
  # carried on an import: the Data Import Tool writes it verbatim. The owner is
  # settled from the log, so every outcome goes there and not only the held
  # one, and there is no fallback: after a hand-over it would write to a
  # former owner.
  for (esito in outcome_vocabulary()) {
    expect_equal(
      mail_referent(c(riga, outcome = esito)), "proprietaria.riga@example.org"
    )
  }
  expect_equal(mail_referent(c(riga[1:2], owner = "")), "")
  expect_equal(
    mail_referent(list(
      record_id = "42", creator = "creatrice.riga@example.org",
      requested_by = "nominato.da.import@example.org"
    )),
    ""
  )
  expect_equal(
    mail_referent(list(record_id = "42", requested_by = NA, owner = NA)), ""
  )
})


test_that("senza proprietario la mail per giro va solo a IT, e lo dice", {
  # eval
  registro <- registro_di_prova(owner = "")
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()
  detto <- mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@example.org"
  )

  # test
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], "it@example.org")
  expect_null(mandate[[1L]][["cc"]])
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "Il canale non ha stabilito il proprietario di questa richiesta: ",
      "questa mail va solo a IT."
    ),
    fixed = TRUE
  )
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "The channel couldn't establish who owns this request: this e-mail ",
      "goes to IT only."
    ),
    fixed = TRUE
  )
  expect_equal(nrow(detto[["recapitate"]]), 1L)

  # eval
  senza_it <- mail_round(
    changed, registro, born = list(), mailer = raccoglitore()[["mailer"]],
    dry_run = FALSE
  )

  # test
  expect_equal(nrow(senza_it[["recapitate"]]), 0L)
  expect_true("POSTA_SENZA_DESTINATARIO" %in% senza_it[["errori"]])
})


test_that("il giro mette nel messaggio il sigillo che la riga vale adesso", {
  # eval
  registro <- registro_di_prova(outcome = "held")
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()

  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]

  # test
  # The current seal is computed from the row and stored nowhere, so it exists
  # only here. `register` is the register as read, which is exactly the frame
  # the seal has to be computed from: computing it from what the round has
  # been rewriting would hand the referent a value for a row that no longer
  # matches what they are looking at.
  expect_true(grepl(request_seal(registro), corpo, fixed = TRUE))
})


test_that("il sigillo del messaggio porta lo username che il giro ha appena scritto", { # nolint: line_length_linter.
  # eval
  registro <- registro_di_prova(outcome = "held", username = "")
  changed <- registro[, colonne_cambiate, drop = FALSE]
  posta <- raccoglitore()
  risolto <- registro
  risolto[["username"]] <- "mario.rossi@ubep.unipd.it"

  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE,
    identified = data.frame(
      record_id = registro[["record_id"]],
      username = "mario.rossi@ubep.unipd.it", identity = "existing",
      stringsAsFactors = FALSE
    )
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]

  # test
  # The round writes the username it resolved through its own door before the
  # message leaves, and `username` is inside the seal. By the time the
  # referent pastes the value the row holds the resolved name, so the seal
  # computed from the row as read would never match it.
  expect_true(grepl(request_seal(risolto), corpo, fixed = TRUE))
  expect_false(grepl(request_seal(registro), corpo, fixed = TRUE))
})


test_that("la mail di accesso va alla persona e a nessun altro", {
  registro <- registro_di_prova()
  posta <- raccoglitore()
  detto <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE,
    copy_to = "it@example.org", granted = "16"
  )
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], "sara.esterna@example.org")
  expect_null(mandate[[1L]][["cc"]])
  expect_true(startsWith(
    mandate[[1L]][["subject"]], "[REDCap] Hai accesso al progetto"
  ))
  expect_identical(detto[["contatori"]][["accessi_recapitati"]], 1L)
  expect_identical(detto[["contatori"]][["accessi_persi"]], 0L)
})


test_that("una mail di accesso persa ha un codice suo e non si ritenta", {
  registro <- registro_di_prova()
  posta <- rifiuta_a("sara.esterna@example.org")
  detto <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE, granted = "16"
  )
  expect_length(posta[["mandate"]](), 1L)
  expect_equal(detto[["errori"]], "POSTA_ACCESSO_PERSA")
  expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
  expect_identical(detto[["contatori"]][["posta_fallite"]], 0L)
})


test_that("senza indirizzo o senza riga la mail di accesso e' persa", {
  senza <- registro_di_prova(contact_email = "")
  posta <- raccoglitore()
  a <- mail_round(
    senza[0, colonne_cambiate, drop = FALSE], senza, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE, granted = "16"
  )
  b <- mail_round(
    senza[0, colonne_cambiate, drop = FALSE], senza, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE, granted = "99"
  )
  expect_length(posta[["mandate"]](), 0L)
  expect_equal(c(a[["errori"]], b[["errori"]]), rep("POSTA_ACCESSO_PERSA", 2L))
  for (detto in list(a, b)) {
    expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
    expect_identical(detto[["contatori"]][["accessi_recapitati"]], 0L)
  }
})


test_that("benvenuto e accesso nello stesso giro: prima il benvenuto", {
  registro <- registro_di_prova()
  posta <- raccoglitore()
  mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro,
    born = nascita_di_prova(finti[["parola"]]), mailer = posta[["mailer"]],
    dry_run = FALSE, granted = "16"
  )
  oggetti <- vapply(posta[["mandate"]](), `[[`, "", "subject")
  expect_lt(
    grep("Il tuo account UBEP", oggetti),
    grep("Hai accesso al progetto", oggetti)
  )
})


test_that("la mail di accesso si dirotta e non parte in simulazione", {
  registro <- registro_di_prova()
  posta <- raccoglitore()
  mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE,
    redirect_to = "prova@example.org", granted = "16"
  )
  expect_equal(posta[["mandate"]]()[[1L]][["to"]], "prova@example.org")
  expect_match(posta[["mandate"]]()[[1L]][["body"]], "^\\[PROVA\\]")
  finta <- raccoglitore()
  simulato <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = finta[["mailer"]], dry_run = TRUE, granted = "16"
  )
  expect_length(finta[["mandate"]](), 0L)
  expect_identical(simulato[["contatori"]][["accessi_recapitati"]], 0L)
})


# The access message of a row whose contact is the person's UBEP address, the
# UPN by decision 12. `identified` carries what the sweep read on the account
# the row resolved to: `mailbox`, its `mail`, and `external`, its first
# address outside the tenant's domain.
accesso_interno <- function(mailbox = "",
                            external = "",
                            owner = "cinzia@ubep.unipd.it",
                            contact_email = "sara.collaudozeta@ubep.unipd.it",
                            copy_to = "it@example.org",
                            redirect_to = NULL) {
  registro <- registro_di_prova(contact_email = contact_email)
  posta <- raccoglitore()
  detto <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE,
    copy_to = copy_to, redirect_to = redirect_to, granted = "16",
    identified = data.frame(
      record_id = "16", username = "sara.collaudozeta@ubep.unipd.it",
      identity = "existing", owner = owner,
      mailbox = mailbox, external = external,
      stringsAsFactors = FALSE
    )
  )
  list(mandate = posta[["mandate"]](), detto = detto)
}


test_that("un recapito interno manda l'accesso alla casella e all'esterno insieme", { # nolint: line_length_linter.
  # eval
  esito <- accesso_interno(
    mailbox = "sara.collaudozeta@ubep.unipd.it",
    external = "sara.privata@example.org"
  )

  # test
  # One message, two recipients: the person reads it wherever they read.
  expect_length(esito[["mandate"]], 1L)
  expect_equal(
    esito[["mandate"]][[1L]][["to"]],
    c("sara.collaudozeta@ubep.unipd.it", "sara.privata@example.org")
  )
  expect_null(esito[["mandate"]][[1L]][["cc"]])
  expect_match(
    esito[["mandate"]][[1L]][["body"]], "^Ciao Sara // Hi Sara", perl = TRUE
  )
  expect_identical(esito[["detto"]][["contatori"]][["accessi_recapitati"]], 1L)
})


test_that("con una sola delle due l'accesso va a quella", {
  # eval
  casella <- accesso_interno(mailbox = "sara.collaudozeta@ubep.unipd.it")
  esterno <- accesso_interno(external = "sara.privata@example.org")

  # test
  expect_equal(
    casella[["mandate"]][[1L]][["to"]], "sara.collaudozeta@ubep.unipd.it"
  )
  expect_equal(esterno[["mandate"]][[1L]][["to"]], "sara.privata@example.org")
})


test_that("la casella uguale all'esterno riceve l'accesso una volta sola", {
  # eval
  esito <- accesso_interno(
    mailbox = "Sara.Privata@example.org", external = "sara.privata@example.org "
  )

  # test
  # The mail service refuses a personalization that names the same address
  # twice, and the person would read the message twice.
  expect_length(esito[["mandate"]], 1L)
  expect_equal(esito[["mandate"]][[1L]][["to"]], "Sara.Privata@example.org")
})


test_that("senza casella ne' esterno l'accesso va al referente, nella mail per giro", { # nolint: line_length_linter.
  # eval
  esito <- accesso_interno()
  messaggio <- esito[["mandate"]][[1L]]

  # test
  # Never to the UPN alone: without a mailbox the tenant refuses it, and the
  # mail service then drops every later message to it in silence. The row
  # is not among the changed ones and enters the referent's mail all the
  # same, as an access to tell the person, IT in copy.
  expect_length(esito[["mandate"]], 1L)
  expect_equal(messaggio[["to"]], "cinzia@ubep.unipd.it")
  expect_equal(messaggio[["cc"]], "it@example.org")
  expect_match(messaggio[["subject"]], "^\\[REDCap\\] Serve un tuo intervento")
  expect_match(
    messaggio[["body"]],
    paste0(
      "- Richiesta 16: Sara Collaudozeta, edc10 progetto 29, collaudo-canale: ",
      "accesso concesso, ma il suo account non ha una casella di posta"
    ),
    fixed = TRUE
  )
  expect_match(messaggio[["body"]], "Avvisa tu la persona", fixed = TRUE)
  expect_match(
    messaggio[["body"]], "Please tell the person yourself", fixed = TRUE
  )
  # Recapitato: the referent is who the message is for now.
  expect_identical(esito[["detto"]][["contatori"]][["accessi_recapitati"]], 1L)
  expect_identical(esito[["detto"]][["contatori"]][["accessi_persi"]], 0L)
  expect_identical(esito[["detto"]][["contatori"]][["posta_partite"]], 0L)
  expect_equal(esito[["detto"]][["errori"]], character())
})


test_that("senza casella, esterno ne' proprietario l'accesso va a IT e lo dice", { # nolint: line_length_linter.
  # eval
  esito <- accesso_interno(owner = "")
  messaggio <- esito[["mandate"]][[1L]]

  # test
  expect_length(esito[["mandate"]], 1L)
  expect_equal(messaggio[["to"]], "it@example.org")
  expect_null(messaggio[["cc"]])
  expect_match(
    messaggio[["subject"]], "^\\[REDCap\\] Senza proprietario, serve"
  )
  expect_match(
    messaggio[["body"]],
    "Il canale non ha stabilito il proprietario di questa richiesta",
    fixed = TRUE
  )
  expect_match(messaggio[["body"]], "Avvisa tu la persona", fixed = TRUE)
  expect_identical(esito[["detto"]][["contatori"]][["accessi_recapitati"]], 1L)
})


test_that("un recapito esterno riceve l'accesso come prima, qualunque casella abbia l'account", { # nolint: line_length_linter.
  # eval
  esito <- accesso_interno(
    contact_email = "sara.esterna@example.org",
    mailbox = "sara.collaudozeta@ubep.unipd.it",
    external = "sara.privata@example.org"
  )

  # test
  expect_length(esito[["mandate"]], 1L)
  expect_equal(esito[["mandate"]][[1L]][["to"]], "sara.esterna@example.org")
  expect_match(
    esito[["mandate"]][[1L]][["body"]], "^Ciao Sara // Hi Sara", perl = TRUE
  )
})


test_that("redirect_to vince anche sui destinatari dell'accesso interno", {
  # eval
  due <- accesso_interno(
    mailbox = "sara.collaudozeta@ubep.unipd.it",
    external = "sara.privata@example.org",
    redirect_to = "prova@example.org"
  )
  referente <- accesso_interno(redirect_to = "prova@example.org")

  # test
  expect_equal(due[["mandate"]][[1L]][["to"]], "prova@example.org")
  expect_match(
    due[["mandate"]][[1L]][["body"]],
    paste0(
      "[PROVA] Sarebbe andato a: sara.collaudozeta@ubep.unipd.it, ",
      "sara.privata@example.org\n"
    ),
    fixed = TRUE
  )
  expect_equal(referente[["mandate"]][[1L]][["to"]], "prova@example.org")
  expect_match(
    referente[["mandate"]][[1L]][["body"]],
    "[PROVA] Sarebbe andato a: cinzia@ubep.unipd.it\n", fixed = TRUE
  )
})


test_that("il servizio di posta riceve piu' destinatari in un messaggio solo", {
  # eval
  catturata <- NULL
  detto <- httr2::with_mocked_responses(
    function(req) {
      catturata <<- req # nolint: assignment_linter.
      httr2::response(status_code = 202L)
    },
    mail_send(
      api_key = finti[["chiave"]], from = "mittente@example.org",
      to = c("uno@example.org", "due@example.org"),
      subject = "oggetto", body = "corpo"
    )
  )
  inviato <- httr2::req_get_body(catturata)

  # test
  expect_true(detto[["ok"]])
  expect_length(inviato[["personalizations"]], 1L)
  expect_equal(
    vapply(inviato[["personalizations"]][[1L]][["to"]], `[[`, "", "email"),
    c("uno@example.org", "due@example.org")
  )
})


# A mailer that refuses a message with more than one recipient, as the mail
# service does when one address of a personalization is not valid, and takes
# one with a single recipient unless `anche_uno` says otherwise.
rifiuta_i_molti <- function(anche_uno = FALSE) {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, cc = cc, subject = subject, body = body
      )
      if (length(to) > 1L || isTRUE(anche_uno)) {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      } else {
        list(ok = TRUE, errors = character())
      }
    },
    mandate = function() mandate
  )
}


interno_di_prova <- "sara.collaudozeta@ubep.unipd.it"


accesso_ritentato <- function(posta,
                              mailbox,
                              external,
                              contact_email = interno_di_prova) {
  registro <- registro_di_prova(contact_email = contact_email)
  mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE,
    copy_to = "it@example.org", granted = "16",
    identified = data.frame(
      record_id = "16", username = "sara.collaudozeta@ubep.unipd.it",
      identity = "existing", owner = "cinzia@ubep.unipd.it",
      mailbox = mailbox, external = external, stringsAsFactors = FALSE
    )
  )
}


test_that("rifiutato a due destinatari, l'accesso si ritenta alla sola casella", { # nolint: line_length_linter.
  # eval
  posta <- rifiuta_i_molti()
  detto <- accesso_ritentato(
    posta, "sara.collaudozeta@ubep.unipd.it", "sara.privata@example.org"
  )
  mandate <- posta[["mandate"]]()

  # test
  # The mailbox is the recipient the message reached before the external
  # address existed for it, so a refusal of the two must not cost it.
  expect_length(mandate, 2L)
  expect_equal(
    mandate[[1L]][["to"]],
    c("sara.collaudozeta@ubep.unipd.it", "sara.privata@example.org")
  )
  expect_equal(mandate[[2L]][["to"]], "sara.collaudozeta@ubep.unipd.it")
  expect_equal(mandate[[2L]][["body"]], mandate[[1L]][["body"]])
  expect_identical(detto[["contatori"]][["accessi_recapitati"]], 1L)
  expect_identical(detto[["contatori"]][["accessi_persi"]], 0L)
  expect_equal(detto[["errori"]], character())
})


test_that("rifiutato anche alla casella, l'accesso e' perso una volta sola", {
  # eval
  posta <- rifiuta_i_molti(anche_uno = TRUE)
  detto <- accesso_ritentato(
    posta, "sara.collaudozeta@ubep.unipd.it", "sara.privata@example.org"
  )

  # test
  expect_length(posta[["mandate"]](), 2L)
  expect_identical(detto[["contatori"]][["accessi_recapitati"]], 0L)
  expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
  expect_equal(detto[["errori"]], "POSTA_ACCESSO_PERSA")
})


test_that("un invio a un destinatario solo che fallisce non si ritenta", {
  # eval
  # The external address alone, the mailbox alone, and a contact outside the
  # domain on an account that has a mailbox: one recipient each, so nothing
  # to fall back to, and the contact outside the domain stays as it was.
  casi <- list(
    list(mailbox = "", external = "sara.privata@example.org"),
    list(mailbox = "sara.collaudozeta@ubep.unipd.it", external = ""),
    list(
      mailbox = "sara.collaudozeta@ubep.unipd.it",
      external = "sara.privata@example.org",
      contact_email = "sara.esterna@example.org"
    )
  )

  for (caso in casi) {
    posta <- rifiuta_i_molti(anche_uno = TRUE)
    detto <- do.call(accesso_ritentato, c(list(posta), caso))

    # test
    expect_length(posta[["mandate"]](), 1L)
    expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
    expect_equal(detto[["errori"]], "POSTA_ACCESSO_PERSA")
  }
})


# What the round did not read is not what the account does not have. A row
# whose addresses `identified` does not carry, or that `identified` does not
# hold, has nobody the round knows to write to; sent to the referent, the
# message would tell them the account has neither a mailbox nor an external
# address, which nobody checked.
test_that("senza gli indirizzi letti la mail di accesso di un interno e' persa, non mandata al referente", { # nolint: line_length_linter.
  # eval
  registro <- registro_di_prova(contact_email = interno_di_prova)
  manda <- function(identified) {
    posta <- raccoglitore()
    detto <- mail_round(
      registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
      mailer = posta[["mailer"]], dry_run = FALSE,
      copy_to = "it@example.org", granted = "16", identified = identified
    )
    list(mandate = posta[["mandate"]](), detto = detto)
  }
  casi <- list(
    senza_colonne = data.frame(
      record_id = "16", username = interno_di_prova, identity = "existing",
      owner = "cinzia@ubep.unipd.it", stringsAsFactors = FALSE
    ),
    senza_riga = data.frame(
      record_id = "99", username = interno_di_prova, identity = "existing",
      owner = "cinzia@ubep.unipd.it", mailbox = "", external = "",
      stringsAsFactors = FALSE
    ),
    senza_identified = NULL
  )

  for (nome in names(casi)) {
    esito <- manda(casi[[nome]])

    # test
    expect_length(esito[["mandate"]], 0L)
    expect_identical(
      esito[["detto"]][["contatori"]][["accessi_persi"]], 1L, info = nome
    )
    expect_identical(
      esito[["detto"]][["contatori"]][["accessi_recapitati"]], 0L, info = nome
    )
    expect_equal(esito[["detto"]][["errori"]], "POSTA_ACCESSO_PERSA")
  }
})


test_that("i campi assenti non sono campi vuoti", {
  # eval
  riga <- riga_di_prova(contact_email = interno_di_prova)
  letti <- utils::modifyList(riga, list(mailbox = "", external = ""))

  # test
  # NULL is "the round did not say", character(0) is "the account has none".
  expect_null(mail_access_recipients(riga))
  expect_null(mail_access_recipients(utils::modifyList(
    riga, list(mailbox = "sara.collaudozeta@ubep.unipd.it")
  )))
  expect_identical(mail_access_recipients(letti), character())
  # A contact outside the domain needs neither field.
  expect_identical(
    mail_access_recipients(riga_di_prova()), "sara.esterna@example.org"
  )
})


# A mailer that answers each call with the next answer of its script, and
# repeats the last one past its end.
posta_a_copione <- function(...) {
  risposte <- list(...)
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, cc = cc, subject = subject, body = body
      )
      risposte[[min(length(mandate), length(risposte))]]
    },
    mandate = function() mandate
  )
}


test_that("un trasporto non raggiungibile non fa ritentare la casella", {
  # eval
  # The connection can fail after the service has taken the message: a 202
  # nobody read. A second send would deliver it to the mailbox twice.
  posta <- posta_a_copione(
    list(ok = FALSE, errors = "TRASPORTO_POSTA_NON_RAGGIUNGIBILE"),
    list(ok = TRUE, errors = character())
  )
  detto <- accesso_ritentato(
    posta, interno_di_prova, "sara.privata@example.org"
  )

  # test
  expect_length(posta[["mandate"]](), 1L)
  expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
  expect_identical(detto[["contatori"]][["accessi_recapitati"]], 0L)
  expect_equal(detto[["errori"]], "POSTA_ACCESSO_PERSA")
})


test_that("con redirect_to un rifiuto non si ritenta", {
  # eval
  # Redirected, the message has one recipient, the test address: a refusal
  # of it cannot come from the external address, and a second send would go
  # to the same test address again.
  posta <- posta_a_copione(
    list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA"),
    list(ok = TRUE, errors = character())
  )
  registro <- registro_di_prova(contact_email = interno_di_prova)
  detto <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE,
    redirect_to = "prova@example.org", copy_to = "it@example.org",
    granted = "16",
    identified = data.frame(
      record_id = "16", username = interno_di_prova, identity = "existing",
      owner = "cinzia@ubep.unipd.it", mailbox = interno_di_prova,
      external = "sara.privata@example.org", stringsAsFactors = FALSE
    )
  )

  # test
  expect_length(posta[["mandate"]](), 1L)
  expect_equal(posta[["mandate"]]()[[1L]][["to"]], "prova@example.org")
  expect_identical(detto[["contatori"]][["accessi_persi"]], 1L)
  expect_equal(detto[["errori"]], "POSTA_ACCESSO_PERSA")
})


test_that("il benvenuto e la mail di accesso salutano anche senza nome", {
  # eval
  saluti <- function(nome) {
    corpi <- list(
      welcome = mail_welcome_message(
        riga_di_prova(first_name = nome),
        upn = "sara.collaudozeta@ubep.unipd.it"
      )[["body"]],
      access = mail_access_message(riga_di_prova(first_name = nome))[["body"]]
    )
    lapply(corpi, function(corpo) {
      righe <- strsplit(corpo, "\n", fixed = TRUE)[[1L]]
      c(
        saluto = righe[[1L]]
      )
    })
  }

  # test
  for (nome in list(NA_character_, "", "  ", "\n ")) {
    for (messaggio in saluti(nome)) {
      expect_identical(
        messaggio, c(saluto = "Ciao // Hi (English below)"),
        info = format(nome)
      )
    }
  }
})


test_that("il benvenuto e la mail di accesso non spezzano il saluto", {
  # eval
  saluti <- function(nome) {
    corpi <- list(
      welcome = mail_welcome_message(
        riga_di_prova(first_name = nome),
        upn = "sara.collaudozeta@ubep.unipd.it"
      )[["body"]],
      access = mail_access_message(riga_di_prova(first_name = nome))[["body"]]
    )
    lapply(corpi, function(corpo) {
      righe <- strsplit(corpo, "\n", fixed = TRUE)[[1L]]
      c(
        saluto = righe[[1L]]
      )
    })
  }

  # test
  for (nome in c("Anna\nMaria", "Anna   Maria", " Anna\t\r\nMaria ")) {
    for (messaggio in saluti(nome)) {
      expect_identical(
        messaggio,
        c(saluto = "Ciao Anna Maria // Hi Anna Maria (English below)"),
        info = format(nome)
      )
    }
  }
})


# --- gli allegati del benvenuto (0.31.0) ------------------------------------

# What was approved, written here again on purpose and not read from the code:
# the work instruction on the first sign-in, version 01.00, in the two
# languages. Changing the attached document asks for changing this table too,
# in the same commit.
allegati_approvati <- list(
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


sha256_di <- function(path) {
  unclass(as.character(
    openssl::sha256(readBin(path, "raw", file.size(path)))
  ))
}


# A folder holding the two approved files, copied from the installed ones, to
# be spoiled one at a time.
cartella_degli_allegati <- function() {
  cartella <- withr::local_tempdir(.local_envir = parent.frame())
  origine <- system.file("extdata", "benvenuto", package = "ubep.azure")
  file.copy(list.files(origine, full.names = TRUE), cartella)
  cartella
}


test_that("il benvenuto porta i due allegati approvati, e nessun altro", {
  # eval
  messaggio <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )
  allegati <- messaggio[["attachments"]]

  # test
  # Name, type and content, one by one: a welcome that leaves without them,
  # or with another version of the document, is the failure this guards.
  expect_length(allegati, length(allegati_approvati))
  for (k in seq_along(allegati_approvati)) {
    approvato <- allegati_approvati[[k]]
    expect_identical(allegati[[k]][["name"]], approvato[["name"]])
    expect_identical(allegati[[k]][["type"]], approvato[["type"]])
    expect_true(file.exists(allegati[[k]][["path"]]))
    expect_identical(sha256_di(allegati[[k]][["path"]]), approvato[["sha256"]])
  }
})


test_that("i file installati sono quelli approvati", {
  # eval
  cartella <- system.file("extdata", "benvenuto", package = "ubep.azure")

  # test
  for (approvato in allegati_approvati) {
    percorso <- file.path(cartella, approvato[["file"]])
    expect_true(file.exists(percorso), info = approvato[["file"]])
    expect_identical(
      sha256_di(percorso), approvato[["sha256"]], info = approvato[["file"]]
    )
  }
})


test_that("la verifica degli allegati passa con i file approvati", {
  # eval
  cartella <- cartella_degli_allegati()

  # test
  expect_no_error(mail_welcome_attachments_check(cartella))
  expect_no_error(mail_welcome_attachments_check())
})


test_that("la verifica degli allegati nomina il file che manca", {
  # eval
  cartella <- cartella_degli_allegati()
  file.remove(file.path(cartella, allegati_approvati[[2L]][["file"]]))

  # test
  expect_error(
    mail_welcome_attachments_check(cartella),
    allegati_approvati[[2L]][["file"]], fixed = TRUE
  )
})


test_that("la verifica degli allegati nomina il file diverso dall'approvato", {
  # eval
  cartella <- cartella_degli_allegati()
  percorso <- file.path(cartella, allegati_approvati[[1L]][["file"]])
  writeBin(
    c(readBin(percorso, "raw", file.size(percorso)), as.raw(0L)), percorso
  )

  # test
  expect_error(
    mail_welcome_attachments_check(cartella),
    allegati_approvati[[1L]][["file"]], fixed = TRUE
  )
})


test_that("la verifica degli allegati nomina il file che non si legge", {
  # eval
  # A folder where the file should be: it exists, and reading it fails with a
  # message that names no file, which the runner would repeat as it is.
  cartella <- cartella_degli_allegati()
  percorso <- file.path(cartella, allegati_approvati[[1L]][["file"]])
  file.remove(percorso)
  dir.create(percorso)
  detto <- tryCatch(
    mail_welcome_attachments_check(cartella),
    error = function(e) conditionMessage(e)
  )

  # test
  expect_type(detto, "character")
  expect_match(detto, allegati_approvati[[1L]][["file"]], fixed = TRUE)
})


test_that("senza la cartella installata la verifica si ferma", {
  # eval
  vuota <- withr::local_tempdir()

  # test
  expect_error(
    mail_welcome_attachments_check(vuota),
    allegati_approvati[[1L]][["file"]], fixed = TRUE
  )
})


test_that("il benvenuto nomina gli allegati, in ogni lingua, fuori dai passi", {
  # eval
  detto <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["body"]]

  # test
  expect_match(
    detto,
    paste0(
      "I passi sono nelle istruzioni allegate (UBEP-WI_004b), in italiano e ",
      "in inglese."
    ),
    fixed = TRUE
  )
  expect_match(
    detto,
    paste0(
      "The steps are in the attached instructions (UBEP-WI_004b), in Italian ",
      "and English."
    ),
    fixed = TRUE
  )
  # Not an item of the steps: those stay three per language.
  righe <- strsplit(detto, "\n", fixed = TRUE)[[1L]]
  expect_false(any(grepl("^- .*allegato|^- .*Attached", righe)))
})


test_that("le altre mail non portano allegati", {
  # eval
  riga <- riga_di_prova()

  # test
  expect_null(mail_round_message(list(mail_round_line(
    c(riga, outcome_before = "")
  )))[["attachments"]])
  expect_null(mail_keys_message(data.frame(
    first_name = "Sara", last_name = "Collaudozeta",
    upn = "sara@ubep.unipd.it", credential = finti[["parola"]],
    deadline = "", stringsAsFactors = FALSE
  ))[["attachments"]])
  expect_null(mail_access_message(riga)[["attachments"]])
})


test_that("mail_send manda gli allegati in base64, con i loro byte", {
  # eval
  catturata <- NULL
  allegati <- mail_welcome_message(
    riga_di_prova(), upn = "sara.collaudozeta@ubep.unipd.it"
  )[["attachments"]]
  detto <- httr2::with_mocked_responses(
    function(req) {
      catturata <<- req # nolint: assignment_linter.
      httr2::response(status_code = 202L)
    },
    mail_send(
      api_key = finti[["chiave"]], from = "mittente@example.org",
      to = "uno@example.org", subject = "oggetto", body = "corpo",
      attachments = allegati
    )
  )
  inviato <- httr2::req_get_body(catturata)

  # test
  expect_true(detto[["ok"]])
  expect_length(inviato[["attachments"]], 2L)
  for (k in 1:2) {
    mandato <- inviato[["attachments"]][[k]]
    expect_identical(mandato[["filename"]], allegati[[k]][["name"]])
    expect_identical(mandato[["type"]], "application/pdf")
    expect_identical(mandato[["disposition"]], "attachment")
    expect_identical(
      as.character(openssl::base64_decode(mandato[["content"]])),
      as.character(readBin(
        allegati[[k]][["path"]], "raw", file.size(allegati[[k]][["path"]])
      ))
    )
    expect_false(grepl("[\r\n]", mandato[["content"]]))
  }
})


test_that("senza allegati il corpo per il servizio di posta non cambia", {
  # eval
  prese <- list()
  httr2::with_mocked_responses(
    function(req) {
      prese[[length(prese) + 1L]] <<- req # nolint: assignment_linter.
      httr2::response(status_code = 202L)
    },
    {
      mail_send(
        api_key = finti[["chiave"]], from = "mittente@example.org",
        to = "uno@example.org", subject = "oggetto", body = "corpo"
      )
      mail_send(
        api_key = finti[["chiave"]], from = "mittente@example.org",
        to = "uno@example.org", subject = "oggetto", body = "corpo",
        attachments = list()
      )
    }
  )

  # test
  for (presa in prese) {
    expect_false("attachments" %in% names(httr2::req_get_body(presa)))
  }
  expect_identical(
    names(httr2::req_get_body(prese[[1L]])),
    c("personalizations", "from", "subject", "content")
  )
})


test_that("mail_send non parte con un allegato che non c'e'", {
  # test
  expect_error(
    mail_send(
      api_key = finti[["chiave"]], from = "mittente@example.org",
      to = "uno@example.org", subject = "oggetto", body = "corpo",
      attachments = list(list(
        path = file.path(withr::local_tempdir(), "manca.pdf"),
        name = "manca.pdf", type = "application/pdf"
      ))
    ),
    "manca.pdf", fixed = TRUE
  )
})


test_that("mail_send nomina l'allegato che esiste ma non si legge", {
  # eval
  # A folder where the file should be: it exists, and reading it fails with a
  # message that names no attachment.
  cartella <- withr::local_tempdir()
  esito <- tryCatch(
    mail_send(
      api_key = finti[["chiave"]], from = "mittente@example.org",
      to = "uno@example.org", subject = "oggetto", body = "corpo",
      attachments = list(list(
        path = cartella, name = "illeggibile.pdf", type = "application/pdf"
      ))
    ),
    error = function(e) conditionMessage(e)
  )

  # test
  expect_type(esito, "character")
  expect_match(esito, "illeggibile.pdf", fixed = TRUE)
})


nascita_con_allegati <- function(redirect_to = NULL) {
  registro <- registro_di_prova()
  posta <- raccoglitore()
  nati <- list(list(
    record_id = "16", upn = "sara@ubep.unipd.it",
    credential = finti[["parola"]] # nolint: object_usage_linter.
  ))
  mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro, born = nati,
    mailer = posta[["mailer"]], dry_run = FALSE, redirect_to = redirect_to,
    copy_to = "it@example.org"
  )
  posta[["mandate"]]()
}


test_that("il mailer riceve gli allegati col benvenuto, e solo con quello", {
  # eval
  mandate <- nascita_con_allegati()
  del_benvenuto <- Filter(
    function(m) grepl("Your UBEP account", m[["subject"]], fixed = TRUE),
    mandate
  )
  altre <- setdiff(seq_along(mandate), which(vapply(
    mandate, function(m) !is.null(m[["attachments"]]), logical(1)
  )))

  # test
  expect_length(mandate, 2L)
  expect_length(del_benvenuto, 1L)
  expect_identical(
    vapply(del_benvenuto[[1L]][["attachments"]], `[[`, "", "name"),
    vapply(allegati_approvati, `[[`, "", "name")
  )
  expect_length(altre, 1L)
  expect_null(mandate[[altre]][["attachments"]])
})


test_that("dirottata, la posta porta gli allegati col benvenuto", {
  # eval
  mandate <- nascita_con_allegati(redirect_to = "prova@example.org")
  con_allegati <- Filter(
    function(m) !is.null(m[["attachments"]]), mandate
  )

  # test
  expect_length(con_allegati, 1L)
  expect_identical(con_allegati[[1L]][["to"]], "prova@example.org")
  expect_match(con_allegati[[1L]][["subject"]], "Your UBEP account")
  expect_length(con_allegati[[1L]][["attachments"]], 2L)
})


test_that("l'esito, l'accesso e il giro dei cambi non portano allegati", {
  # eval
  registro <- registro_di_prova()
  changed <- registro[, colonne_cambiate, drop = FALSE]
  changed[["outcome"]] <- "applied"
  posta <- raccoglitore()
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@example.org", granted = "16"
  )

  # test
  mandate <- posta[["mandate"]]()
  expect_gte(length(mandate), 1L)
  for (m in mandate) {
    expect_null(m[["attachments"]])
  }
})


test_that("un allegato sparito dopo il controllo perde il benvenuto, non la chiave", { # nolint: line_length_linter.
  # eval
  # The file is checked before the first creation and goes away before the
  # welcome leaves: a package reinstalled while the round runs. The mailer is
  # the runner's, `mail_send()` on a mocked service, so the stop is the one
  # the transport raises.
  cartella <- cartella_degli_allegati()
  approvati_in <- mail_welcome_attachments
  local_mocked_bindings(
    mail_welcome_attachments = function(dir) approvati_in(cartella)
  )
  file.remove(file.path(cartella, allegati_approvati[[2L]][["file"]]))
  registro <- registro_di_prova()
  oggetti <- character()
  mailer <- function(to, cc, subject, body, attachments = NULL) {
    httr2::with_mocked_responses(
      function(req) {
        oggetti <<- c(oggetti, subject) # nolint: assignment_linter.
        httr2::response(status_code = 202L)
      },
      mail_send(
        api_key = finti[["chiave"]], from = "mittente@example.org",
        to = to, subject = subject, body = body, cc = cc,
        attachments = attachments
      )
    )
  }
  detto <- NULL
  giornale <- testthat::capture_messages(
    detto <- mail_round(
      registro[0, colonne_cambiate, drop = FALSE], registro,
      born = nascita_di_prova(finti[["parola"]]),
      mailer = mailer, dry_run = FALSE
    )
  )

  # test
  # The round goes on: the welcome is lost and counted, the key leaves.
  expect_false(is.null(detto))
  conto <- detto[["contatori"]]
  expect_equal(detto[["errori"]], "POSTA_BENVENUTO_PERSO")
  expect_equal(conto[["benvenuti_persi"]], 1L)
  expect_equal(conto[["benvenuti_recapitati"]], 0L)
  expect_equal(conto[["credenziali_recapitate"]], 1L)
  expect_equal(conto[["credenziali_perse"]], 0L)
  expect_length(oggetti, 1L)
  expect_false(grepl("Your UBEP account", oggetti, fixed = TRUE))
  # Why it was lost goes to the journal, with the file's name.
  expect_match(
    paste(giornale, collapse = ""), allegati_approvati[[2L]][["file"]],
    fixed = TRUE
  )
})


# The bilingual frame of the 0.32.0 mails. The expected text is draft 1 of the
# approved drafts, typed out whole: the function must reproduce it exactly.
bozza_1 <- paste(
  c(
    "Ciao // Hi (English below)",
    "",
    "-- TL;DR --",
    "",
    paste0(
      "- Giro del 2026-12-19 alle 09:00 (ora italiana): 1 richiesta, fatta. ",
      "Non serve fare niente. // Round of 2026-12-19 at 09:00 (Italian ",
      "time): 1 request, done. Nothing to do."
    ),
    "",
    "------------",
    "",
    "FATTO (1)",
    "",
    paste0(
      "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: accesso ",
      "concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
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
    "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
  ),
  collapse = "\n"
)

corpo_it_1 <- paste0(
  "FATTO (1)\n\n",
  "- Richiesta 16: Sara Bianchi, edc11 progetto 9043, Data entry: accesso ",
  "concesso. L'account c'era gi\u00e0, quindi nessuna chiave."
)
corpo_en_1 <- paste0(
  "DONE (1)\n\n",
  "- Request 16: Sara Bianchi, edc11 project 9043, Data entry: access ",
  "granted. The account already existed, so no key."
)


test_that("mail_frame() renders the form of the drafts", {
  # eval
  testo <- mail_frame(
    it = corpo_it_1,
    en = corpo_en_1,
    tldr = list(c(
      it = paste0(
        "Giro del 2026-12-19 alle 09:00 (ora italiana): 1 richiesta, fatta. ",
        "Non serve fare niente."
      ),
      en = paste0(
        "Round of 2026-12-19 at 09:00 (Italian time): 1 request, done. ",
        "Nothing to do."
      )
    )),
    reply = c(
      it = "Per domande rispondi a questa mail: arriva a IT.",
      en = "For questions, reply to this e-mail: it reaches IT."
    )
  )

  # test
  expect_identical(testo, bozza_1)
})


test_that("mail_frame() without TL;DR has no rule line", {
  # eval
  testo <- mail_frame(
    it = "Ora hai accesso.", en = "You now have access.",
    greeting = c(it = "Ciao Anna", en = "Hi Anna")
  )

  # test
  expect_identical(
    testo,
    paste(
      c(
        "Ciao Anna // Hi Anna (English below)",
        "",
        "Ora hai accesso.",
        "",
        "",
        "=== ENGLISH START ===",
        "",
        "",
        "You now have access.",
        "",
        "",
        "=== ENGLISH END ===",
        "",
        "",
        "Ciao, cheers,",
        "REDCap di UBEP, messaggio automatico // UBEP REDCap, automatic message"
      ),
      collapse = "\n"
    )
  )
  expect_false(grepl("TL;DR", testo, fixed = TRUE))
  expect_false(grepl("------------", testo, fixed = TRUE))
  expect_identical(MAIL_CLOSING[[1L]], "Ciao, cheers,")
})


test_that("mail_frame() writes one line for each TL;DR entry", {
  # eval
  testo <- mail_frame(
    it = "a", en = "b",
    tldr = list(c(it = "uno", en = "one"), c(it = "due", en = "two"))
  )

  # test
  expect_match(
    testo,
    "-- TL;DR --\n\n- uno // one\n- due // two\n\n------------\n\na\n",
    fixed = TRUE
  )
})


test_that("mail_frame() names the TL;DR entry that lacks a language", {
  # test
  for (voce in list(c(it = "due"), "due", list(it = "due", en = "two"))) {
    expect_error(
      mail_frame(
        it = "a", en = "b", tldr = list(c(it = "uno", en = "one"), voce)
      ),
      "the TL;DR entry 2 is not a character vector with `it` and `en`",
      fixed = TRUE
    )
  }
})


test_that("mail_bilingual_body() wraps English in the markers", {
  # eval
  testo <- mail_bilingual_body("testo italiano", "english text")

  # test
  expect_identical(
    testo,
    paste0(
      "testo italiano\n\n\n=== ENGLISH START ===\n\n\nenglish text",
      "\n\n\n=== ENGLISH END ==="
    )
  )
  expect_false(grepl("Ciao", testo, fixed = TRUE))
  expect_false(grepl("messaggio automatico", testo, fixed = TRUE))
})


test_that("an accented subject and body reach the payload as UTF-8", {
  # eval
  catturata <- NULL
  detto <- httr2::with_mocked_responses(
    function(req) {
      catturata <<- req
      httr2::response(status_code = 202L)
    },
    mail_send(
      api_key = finti[["chiave"]], from = "m@example.org",
      to = "d@example.org",
      subject = "[REDCap] Chiavi d'ingresso da consegnare: 2",
      body = mail_frame("L'account \u00e8 pronto.", "The account is ready.")
    )
  )

  # The mock sees the request before httr2 serialises the body, so the JSON is
  # rendered here the way httr2 renders it: `jsonlite::toJSON()` with the
  # params the request carries. What is checked is what goes into it.
  json <- do.call(
    jsonlite::toJSON,
    c(list(catturata[["body"]][["data"]]), catturata[["body"]][["params"]])
  )
  byte <- charToRaw(enc2utf8(as.character(json)))

  # test
  expect_true(detto[["ok"]])
  valore <- catturata[["body"]][["data"]][["content"]][[1L]][["value"]]
  expect_identical(Encoding(valore), "UTF-8")
  # UTF-8 of "\u00e8" is c3 a8; a doubled escape would leave a literal "\\u00e8"
  # and a lossy conversion a "?".
  expect_true(any(
    byte[-length(byte)] == as.raw(0xc3) & byte[-1L] == as.raw(0xa8)
  ))
  expect_false(grepl("\\u00e8", as.character(json), fixed = TRUE))
  expect_false(grepl("L'account ? pronto", as.character(json), fixed = TRUE))
})


# --- the mails of a round, one per owner (0.32.0) ---------------------------

# A register of `n` rows for `owner`, with invented names and the
# `ubep.example` domain; `outcome` is the outcome as read. Ids from 1001.
registro_di_molti <- function(n, owner = "referente.uno@ubep.example",
                              outcome = "", inizio = 1001L) {
  ids <- seq.int(inizio, length.out = n)
  data.frame(
    record_id = as.character(ids), server = "edc10", project_id = "9029",
    username = "", first_name = sprintf("Nome%03d", ids),
    last_name = sprintf("Cognome%03d", ids),
    contact_email = sprintf("persona.%03d@example.org", ids),
    identity = "", role_name = "Data entry", dag_name = "",
    expiration = "", requested_by = owner, request_status = "active",
    owner = owner, outcome = outcome, outcome_detail = "",
    outcome_at = "", applied_as = "", stringsAsFactors = FALSE
  )
}


# The rows of `registro` as this round writes them.
cambiate_in <- function(registro, outcome, at = "2026-12-18 13:00") {
  data.frame(
    record_id = registro[["record_id"]], outcome = outcome,
    outcome_detail = "", outcome_at = at, applied_as = "",
    stringsAsFactors = FALSE
  )
}


# One birth per row of `registro`, with a fake key each.
nascite_di <- function(registro, created_at = "2026-12-18T13:00:00Z") {
  lapply(registro[["record_id"]], function(id) {
    list(
      record_id = id, upn = paste0("persona.", id, "@ubep.example"),
      credential = paste0(
        finti[["parola"]], "-", id # nolint: object_usage_linter.
      ),
      created_at = created_at
    )
  })
}


# Who got how many mails, and with whom in copy.
destinatari_di <- function(mandate) {
  vapply(mandate, function(m) paste(m[["to"]], collapse = ","), character(1))
}
copie_di <- function(mandate) {
  unlist(lapply(mandate, function(m) m[["cc"]]))
}
e_per_giro <- function(subject) {
  grepl(
    paste0(
      "^\\[REDCap\\] (Senza proprietario, )?",
      "([Ss]erve un tuo intervento|[Ii]n corso|[Ff]atto)"
    ),
    subject
  )
}
e_di_chiavi <- function(subject) {
  grepl("^\\[REDCap\\] Chiav[ei] d'ingresso da consegnare", subject)
}


test_that("the afternoon of 2026-12-18 sends 3 mails to the owner instead of 273", { # nolint: line_length_linter.
  # eval
  proprietario <- "referente.uno@ubep.example"
  registro <- registro_di_molti(91L, owner = proprietario)
  primo <- raccoglitore()
  uno <- mail_round(
    cambiate_in(registro, "pending"), registro,
    born = nascite_di(registro), mailer = primo[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example", at = "2026-12-18 13:00"
  )
  # The second round reads what the first one wrote.
  registro[["outcome"]] <- "pending"
  secondo <- raccoglitore()
  due <- mail_round(
    cambiate_in(registro, "applied", at = "2026-12-18 14:00"), registro,
    born = list(), mailer = secondo[["mailer"]], dry_run = FALSE,
    copy_to = "it@ubep.example", granted = registro[["record_id"]],
    at = "2026-12-18 14:00"
  )
  mandate <- c(primo[["mandate"]](), secondo[["mandate"]]())
  a <- destinatari_di(mandate)

  # test
  expect_equal(sum(a == proprietario), 3L)
  expect_equal(sum(copie_di(mandate) == "it@ubep.example"), 2L)
  expect_equal(sum(a == "it@ubep.example"), 0L)
  expect_equal(sum(grepl("@example.org$", a)), 182L)
  expect_equal(length(mandate), 185L)
  al_proprietario <- Filter(function(m) identical(m[["to"]], proprietario),
                            mandate)
  oggetti <- vapply(al_proprietario, `[[`, "", "subject")
  expect_equal(sum(e_per_giro(oggetti)), 2L)
  expect_equal(sum(e_di_chiavi(oggetti)), 1L)
  expect_equal(uno[["contatori"]][["posta_partite"]], 91L)
  expect_equal(uno[["contatori"]][["posta_fallite"]], 0L)
  expect_equal(uno[["contatori"]][["credenziali_recapitate"]], 91L)
  expect_equal(uno[["contatori"]][["benvenuti_recapitati"]], 91L)
  expect_equal(due[["contatori"]][["posta_partite"]], 91L)
  expect_equal(due[["contatori"]][["accessi_recapitati"]], 91L)
  expect_equal(c(uno[["errori"]], due[["errori"]]), character())
  expect_equal(nrow(uno[["recapitate"]]), 91L)
  expect_equal(nrow(due[["recapitate"]]), 91L)
})


test_that("a round mail that fails holds back only its owner's rows", {
  # eval
  primo <- registro_di_molti(2L, owner = "referente.uno@ubep.example")
  secondo <- registro_di_molti(
    3L, owner = "referente.due@ubep.example", inizio = 2001L
  )
  registro <- rbind(primo, secondo)
  detto <- mail_round(
    cambiate_in(registro, "applied"), registro, born = list(),
    mailer = rifiuta_a("referente.uno@ubep.example")[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )

  # test
  expect_equal(detto[["recapitate"]][["record_id"]], secondo[["record_id"]])
  expect_equal(detto[["contatori"]][["posta_fallite"]], 2L)
  expect_equal(detto[["contatori"]][["posta_partite"]], 3L)
  expect_equal(detto[["errori"]], rep("TRASPORTO_POSTA_RIFIUTATA", 2L))
})


test_that("the keys go to the owner alone", {
  # eval
  con <- registro_di_molti(2L, owner = "referente.uno@ubep.example")
  senza <- registro_di_molti(1L, owner = "", inizio = 3001L)
  registro <- rbind(con, senza)
  posta <- raccoglitore()
  detto <- mail_round(
    cambiate_in(registro, "pending"), registro,
    born = nascite_di(registro), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )
  mandate <- posta[["mandate"]]()
  oggetti <- vapply(mandate, `[[`, "", "subject")
  di_chiavi <- mandate[e_di_chiavi(oggetti)]
  altre <- mandate[!e_di_chiavi(oggetti)]
  segreti <- vapply(nascite_di(registro), `[[`, "", "credential")

  # test
  expect_length(di_chiavi, 1L)
  expect_identical(di_chiavi[[1L]][["to"]], "referente.uno@ubep.example")
  expect_null(di_chiavi[[1L]][["cc"]])
  for (s in segreti[1:2]) {
    expect_match(di_chiavi[[1L]][["body"]], s, fixed = TRUE)
  }
  # No key in any other body, the copies to IT included, and the key of the
  # birth without an owner nowhere.
  for (m in altre) {
    for (s in segreti) {
      expect_no_match(m[["body"]], s, fixed = TRUE)
    }
  }
  expect_no_match(di_chiavi[[1L]][["body"]], segreti[[3L]], fixed = TRUE)
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 2L)
  expect_equal(detto[["contatori"]][["credenziali_perse"]], 1L)
  expect_equal(detto[["errori"]], "POSTA_CREDENZIALE_PERSA")
})


# A mailer that refuses the messages whose subject `rifiuta` says TRUE of.
posta_che_rifiuta <- function(rifiuta) {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, cc = cc, subject = subject, body = body
      )
      if (rifiuta(subject)) {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      } else {
        list(ok = TRUE, errors = character())
      }
    },
    mandate = function() mandate
  )
}


test_that("a keys mail that fails loses every key it carried", {
  # eval
  registro <- registro_di_molti(3L)
  posta <- posta_che_rifiuta(e_di_chiavi)
  detto <- mail_round(
    cambiate_in(registro, "pending"), registro,
    born = nascite_di(registro), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )

  # test
  expect_equal(detto[["contatori"]][["credenziali_perse"]], 3L)
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 0L)
  expect_equal(detto[["errori"]], rep("POSTA_CREDENZIALE_PERSA", 3L))
  # The rows are announced all the same: their mail of the round left.
  expect_equal(nrow(detto[["recapitate"]]), 3L)
  expect_equal(detto[["contatori"]][["posta_partite"]], 3L)
  expect_equal(detto[["contatori"]][["benvenuti_recapitati"]], 3L)
})


# A row granted this round on an account that reads mail nowhere.
giro_da_girare <- function(posta,
                           cambiata = TRUE,
                           owner = "cinzia@ubep.unipd.it",
                           copy_to = "it@example.org") {
  registro <- registro_di_prova(
    contact_email = "sara.collaudozeta@ubep.unipd.it",
    expiration = "2027-06-30", owner = owner
  )
  changed <- registro[, colonne_cambiate, drop = FALSE]
  changed[["outcome"]] <- "applied"
  changed[["outcome_detail"]] <- ""
  if (!cambiata) changed <- changed[0, , drop = FALSE]
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = copy_to, granted = "16",
    hosts = c(edc10 = "edc10.example.org"),
    identified = data.frame(
      record_id = "16", username = "sara.collaudozeta@ubep.unipd.it",
      identity = "existing", owner = owner, mailbox = "", external = "",
      stringsAsFactors = FALSE
    )
  )
}


test_that("an access to relay is a line of the round mail", {
  for (cambiata in c(TRUE, FALSE)) {
    # eval
    posta <- raccoglitore()
    detto <- giro_da_girare(posta, cambiata = cambiata)
    mandate <- posta[["mandate"]]()

    # test
    # No mail to the person: one mail, the owner's of the round.
    expect_length(mandate, 1L)
    expect_equal(mandate[[1L]][["to"]], "cinzia@ubep.unipd.it")
    expect_equal(mandate[[1L]][["cc"]], "it@example.org")
    expect_match(
      mandate[[1L]][["subject"]], "^\\[REDCap\\] Serve un tuo intervento"
    )
    corpo <- mandate[[1L]][["body"]]
    expect_match(corpo, "SERVE UN TUO INTERVENTO (1)", fixed = TRUE)
    expect_match(
      corpo,
      paste0(
        "Avvisa tu la persona: REDCap si apre da https://edc10.example.org/, ",
        "ultimo giorno di accesso 2027-06-30."
      ),
      fixed = TRUE
    )
    expect_identical(detto[["contatori"]][["accessi_recapitati"]], 1L)
    expect_identical(detto[["contatori"]][["accessi_persi"]], 0L)
    # A row not among the changed ones is not counted as announced.
    expect_identical(
      detto[["contatori"]][["posta_partite"]], if (cambiata) 1L else 0L
    )

    # eval
    persa <- giro_da_girare(raccoglitore(riesce = FALSE), cambiata = cambiata)

    # test
    expect_identical(persa[["contatori"]][["accessi_persi"]], 1L)
    expect_identical(persa[["contatori"]][["accessi_recapitati"]], 0L)
    expect_true("POSTA_ACCESSO_PERSA" %in% persa[["errori"]])
  }

  # eval
  # A row without an owner: the relay goes to IT, in its mail.
  posta <- raccoglitore()
  a_it <- giro_da_girare(posta, owner = "")

  # test
  expect_equal(posta[["mandate"]]()[[1L]][["to"]], "it@example.org")
  expect_null(posta[["mandate"]]()[[1L]][["cc"]])
  expect_match(
    posta[["mandate"]]()[[1L]][["body"]], "Avvisa tu la persona", fixed = TRUE
  )
  expect_identical(a_it[["contatori"]][["accessi_recapitati"]], 1L)
})


test_that("rows without an owner go to IT alone", {
  # eval
  registro <- registro_di_molti(2L, owner = "")
  changed <- cambiate_in(registro, "applied")
  posta <- raccoglitore()
  detto <- mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )
  mandate <- posta[["mandate"]]()

  # test
  expect_length(mandate, 1L)
  expect_match(
    mandate[[1L]][["subject"]], "^\\[REDCap\\] Senza proprietario, "
  )
  expect_identical(mandate[[1L]][["to"]], "it@ubep.example")
  expect_null(mandate[[1L]][["cc"]])
  expect_equal(nrow(detto[["recapitate"]]), 2L)

  # eval
  senza_it <- mail_round(
    changed, registro, born = list(), mailer = raccoglitore()[["mailer"]],
    dry_run = FALSE
  )

  # test
  expect_equal(nrow(senza_it[["recapitate"]]), 0L)
  expect_equal(senza_it[["errori"]], rep("POSTA_SENZA_DESTINATARIO", 2L))
  expect_equal(senza_it[["contatori"]][["posta_fallite"]], 2L)
})


test_that("one owner spelled twice gets one mail", {
  # eval
  registro <- rbind(
    registro_di_molti(1L, owner = "Referente.Uno@ubep.example"),
    registro_di_molti(
      1L, owner = " referente.uno@UBEP.example ", inizio = 1002L
    )
  )
  posta <- raccoglitore()
  detto <- mail_round(
    cambiate_in(registro, "applied"), registro, born = list(),
    mailer = posta[["mailer"]], dry_run = FALSE, copy_to = "it@ubep.example"
  )
  mandate <- posta[["mandate"]]()

  # test
  # One mail, to the spelling met first, with both rows.
  expect_length(mandate, 1L)
  expect_identical(mandate[[1L]][["to"]], "Referente.Uno@ubep.example")
  expect_match(mandate[[1L]][["body"]], "Richiesta 1001:", fixed = TRUE)
  expect_match(mandate[[1L]][["body"]], "Richiesta 1002:", fixed = TRUE)
  expect_equal(nrow(detto[["recapitate"]]), 2L)
})


test_that("a birth from a row already pending sends welcome and keys, and no empty round mail", { # nolint: line_length_linter.
  # eval
  # The register had the row `pending` already, and this round's outcome is
  # the same: the row is not in `changed`, the account is born all the same.
  registro <- registro_di_molti(1L, outcome = "pending")
  posta <- raccoglitore()
  detto <- mail_round(
    registro[0, colonne_cambiate, drop = FALSE], registro,
    born = nascite_di(registro), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )
  oggetti <- vapply(posta[["mandate"]](), `[[`, "", "subject")

  # test
  expect_length(oggetti, 2L)
  expect_equal(sum(grepl("Il tuo account UBEP", oggetti, fixed = TRUE)), 1L)
  expect_equal(sum(e_di_chiavi(oggetti)), 1L)
  expect_false(any(e_per_giro(oggetti)))
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 1L)
  expect_equal(detto[["contatori"]][["benvenuti_recapitati"]], 1L)
  expect_equal(detto[["contatori"]][["posta_partite"]], 0L)
})


test_that("an account the channel made in an earlier round is not said to have been there", { # nolint: line_length_linter.
  # eval
  # Round 1 made the account but its round mail failed: the register keeps
  # no outcome and says `created`. Round 2 grants the row and the directory
  # now says `existing`: the key went out in round 1.
  registro <- registro_di_molti(1L, owner = "referente.uno@ubep.example")
  registro[["username"]] <- "persona.1001@ubep.example"
  registro[["identity"]] <- "created"
  posta <- raccoglitore()
  mail_round(
    cambiate_in(registro, "applied", at = "2026-12-18 14:00"), registro,
    born = list(), mailer = posta[["mailer"]], dry_run = FALSE,
    copy_to = "it@ubep.example",
    identified = data.frame(
      record_id = "1001", identity = "existing",
      owner = "referente.uno@ubep.example", stringsAsFactors = FALSE
    )
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]

  # test
  expect_match(corpo, "Richiesta 1001:", fixed = TRUE)
  expect_match(corpo, "accesso concesso.", fixed = TRUE)
  expect_no_match(corpo, "c'era gi\u00e0", fixed = TRUE)
  expect_no_match(corpo, "already existed", fixed = TRUE)
})


test_that("an owner of only spaces loses its keys and stops nobody else's", {
  # eval
  vuoto <- registro_di_molti(1L, owner = "   ")
  altro <- registro_di_molti(
    1L, owner = "referente.due@ubep.example", inizio = 2001L
  )
  registro <- rbind(vuoto, altro)
  posta <- raccoglitore()
  detto <- mail_round(
    cambiate_in(registro, "pending"), registro,
    born = nascite_di(registro), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example"
  )
  mandate <- posta[["mandate"]]()
  oggetti <- vapply(mandate, `[[`, "", "subject")
  a <- destinatari_di(mandate)

  # test
  expect_equal(sum(e_di_chiavi(oggetti)), 1L)
  expect_identical(a[e_di_chiavi(oggetti)], "referente.due@ubep.example")
  expect_equal(detto[["contatori"]][["credenziali_recapitate"]], 1L)
  expect_equal(detto[["contatori"]][["credenziali_perse"]], 1L)
  expect_equal(sum(detto[["errori"]] == "POSTA_CREDENZIALE_PERSA"), 1L)
  # The row of the blank owner goes to IT's mail, as a row with no owner.
  senza <- mandate[[which(grepl("Senza proprietario", oggetti, fixed = TRUE))]]
  expect_identical(senza[["to"]], "it@ubep.example")
  expect_match(senza[["body"]], "Richiesta 1001:", fixed = TRUE)
  expect_equal(nrow(detto[["recapitate"]]), 2L)
})


test_that("a birth with no key to send loses it and stops no other key", {
  # eval
  registro <- registro_di_molti(3L, owner = "referente.uno@ubep.example")
  for (guasto in c("credential", "upn")) {
    nati <- nascite_di(registro)
    if (identical(guasto, "credential")) {
      nati[[2L]][["credential"]] <- ""
    } else {
      nati[[2L]][["upn"]] <- NULL
    }
    posta <- raccoglitore()
    detto <- mail_round(
      cambiate_in(registro, "pending"), registro, born = nati,
      mailer = posta[["mailer"]], dry_run = FALSE, copy_to = "it@ubep.example"
    )
    mandate <- posta[["mandate"]]()
    chiavi <- Filter(function(m) e_di_chiavi(m[["subject"]]), mandate)

    # test
    expect_equal(length(chiavi), 1L, label = guasto)
    expect_match(chiavi[[1L]][["body"]], "persona.1001@ubep.example",
                 fixed = TRUE, label = guasto)
    expect_match(chiavi[[1L]][["body"]], "persona.1003@ubep.example",
                 fixed = TRUE, label = guasto)
    expect_no_match(chiavi[[1L]][["body"]], "persona.1002@ubep.example",
                    fixed = TRUE, label = guasto)
    expect_equal(
      detto[["contatori"]][["credenziali_recapitate"]], 2L, label = guasto
    )
    expect_equal(
      detto[["contatori"]][["credenziali_perse"]], 1L, label = guasto
    )
    expect_equal(
      sum(detto[["errori"]] == "POSTA_CREDENZIALE_PERSA"), 1L, label = guasto
    )
    expect_equal(nrow(detto[["recapitate"]]), 3L, label = guasto)
    # The welcome names the account: without an upn it is lost too.
    expect_equal(
      detto[["contatori"]][["benvenuti_persi"]], as.integer(guasto == "upn"),
      label = guasto
    )
  }
})


test_that("a row sharing a creation names the row that made the account", {
  # eval
  # Rows 1001 and 1002 are one person on two projects; 1003 waits for the
  # same name as a namesake, and is not in `shared`.
  registro <- registro_di_molti(3L)
  nato <- nascite_di(registro[1L, , drop = FALSE])
  nato[[1L]][["shared"]] <- "1002"
  posta <- raccoglitore()
  mail_round(
    cambiate_in(registro, "pending"), registro, born = nato,
    mailer = posta[["mailer"]], dry_run = FALSE, copy_to = "it@ubep.example"
  )
  per_giro <- Filter(
    function(m) e_per_giro(m[["subject"]]), posta[["mandate"]]()
  )
  righe <- strsplit(per_giro[[1L]][["body"]], "\n", fixed = TRUE)[[1L]]
  di <- function(id) grep(paste0("^- Richiesta ", id, ":"), righe, value = TRUE)

  # test
  expect_match(di("1001"), "account creato, l'accesso arriva", fixed = TRUE)
  expect_match(di("1002"), "account creato con la richiesta 1001", fixed = TRUE)
  expect_match(di("1003"), "in attesa: il canale la riprende", fixed = TRUE)
  expect_match(
    per_giro[[1L]][["body"]], "1 account creato: l'accesso arriva",
    fixed = TRUE
  )
})


test_that("no code reaches a round mail", {
  # eval
  # One row per code the package writes into `outcome_detail`, with its
  # outcome, plus the outcomes that carry none, a relay and a hand-over.
  codici <- c(
    "DATO_AMBITO_NON_AUTORIZZATO", "DATO_COGNOME_ASSENTE",
    "DATO_COPPIA_CAMBIATA", "DATO_COPPIA_DUPLICATA", "DATO_DAG_INESISTENTE",
    "DATO_IDENTITA_IN_COLLISIONE:nome.cognome.2@ubep.example",
    "DATO_NOME_DIVERGENTE", "DATO_PROGETTO_INESISTENTE",
    "DATO_RECAPITO_ASSENTE", "DATO_RECAPITO_INTERNO_DIVERGENTE",
    "DATO_RECAPITO_INTERNO_INESISTENTE", "DATO_RECAPITO_NON_IDENTIFICA",
    "DATO_RUOLO_INESISTENTE", "DATO_SCADENZA_NON_VALIDA",
    "DATO_UTENTE_DICHIARATO_DIVERSO", "DATO_UTENTE_NON_VALIDO",
    "SIGILLO_DIVERSO:a1b2c3d4e5f6", "TRASPORTO_ACCOUNT_DISATTIVATO",
    "TRASPORTO_ACCOUNT_DIVERSO", "TRASPORTO_ACCOUNT_RINOMINATO",
    "TRASPORTO_AMBITO_NON_LEGGIBILE", "TRASPORTO_AUTORE_NON_LEGGIBILE",
    "TRASPORTO_CONTRATTO_DISALLINEATO",
    "TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE", "TRASPORTO_CREAZIONE_RIFIUTATA",
    "TRASPORTO_CREAZIONE_RIMANDATA",
    "TRASPORTO_CREAZIONE_RISPOSTA_INATTESA",
    "TRASPORTO_CREAZIONE_SENZA_POSTA",
    "TRASPORTO_DIRECTORY_NON_RAGGIUNGIBILE",
    "TRASPORTO_DIRECTORY_PAGINA_ALTROVE",
    "TRASPORTO_DIRECTORY_PAGINE_SENZA_FINE", "TRASPORTO_DIRECTORY_RIFIUTATO",
    "TRASPORTO_DIRECTORY_RISPOSTA_INATTESA",
    "TRASPORTO_DIRECTORY_SENZA_ENDPOINT", "TRASPORTO_ENTRA_ID_NON_REGISTRATO",
    "TRASPORTO_GIORNO_CAMBIATO", "TRASPORTO_IDENTITA_CAMBIATA",
    "TRASPORTO_ISTANZA_SENZA_MODULO", "TRASPORTO_MODULO_ASSENTE",
    "TRASPORTO_NOME_NON_LEGGIBILE", "TRASPORTO_NOME_NON_VERIFICATO",
    "TRASPORTO_NOME_RIASSEGNATO", "TRASPORTO_NON_RAGGIUNGIBILE",
    "TRASPORTO_PASSAGGIO_NON_REGISTRATO", "TRASPORTO_PERMESSO_NON_LEGGIBILE",
    "TRASPORTO_POSTA_NON_RAGGIUNGIBILE", "TRASPORTO_POSTA_RIFIUTATA",
    "TRASPORTO_REGISTRO_CANALE_ASSENTE", "TRASPORTO_REGISTRO_LOG_INATTESO",
    "TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE", "TRASPORTO_REGISTRO_RIFIUTATO",
    "TRASPORTO_REGISTRO_RISPOSTA_INATTESA",
    "TRASPORTO_REGISTRO_SCRITTURA_PARZIALE", "TRASPORTO_RILETTURA_FALLITA",
    "TRASPORTO_SCRITTURA_NON_CONFERMATA", "TRASPORTO_SEGRETO_NON_LEGGIBILE",
    "TRASPORTO_SIGILLO_NON_REGISTRATO", "TRASPORTO_SOPPRESSIONI_INCOMPLETE",
    "TRASPORTO_SOPPRESSIONI_NON_LEGGIBILI", "TRASPORTO_STATO_VUOTO",
    "TRASPORTO_TIPO_UTENTE_NON_LEGGIBILE"
  )
  esito_di <- function(codice) {
    switch(
      sub("_.*$", "", codice),
      DATO = "data_error", TRASPORTO = "transport_error", SIGILLO = "held"
    )
  }
  esiti <- c(
    vapply(codici, esito_di, ""), "applied", "applied", "pending", "simulated"
  )
  dettagli <- c(codici, "", "", "", "")
  registro <- registro_di_molti(length(esiti))
  registro[["identity"]] <- "existing"
  registro[["request_status"]][[length(codici) + 2L]] <- "revoked"
  changed <- cambiate_in(registro, esiti)
  changed[["outcome_detail"]] <- dettagli
  # The first applied row is granted, and its account has no mailbox and no
  # external address: its access is a line to relay in the round mail.
  da_girare <- registro[["record_id"]][[length(codici) + 1L]]
  contatti <- registro[["contact_email"]]
  contatti[[length(codici) + 1L]] <- "sara.collaudozeta@ubep.unipd.it"
  posta <- raccoglitore()
  mail_round(
    changed, registro, born = list(), mailer = posta[["mailer"]],
    dry_run = FALSE, copy_to = "it@ubep.example", granted = da_girare,
    hosts = c(edc10 = "edc10.example.org"),
    identified = data.frame(
      record_id = registro[["record_id"]],
      owner = rep(
        c("referente.uno@ubep.example", ""), length.out = nrow(registro)
      ),
      passed = rep(c(FALSE, TRUE), length.out = nrow(registro)),
      contact_email = contatti, mailbox = "", external = "",
      stringsAsFactors = FALSE
    )
  )
  per_giro <- Filter(
    function(m) e_per_giro(m[["subject"]]), posta[["mandate"]]()
  )

  # test
  expect_length(per_giro, 2L)
  # The relay line is in one of the mails the loop below scans.
  expect_equal(
    sum(grepl("Avvisa tu la persona", vapply(per_giro, `[[`, "", "body"))), 1L
  )
  for (m in per_giro) {
    expect_no_match(m[["body"]], "(DATO|TRASPORTO|POSTA|SIGILLO)_")
    expect_no_match(m[["subject"]], "(DATO|TRASPORTO|POSTA|SIGILLO)_")
  }
})


test_that("redirect and dry run behave as before", {
  # eval
  registro <- registro_di_molti(2L)
  changed <- cambiate_in(registro, "pending")
  posta <- raccoglitore()
  detto <- mail_round(
    changed, registro, born = nascite_di(registro),
    mailer = posta[["mailer"]], dry_run = FALSE,
    redirect_to = "prova@ubep.example", copy_to = "it@ubep.example"
  )
  mandate <- posta[["mandate"]]()

  # test
  # Mail of the round, two welcomes, mail of the keys: all to the test
  # address, nobody in copy, each saying where it would have gone.
  expect_length(mandate, 4L)
  for (m in mandate) {
    expect_identical(m[["to"]], "prova@ubep.example")
    expect_null(m[["cc"]])
    expect_match(m[["body"]], "^\\[PROVA\\] Questo messaggio")
  }
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "[PROVA] Sarebbe andato a: referente.uno@ubep.example\n",
      "[PROVA] In copia a: it@ubep.example"
    ),
    fixed = TRUE
  )
  expect_true(detto[["contatori"]][["posta_dirottata"]])
  expect_equal(nrow(detto[["recapitate"]]), 2L)

  # eval
  finta <- raccoglitore()
  simulato <- mail_round(
    changed, registro, born = nascite_di(registro),
    mailer = finta[["mailer"]], dry_run = TRUE, granted = "1001"
  )

  # test
  expect_length(finta[["mandate"]](), 0L)
  expect_equal(nrow(simulato[["recapitate"]]), 2L)
  for (campo in c(
    "posta_partite", "posta_fallite", "benvenuti_recapitati", "benvenuti_persi",
    "credenziali_recapitate", "credenziali_perse",
    "accessi_recapitati", "accessi_persi"
  )) {
    expect_identical(simulato[["contatori"]][[campo]], 0L, info = campo)
  }
})


test_that("the round mail and the keys mail name the round's time", {
  # eval
  registro <- registro_di_molti(1L)
  posta <- raccoglitore()
  mail_round(
    cambiate_in(registro, "pending", at = ""), registro,
    born = nascite_di(registro), mailer = posta[["mailer"]],
    dry_run = FALSE, at = "2026-12-18 13:00"
  )
  mandate <- posta[["mandate"]]()
  per_giro <- Filter(function(m) e_per_giro(m[["subject"]]), mandate)[[1L]]
  chiavi <- Filter(function(m) e_di_chiavi(m[["subject"]]), mandate)[[1L]]

  # test
  # 13:00 UTC is 14:00 in Rome in December.
  expect_match(
    per_giro[["body"]], "Giro del 2026-12-18 alle 14:00", fixed = TRUE
  )
  expect_match(
    chiavi[["body"]], "nel giro del 2026-12-18 alle 14:00", fixed = TRUE
  )
})
