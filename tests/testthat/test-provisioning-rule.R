# Gli avvisi della regola sugli account mai usati (0.30.0): l'avviso al
# referente quando la regola ha sostituito la chiave, il preavviso a 45 giorni
# e la riga del rapporto mensile di IT. Persone, indirizzi e identificativi
# sono inventati; i GUID sono finti evidenti.

id_carla <- "00000000-0000-0000-0000-0000000000c1"
id_dario <- "00000000-0000-0000-0000-0000000000d1"
id_elsa <- "00000000-0000-0000-0000-0000000000e1"
job_uno <- "00000000-0000-0000-0000-00000000a001"
job_due <- "00000000-0000-0000-0000-00000000a002"

carla <- "carla.inventata@ubep.unipd.it"
dario <- "dario.ipotetico@ubep.unipd.it"
elsa <- "elsa.supposta@ubep.unipd.it"
anna <- "anna.esempio@ubep.unipd.it"
bruno <- "bruno.fittizio@ubep.unipd.it"

ora_utc <- function(x) as.POSIXct(x, tz = "UTC")

# Il giorno dei test: lunedi' 30 novembre 2026, al giro del rapporto.
adesso <- ora_utc("2026-11-30 06:30")

# Righe del log del runbook come le consegna il lettore.
log_di <- function(...) {
  righe <- list(...)
  if (length(righe) == 0L) {
    return(data.frame(
      TimeGenerated = ora_utc(character()), JobId = character(),
      testo = character(), stringsAsFactors = FALSE
    ))
  }
  do.call(rbind, lapply(righe, function(r) {
    data.frame(
      TimeGenerated = ora_utc(r[[1L]]), JobId = r[[2L]], testo = r[[3L]],
      stringsAsFactors = FALSE
    )
  }))
}

azione_d31 <- function(id, azione = "password", tipo = "fatto",
                       esito = "fatto") {
  paste0(
    'D31-AZIONE {"tipo":"', tipo, '","id":"', id, '","azione":"', azione,
    '","esito":"', esito, '"}'
  )
}

esito_d31 <- function(modo) {
  paste0('D31-ESITO {"esito":"VERDE","codice":0,"modo":"', modo, '"}')
}

piano_d31 <- function(id) {
  paste0('D31-PIANO {"id":"', id, '","azione":"password"}')
}

# Un reset fatto in modo scrivi, il giorno prima.
reset_di <- function(id, job = job_uno, quando = "2026-11-29 04:33") {
  list(quando, job, azione_d31(id))
}

# Un account della directory nella forma della spazzata.
conto_di <- function(...) {
  utils::modifyList(
    list(
      id = id_carla, userPrincipalName = carla,
      givenName = "Carla", surname = "Inventata",
      createdDateTime = "2026-10-16T08:00:00Z",
      lastPasswordChangeDateTime = "2026-10-16T08:00:00Z",
      accountEnabled = TRUE, userType = "Member"
    ),
    list(...)
  )
}

rubrica_di <- function(...) {
  directory_frame(list(...))
}

# I referenti dei test, attivi e con un account vecchio: un avviso va solo a
# un referente che la directory dice attivo. Si aggiungono a una rubrica che
# non li ha gia', cosi' un test puo' darne uno spento.
aggiungi_referenti <- function(rubrica) {
  referenti <- rubrica_di(
    conto_di(
      id = "00000000-0000-0000-0000-0000000000a1", userPrincipalName = anna,
      givenName = "Anna", surname = "Esempio",
      createdDateTime = "2020-01-01T08:00:00Z",
      lastPasswordChangeDateTime = "2020-02-01T08:00:00Z"
    ),
    conto_di(
      id = "00000000-0000-0000-0000-0000000000b1", userPrincipalName = bruno,
      givenName = "Bruno", surname = "Fittizio",
      createdDateTime = "2020-01-01T08:00:00Z",
      lastPasswordChangeDateTime = "2020-02-01T08:00:00Z"
    )
  )
  nuovi <- !(tolower(referenti[["userPrincipalName"]]) %in%
               tolower(rubrica[["userPrincipalName"]]))
  rbind(rubrica, referenti[nuovi, , drop = FALSE])
}

# Carla creata 45 giorni fa a Roma e mai entrata; Dario entrato.
rubrica_base <- function(...) {
  aggiungi_referenti(rubrica_di(
    conto_di(),
    conto_di(
      id = id_dario, userPrincipalName = dario,
      createdDateTime = "2026-10-16T08:00:00Z",
      lastPasswordChangeDateTime = "2026-10-20T08:00:00Z"
    ),
    ...
  ))
}

# Le righe del registro come il rapporto le passa: col proprietario di oggi.
riga_reg <- function(...) {
  utils::modifyList(
    list(
      record_id = "41", server = "edc10", username = carla,
      applied_entra_id = id_carla, owner = anna
    ),
    list(...)
  )
}

registro_reg <- function(...) {
  do.call(rbind, lapply(list(...), as.data.frame, stringsAsFactors = FALSE))
}

posta_regola <- function(rifiuta = character()) {
  inviate <- new.env()
  inviate[["mail"]] <- list()
  list(
    inviate = inviate,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      inviate[["mail"]][[length(inviate[["mail"]]) + 1L]] <- list(
        to = to, cc = cc, subject = subject, body = body
      )
      if (to %in% rifiuta) {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      } else {
        list(ok = TRUE, errors = character())
      }
    }
  )
}

# Un giro degli avvisi, con la directory di prima del primo accesso di Carla
# spostata in avanti: il preavviso non parte, cosi' i test del reset contano
# solo il reset.
giro <- function(righe, cartella, posta, registro = registro_reg(riga_reg()),
                 rubrica = rubrica_di(conto_di(
                   createdDateTime = "2026-09-01T08:00:00Z",
                   lastPasswordChangeDateTime = "2026-09-01T08:00:00Z"
                 )),
                 server = list(), ora = adesso, ...) {
  rule_round(
    righe, registro, aggiungi_referenti(rubrica), server, cartella, ora,
    mailer = posta[["mailer"]], ...
  )
}

mail_di <- function(posta) posta[["inviate"]][["mail"]]


# --- quali righe sono un reset ------------------------------------------------

test_that("un reset e' una D31-AZIONE fatta sulla password fuori dal piano", {
  # eval
  righe <- log_di(
    list("2026-11-29 04:33", job_uno, piano_d31(id_dario)),
    list("2026-11-29 04:33", job_uno,
         azione_d31(id_dario, tipo = "intenzione")),
    list("2026-11-29 04:34", job_uno, azione_d31(id_carla)),
    list("2026-11-29 04:34", job_uno, azione_d31(id_elsa, esito = "fallito")),
    list("2026-11-29 04:34", job_uno, azione_d31(id_elsa, azione = "licenze")),
    list("2026-11-29 04:34", job_uno, "D31-AZIONE {rotto"),
    list("2026-11-29 04:35", job_uno, esito_d31("scrivi"))
  )

  resets <- rule_resets(righe)

  # test
  expect_equal(resets[["id"]], id_carla)
  expect_equal(resets[["job"]], job_uno)
  expect_equal(resets[["tempo"]], ora_utc("2026-11-29 04:34"))
  expect_false(resets[["disattivato"]])
})


test_that("una riga fatta in un giro in modo piano non e' un reset", {
  # eval
  in_piano <- log_di(
    list("2026-11-29 04:34", job_uno, azione_d31(id_carla)),
    list("2026-11-29 04:35", job_uno, esito_d31("piano"))
  )
  # Un giro interrotto dopo l'azione l'ha fatta: senza esito conta.
  senza_esito <- log_di(
    list("2026-11-29 04:34", job_due, azione_d31(id_carla))
  )

  # test
  expect_equal(nrow(rule_resets(in_piano)), 0L)
  expect_equal(rule_resets(senza_esito)[["id"]], id_carla)
})


test_that("la stessa riga due volte nella risposta e' un reset solo", {
  # eval
  righe <- log_di(reset_di(id_carla), reset_di(id_carla))

  # test
  expect_equal(nrow(rule_resets(righe)), 1L)
})


test_that("un reset dice se nello stesso giro l'account e' stato disattivato", {
  # eval
  righe <- log_di(
    reset_di(id_carla),
    list("2026-11-29 04:34", job_uno, azione_d31(id_carla, "disabilita")),
    reset_di(id_dario, job = job_due),
    list("2026-11-29 04:34", job_uno, azione_d31(id_dario, "disabilita"))
  )

  resets <- rule_resets(righe)

  # test
  # Carla: password e disattivazione nello stesso giro, un reset solo.
  # Dario: due giri, due reset; disattivato solo in quello della
  # disattivazione, che ha sostituito anche la chiave.
  expect_equal(resets[["id"]], c(id_carla, id_dario, id_dario))
  expect_equal(resets[["job"]], c(job_uno, job_due, job_uno))
  expect_equal(resets[["disattivato"]], c(TRUE, FALSE, TRUE))
})


test_that("una disattivazione fatta e' anche un reset, con l'account spento", {
  # eval
  # La forma vera del runbook (risposta di update-redcap del 2026-12-03): chi
  # si disattiva ha la password sostituita prima, e il log porta una sola
  # D31-AZIONE fatta, con `azione` `disabilita`.
  righe <- log_di(
    list("2026-12-04 04:31", job_uno,
         azione_d31(id_carla, "disabilita", tipo = "intenzione")),
    list("2026-12-04 04:31", job_uno, azione_d31(id_carla, "disabilita")),
    list("2026-12-04 04:32", job_uno, esito_d31("scrivi"))
  )
  in_piano <- log_di(
    list("2026-12-04 04:31", job_due, azione_d31(id_carla, "disabilita")),
    list("2026-12-04 04:32", job_due, esito_d31("piano"))
  )

  resets <- rule_resets(righe)

  # test
  expect_equal(resets[["id"]], id_carla)
  expect_equal(resets[["job"]], job_uno)
  expect_equal(resets[["tempo"]], ora_utc("2026-12-04 04:31"))
  expect_true(resets[["disattivato"]])
  expect_equal(nrow(rule_resets(in_piano)), 0L)
})


test_that("lo stesso account scritto con maiuscole diverse e' un reset solo", {
  # eval
  righe <- log_di(
    list("2026-12-04 04:31", job_uno, azione_d31(toupper(id_carla))),
    list("2026-12-04 04:31", job_uno, azione_d31(id_carla, "disabilita")),
    list("2026-12-04 04:32", job_uno, esito_d31("scrivi"))
  )

  resets <- rule_resets(righe)

  # test
  expect_equal(nrow(resets), 1L)
  expect_true(resets[["disattivato"]])
})


test_that("una disattivazione fallita dopo la password e' un reset", {
  # eval
  # La password e' cambiata, la disattivazione no: la chiave non vale piu' e
  # l'account resta acceso. Con un altro passo la chiave non e' detta
  # cambiata, e la riga non conta.
  fallita <- function(id, esito, passo) {
    paste0(
      'D31-AZIONE {"tipo":"fatto","id":"', id, '","azione":"disabilita",',
      '"esito":"', esito, '","passo":"', passo, '","http":403}'
    )
  }
  righe <- log_di(
    list("2026-12-04 04:31", job_uno,
         fallita(id_carla, "rifiutato", "disabilita, password gia' cambiata")),
    list("2026-12-04 04:31", job_uno,
         fallita(id_elsa, "errore", "disabilita, password gia' cambiata")),
    list("2026-12-04 04:31", job_uno, fallita(id_dario, "errore", "password")),
    list("2026-12-04 04:32", job_uno, esito_d31("scrivi"))
  )

  resets <- rule_resets(righe)

  # test
  expect_equal(resets[["id"]], c(id_carla, id_elsa))
  expect_equal(resets[["disattivato"]], c(FALSE, FALSE))
})


test_that("i reset si contano da `since` in poi", {
  # eval
  righe <- log_di(
    reset_di(id_carla, quando = "2026-11-22 04:33"),
    reset_di(id_dario, job = job_due, quando = "2026-11-24 04:33")
  )

  # test
  expect_equal(
    rule_resets(righe, since = adesso - 7 * 86400)[["id"]], id_dario
  )
})


# --- i test che devono fallire senza il codice -----------------------------

test_that("nessun avviso al reset da piano, intenzione, giro in piano o IT", {
  # eval
  # Il controllo positivo: lo stesso scenario con un reset vero manda una
  # mail, cosi' i quattro casi sotto non passano su un giro che non manda mai.
  posta_vera <- posta_regola()
  giro(log_di(reset_di(id_carla)), withr::local_tempdir(), posta_vera)

  casi <- list(
    piano = log_di(list("2026-11-29 04:33", job_uno, piano_d31(id_carla))),
    intenzione = log_di(list(
      "2026-11-29 04:33", job_uno, azione_d31(id_carla, tipo = "intenzione")
    )),
    giro_in_piano = log_di(
      reset_di(id_carla),
      list("2026-11-29 04:35", job_uno, esito_d31("piano"))
    )
  )
  mandate <- vapply(casi, function(righe) {
    posta <- posta_regola()
    giro(righe, withr::local_tempdir(), posta)
    length(mail_di(posta))
  }, integer(1))

  # Un reset di IT: la chiave cambiata su Entra e nessuna riga nel log.
  posta_it <- posta_regola()
  giro(
    log_di(), withr::local_tempdir(), posta_it,
    rubrica = rubrica_di(conto_di(lastPasswordChangeDateTime =
                                    "2026-11-29T09:00:00Z"))
  )

  # test
  expect_length(mail_di(posta_vera), 1L)
  expect_match(
    mail_di(posta_vera)[[1L]][["subject"]],
    "^\\[REDCap\\] Chiave d'ingresso"
  )
  expect_equal(mandate, c(piano = 0L, intenzione = 0L, giro_in_piano = 0L))
  expect_length(mail_di(posta_it), 0L)
})


test_that("lo stesso reset in due giri e due volte nella risposta: una mail", {
  # eval
  cartella <- withr::local_tempdir()
  posta <- posta_regola()
  doppia <- log_di(reset_di(id_carla), reset_di(id_carla))

  primo <- giro(doppia, cartella, posta)
  # Il giorno dopo la finestra di sette giorni contiene ancora la riga.
  secondo <- giro(doppia, cartella, posta, ora = adesso + 86400)

  # test
  expect_length(mail_di(posta), 1L)
  # La persona e' nell'elenco una volta sola.
  expect_equal(
    lengths(regmatches(
      mail_di(posta)[[1L]][["body"]],
      gregexpr(carla, mail_di(posta)[[1L]][["body"]], fixed = TRUE)
    )),
    2L
  )
  expect_equal(primo[["avvisi"]][["esito"]], "mandato")
  expect_equal(nrow(secondo[["avvisi"]]), 0L)
})


# --- l'avviso al reset --------------------------------------------------------

test_that("l'avviso al reset va al referente, senza copia, con i testi", {
  # eval
  posta <- posta_regola()
  righe <- log_di(
    reset_di(id_carla),
    list("2026-11-29 04:34", job_uno, azione_d31(id_carla, "disabilita"))
  )

  giro(righe, withr::local_tempdir(), posta)

  # test
  mail <- mail_di(posta)
  expect_length(mail, 1L)
  expect_equal(mail[[1L]][["to"]], anna)
  expect_null(mail[[1L]][["cc"]])
  expect_equal(
    mail[[1L]][["subject"]],
    paste0(
      "[REDCap] Chiave d'ingresso non pi\u00f9 valida // ",
      "Sign-in key no longer valid"
    )
  )
  corpo <- mail[[1L]][["body"]]
  expect_match(corpo, "=== ENGLISH START ===", fixed = TRUE)
  expect_false(any(strsplit(corpo, "\n", fixed = TRUE)[[1L]] == "---"))
  expect_match(
    corpo,
    paste0(
      "La chiave d'ingresso di queste persone, per cui hai chiesto ",
      "l'accesso, non vale piu', perche' il primo accesso non e' stato ",
      "fatto in tempo:"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo, paste0("- ", carla, " (account disattivato)"), fixed = TRUE
  )
  expect_match(
    corpo, paste0("- ", carla, " (account deactivated)"), fixed = TRUE
  )
  expect_match(
    corpo,
    paste0(
      "Se la persona ha ancora bisogno dell'account, rispondi a questa ",
      "mail: IT ti manda una chiave nuova."
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    "If the person still needs the account, reply to this e-mail: IT will",
    fixed = TRUE
  )
  expect_false(grepl("120", corpo, fixed = TRUE))
  expect_false(grepl("[^ -~\n]", corpo))
})


test_that("la sola riga della disattivazione manda l'avviso al referente", {
  # eval
  posta <- posta_regola()
  righe <- log_di(
    list("2026-11-29 04:34", job_uno, azione_d31(id_carla, "disabilita")),
    list("2026-11-29 04:35", job_uno, esito_d31("scrivi"))
  )

  esito <- giro(righe, withr::local_tempdir(), posta)

  # test
  mail <- mail_di(posta)
  expect_length(mail, 1L)
  expect_equal(mail[[1L]][["to"]], anna)
  expect_match(
    mail[[1L]][["body"]], paste0("- ", carla, " (account disattivato)"),
    fixed = TRUE
  )
  expect_equal(esito[["avvisi"]][["esito"]], "mandato")
})


test_that("una mail per referente e per tipo, una per ogni proprietario", {
  # eval
  posta <- posta_regola()
  registro <- registro_reg(
    riga_reg(record_id = "41"),
    # La stessa persona su un altro server, stesso referente.
    riga_reg(record_id = "42", server = "edc12"),
    # Dario, stesso referente: un elenco solo.
    riga_reg(record_id = "43", username = dario, applied_entra_id = id_dario),
    # Carla chiesta anche da Bruno.
    riga_reg(record_id = "44", owner = bruno),
    # Elsa senza proprietario stabilito: nessun avviso.
    riga_reg(record_id = "45", username = elsa, applied_entra_id = id_elsa,
             owner = "")
  )
  righe <- log_di(
    reset_di(id_carla), reset_di(id_dario), reset_di(id_elsa),
    # Un account senza righe nel registro: nessun avviso.
    reset_di("00000000-0000-0000-0000-0000000000f1")
  )

  giro(righe, withr::local_tempdir(), posta, registro = registro)

  # test
  mail <- mail_di(posta)
  expect_equal(vapply(mail, `[[`, "", "to"), c(anna, bruno))
  expect_match(mail[[1L]][["body"]], paste0("- ", carla, "\n"), fixed = TRUE)
  expect_match(mail[[1L]][["body"]], paste0("- ", dario, "\n"), fixed = TRUE)
  expect_false(grepl(elsa, mail[[1L]][["body"]], fixed = TRUE))
  expect_false(grepl(dario, mail[[2L]][["body"]], fixed = TRUE))
})


test_that("una riga senza id su Entra si lega all'account per nome", {
  # eval
  posta <- posta_regola()
  registro <- registro_reg(
    riga_reg(record_id = "41", applied_entra_id = "",
             username = toupper(carla)),
    # Con l'id di un altro account non si lega, anche col nome uguale.
    riga_reg(record_id = "42", applied_entra_id = id_dario, owner = bruno)
  )

  giro(
    log_di(reset_di(id_carla)), withr::local_tempdir(), posta,
    registro = registro
  )

  # test
  expect_equal(vapply(mail_di(posta), `[[`, "", "to"), anna)
})


test_that("una mail fallita non scrive la chiave e si ritenta il giorno dopo", {
  # eval
  cartella <- withr::local_tempdir()
  rifiuta <- posta_regola(rifiuta = anna)
  accetta <- posta_regola()
  righe <- log_di(reset_di(id_carla))

  primo <- giro(righe, cartella, rifiuta)
  secondo <- giro(righe, cartella, accetta, ora = adesso + 86400)

  # test
  expect_equal(primo[["avvisi"]][["esito"]], "fallito")
  expect_true("TRASPORTO_POSTA_RIFIUTATA" %in% primo[["errors"]])
  expect_length(mail_di(accetta), 1L)
  expect_equal(secondo[["avvisi"]][["esito"]], "mandato")
})


test_that("la mail fallita a un referente non toglie l'avviso all'altro", {
  # eval
  cartella <- withr::local_tempdir()
  # Carla e' legata a due righe con due proprietari diversi.
  registro <- registro_reg(
    riga_reg(), riga_reg(record_id = "42", owner = bruno)
  )
  righe <- log_di(reset_di(id_carla))
  prima <- posta_regola(rifiuta = bruno)
  dopo <- posta_regola()

  primo <- giro(righe, cartella, prima, registro = registro)
  giro(righe, cartella, dopo, registro = registro, ora = adesso + 86400)

  # test
  expect_setequal(vapply(mail_di(prima), `[[`, "", "to"), c(anna, bruno))
  expect_setequal(primo[["avvisi"]][["esito"]], c("mandato", "fallito"))
  # Il giorno dopo la posta di Bruno funziona: ha il suo avviso, e Anna, che
  # l'aveva avuto, non lo riceve di nuovo.
  expect_equal(vapply(mail_di(dopo), `[[`, "", "to"), bruno)
  expect_setequal(
    names(rule_ledger_read(cartella)[["chiavi"]]),
    paste0("reset/", id_carla, "/", job_uno, "/", c(anna, bruno))
  )
})


test_that("niente avviso a un referente non attivo, e gli altri lo ricevono", {
  # eval
  cartella <- withr::local_tempdir()
  registro <- registro_reg(
    riga_reg(),
    riga_reg(record_id = "42", owner = bruno),
    riga_reg(record_id = "43", owner = "assente.inventato@ubep.unipd.it")
  )
  rubrica <- rubrica_di(
    conto_di(createdDateTime = "2026-09-01T08:00:00Z",
             lastPasswordChangeDateTime = "2026-09-01T08:00:00Z"),
    conto_di(id = "00000000-0000-0000-0000-0000000000a9",
             userPrincipalName = anna, accountEnabled = FALSE,
             createdDateTime = "2020-01-01T08:00:00Z",
             lastPasswordChangeDateTime = "2020-02-01T08:00:00Z")
  )
  posta <- posta_regola()

  esito <- giro(
    log_di(reset_di(id_carla)), cartella, posta, registro = registro,
    rubrica = rubrica
  )

  # test
  # Anna e' disabilitata, l'altro non c'e' in directory: resta Bruno.
  expect_equal(vapply(mail_di(posta), `[[`, "", "to"), bruno)
  expect_equal(esito[["avvisi"]][["destinatario"]], bruno)
  # Nessuna chiave per chi non e' stato avvisato.
  expect_equal(
    names(rule_ledger_read(cartella)[["chiavi"]]),
    paste0("reset/", id_carla, "/", job_uno, "/", bruno)
  )
})


test_that("senza posta, o senza mandare, il giro calcola e non scrive", {
  # eval
  cartella <- withr::local_tempdir()
  righe <- log_di(reset_di(id_carla))

  spenta <- rule_round(
    righe, registro_reg(riga_reg()), rubrica_base(), list(), cartella, adesso
  )
  posta <- posta_regola()
  forzata <- giro(righe, cartella, posta, send = FALSE)
  scritto <- file.exists(rule_ledger_path(cartella))
  vera <- giro(righe, cartella, posta)

  # test
  # Un reset e niente preavviso: la chiave di Carla l'ha appena sostituita
  # la regola, e la data della mail delle chiavi non vale piu'.
  expect_equal(spenta[["avvisi"]][["tipo"]], "reset")
  expect_equal(spenta[["avvisi"]][["esito"]], "non_mandato")
  expect_equal(forzata[["avvisi"]][["esito"]], "non_mandato")
  expect_false(scritto)
  # Il primo giro che manda lo manda: nessuna chiave era stata scritta.
  expect_equal(vera[["avvisi"]][["esito"]], "mandato")
})


test_that("il collaudo tiene un registro suo, accanto a quello vero", {
  # eval
  cartella <- withr::local_tempdir()
  posta <- posta_regola()
  righe <- log_di(reset_di(id_carla))

  giro(righe, cartella, posta, redirect_to = "prova@example.org",
       collaudo = TRUE)
  giro(righe, cartella, posta, redirect_to = "prova@example.org",
       collaudo = TRUE)
  giro(righe, cartella, posta)

  # test
  mail <- mail_di(posta)
  expect_equal(
    vapply(mail, `[[`, "", "to"), c("prova@example.org", anna)
  )
  expect_match(mail[[1L]][["body"]], paste0("Sarebbe andato a: ", anna),
               fixed = TRUE)
  expect_true(file.exists(rule_ledger_path(cartella, collaudo = TRUE)))
  expect_match(rule_ledger_path(cartella), "avvisi-regola[.]json$")
  expect_match(
    rule_ledger_path(cartella, collaudo = TRUE),
    "avvisi-regola[.]collaudo[.]json$"
  )
})


test_that("un registro degli avvisi illeggibile ferma gli invii e lo dice", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines("{ rotto", rule_ledger_path(cartella))
  posta <- posta_regola()

  esito <- giro(log_di(reset_di(id_carla)), cartella, posta)

  # test
  expect_length(mail_di(posta), 0L)
  expect_true("REGOLA_AVVISI_ILLEGGIBILI" %in% esito[["errors"]])
})


test_that("un registro con un valore che non e' una data e' illeggibile", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines('{"chiavi": {"preavviso/x/y": "a mano"}}',
             rule_ledger_path(cartella))
  posta <- posta_regola()

  esito <- NULL
  expect_no_error(
    esito <- giro(log_di(reset_di(id_carla)), cartella, posta)
  )

  # test
  expect_false(rule_ledger_read(cartella)[["ok"]])
  expect_length(mail_di(posta), 0L)
  expect_true("REGOLA_AVVISI_ILLEGGIBILI" %in% esito[["errors"]])
})


test_that("un errore imprevisto negli avvisi e' un codice, non una morte", {
  # eval
  testthat::local_mocked_bindings(
    rule_notices = function(...) stop("guasto")
  )
  posta <- posta_regola()

  esito <- NULL
  expect_no_error(
    esito <- giro(log_di(reset_di(id_carla)), withr::local_tempdir(), posta)
  )

  # test
  expect_equal(esito[["errors"]], "REGOLA_AVVISI_IMPREVISTO")
  expect_equal(nrow(esito[["avvisi"]]), 0L)
  expect_length(mail_di(posta), 0L)
})


test_that("le chiavi piu' vecchie di 180 giorni si potano", {
  # eval
  cartella <- withr::local_tempdir()
  scritto <- rule_ledger_write(
    cartella,
    c("reset/vecchio/job" = "2026-05-01 07:30",
      "reset/recente/job" = "2026-11-01 07:30")
  )
  posta <- posta_regola()

  giro(log_di(reset_di(id_carla)), cartella, posta)
  letto <- rule_ledger_read(cartella)

  # test
  expect_true(scritto[["ok"]])
  expect_setequal(
    names(letto[["chiavi"]]),
    c("reset/recente/job", paste0("reset/", id_carla, "/", job_uno, "/", anna))
  )
  expect_equal(
    letto[["chiavi"]][[paste0("reset/", id_carla, "/", job_uno, "/", anna)]],
    "2026-11-30 07:30"
  )
})


# --- il preavviso a 45 giorni ------------------------------------------------

preavvisi <- function(rubrica, server = list(), ora = adesso,
                      cartella = withr::local_tempdir(),
                      registro = registro_reg(riga_reg())) {
  posta <- posta_regola()
  giro(log_di(), cartella, posta, registro = registro, rubrica = rubrica,
       server = server, ora = ora)
  mail_di(posta)
}

nato_il <- function(giorno, ...) {
  rubrica_di(conto_di(
    createdDateTime = paste0(giorno, "T08:00:00Z"),
    lastPasswordChangeDateTime = paste0(giorno, "T08:00:30Z"), ...
  ))
}


test_that("il preavviso parte a 45 giorni, non a 44 ne' a 59", {
  # eval
  a45 <- preavvisi(nato_il("2026-10-16"))
  a44 <- preavvisi(nato_il("2026-10-17"))
  a58 <- preavvisi(nato_il("2026-10-03"))
  a59 <- preavvisi(nato_il("2026-10-02"))

  # test
  expect_length(a45, 1L)
  expect_length(a44, 0L)
  expect_length(a58, 1L)
  expect_length(a59, 0L)
  expect_equal(a45[[1L]][["to"]], anna)
  expect_null(a45[[1L]][["cc"]])
  expect_equal(
    a45[[1L]][["subject"]],
    "[REDCap] Primo accesso in scadenza // First sign-in due soon"
  )
  # La data della mail delle chiavi: la nascita a Roma piu' 59 giorni.
  expect_match(
    a45[[1L]][["body"]], paste0("- ", carla, ": entro il 2026-12-14"),
    fixed = TRUE
  )
  expect_match(
    a45[[1L]][["body"]], paste0("- ", carla, ": by 2026-12-14"),
    fixed = TRUE
  )
  expect_match(
    a45[[1L]][["body"]],
    paste0(
      "Ricorda loro di entrare entro quella data. Dopo, la chiave ",
      "d'ingresso non vale piu': per una nuova rispondi a questa mail."
    ),
    fixed = TRUE
  )
  expect_false(grepl("[^ -~\n]", a45[[1L]][["body"]]))
  # Italian first, English between the markers, as every message of the
  # channel.
  righe <- strsplit(a45[[1L]][["body"]], "\n", fixed = TRUE)[[1L]]
  inizio <- which(righe == "=== ENGLISH START ===")
  fine <- which(righe == "=== ENGLISH END ===")
  expect_length(inizio, 1L)
  expect_length(fine, 1L)
  italiano <- grep("entro il 2026-12-14", righe, fixed = TRUE)
  inglese <- grep("by 2026-12-14", righe, fixed = TRUE)
  expect_true(italiano < inizio)
  expect_true(inizio < inglese && inglese < fine)
})


test_that("i giorni del preavviso si contano sul calendario di Roma", {
  # eval
  # Nato alle 23:30 UTC del 15 ottobre: a Roma e' gia' il 16, quindi oggi ha
  # 45 giorni e non 46.
  tardi <- preavvisi(rubrica_di(conto_di(
    createdDateTime = "2026-10-15T23:30:00Z",
    lastPasswordChangeDateTime = "2026-10-15T23:30:00Z"
  )))
  # Il 14 dicembre a Roma il preavviso del 16 ottobre ha 59 giorni.
  ultimo <- preavvisi(nato_il("2026-10-16"), ora = ora_utc("2026-12-13 23:30"))

  # test
  expect_length(tardi, 1L)
  expect_match(tardi[[1L]][["body"]], "entro il 2026-12-14", fixed = TRUE)
  expect_length(ultimo, 0L)
})


test_that("niente preavviso se entrata, chiave cambiata o account spento", {
  # eval
  entrata <- list(edc10 = list(letto = TRUE, conti = report_accounts_frame(
    list(accounts = list(list(
      username = carla, exists = TRUE,
      user_firstvisit = "2026-11-02T08:00:00Z",
      user_lastlogin = NULL, user_lastactivity = NULL
    ))),
    carla
  )))
  # Un server letto in cui la persona non e' mai entrata non ferma niente.
  mai <- list(edc10 = list(letto = TRUE, conti = report_accounts_frame(
    list(accounts = list(list(
      username = carla, exists = TRUE, user_firstvisit = NULL,
      user_lastlogin = NULL, user_lastactivity = NULL
    ))),
    carla
  )))

  # test
  expect_length(preavvisi(nato_il("2026-10-16"), server = entrata), 0L)
  expect_length(preavvisi(nato_il("2026-10-16"), server = mai), 1L)
  expect_length(
    preavvisi(rubrica_di(conto_di(
      lastPasswordChangeDateTime = "2026-10-16T08:01:01Z"
    ))),
    0L
  )
  expect_length(
    preavvisi(nato_il("2026-10-16", accountEnabled = FALSE)), 0L
  )
  # Senza una riga col referente, nessun preavviso.
  expect_length(
    preavvisi(nato_il("2026-10-16"),
              registro = registro_reg(riga_reg(owner = ""))),
    0L
  )
})


test_that("il preavviso parte una volta sola", {
  # eval
  cartella <- withr::local_tempdir()

  primo <- preavvisi(nato_il("2026-10-16"), cartella = cartella)
  secondo <- preavvisi(
    nato_il("2026-10-16"), cartella = cartella, ora = adesso + 86400
  )

  # test
  expect_length(primo, 1L)
  expect_length(secondo, 0L)
  expect_true(
    paste0("preavviso/", id_carla, "/2026-10-16T08:00:00Z/", anna) %in%
      names(rule_ledger_read(cartella)[["chiavi"]])
  )
})


test_that("niente preavviso a un referente non attivo", {
  # eval
  rubrica <- rubrica_di(
    conto_di(createdDateTime = "2026-10-16T08:00:00Z",
             lastPasswordChangeDateTime = "2026-10-16T08:00:00Z"),
    conto_di(id = "00000000-0000-0000-0000-0000000000a9",
             userPrincipalName = anna, accountEnabled = FALSE,
             createdDateTime = "2020-01-01T08:00:00Z",
             lastPasswordChangeDateTime = "2020-02-01T08:00:00Z")
  )

  # test
  expect_length(preavvisi(rubrica), 0L)
})


test_that("preavviso e reset allo stesso referente sono due mail", {
  # eval
  posta <- posta_regola()
  rubrica <- rubrica_di(
    conto_di(),
    conto_di(id = id_dario, userPrincipalName = dario)
  )
  registro <- registro_reg(
    riga_reg(record_id = "41"),
    riga_reg(record_id = "43", username = dario, applied_entra_id = id_dario)
  )

  giro(log_di(reset_di(id_dario)), withr::local_tempdir(), posta,
       registro = registro, rubrica = rubrica)

  # test
  mail <- mail_di(posta)
  expect_equal(vapply(mail, `[[`, "", "to"), c(anna, anna))
  expect_match(mail[[1L]][["subject"]], "^\\[REDCap\\] Chiave d'ingresso")
  expect_match(
    mail[[2L]][["subject"]],
    "^\\[REDCap\\] Primo accesso in scadenza"
  )
  # Un preavviso a Dario, la cui chiave la regola ha appena sostituito,
  # direbbe una data falsa.
  expect_false(grepl(dario, mail[[2L]][["body"]], fixed = TRUE))
})


# --- il lettore ---------------------------------------------------------------

risorsa_finta <- paste0(
  "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/",
  "gruppo-finto/providers/Microsoft.Automation/automationAccounts/conto-finto"
)

risposta_log <- function(righe, stato = 200L) {
  corpo <- list(tables = list(list(
    name = "PrimaryResult",
    columns = list(
      list(name = "TimeGenerated", type = "datetime"),
      list(name = "JobId_g", type = "string"),
      list(name = "ResultDescription", type = "string")
    ),
    rows = righe
  )))
  httr2::response(
    status_code = stato,
    headers = list(`Content-Type` = "application/json"),
    body = charToRaw(jsonlite::toJSON(corpo, auto_unbox = TRUE))
  )
}


test_that("il lettore chiede una query KQL nel contesto della risorsa", {
  # eval
  fatte <- new.env()
  letto <- httr2::with_mocked_responses(
    function(req) {
      fatte[["req"]] <- req
      risposta_log(list(
        list("2026-11-29T04:34:12.5Z", job_uno, azione_d31(id_carla)),
        list("2026-11-29T04:35:00Z", job_uno, esito_d31("scrivi"))
      ))
    },
    rule_log_read(finti[["gettone"]], risorsa_finta, "runbook-finto")
  )

  # test
  req <- fatte[["req"]]
  expect_equal(
    req[["url"]],
    paste0("https://api.loganalytics.io/v1", risorsa_finta, "/query")
  )
  expect_equal(httr2::req_get_method(req), "POST")
  corpo <- req[["body"]][["data"]]
  expect_equal(corpo[["timespan"]], "P7D")
  expect_match(corpo[["query"]], "AzureDiagnostics", fixed = TRUE)
  expect_match(corpo[["query"]], 'RunbookName_s == "runbook-finto"',
               fixed = TRUE)
  expect_match(corpo[["query"]], 'startswith "D31-"', fixed = TRUE)
  expect_match(
    corpo[["query"]], "project TimeGenerated, JobId_g, ResultDescription",
    fixed = TRUE
  )
  expect_true(letto[["ok"]])
  expect_equal(letto[["righe"]][["JobId"]], c(job_uno, job_uno))
  expect_equal(
    letto[["righe"]][["TimeGenerated"]][[1L]],
    ora_utc("2026-11-29 04:34:12.5")
  )
  expect_equal(rule_resets(letto[["righe"]])[["id"]], id_carla)
})


test_that("una lettura che non riesce e' REGOLA_NON_LEGGIBILE", {
  # eval
  leggi <- function(risposta, runbook = "runbook-finto",
                    risorsa = risorsa_finta) {
    suppressMessages(httr2::with_mocked_responses(
      function(req) risposta,
      rule_log_read(finti[["gettone"]], risorsa, runbook)
    ))
  }
  malformata <- httr2::response(
    status_code = 200L,
    headers = list(`Content-Type` = "application/json"),
    body = charToRaw('{"tables": "niente"}')
  )
  parziale <- httr2::response(
    status_code = 200L,
    headers = list(`Content-Type` = "application/json"),
    body = charToRaw(paste0(
      '{"tables":[{"name":"PrimaryResult","columns":[],"rows":[]}],',
      '"error":{"code":"PartialError"}}'
    ))
  )

  # test
  for (esito in list(
    leggi(risposta_log(list(), stato = 403L)),
    leggi(malformata),
    leggi(parziale),
    # Un nome che uscirebbe dalla stringa KQL non diventa una query.
    leggi(risposta_log(list()), runbook = 'x" or 1 == 1 //'),
    leggi(risposta_log(list()), risorsa = "subscriptions/senza-barra")
  )) {
    expect_false(esito[["ok"]])
    expect_equal(esito[["errors"]], "REGOLA_NON_LEGGIBILE")
    expect_null(esito[["righe"]])
  }
})


test_that("una risposta senza righe e' una lettura vuota, non un errore", {
  # eval
  letto <- httr2::with_mocked_responses(
    function(req) risposta_log(list()),
    rule_log_read(finti[["gettone"]], risorsa_finta, "runbook-finto",
                  timespan = "2026-10-01T00:00:00Z/2026-11-30T06:30:00Z")
  )

  # test
  expect_true(letto[["ok"]])
  expect_equal(nrow(letto[["righe"]]), 0L)
  expect_equal(nrow(rule_resets(letto[["righe"]])), 0L)
})


test_that("la finestra copre i sette giorni e il mese del rapporto", {
  # test
  expect_equal(
    rule_timespan(adesso, "2026-10"),
    "2026-09-30T22:00:00Z/2026-11-30T06:30:00Z"
  )
  # Il mese coperto e' piu' vicino di sette giorni solo in un mese forzato.
  expect_equal(
    rule_timespan(adesso, "2026-11"),
    "2026-10-31T23:00:00Z/2026-11-30T06:30:00Z"
  )
  expect_equal(
    rule_timespan(adesso, "2026-12"),
    "2026-11-23T06:30:00Z/2026-11-30T06:30:00Z"
  )
})


# --- la riga del mensile per IT ----------------------------------------------

test_that("il mensile conta le azioni del mese per tipo e per provenienza", {
  # eval
  righe <- log_di(
    list("2026-10-05 04:33", job_uno, azione_d31(id_carla)),
    list("2026-10-05 04:33", job_uno, azione_d31(id_carla, "disabilita")),
    list("2026-10-05 04:33", job_uno, azione_d31(id_carla, "licenze")),
    list("2026-10-05 04:33", job_uno, azione_d31(id_elsa)),
    list("2026-10-05 04:33", job_uno, azione_d31(id_elsa, "disabilita")),
    list("2026-10-05 04:40", job_uno, esito_d31("scrivi")),
    # In piano: non conta.
    list("2026-10-06 04:33", job_due, azione_d31(id_dario)),
    list("2026-10-06 04:40", job_due, esito_d31("piano")),
    # Fuori dal mese, a Roma: il primo novembre alle 00:30.
    list("2026-10-31 23:30", "00000000-0000-0000-0000-00000000a003",
         azione_d31(id_dario))
  )
  registro <- registro_reg(riga_reg())

  conti <- rule_month_counts(righe, registro, rubrica_base(), "2026-10")

  # test
  expect_equal(conti[["password"]], 2L)
  expect_equal(conti[["password_canale"]], 1L)
  expect_equal(conti[["disabilita"]], 2L)
  expect_equal(conti[["disabilita_canale"]], 1L)
  expect_equal(conti[["licenze"]], 1L)
})


test_that("nel mensile una disattivazione conta anche come chiave sostituita", {
  # eval
  # La forma vera del runbook: chi si disattiva ha una riga sola,
  # `disabilita`, e la password gia' sostituita.
  righe <- log_di(
    list("2026-10-05 04:33", job_uno, azione_d31(id_carla, "disabilita")),
    list("2026-10-05 04:33", job_uno, azione_d31(id_elsa)),
    list("2026-10-05 04:40", job_uno, esito_d31("scrivi"))
  )
  registro <- registro_reg(riga_reg())

  conti <- rule_month_counts(righe, registro, rubrica_base(), "2026-10")

  # test
  expect_equal(conti[["password"]], 2L)
  expect_equal(conti[["password_canale"]], 1L)
  expect_equal(conti[["disabilita"]], 1L)
  expect_equal(conti[["disabilita_canale"]], 1L)
})


test_that("la riga del mensile dice i numeri, o che la fonte non si legge", {
  # eval
  letta <- rule_month_line(
    list(letta = TRUE, password = 3L, password_canale = 1L, disabilita = 2L,
         disabilita_canale = 0L, licenze = 4L),
    "2026-10"
  )
  non_letta <- rule_month_line(list(letta = FALSE), "2026-10")

  # test
  expect_equal(
    letta[["it"]],
    paste0(
      "Regola sugli account mai usati, ottobre 2026: 3 chiavi sostituite ",
      "(1 di account chiesti col canale), 2 account disattivati (0), ",
      "4 licenze tolte."
    )
  )
  expect_match(letta[["en"]], "October 2026", fixed = TRUE)
  expect_match(non_letta[["it"]], "non si leggono", fixed = TRUE)
  expect_false(grepl("[0-9] chiavi", non_letta[["it"]]))
})


test_that("la mail a IT porta la riga della regola quando c'e'", {
  # eval
  periodo <- report_month(adesso)
  base <- list(
    senza_referente = data.frame(
      record_id = "41", first_name = "Carla", last_name = "Inventata",
      username = carla, server = "edc10", project_id = "9301",
      creator = "", motivo = "non_stabilito", outcome = "applied",
      stringsAsFactors = FALSE
    )
  )
  con_regola <- base
  con_regola[["regola"]] <- list(
    letta = TRUE, password = 3L, password_canale = 1L, disabilita = 2L,
    disabilita_canale = 0L, licenze = 4L
  )

  senza <- report_it_message(base, periodo)
  con <- report_it_message(con_regola, periodo)

  # test
  expect_false(grepl("Regola sugli account", senza[["body"]], fixed = TRUE))
  expect_match(
    con[["body"]], "Regola sugli account mai usati, ottobre 2026: 3 chiavi",
    fixed = TRUE
  )
  expect_match(
    con[["body"]], "Rule on never-used accounts, October 2026: 3 keys",
    fixed = TRUE
  )
  # Un'informazione, non una cosa da guardare.
  expect_equal(con[["n"]], senza[["n"]])
})
