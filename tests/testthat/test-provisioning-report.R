# The monthly report to the referents. Every person, address and project in
# this file is invented; projects live above the fixture floor, like the rest
# of the suite.

# One event of a row's log, newest first in the frame as REDCap answers.
evento <- function(timestamp, username, details, record = "41",
                   action = "Update record") {
  data.frame(
    timestamp = timestamp, username = username, action = action,
    details = details, record = record, stringsAsFactors = FALSE
  )
}

canale <- "svc-canale-prova"


# --- the month ---------------------------------------------------------------

test_that("the report of the first of the month covers the month before", {
  # eval
  periodo <- report_month(as.POSIXct("2026-11-01 06:30", tz = "UTC"))

  # test
  expect_equal(periodo[["mese"]], "2026-10")
  expect_false(periodo[["forzato"]])
  expect_equal(periodo[["giorno"]], 1L)
  # 06:30 UTC is 07:30 in Rome in November: the hour the mail says it read
  # the state at is the one a person in Padova reads on the clock.
  expect_equal(periodo[["letto"]], "2026-11-01 07:30")
  expect_equal(periodo[["oggi"]], as.Date("2026-11-01"))
  expect_equal(periodo[["prossimo"]], as.Date("2026-12-01"))
})


test_that("the month turns at midnight in Rome, not at midnight UTC", {
  # eval
  # 23:30 UTC on 31 October is already half past midnight on 1 November in
  # Rome. Cut in UTC, this run would still be in October and would cover
  # September.
  periodo <- report_month(as.POSIXct("2026-10-31 23:30", tz = "UTC"))

  # test
  expect_equal(periodo[["mese"]], "2026-10")
  expect_equal(periodo[["giorno"]], 1L)
})


test_that("January's report covers December of the year before", {
  # eval
  periodo <- report_month(as.POSIXct("2027-01-01 06:30", tz = "UTC"))

  # test
  expect_equal(periodo[["mese"]], "2026-12")
  expect_equal(periodo[["prossimo"]], as.Date("2027-02-01"))
})


test_that("a forced month replaces the one the clock gives, and says so", {
  # eval
  periodo <- report_month(
    as.POSIXct("2026-10-20 08:00", tz = "UTC"), forced = "2026-10"
  )

  # test
  expect_equal(periodo[["mese"]], "2026-10")
  expect_true(periodo[["forzato"]])
  # The day stays the real one: it is what lateness is judged on.
  expect_equal(periodo[["giorno"]], 20L)
  expect_equal(periodo[["prossimo"]], as.Date("2026-12-01"))
})


test_that("a forced month that is not a month stops the run", {
  ora <- as.POSIXct("2026-10-20 08:00", tz = "UTC")

  expect_error(report_month(ora, forced = "2026-13"), "AAAA-MM")
  expect_error(report_month(ora, forced = "ottobre"), "AAAA-MM")
  expect_error(report_month(ora, forced = "2026-1"), "AAAA-MM")
})


test_that("a month is said in both languages without asking the locale", {
  expect_equal(
    report_month_words("2026-10"),
    c(it = "ottobre 2026", en = "October 2026")
  )
  expect_equal(
    report_day_words(as.Date("2026-12-01")),
    c(it = "1 dicembre 2026", en = "1 December 2026")
  )
})


# --- when a request was activated -------------------------------------------

test_that("activation is the channel's first seal, not the last outcome", {
  # eval
  # Newest first, as REDCap answers. The row was applied on the 8th, modified
  # by its creator on the 11th and applied again on the 12th: `outcome_at`
  # would say the 12th, and the request would look activated twice.
  eventi <- rbind(
    evento("2026-10-12 06:03", canale,
           "outcome = 'applied', applied_seal = 'bbbbbbbbbbbb'"),
    evento("2026-10-11 15:20", "anna.esempio@ubep.unipd.it",
           "role_name = 'data_entry'"),
    evento("2026-10-08 23:03", canale, paste0(
      "outcome = 'applied', applied_seal = 'aaaaaaaaaaaa', ",
      "seal_state = 'intact'"
    )),
    evento("2026-10-08 10:00", "anna.esempio@ubep.unipd.it",
           "record_id = '41', role_name = 'user'", action = "Create record 41")
  )

  # test
  expect_equal(
    report_executions(eventi, "41"),
    c("2026-10-08 23:03", "2026-10-12 06:03")
  )
})


test_that("events of other records are dropped here, whatever REDCap sent", {
  # eval
  # Whether `exportLogging` honors `record` is measured only with the 0.19.0
  # in service. If it does not, the answer is the whole log, and another
  # row's execution must not date this one.
  eventi <- rbind(
    evento("2026-10-09 06:03", canale,
           "applied_seal = 'cccccccccccc'", record = "42"),
    evento("2026-10-08 23:03", canale,
           "applied_seal = 'aaaaaaaaaaaa'", record = "41"),
    evento("2026-09-30 23:03", canale,
           "applied_seal = 'dddddddddddd'", record = "42")
  )

  # test
  expect_equal(report_executions(eventi, "41"), "2026-10-08 23:03")
})


test_that("a log with no seal by the channel has no activation", {
  # eval
  eventi <- rbind(
    evento("2026-10-08 23:03", canale, "outcome = 'transport_error'"),
    # A seal blanked is not an execution: the round seals what it applied,
    # and an empty value applied nothing.
    evento("2026-10-07 23:03", canale, "applied_seal = ''")
  )

  # test
  expect_equal(report_executions(eventi, "41"), character())
  expect_equal(report_executions(eventi[0, ], "41"), character())
})


test_that("a record id used before keeps its earlier life out of the date", {
  # eval
  # The register reuses ids: one was created for a field test, deleted with
  # the rest on 2026-09-01, and created again as the first real request.
  # Asked by `record`, REDCap answers with both lives, newest first.
  vecchia_e_nuova <- rbind(
    evento("2026-10-12 06:03", canale, "applied_seal = 'bbbbbbbbbbbb'"),
    evento("2026-10-08 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'"),
    evento("2026-10-08 10:00", "anna.esempio@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41"),
    evento("2026-09-01 12:00", "amministratore.prova@ubep.unipd.it",
           "record_id = '41'", action = "Delete record 41"),
    evento("2026-08-15 23:03", canale, "applied_seal = 'eeeeeeeeeeee'"),
    evento("2026-08-15 10:00", "collaudo.prova@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41")
  )

  # test
  # The old life's execution would date the request in August, and the
  # October one would read as a change: a new request reported as modified.
  expect_equal(
    report_executions(vecchia_e_nuova, "41"),
    c("2026-10-08 23:03", "2026-10-12 06:03")
  )
})


test_that("a new life not executed yet does not inherit the old one's date", {
  # eval
  eventi <- rbind(
    evento("2026-10-08 10:00", "anna.esempio@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41"),
    evento("2026-08-15 23:03", canale, "applied_seal = 'eeeeeeeeeeee'"),
    evento("2026-08-15 10:00", "collaudo.prova@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41")
  )

  # test
  expect_equal(report_executions(eventi, "41"), character())
})


test_that("another account that served the old life does not blind the new", {
  # eval
  # A field test that ran under a different token wrote the channel's fields
  # under a second account. Counted on the whole log, the date would be
  # unknown; the row that stands now was executed by one account only.
  eventi <- rbind(
    evento("2026-10-08 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'"),
    evento("2026-10-08 10:00", "anna.esempio@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41"),
    evento("2026-08-15 23:03", "svc-collaudo-prova",
           "applied_seal = 'eeeeeeeeeeee'"),
    evento("2026-08-15 10:00", "collaudo.prova@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41")
  )

  # test
  expect_equal(report_executions(eventi, "41"), "2026-10-08 23:03")
})


test_that("the creator of a reused id is the one of the life standing now", {
  # eval
  # What the report sends a row by. `log_creators()` reads the creations
  # newest first and takes the first, which is the current life; this pins
  # it from the report's side too, since a report sent to the creator of a
  # row that no longer exists would describe somebody else's request.
  creazioni <- rbind(
    evento("2026-10-08 10:00", "anna.esempio@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41"),
    evento("2026-08-15 10:00", "collaudo.prova@ubep.unipd.it",
           "record_id = '41'", action = "Create record 41")
  )

  # test
  expect_equal(log_creators(creazioni, "41"), "anna.esempio@ubep.unipd.it")
})


test_that("two accounts writing the channel's fields leave the date unknown", {
  # eval
  # Only the channel writes `applied_seal`; a second account doing it is
  # nothing anybody planned, and which of the two executed the row is not a
  # question the log can answer.
  eventi <- rbind(
    evento("2026-10-09 06:03", "qualcun.altro@ubep.unipd.it",
           "applied_seal = 'cccccccccccc'"),
    evento("2026-10-08 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'")
  )

  # test
  expect_identical(report_executions(eventi, "41"), NA_character_)
})


test_that("with the channel's account configured, another account's seal is ignored", { # nolint: line_length_linter.
  # eval
  eventi <- rbind(
    evento("2026-10-09 06:03", "qualcun.altro@ubep.unipd.it",
           "applied_seal = 'cccccccccccc'"),
    evento("2026-10-08 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'")
  )

  # test
  # Nothing is left to guess: the channel is the configured account, and a
  # write of the seal by anybody else executed nothing.
  expect_equal(report_executions(eventi, "41", canale), "2026-10-08 23:03")
  expect_equal(report_person_since(eventi, "41", canale), "2026-10-08 23:03")
})


# --- the first sign-in, from Entra ------------------------------------------

# One directory account in the shape the sweep hands back, built through the
# same function, so the report is tested against the frame that arrives.
conto <- function(...) {
  utils::modifyList(
    list(
      id = "00000000-0000-0000-0000-000000000001",
      userPrincipalName = "carla.inventata@ubep.unipd.it",
      givenName = "Carla", surname = "Inventata",
      createdDateTime = "2026-09-12T08:00:00Z",
      lastPasswordChangeDateTime = "2026-09-12T08:00:00Z",
      accountEnabled = TRUE, userType = "Member"
    ),
    list(...)
  )
}

rubrica <- function(...) {
  directory_frame(list(...))
}


test_that("the tolerance between the dates is sixty seconds, in one place", {
  expect_equal(report_tolerance(), 60)
  expect_equal(report_grace_days(), 30L)
})


test_that("equal dates mean nobody has signed in, within the tolerance", {
  # eval
  uguali <- rubrica(conto())
  vicine <- rubrica(conto(lastPasswordChangeDateTime = "2026-09-12T08:01:00Z"))
  lontane <- rubrica(conto(lastPasswordChangeDateTime = "2026-09-12T08:01:01Z"))

  # test
  expect_equal(
    report_first_access(uguali, "carla.inventata@ubep.unipd.it"),
    "mai_entrata"
  )
  # Sixty seconds is inside; sixty-one is a key that changed.
  expect_equal(
    report_first_access(vicine, "carla.inventata@ubep.unipd.it"),
    "mai_entrata"
  )
  expect_equal(
    report_first_access(lontane, "carla.inventata@ubep.unipd.it"),
    "entrata"
  )
})


test_that("the tolerance is read from the constant, not written twice", {
  # eval
  lontane <- rubrica(conto(lastPasswordChangeDateTime = "2026-09-12T08:05:00Z"))

  # test
  expect_equal(
    report_first_access(
      lontane, "carla.inventata@ubep.unipd.it", tolerance = 600
    ),
    "mai_entrata"
  )
})


test_that("the account is found whatever the case of the name", {
  expect_equal(
    report_first_access(rubrica(conto()), " Carla.Inventata@UBEP.unipd.it "),
    "mai_entrata"
  )
})


test_that("an account that cannot sign in or cannot be judged says why", {
  # eval
  disabilitato <- rubrica(conto(accountEnabled = FALSE))
  senza_stato <- rubrica(conto(accountEnabled = NULL))
  senza_nascita <- rubrica(conto(createdDateTime = NULL))
  senza_chiave <- rubrica(conto(lastPasswordChangeDateTime = NULL))
  upn <- "carla.inventata@ubep.unipd.it"

  # test
  # Disabled: it cannot make a first sign-in, and the referent is not the one
  # to ask why. It goes to IT, like the three that cannot be judged.
  expect_equal(report_first_access(disabilitato, upn), "disabilitato")
  expect_equal(report_first_access(senza_stato, upn), "non_giudicabile")
  # Null for some accounts created before June 2018, says Learn.
  expect_equal(report_first_access(senza_nascita, upn), "senza_creazione")
  expect_equal(report_first_access(senza_chiave, upn), "non_giudicabile")
  expect_equal(
    report_first_access(rubrica(conto()), "nessuno@ubep.unipd.it"),
    "non_trovato"
  )
  expect_equal(report_first_access(rubrica(conto()), ""), "non_trovato")
})


# --- which rows, and whose ---------------------------------------------------

# One register row as the round leaves it once applied. Projects above the
# fixture floor; people and addresses invented.
richiesta <- function(...) {
  utils::modifyList(
    list(
      record_id = "41", server = "edc10", project_id = "9301",
      username = "carla.inventata@ubep.unipd.it",
      first_name = "Carla", last_name = "Inventata",
      contact_email = "carla.inventata@example.org", identity = "created",
      role_name = "user", dag_name = "", expiration = "",
      requested_by = "anna.esempio@ubep.unipd.it", request_status = "active",
      outcome = "applied", outcome_detail = "",
      outcome_at = "2026-10-08 21:03", applied_as = "",
      applied_seal = "aaaaaaaaaaaa", seal_state = "intact", approved_seal = ""
    ),
    list(...)
  )
}

registro_di <- function(...) {
  do.call(rbind, lapply(list(...), as.data.frame, stringsAsFactors = FALSE))
}

novembre <- function() {
  report_month(as.POSIXct("2026-11-01 06:30", tz = "UTC"))
}

referente <- "anna.esempio@ubep.unipd.it"

# The people a ledger entry names, one row for each person and server.
coppie <- function(upn = character(), server = rep("", length(upn))) {
  data.frame(upn = upn, server = server, stringsAsFactors = FALSE)
}


test_that("only active rows the channel has executed enter the report", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    # Revoked: the access is gone, and a revocation the round carried out
    # closes with `applied` too, so the filter is on the request.
    richiesta(record_id = "42", request_status = "revoked"),
    # Never executed, so no access: every change of outcome already has its
    # mail. A row executed and then stopped is another matter, below.
    richiesta(record_id = "43", outcome = "transport_error", applied_seal = ""),
    richiesta(record_id = "44", outcome = "held", applied_seal = "")
  )
  esecuzioni <- rep(list("2026-10-08 23:03"), 4L)

  righe <- report_rows(registro, rep(referente, 4L), esecuzioni, novembre())

  # test
  expect_equal(righe[["record_id"]], "41")
  expect_equal(righe[["creator"]], referente)
  expect_equal(righe[["attivata_il"]], "2026-10-08 23:03")
  expect_equal(righe[["nel_mese"]], "attivata")
})


test_that("a row is new, modified or neither, and later ones wait", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42"),
    richiesta(record_id = "43"),
    richiesta(record_id = "44"),
    richiesta(record_id = "45")
  )
  esecuzioni <- list(
    # Activated on the last evening of the month, Italian time: inside.
    "2026-10-31 22:00",
    # Activated in September, executed again in October after a change.
    c("2026-09-12 23:03", "2026-10-20 07:03"),
    # Activated in September and left alone.
    "2026-09-12 23:03",
    # Activated after the month: it belongs to the next report.
    "2026-11-01 00:03",
    # Activated in September, changed in November: not this month's news.
    c("2026-09-12 23:03", "2026-11-01 00:03")
  )

  righe <- report_rows(registro, rep(referente, 5L), esecuzioni, novembre())

  # test
  expect_equal(righe[["record_id"]], c("41", "42", "43", "45"))
  expect_equal(righe[["nel_mese"]], c("attivata", "modificata", "", ""))
})


test_that("a row without a date is kept for IT, an unread one is left out", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42"),
    richiesta(record_id = "43")
  )
  # `NULL` is a log the run could not read: the run sends nothing that day,
  # and the row is not judged on a reading that did not happen.
  esecuzioni <- list(character(), NA_character_, NULL)

  righe <- report_rows(registro, rep(referente, 3L), esecuzioni, novembre())

  # test
  expect_equal(righe[["record_id"]], c("41", "42"))
  expect_equal(righe[["senza_data"]], c(TRUE, TRUE))
  # No seal by the channel, and seals by two accounts: IT looks for different
  # things in the two.
  expect_equal(righe[["data_motivo"]], c("senza_sigillo", "log_ambiguo"))
})


# The directory of the tests below: the referent, a second referent, and the
# people they asked for.
rubrica_mensile <- function(...) {
  persone <- list(
    conto(userPrincipalName = "anna.esempio@ubep.unipd.it",
          createdDateTime = "2025-01-10T08:00:00Z",
          lastPasswordChangeDateTime = "2025-03-01T08:00:00Z"),
    conto(userPrincipalName = "bruno.fittizio@ubep.unipd.it",
          createdDateTime = "2025-01-10T08:00:00Z",
          lastPasswordChangeDateTime = "2025-03-01T08:00:00Z"),
    # Never signed in: the two dates are equal.
    conto(userPrincipalName = "carla.inventata@ubep.unipd.it",
          createdDateTime = "2026-08-03T08:00:00Z",
          lastPasswordChangeDateTime = "2026-08-03T08:00:00Z"),
    # Signed in: the key changed a week after the account was born.
    conto(userPrincipalName = "dario.ipotetico@ubep.unipd.it",
          createdDateTime = "2026-08-03T08:00:00Z",
          lastPasswordChangeDateTime = "2026-08-10T08:00:00Z")
  )
  directory_frame(c(persone, list(...)))
}


# --- the servers that decide the first sign-in ----------------------------

carla <- "carla.inventata@ubep.unipd.it"
dario <- "dario.ipotetico@ubep.unipd.it"

# What a module answers for a person who has entered, as the report reads it.
entrata_su <- function(upn, prima = "2026-09-01T08:00:00Z", login = NULL,
                       attivita = NULL) {
  list(
    username = upn, exists = TRUE, user_firstvisit = prima,
    user_lastlogin = login, user_lastactivity = attivita
  )
}

# A server that was read: the persons given have entered, the others are not
# on it.
server_letto <- function(...) {
  accounts <- list(...)
  list(
    letto = TRUE,
    conti = report_accounts_frame(
      list(accounts = accounts),
      vapply(accounts, `[[`, "", "username")
    )
  )
}

# A server that was not read.
server_muto <- function(motivo = "TRASPORTO_CONTRATTO_DISALLINEATO") {
  list(letto = FALSE, motivo = motivo)
}

# The servers of some rows, all read, with the answer the old rule would have
# given for each person: whoever Entra says has entered has entered.
server_come_entra <- function(righe, rubrica) {
  upn <- unique(as.character(righe[["username"]]))
  entrati <- upn[vapply(
    upn, function(chi) identical(report_first_access(rubrica, chi), "entrata"),
    logical(1)
  )]
  letto <- do.call(server_letto, lapply(entrati, entrata_su))
  servers <- unique(as.character(righe[["server"]]))
  stats::setNames(rep(list(letto), length(servers)), servers)
}


test_that("the first-access item waits thirty days on the calendar", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", project_id = "9301"),
    richiesta(record_id = "42", project_id = "9302")
  )
  # The 2nd of October is 30 days before the 1st of November; the 3rd is 29.
  esecuzioni <- list("2026-10-02 23:03", "2026-10-03 23:03")
  righe <- report_rows(registro, rep(referente, 2L), esecuzioni, novembre())

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )
  mio <- rapporto[["referenti"]][[referente]]

  # test
  persone <- mio[["senza_primo_accesso"]]
  expect_length(persone, 1L)
  expect_equal(persone[[1L]][["upn"]], "carla.inventata@ubep.unipd.it")
  expect_equal(persone[[1L]][["progetti"]][["project_id"]], "9301")
  expect_equal(persone[[1L]][["attivata_il"]], "2026-10-02")
  expect_equal(persone[[1L]][["giorni"]], 30L)
  # Both rows were activated in October, so both are news this month.
  expect_equal(mio[["attivati"]][["record_id"]], c("41", "42"))
})


test_that("a person is one item per server, with every project there", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9302"),
    richiesta(record_id = "42", server = "edc10", project_id = "9301"),
    richiesta(record_id = "43", server = "edc12", project_id = "9303"),
    richiesta(record_id = "44", username = "dario.ipotetico@ubep.unipd.it")
  )
  esecuzioni <- list(
    "2026-08-03 23:03", "2026-09-12 23:03", "2026-09-20 23:03",
    "2026-08-03 23:03"
  )
  righe <- report_rows(registro, rep(referente, 4L), esecuzioni, novembre())

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )
  persone <- rapporto[["referenti"]][[referente]][["senza_primo_accesso"]]

  # test
  # Dario signed in, so he is not there; Carla is there once for each server.
  expect_length(persone, 2L)
  su_edc10 <- persone[[1L]]
  expect_equal(su_edc10[["nome"]], "Carla Inventata")
  expect_equal(su_edc10[["server"]], "edc10")
  expect_equal(su_edc10[["progetti"]][["server"]], c("edc10", "edc10"))
  expect_equal(su_edc10[["progetti"]][["project_id"]], c("9301", "9302"))
  # Dated by her oldest request on that server: 90 days, three months of
  # thirty.
  expect_equal(su_edc10[["attivata_il"]], "2026-08-03")
  expect_equal(su_edc10[["giorni"]], 90L)
  expect_equal(su_edc10[["mesi"]], 3L)
  expect_equal(su_edc10[["segnalata"]], character())
  su_edc12 <- persone[[2L]]
  expect_equal(su_edc12[["server"]], "edc12")
  expect_equal(su_edc12[["progetti"]][["project_id"]], "9303")
  expect_equal(su_edc12[["attivata_il"]], "2026-09-20")
  expect_equal(su_edc12[["giorni"]], 42L)
  expect_equal(su_edc12[["mesi"]], 1L)
  # None of the four was activated or changed in October.
  expect_equal(nrow(rapporto[["referenti"]][[referente]][["attivati"]]), 0L)
})


test_that("an expired access is news in its month and nothing after", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", expiration = "2026-10-31"),
    richiesta(record_id = "42", expiration = "2026-11-01"),
    richiesta(record_id = "43", expiration = "2026-11-02",
              username = "bruno.fittizio@ubep.unipd.it")
  )
  esecuzioni <- list(
    "2026-10-01 10:00", "2026-09-01 10:00", "2026-09-01 10:00"
  )
  righe <- report_rows(registro, rep(referente, 3L), esecuzioni, novembre())

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )
  mio <- rapporto[["referenti"]][[referente]]

  # test
  # REDCap refuses on `expiration <= today`, so the 1st of November, read on
  # the 1st of November, is already over: neither Carla row is asked about,
  # and Bruno signed in long ago.
  expect_length(mio[["senza_primo_accesso"]], 0L)
  expect_equal(mio[["attivati"]][["record_id"]], "41")
})


test_that("a person asked for by two referents is in both, with each's rows", {
  # eval
  bruno <- "bruno.fittizio@ubep.unipd.it"
  registro <- registro_di(
    richiesta(record_id = "41", project_id = "9301"),
    richiesta(record_id = "42", project_id = "9302")
  )
  righe <- report_rows(
    registro, c(referente, bruno),
    list("2026-08-03 23:03", "2026-09-03 23:03"), novembre()
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )

  # test
  expect_setequal(names(rapporto[["referenti"]]), c(referente, bruno))
  di <- function(chi) {
    rapporto[["referenti"]][[chi]][["senza_primo_accesso"]][[1L]]
  }
  expect_equal(di(referente)[["progetti"]][["project_id"]], "9301")
  expect_equal(di(bruno)[["progetti"]][["project_id"]], "9302")
  expect_null(rapporto[["it"]])
})


test_that("earlier reports are read back for the same referent only", {
  # eval
  registro <- registro_di(richiesta(record_id = "41"))
  righe <- report_rows(
    registro, referente, list("2026-08-03 23:03"), novembre()
  )
  precedenti <- list(
    list(destinatario = referente, at = "2026-09-01 07:31",
         senza_primo_accesso = coppie()),
    list(destinatario = referente, at = "2026-10-01 07:30",
         senza_primo_accesso = coppie("Carla.Inventata@ubep.unipd.it")),
    # Somebody else's report about the same person is somebody else's.
    list(destinatario = "bruno.fittizio@ubep.unipd.it",
         at = "2026-10-02 07:30",
         senza_primo_accesso = coppie("carla.inventata@ubep.unipd.it"))
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(), precedenti,
    servers = server_come_entra(righe, rubrica_mensile())
  )

  # test
  carla <- rapporto[["referenti"]][[referente]][["senza_primo_accesso"]][[1L]]
  expect_equal(carla[["segnalata"]], "2026-10-01")
})


test_that("every person of a report with several is read back", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(
      record_id = "42", username = "elena.supposta@ubep.unipd.it",
      first_name = "Elena", last_name = "Supposta"
    )
  )
  righe <- report_rows(
    registro, c(referente, referente),
    list("2026-08-03 23:03", "2026-08-03 23:03"), novembre()
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "elena.supposta@ubep.unipd.it",
          createdDateTime = "2026-08-03T08:00:00Z",
          lastPasswordChangeDateTime = "2026-08-03T08:00:00Z")
  )
  precedenti <- list(
    list(destinatario = referente, at = "2026-10-01 07:30",
         senza_primo_accesso = coppie(
           c("elena.supposta@ubep.unipd.it", "Carla.Inventata@ubep.unipd.it"),
           c("edc10", "edc10")
         ))
  )

  rapporto <- report_assemble(
    righe, rubrica, novembre(), precedenti,
    servers = server_come_entra(righe, rubrica)
  )

  # test
  persone <- rapporto[["referenti"]][[referente]][["senza_primo_accesso"]]
  expect_length(persone, 2L)
  expect_equal(
    vapply(persone, function(p) p[["segnalata"]], ""),
    c("2026-10-01", "2026-10-01")
  )
})


test_that("rows with nobody to send them to go to IT, with the reason", {
  # eval
  sconosciuto <- "chi.non.esiste@ubep.unipd.it"
  spento <- "bruno.fittizio@ubep.unipd.it"
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42"),
    richiesta(record_id = "43")
  )
  righe <- report_rows(
    registro, c("", spento, sconosciuto),
    rep(list("2026-10-08 23:03"), 3L), novembre()
  )
  rubrica <- rubrica_mensile()
  rubrica[["accountEnabled"]][
    rubrica[["userPrincipalName"]] == spento
  ] <- FALSE

  rapporto <- report_assemble(
    righe, rubrica, novembre(),
    servers = server_come_entra(righe, rubrica)
  )

  # test
  # A creator the log does not name, one whose account is disabled, one the
  # directory does not hold: none receives anything, and IT gets the rows.
  expect_length(rapporto[["referenti"]], 0L)
  fuori <- rapporto[["it"]][["senza_referente"]]
  expect_equal(fuori[["record_id"]], c("41", "42", "43"))
  expect_equal(
    fuori[["motivo"]], c("non_stabilito", "disabilitato", "non_trovato")
  )
  expect_equal(rapporto[["senza_creatore"]], 3L)
})


test_that("a person the report cannot judge goes to IT, not to the referent", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41",
              username = "elena.supposta@ubep.unipd.it",
              first_name = "Elena", last_name = "Supposta"),
    richiesta(record_id = "42",
              username = "franco.presunto@ubep.unipd.it",
              first_name = "Franco", last_name = "Presunto"),
    richiesta(record_id = "43",
              username = "gina.immaginaria@ubep.unipd.it",
              first_name = "Gina", last_name = "Immaginaria"),
    # Not old enough to be judged: no item anywhere.
    richiesta(record_id = "44",
              username = "elena.supposta@ubep.unipd.it",
              first_name = "Elena", last_name = "Supposta")
  )
  righe <- report_rows(
    registro, rep(referente, 4L),
    list("2026-08-03 23:03", "2026-08-03 23:03", "2026-08-03 23:03",
         "2026-10-20 23:03"),
    novembre()
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "elena.supposta@ubep.unipd.it",
          accountEnabled = FALSE),
    conto(userPrincipalName = "franco.presunto@ubep.unipd.it",
          createdDateTime = NULL)
  )

  # Entra's verdicts are what the report judges on when a server did not
  # answer: here the one of the person's instance.
  rapporto <- report_assemble(
    righe, rubrica, novembre(),
    servers = list(edc10 = server_muto())
  )

  # test
  mio <- rapporto[["referenti"]][[referente]]
  expect_length(mio[["senza_primo_accesso"]], 0L)
  persone <- rapporto[["it"]][["non_giudicabili"]]
  expect_equal(
    vapply(persone, `[[`, "", "upn"),
    c(
      "elena.supposta@ubep.unipd.it", "franco.presunto@ubep.unipd.it",
      "gina.immaginaria@ubep.unipd.it"
    )
  )
  expect_equal(
    vapply(persone, `[[`, "", "motivo"),
    c("disabilitato", "senza_creazione", "non_trovato")
  )
  expect_equal(vapply(persone, `[[`, "", "referente"), rep(referente, 3L))
  # The referent still gets a report: they have active requests.
  expect_equal(mio[["attivati"]][["record_id"]], "44")
  expect_equal(rapporto[["senza_creatore"]], 0L)
})


test_that("a row the log does not date goes to IT whoever created it", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42")
  )
  righe <- report_rows(
    registro, c(referente, referente),
    list(character(), "2026-09-08 23:03"), novembre()
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )

  # test
  expect_equal(rapporto[["it"]][["senza_data"]][["record_id"]], "41")
  # The other row still makes Anna a referent with a report due.
  expect_named(rapporto[["referenti"]], referente)
})


test_that("a referent with only old, quiet requests still has a report", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", username = "dario.ipotetico@ubep.unipd.it")
  )
  righe <- report_rows(
    registro, referente, list("2026-08-03 23:03"), novembre()
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = server_come_entra(righe, rubrica_mensile())
  )

  # test
  # Decided on 2026-10-15: whoever has an active and applied request gets the
  # report, and an all-clear is a report too.
  mio <- rapporto[["referenti"]][[referente]]
  expect_equal(nrow(mio[["attivati"]]), 0L)
  expect_length(mio[["senza_primo_accesso"]], 0L)
})


# --- the first sign-in, per server -------------------------------------------

# Carla and Dario, both activated in August on edc10. Carla's two dates on
# Entra are equal; Dario's key changed a week after his account was born.
assemblato <- function(servers = list(), previous = list(), registro = NULL,
                       esecuzioni = NULL, rubrica = rubrica_mensile(),
                       periodo = novembre()) {
  registro <- registro %||% registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42", username = dario,
              first_name = "Dario", last_name = "Ipotetico")
  )
  esecuzioni <- esecuzioni %||% rep(list("2026-08-03 23:03"), nrow(registro))
  righe <- report_rows(
    registro, rep(referente, nrow(registro)), esecuzioni, periodo
  )
  report_assemble(
    righe, rubrica, periodo, previous, servers = servers,
    stopped = report_stopped_rows(registro)
  )
}

# A row the round stopped because the account of its person is disabled.
ferma <- function(...) {
  richiesta(
    outcome = "transport_error",
    outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO", ...
  )
}

voci_b <- function(rapporto) {
  rapporto[["referenti"]][[referente]][["senza_primo_accesso"]]
}

# What IT gets, made by the code from invented people: the server edc12 was
# not read and Carla fell back on Entra for it; three rows are stopped on a
# disabled account.
per_it_con_ferme <- function() {
  elena <- "elena.supposta@ubep.unipd.it"
  assemblato(
    servers = list(
      edc10 = server_letto(entrata_su(carla), entrata_su(dario)),
      edc12 = server_muto()
    ),
    registro = registro_di(
      richiesta(record_id = "41"),
      richiesta(record_id = "42", server = "edc12", project_id = "9302"),
      ferma(record_id = "51", username = elena,
            first_name = "Elena", last_name = "Supposta"),
      ferma(record_id = "52", username = dario,
            first_name = "Dario", last_name = "Ipotetico",
            project_id = "9302"),
      ferma(record_id = "53", username = elena, server = "edc12",
            first_name = "Elena", last_name = "Supposta",
            project_id = "9303")
    )
  )[["it"]]
}

test_that("il server decide la voce B anche quando Entra dice entrata", {
  # eval
  # Dario: chiave cambiata su Entra, ma assente da edc10.
  persone <- voci_b(assemblato(servers = list(edc10 = server_letto())))

  # test
  expect_equal(vapply(persone, `[[`, "", "upn"), c(carla, dario))
  expect_equal(persone[[2L]][["server"]], "edc10")
  expect_equal(persone[[2L]][["fonte"]], "server")
  expect_equal(persone[[2L]][["limite"]], "")
  expect_equal(persone[[2L]][["progetti"]][["server"]], "edc10")
})


test_that("una persona entrata sul server non e' nella voce B", {
  # eval
  # Carla ha user_firstvisit su edc10 anche se Entra ha le date uguali.
  rapporto <- assemblato(servers = list(edc10 = server_letto(
    entrata_su(carla), entrata_su(dario)
  )))

  # test
  expect_length(voci_b(rapporto), 0L)
  expect_null(rapporto[["it"]])
})


test_that("la data limite D-31 c'e' solo con la chiave della creazione", {
  # eval
  persone <- voci_b(assemblato(servers = list(edc10 = server_letto())))

  # test
  # Carla: createdDateTime 2026-08-03T08:00:00Z uguale alla chiave, 59 giorni
  # dopo la nascita dell'account.
  expect_equal(persone[[1L]][["limite"]], "2026-10-01")
  # Dario: le date divergono, e la riga non dice altro che il server.
  expect_equal(persone[[2L]][["limite"]], "")
})


test_that("la data limite non esce se la data di creazione non si legge", {
  # eval
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = carla,
          createdDateTime = "2026-08-03T10:00:00+02:00",
          lastPasswordChangeDateTime = "2026-08-03T10:00:00+02:00")
  )
  rubrica <- rubrica[!duplicated(rubrica[["userPrincipalName"]],
                                 fromLast = TRUE), ]

  persone <- voci_b(assemblato(
    servers = list(edc10 = server_letto(entrata_su(dario))),
    rubrica = rubrica
  ))

  # test
  # Una data che non ha la forma di Graph non da' una data limite sbagliata.
  expect_equal(vapply(persone, `[[`, "", "upn"), carla)
  expect_equal(persone[[1L]][["limite"]], "")
})


test_that("un server non letto ricade su Entra, e IT lo sa", {
  # eval
  a <- assemblato(servers = list(edc10 = server_muto()))

  # test
  persone <- voci_b(a)
  expect_equal(vapply(persone, `[[`, "", "upn"), carla)
  expect_equal(vapply(persone, `[[`, "", "fonte"), "entra")
  expect_equal(persone[[1L]][["limite"]], "2026-10-01")
  non_letti <- a[["it"]][["server_non_letti"]]
  expect_equal(non_letti[["server"]], "edc10")
  expect_equal(non_letti[["motivo"]], "TRASPORTO_CONTRATTO_DISALLINEATO")
  expect_equal(non_letti[["entra"]], 1L)
})


test_that("un server assente da servers e' non letto, senza modulo", {
  # eval
  a <- assemblato()

  # test
  expect_equal(vapply(voci_b(a), `[[`, "", "fonte"), "entra")
  expect_equal(
    a[["it"]][["server_non_letti"]][["motivo"]],
    "TRASPORTO_ISTANZA_SENZA_MODULO"
  )
})


test_that("un server letto male non decide: ricade su Entra", {
  # eval
  # `letto` vero senza i conti non e' una lettura.
  a <- assemblato(servers = list(edc10 = list(letto = TRUE)))

  # test
  expect_equal(vapply(voci_b(a), `[[`, "", "fonte"), "entra")
  expect_equal(a[["it"]][["server_non_letti"]][["motivo"]], "INTERNO")
})


test_that("un server non letto compare a IT anche senza coppie su Entra", {
  # eval
  letto <- assemblato(
    servers = list(edc10 = server_letto(entrata_su(carla), entrata_su(dario)))
  )
  tutti_entrati <- assemblato(
    servers = list(edc10 = server_muto("INTERNO")),
    registro = registro_di(richiesta(
      record_id = "42", username = dario,
      first_name = "Dario", last_name = "Ipotetico"
    ))
  )

  # test
  expect_equal(tutti_entrati[["it"]][["server_non_letti"]][["entra"]], 0L)
  expect_length(voci_b(tutti_entrati), 0L)
  # Un server letto non e' nell'elenco, e senza altro per IT non c'e' IT.
  expect_null(letto[["it"]])
})


test_that("le righe ferme arrivano a IT, con se la persona e' mai entrata", {
  # eval
  elena <- "elena.supposta@ubep.unipd.it"
  registro <- registro_di(
    richiesta(record_id = "41"),
    ferma(record_id = "51", username = elena,
          first_name = "Elena", last_name = "Supposta"),
    ferma(record_id = "52", username = dario,
          first_name = "Dario", last_name = "Ipotetico", project_id = "9302"),
    ferma(record_id = "53", username = elena, server = "edc12",
          first_name = "Elena", last_name = "Supposta", project_id = "9303")
  )

  a <- assemblato(
    servers = list(
      edc10 = server_letto(entrata_su(carla), entrata_su(dario)),
      edc12 = server_muto()
    ),
    registro = registro
  )

  # test
  fermi <- a[["it"]][["disattivati"]]
  expect_equal(fermi[["record_id"]], c("51", "52", "53"))
  # Elena non e' su edc10 (letto), Dario si', edc12 non e' stato letto.
  expect_equal(fermi[["entrata"]], c("no", "si", ""))
})


test_that("una riga ferma basta a far partire IT, e senza ferme non parte", {
  # eval
  solo_ferma <- assemblato(
    servers = list(edc10 = server_letto(entrata_su(carla))),
    registro = registro_di(
      richiesta(record_id = "41"),
      ferma(record_id = "51", username = dario,
            first_name = "Dario", last_name = "Ipotetico")
    )
  )
  nessuna <- assemblato(servers = list(edc10 = server_letto(entrata_su(carla))))

  # test
  expect_equal(nrow(solo_ferma[["it"]][["disattivati"]]), 1L)
  expect_null(nessuna[["it"]])
})


test_that("un server non letto con sole righe ferme e' tra i non letti", {
  # eval
  a <- assemblato(
    servers = list(
      edc10 = server_letto(entrata_su(carla)),
      edc12 = server_muto("TRASPORTO_NON_RAGGIUNGIBILE")
    ),
    registro = registro_di(
      richiesta(record_id = "41"),
      ferma(record_id = "51", server = "edc12",
            username = "elena.supposta@ubep.unipd.it",
            first_name = "Elena", last_name = "Supposta")
    )
  )

  # test
  non_letti <- a[["it"]][["server_non_letti"]]
  expect_equal(non_letti[["server"]], "edc12")
  expect_equal(non_letti[["motivo"]], "TRASPORTO_NON_RAGGIUNGIBILE")
  expect_equal(non_letti[["entra"]], 0L)
  expect_equal(non_letti[["non_controllate"]], 0L)
})


test_that("una persona su due server ha due voci, una per server", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9301"),
    richiesta(record_id = "42", server = "edc12", project_id = "9302")
  )
  a <- assemblato(
    servers = list(edc10 = server_letto(), edc12 = server_muto()),
    registro = registro
  )

  # test
  persone <- voci_b(a)
  expect_equal(vapply(persone, `[[`, "", "server"), c("edc10", "edc12"))
  expect_equal(vapply(persone, `[[`, "", "fonte"), c("server", "entra"))
  expect_equal(persone[[1L]][["progetti"]][["project_id"]], "9301")
  expect_equal(persone[[2L]][["progetti"]][["project_id"]], "9302")
  # Solo edc12 non e' letto.
  expect_equal(a[["it"]][["server_non_letti"]][["server"]], "edc12")
  expect_equal(a[["it"]][["server_non_letti"]][["entra"]], 1L)
})


test_that("ogni voce e' datata dalla richiesta piu' vecchia del suo server", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9301"),
    richiesta(record_id = "42", server = "edc12", project_id = "9302")
  )
  a <- assemblato(
    servers = list(edc10 = server_letto(), edc12 = server_letto()),
    registro = registro,
    esecuzioni = list("2026-08-03 23:03", "2026-09-12 23:03")
  )

  # test
  persone <- voci_b(a)
  expect_equal(
    vapply(persone, `[[`, "", "attivata_il"), c("2026-08-03", "2026-09-12")
  )
  expect_equal(vapply(persone, `[[`, 0L, "giorni"), c(90L, 50L))
  expect_equal(vapply(persone, `[[`, 0L, "mesi"), c(3L, 1L))
})


test_that("un account che non e' attivo va a IT una volta, qualunque server", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9301"),
    richiesta(record_id = "42", server = "edc12", project_id = "9302")
  )
  rubrica <- rubrica_mensile()
  rubrica[["accountEnabled"]][rubrica[["userPrincipalName"]] == carla] <- FALSE

  a <- assemblato(
    servers = list(edc10 = server_letto(), edc12 = server_letto()),
    registro = registro, rubrica = rubrica
  )

  # test
  # Il server letto non salva un account che Entra dice disabilitato.
  expect_length(voci_b(a), 0L)
  persone <- a[["it"]][["non_giudicabili"]]
  expect_equal(vapply(persone, `[[`, "", "upn"), carla)
  expect_equal(persone[[1L]][["motivo"]], "disabilitato")
  expect_equal(persone[[1L]][["progetti"]][["project_id"]], c("9301", "9302"))
  expect_equal(a[["referenti"]][[referente]][["non_giudicati"]], 1L)
})


test_that("un verdetto di Entra non leggibile conta solo dove il server tace", {
  # eval
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = carla, createdDateTime = NULL)
  )
  rubrica <- rubrica[!duplicated(rubrica[["userPrincipalName"]],
                                 fromLast = TRUE), ]
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9301"),
    richiesta(record_id = "42", server = "edc12", project_id = "9302")
  )

  a <- assemblato(
    servers = list(edc10 = server_letto(), edc12 = server_muto()),
    registro = registro, rubrica = rubrica
  )

  # test
  # Su edc10 decide il server: mai entrata, senza data limite. Su edc12 la
  # data di creazione manca, e la persona non si giudica.
  persone <- voci_b(a)
  expect_equal(vapply(persone, `[[`, "", "server"), "edc10")
  expect_equal(persone[[1L]][["limite"]], "")
  non_giudicabili <- a[["it"]][["non_giudicabili"]]
  expect_equal(vapply(non_giudicabili, `[[`, "", "motivo"), "senza_creazione")
  expect_equal(non_giudicabili[[1L]][["progetti"]][["server"]], "edc12")
  expect_equal(a[["it"]][["server_non_letti"]][["entra"]], 0L)
})


test_that("segnalata anche il: per server, e i registri vecchi per tutti", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc10", project_id = "9301"),
    richiesta(record_id = "42", server = "edc12", project_id = "9302")
  )
  precedenti <- list(
    list(destinatario = referente, at = "2026-11-01 07:30",
         senza_primo_accesso = coppie(toupper(carla), "edc10")),
    list(destinatario = referente, at = "2026-10-01 07:30",
         senza_primo_accesso = coppie(carla, "")),
    # Un'altra persona sullo stesso server non c'entra.
    list(destinatario = referente, at = "2026-09-01 07:30",
         senza_primo_accesso = coppie(dario, "edc12"))
  )

  a <- assemblato(
    servers = list(edc10 = server_letto(), edc12 = server_letto()),
    registro = registro, previous = precedenti
  )

  # test
  su_edc10 <- voci_b(a)[[1L]]
  su_edc12 <- voci_b(a)[[2L]]
  expect_equal(su_edc10[["segnalata"]], c("2026-10-01", "2026-11-01"))
  expect_equal(su_edc12[["segnalata"]], "2026-10-01")
})


test_that("una segnalazione su un altro server non vale per questo", {
  # eval
  precedenti <- list(
    list(destinatario = referente, at = "2026-10-01 07:30",
         senza_primo_accesso = coppie(carla, "edc12"))
  )

  a <- assemblato(
    servers = list(edc10 = server_letto()), previous = precedenti
  )

  # test
  expect_equal(voci_b(a)[[1L]][["segnalata"]], character())
})


# --- the year without access, per server -------------------------------------

# One year after the first of November 2026, which is the first report that
# can name anybody.
novembre_2027 <- function() {
  report_month(as.POSIXct("2027-11-01 06:30", tz = "UTC"))
}

# Carla and Dario, both activated on 2026-10-01 on edc10 (396 days before the
# reading of the tests below).
assemblato_2027 <- function(servers, previous = list(), registro = NULL,
                            esecuzioni = NULL) {
  registro <- registro %||% registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42", username = dario,
              first_name = "Dario", last_name = "Ipotetico")
  )
  assemblato(
    servers = servers, previous = previous, registro = registro,
    esecuzioni = esecuzioni %||%
      rep(list("2026-10-01 23:03"), nrow(registro)),
    periodo = novembre_2027()
  )
}

voci_c <- function(rapporto) {
  rapporto[["referenti"]][[referente]][["senza_accessi"]]
}

test_that("la voce C vuole un anno di accesso e un anno senza entrare", {
  # eval
  # Carla: ultimo 2026-10-31T10:00:00Z, 366 giorni prima del 2027-11-01.
  # Dario: ultimo 2026-11-01T10:00:00Z, 365 giorni.
  a <- assemblato_2027(list(edc10 = server_letto(
    entrata_su(carla, login = "2026-10-31T10:00:00Z"),
    entrata_su(dario, login = "2026-11-01T10:00:00Z")
  )))

  # test
  c_esteso <- voci_c(a)
  expect_equal(vapply(c_esteso, `[[`, "", "upn"), carla)
  expect_equal(c_esteso[[1L]][["ultimo"]], "2026-10-31")
  expect_equal(c_esteso[[1L]][["nome"]], "Carla Inventata")
  expect_equal(c_esteso[[1L]][["server"]], "edc10")
  expect_equal(c_esteso[[1L]][["attivata_il"]], "2026-10-01")
  expect_equal(c_esteso[[1L]][["progetti"]][["project_id"]], "9301")
  expect_null(a[["it"]])
})


test_that("l'ultimo accesso e' il piu' recente fra login e attivita'", {
  # eval
  a <- assemblato_2027(list(edc10 = server_letto(
    entrata_su(carla, login = "2026-09-01T10:00:00Z",
               attivita = "2026-10-15T10:00:00Z"),
    entrata_su(dario, login = "2026-10-20T10:00:00Z",
               attivita = "2026-09-01T10:00:00Z")
  )))

  # test
  expect_equal(
    vapply(voci_c(a), `[[`, "", "ultimo"), c("2026-10-15", "2026-10-20")
  )
})


test_that("la data dell'ultimo accesso e' in ora italiana", {
  # eval
  # 2026-10-31T23:30:00Z e' gia' il primo novembre a Roma: 365 giorni, fuori.
  a <- assemblato_2027(list(edc10 = server_letto(
    entrata_su(carla, login = "2026-10-31T23:30:00Z"),
    entrata_su(dario, login = "2026-10-31T22:30:00Z")
  )))

  # test
  # Dario, 23:30 a Roma ancora il 31 ottobre: 366 giorni.
  expect_equal(vapply(voci_c(a), `[[`, "", "upn"), dario)
  expect_equal(voci_c(a)[[1L]][["ultimo"]], "2026-10-31")
})


test_that("senza login ne' attivita' l'ultimo accesso e' il primo", {
  # eval
  a <- assemblato_2027(list(edc10 = server_letto(
    entrata_su(carla, prima = "2026-10-20T08:00:00Z"),
    entrata_su(dario, prima = "2027-06-01T08:00:00Z")
  )))

  # test
  c_esteso <- voci_c(a)
  expect_equal(vapply(c_esteso, `[[`, "", "upn"), carla)
  expect_equal(c_esteso[[1L]][["ultimo"]], "2026-10-20")
})


test_that("chi non e' mai entrato sul server non e' nella voce C", {
  # eval
  a <- assemblato_2027(list(edc10 = server_letto()))
  mio <- a[["referenti"]][[referente]]

  # test
  # Sono nella voce B, che e' l'altra domanda.
  expect_length(mio[["senza_accessi"]], 0L)
  expect_equal(mio[["senza_accessi_gia"]], 0L)
  expect_equal(nrow(mio[["non_controllati"]]), 0L)
  expect_length(voci_b(a), 2L)
})


test_that("una coppia gia' segnalata diventa una riga di conteggio", {
  # eval
  precedenti <- list(
    list(destinatario = referente, at = "2027-10-01 07:30",
         senza_primo_accesso = coppie(),
         senza_accessi = coppie(toupper(carla), "edc10")),
    # Un altro referente non c'entra.
    list(destinatario = "bruno.fittizio@ubep.unipd.it",
         at = "2027-10-01 07:30", senza_primo_accesso = coppie(),
         senza_accessi = coppie(dario, "edc10"))
  )
  a <- assemblato_2027(
    list(edc10 = server_letto(
      entrata_su(carla, login = "2026-10-01T10:00:00Z"),
      entrata_su(dario, login = "2026-10-01T10:00:00Z")
    )),
    previous = precedenti
  )

  # test
  mio <- a[["referenti"]][[referente]]
  expect_equal(vapply(mio[["senza_accessi"]], `[[`, "", "upn"), dario)
  expect_equal(mio[["senza_accessi_gia"]], 1L)
  expect_equal(mio[["senza_accessi_gia_coppie"]], coppie(carla, "edc10"))
})


test_that("una coppia segnalata senza server vale per tutti, per un altro no", {
  # eval
  precedenti <- list(
    list(destinatario = referente, at = "2027-09-01 07:30",
         senza_primo_accesso = coppie(), senza_accessi = coppie(carla, "")),
    list(destinatario = referente, at = "2027-10-01 07:30",
         senza_primo_accesso = coppie(), senza_accessi = coppie(dario, "edc12"))
  )
  a <- assemblato_2027(
    list(edc10 = server_letto(
      entrata_su(carla, login = "2026-10-01T10:00:00Z"),
      entrata_su(dario, login = "2026-10-01T10:00:00Z")
    )),
    previous = precedenti
  )

  # test
  mio <- a[["referenti"]][[referente]]
  expect_equal(mio[["senza_accessi_gia"]], 1L)
  expect_equal(vapply(mio[["senza_accessi"]], `[[`, "", "upn"), dario)
})


test_that("su un server non letto la voce C dice non controllato, e va a IT", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", server = "edc12"),
    # Attivata da meno di un anno: non e' candidata, non si conta.
    richiesta(record_id = "42", server = "edc12", username = dario,
              first_name = "Dario", last_name = "Ipotetico"),
    # Un server letto, con la stessa persona: nessuna riga.
    richiesta(record_id = "43", server = "edc10", project_id = "9302")
  )
  a <- assemblato_2027(
    list(
      edc10 = server_letto(entrata_su(carla, login = "2027-09-01T10:00:00Z")),
      edc12 = server_muto()
    ),
    registro = registro,
    esecuzioni = list("2026-10-01 23:03", "2027-09-01 23:03",
                      "2026-10-01 23:03")
  )

  # test
  mio <- a[["referenti"]][[referente]]
  expect_length(mio[["senza_accessi"]], 0L)
  expect_equal(
    mio[["non_controllati"]], data.frame(server = "edc12", coppie = 1L)
  )
  expect_equal(a[["it"]][["server_non_letti"]][["non_controllate"]], 1L)
})


test_that("una riga scaduta non e' candidata alla voce C", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", expiration = "2027-12-31"),
    richiesta(record_id = "42", server = "edc12", username = dario,
              first_name = "Dario", last_name = "Ipotetico",
              expiration = "2027-10-31")
  )
  a <- assemblato_2027(
    list(
      edc10 = server_letto(entrata_su(carla, login = "2026-10-01T10:00:00Z")),
      edc12 = server_muto()
    ),
    registro = registro
  )

  # test
  # Carla non e' scaduta e resta; Dario e' scaduto a ottobre: ne' riga, ne'
  # "non controllato".
  mio <- a[["referenti"]][[referente]]
  expect_equal(vapply(mio[["senza_accessi"]], `[[`, "", "upn"), carla)
  expect_equal(nrow(mio[["non_controllati"]]), 0L)
})


test_that("senza_accessi_gia e non_controllati ci sono anche a vuoto", {
  # eval
  a <- assemblato(servers = list(edc10 = server_letto(
    entrata_su(carla), entrata_su(dario)
  )))
  mio <- a[["referenti"]][[referente]]

  # test
  expect_equal(mio[["senza_accessi"]], list())
  expect_equal(mio[["senza_accessi_gia"]], 0L)
  expect_equal(
    mio[["non_controllati"]],
    data.frame(server = character(), coppie = integer())
  )
})


# --- the expirations of the month -------------------------------------------

test_that("le scadenze sono quelle del mese in cui si manda, oggi escluso", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", expiration = "2026-11-01"),
    richiesta(record_id = "42", expiration = "2026-11-30"),
    richiesta(record_id = "43", expiration = "2026-11-02"),
    richiesta(record_id = "44", expiration = "2026-12-01"),
    richiesta(record_id = "45", expiration = ""),
    # Not an access any more, or never executed: no expiration to speak of.
    # One executed and then stopped is an access, below in this file.
    richiesta(record_id = "46", expiration = "2026-11-10",
              request_status = "revoked"),
    richiesta(record_id = "47", expiration = "2026-11-10",
              outcome = "held", applied_seal = "")
  )
  mio <- assemblato(registro = registro)[["referenti"]][[referente]]
  righe <- report_expiring_lines(mio[["scadenze"]], novembre())

  # test
  # In date order, the 1st (the day of the reading) and December out.
  expect_equal(mio[["scadenze"]][["record_id"]], c("43", "42"))
  expect_match(
    righe[["it"]][[1L]],
    "^3[.] Scadono entro novembre [(]2[)], per informazione"
  )
  expect_match(righe[["en"]][[1L]], "^3[.] Expiring by the end of November")
  expect_length(righe[["it"]], 3L)
  expect_equal(
    righe[["it"]][[2L]],
    "   - Carla Inventata: edc10, progetto 9301, scade il 2026-11-02."
  )
  expect_equal(
    righe[["en"]][[3L]],
    "   - Carla Inventata: edc10, project 9301, expires on 2026-11-30."
  )
})


test_that("le scadenze sono del referente, e il mese e' quello della lettura", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41", expiration = "2026-11-15"),
    richiesta(record_id = "42", expiration = "2026-11-15")
  )
  righe <- report_rows(
    registro, c(referente, "bruno.fittizio@ubep.unipd.it"),
    rep(list("2026-08-03 23:03"), 2L), novembre()
  )
  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(), servers = list(edc10 = server_letto())
  )
  dicembre <- report_month(as.POSIXct("2026-12-01 06:30", tz = "UTC"))

  # test
  expect_equal(
    rapporto[["referenti"]][[referente]][["scadenze"]][["record_id"]], "41"
  )
  expect_match(
    report_expiring_lines(
      registro_di(richiesta(expiration = "2026-12-31")), dicembre
    )[["it"]][[1L]],
    "^3[.] Scadono entro dicembre [(]1[)]"
  )
})


test_that("senza scadenze la voce non ha righe", {
  # eval
  mio <- assemblato()[["referenti"]][[referente]]
  righe <- report_expiring_lines(mio[["scadenze"]], novembre())

  # test
  expect_equal(nrow(mio[["scadenze"]]), 0L)
  expect_length(righe[["it"]], 0L)
  expect_length(righe[["en"]], 0L)
})


# The report of a referent, with what the item needs.
rapporto_c <- function(esteso = list(), gia = 0L, non_controllati = NULL) {
  list(
    senza_accessi = esteso, senza_accessi_gia = gia,
    non_controllati = non_controllati %||%
      data.frame(server = character(), coppie = integer())
  )
}

coppia_c <- function(..., progetti = data.frame(
  server = "edc10", project_id = "9301", stringsAsFactors = FALSE
)) {
  chi <- utils::modifyList(
    list(
      nome = "Carla Inventata", upn = carla, server = "edc10",
      ultimo = "2026-10-31", attivata_il = "2026-10-01"
    ),
    list(...)
  )
  chi[["progetti"]] <- progetti
  chi
}

test_that("la voce C dice nessuno solo se non c'e' altro da dire", {
  # eval
  vuota <- report_idle_lines(rapporto_c())
  solo_gia <- report_idle_lines(rapporto_c(gia = 2L))
  solo_muto <- report_idle_lines(rapporto_c(
    non_controllati = data.frame(server = "edc12", coppie = 3L)
  ))

  # test
  expect_equal(
    vuota[["it"]], "2. Senza accessi da piu' di un anno: nessuno."
  )
  expect_equal(vuota[["en"]], "2. No access in more than a year: none.")
  for (lingua in c("it", "en")) {
    expect_false(any(grepl("nessuno|none", solo_gia[[lingua]])))
    expect_false(any(grepl("nessuno|none", solo_muto[[lingua]])))
  }
})


test_that("la voce C elenca per esteso, conta le gia' segnalate, dice i muti", {
  # eval
  righe <- report_idle_lines(rapporto_c(
    esteso = list(coppia_c()), gia = 2L,
    non_controllati = data.frame(
      server = c("edc12", "edc14"), coppie = c(3L, 1L),
      stringsAsFactors = FALSE
    )
  ))

  # test
  expect_equal(righe[["it"]][[1L]], "2. Senza accessi da piu' di un anno (1)")
  expect_equal(
    righe[["it"]][[2L]],
    paste0(
      "   Hanno l'accesso da piu' di un anno e su quel server non entrano ",
      "da piu' di un anno."
    )
  )
  expect_equal(
    righe[["it"]][[3L]],
    paste0(
      "   - Carla Inventata, ", carla, ": attivata il 2026-10-01; ultimo ",
      "accesso il 2026-10-31."
    )
  )
  expect_true(any(righe[["it"]] == "     edc10, progetto 9301."))
  expect_true(any(righe[["it"]] == paste0(
    "   Gia' segnalate nei mesi scorsi e ancora senza accessi: 2."
  )))
  expect_true(any(righe[["it"]] == paste0(
    "   Non controllato per 3 persone su edc12: il server non ha risposto."
  )))
  expect_true(any(righe[["it"]] == paste0(
    "   Non controllato per 1 persona su edc14: il server non ha risposto."
  )))
  expect_equal(
    righe[["it"]][[length(righe[["it"]])]],
    paste0(
      "   Che cosa fare: se la persona non lavora piu' su quei progetti, ",
      "metti le richieste a revoked. Se deve restare, non serve niente: dal ",
      "mese prossimo sara' solo contata."
    )
  )
  expect_equal(righe[["en"]][[1L]], "2. No access in more than a year (1)")
  expect_equal(
    righe[["en"]][[2L]],
    paste0(
      "   They have had access for more than a year and have not signed in ",
      "on that server for more than a year."
    )
  )
  expect_true(any(righe[["en"]] == paste0(
    "   Already reported in earlier months and still without access: 2."
  )))
  expect_true(any(righe[["en"]] == paste0(
    "   Not checked for 3 people on edc12: the server did not answer."
  )))
  expect_true(any(righe[["en"]] == paste0(
    "   Not checked for 1 person on edc14: the server did not answer."
  )))
  expect_equal(
    righe[["en"]][[length(righe[["en"]])]],
    paste0(
      "   What to do: if the person no longer works on those projects, set ",
      "the requests to revoked. If they must stay, nothing is needed: from ",
      "next month they will only be counted."
    )
  )
  # Without a line in full there is nothing to explain nor to do.
  sole <- report_idle_lines(rapporto_c(gia = 2L))
  expect_false(any(grepl("Che cosa fare|What to do", unlist(sole))))
})


# --- the mails ---------------------------------------------------------------

# A referent's report as report_assemble() hands it over, built by hand so
# each test names the item it is about.
attivati_di <- function(...) {
  righe <- registro_di(...)
  righe[["attivata_il"]] <- "2026-10-08 23:03"
  righe[["nel_mese"]] <- "attivata"
  righe
}

# `progetti` is set apart from the rest: modifyList() walks into a data frame
# as into any list, and would merge the frames column by column.
persona <- function(..., progetti = data.frame(
  server = "edc10", project_id = "9301", stringsAsFactors = FALSE
)) {
  chi <- utils::modifyList(
    list(
      nome = "Carla Inventata", upn = "carla.inventata@ubep.unipd.it",
      server = "edc10", attivata_il = "2026-09-12", giorni = 50L, mesi = 1L,
      segnalata = character(), fonte = "server", limite = ""
    ),
    list(...)
  )
  chi[["progetti"]] <- progetti
  chi
}

rapporto_di <- function(attivati = attivati_di(richiesta())[0, ],
                        persone = list()) {
  list(
    referente = referente, attivati = attivati, senza_primo_accesso = persone
  )
}

parti <- function(messaggio) {
  testo <- strsplit(messaggio[["body"]], "\n", fixed = TRUE)[[1L]]
  inizio <- which(testo == "=== ENGLISH START ===")
  fine <- which(testo == "=== ENGLISH END ===")
  list(
    it = testo[seq_len(inizio - 2L)],
    en = testo[seq(inizio + 2L, fine - 3L)]
  )
}

# The body is the bilingual one: the English between its two markers, and
# no line of dashes between the languages.
bilingue_ok <- function(corpo) {
  righe <- strsplit(corpo, "\n", fixed = TRUE)[[1L]]
  testthat::expect_true("=== ENGLISH START ===" %in% righe)
  testthat::expect_true("=== ENGLISH END ===" %in% righe)
  testthat::expect_false("---" %in% righe)
}


test_that("an all-clear report says so in the first word of the subject", {
  # eval
  attivati <- attivati_di(
    richiesta(record_id = "41", dag_name = "torino"),
    richiesta(record_id = "42",
              username = "bruno.fittizio@ubep.unipd.it",
              first_name = "Bruno", last_name = "Fittizio",
              project_id = "9302", role_name = "data_entry",
              expiration = "2027-06-30")
  )
  attivati[["account"]] <- c("nuovo", "esistente")
  messaggio <- report_message(rapporto_di(attivati), novembre())
  testo <- parti(messaggio)

  # test
  expect_equal(messaggio[["forma"]], "in_ordine")
  expect_equal(messaggio[["n"]], 0L)
  expect_equal(
    messaggio[["subject"]],
    paste0(
      "[REDCap] Tutto in ordine: accessi REDCap, ottobre 2026 // ",
      "All clear: REDCap access, October 2026"
    )
  )
  bilingue_ok(messaggio[["body"]])
  # A mail of plain text, so the verdict is said again on the first line.
  expect_equal(testo[["it"]][[1L]], "TUTTO IN ORDINE")
  expect_equal(testo[["en"]][[2L]], "ALL CLEAR")
  # The rows are the referent's, created or passed to them, not only created.
  expect_true(paste0(
    "Rapporto mensile sulle richieste di accesso a REDCap di cui sei ",
    "referente. Mese: ottobre 2026."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "Monthly report on the REDCap access requests you are the referent of. ",
    "Month: October 2026."
  ) %in% testo[["en"]])
  expect_true(
    "1. Senza primo accesso al server dopo 30 giorni: nessuna." %in%
      testo[["it"]]
  )
  expect_true(
    "1. No first sign-in on the server after 30 days: none." %in%
      testo[["en"]]
  )
  expect_true(
    "2. Senza accessi da piu' di un anno: nessuno." %in% testo[["it"]]
  )
  expect_true(
    "2. No access in more than a year: none." %in% testo[["en"]]
  )
  expect_true(
    "Accessi attivati nel mese (2), per informazione:" %in% testo[["it"]]
  )
  expect_true(paste0(
    "- Carla Inventata, carla.inventata@ubep.unipd.it: edc10, progetto 9301, ",
    "ruolo user, DAG torino, senza scadenza. Account nuovo."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "- Bruno Fittizio, bruno.fittizio@ubep.unipd.it: edc10, progetto 9302, ",
    "ruolo data_entry, scadenza 2027-06-30. Account gia' esistente."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "- Bruno Fittizio, bruno.fittizio@ubep.unipd.it: edc10, project 9302, ",
    "role data_entry, last day 2027-06-30. Existing account."
  ) %in% testo[["en"]])
  expect_true(paste0(
    "Situazione letta il 2026-11-01 alle 07:30 (ora italiana). ",
    "Prossimo rapporto: 1 dicembre 2026."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "State read on 2026-11-01 at 07:30 (Italian time). ",
    "Next report: 1 December 2026."
  ) %in% testo[["en"]])
})


test_that("a modified request is said to be one, and a quiet month is said", {
  # eval
  modificata <- attivati_di(richiesta(record_id = "41"))
  modificata[["nel_mese"]] <- "modificata"
  con_modifica <- parti(report_message(rapporto_di(modificata), novembre()))
  vuoto <- parti(report_message(rapporto_di(), novembre()))

  # test
  expect_true(paste0(
    "- Carla Inventata, carla.inventata@ubep.unipd.it: edc10, progetto 9301, ",
    "ruolo user, senza scadenza. Richiesta modificata e rieseguita nel mese."
  ) %in% con_modifica[["it"]])
  expect_true("Accessi attivati nel mese: nessuno." %in% vuoto[["it"]])
  expect_true("Access granted this month: none." %in% vuoto[["en"]])
})


test_that("a report to review counts the people, and puts them first", {
  # eval
  messaggio <- report_message(
    rapporto_di(
      attivati_di(richiesta(record_id = "45")),
      list(
        persona(),
        persona(
          nome = "Dario Ipotetico", upn = "dario.ipotetico@ubep.unipd.it",
          server = "edc12",
          progetti = data.frame(
            server = c("edc12", "edc12"),
            project_id = c("9302", "9303"), stringsAsFactors = FALSE
          ),
          attivata_il = "2026-08-03", giorni = 90L, mesi = 3L,
          segnalata = c("2026-09-01", "2026-10-01")
        )
      )
    ),
    novembre()
  )
  testo <- parti(messaggio)

  # test
  expect_equal(messaggio[["forma"]], "da_guardare")
  expect_equal(messaggio[["n"]], 2L)
  expect_equal(
    messaggio[["subject"]],
    paste0(
      "[REDCap] Da guardare (2): accessi REDCap, ottobre 2026 // ",
      "To review (2): REDCap access, October 2026"
    )
  )
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 2")
  expect_equal(testo[["en"]][[2L]], "TO REVIEW: 2")

  # The anomalies first, the information after.
  prima <- which(
    testo[["it"]] == "1. Senza primo accesso al server dopo 30 giorni (2)"
  )
  dopo <- which(startsWith(testo[["it"]], "Accessi attivati nel mese"))
  expect_length(prima, 1L)
  expect_lt(prima, dopo)
  expect_true(
    "2. Senza accessi da piu' di un anno: nessuno." %in% testo[["it"]]
  )

  expect_true(paste0(
    "   - Carla Inventata, carla.inventata@ubep.unipd.it: attivata il ",
    "2026-09-12, 50 giorni fa; senza primo accesso da 1 mese."
  ) %in% testo[["it"]])
  expect_true(
    "     edc10, progetto 9301. Prima segnalazione." %in% testo[["it"]]
  )
  expect_true(paste0(
    "   - Dario Ipotetico, dario.ipotetico@ubep.unipd.it: attivata il ",
    "2026-08-03, 90 giorni fa; senza primo accesso da 3 mesi."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "     edc12, progetti 9302 e 9303. ",
    "Segnalata anche il 2026-09-01 e il 2026-10-01."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "     edc12, projects 9302 and 9303. ",
    "Also reported on 2026-09-01 and 2026-10-01."
  ) %in% testo[["en"]])
  expect_true("     Su edc10 non e' mai entrata." %in% testo[["it"]])
  expect_true("     Su edc12 non e' mai entrata." %in% testo[["it"]])
  expect_true("     Has never signed in on edc12." %in% testo[["en"]])
  expect_true(any(startsWith(testo[["it"]], "   Che cosa fare: chiedi")))
  expect_true(paste0(
    "   Hanno l'accesso a un server da almeno 30 giorni e su quel server ",
    "non sono ancora entrate."
  ) %in% testo[["it"]])
  expect_true(any(startsWith(testo[["en"]], "   What to do: ask")))
})


test_that("le voci vengono nell'ordine della bozza", {
  # eval
  scadenze <- registro_di(richiesta(expiration = "2026-11-20"))
  mio <- c(
    rapporto_di(
      attivati_di(richiesta(record_id = "45")), list(persona())
    ),
    list(
      senza_accessi = list(coppia_c(nome = "Dario Ipotetico", upn = dario)),
      scadenze = scadenze
    )
  )
  testo <- parti(report_message(mio, novembre()))

  # test
  for (lingua in c("it", "en")) {
    posizione <- function(inizio) {
      which(startsWith(testo[[lingua]], inizio))[[1L]]
    }
    inizi <- if (lingua == "it") {
      c("1. Senza primo accesso al server", "2. Senza accessi da piu'",
        "3. Scadono entro", "Accessi attivati nel mese")
    } else {
      c("1. No first sign-in on the server", "2. No access in more than",
        "3. Expiring by", "Access granted this month")
    }
    expect_true(!is.unsorted(vapply(inizi, posizione, 1L), strictly = TRUE))
  }
  # The expirations are information: without any, the item does not exist.
  senza <- parti(report_message(rapporto_di(persone = list(persona())),
                                novembre()))
  expect_false(any(startsWith(senza[["it"]], "3.")))
})


test_that("le persone dell'oggetto sono distinte, anche fra voce B e C", {
  # eval
  due_server <- report_message(
    rapporto_di(persone = list(
      persona(server = "edc10"),
      persona(
        server = "edc12",
        progetti = data.frame(
          server = "edc12", project_id = "9303", stringsAsFactors = FALSE
        )
      )
    )),
    novembre()
  )
  # Carla is in the first item on one server and in the second on another,
  # the user name written with other capitals.
  maiuscola <- coppia_c(upn = "Carla.Inventata@ubep.unipd.it", server = "edc12")
  b_e_c <- rapporto_di(persone = list(persona()))
  b_e_c[["senza_accessi"]] <- list(maiuscola)
  due_voci <- report_message(b_e_c, novembre())
  b_e_c[["senza_accessi"]] <- list(
    maiuscola, coppia_c(nome = "Dario Ipotetico", upn = dario)
  )
  due_persone <- report_message(b_e_c, novembre())

  # test
  expect_equal(due_server[["n"]], 1L)
  expect_match(
    due_server[["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]: accessi"
  )
  expect_equal(due_voci[["n"]], 1L)
  expect_equal(due_persone[["n"]], 2L)
  expect_equal(parti(due_persone)[["it"]][[1L]], "DA GUARDARE: 2")
})


test_that("solo la voce C porta al da guardare, e la B dice nessuna", {
  # eval
  messaggio <- report_message(
    c(rapporto_di(), list(senza_accessi = list(coppia_c()))), novembre()
  )
  testo <- parti(messaggio)

  # test
  expect_equal(messaggio[["forma"]], "da_guardare")
  expect_equal(messaggio[["n"]], 1L)
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 1")
  expect_true(
    "1. Senza primo accesso al server dopo 30 giorni: nessuna." %in%
      testo[["it"]]
  )
  expect_true("2. Senza accessi da piu' di un anno (1)" %in% testo[["it"]])
})


test_that("tutto in ordine dice nessuna e nessuno, e non 'non controllato'", {
  # eval
  messaggio <- report_message(rapporto_di(), novembre())
  testo <- parti(messaggio)

  # test
  expect_equal(testo[["it"]][[1L]], "TUTTO IN ORDINE")
  expect_equal(testo[["en"]][[2L]], "ALL CLEAR")
  expect_false(any(grepl("non ancora controllato", testo[["it"]],
                         fixed = TRUE)))
  expect_false(any(grepl("not checked yet", testo[["en"]], fixed = TRUE)))
  expect_true(any(grepl(
    "^2[.] Senza accessi da piu' di un anno: nessuno[.]$", testo[["it"]]
  )))
  expect_true(any(grepl(
    "^1[.] Senza primo accesso al server dopo 30 giorni: nessuna[.]$",
    testo[["it"]]
  )))
})


test_that("la riga delle scadenze e' quella della bozza, in due lingue", {
  # eval
  mio <- rapporto_di(persone = list(persona(limite = "2026-12-18")))
  mio[["scadenze"]] <- registro_di(
    richiesta(first_name = "Elena", last_name = "Supposta",
              expiration = "2026-11-15")
  )
  testo <- parti(report_message(mio, novembre()))

  # test
  expect_true(
    "3. Scadono entro novembre (1), per informazione" %in% testo[["it"]]
  )
  expect_true(
    "   - Elena Supposta: edc10, progetto 9301, scade il 2026-11-15." %in%
      testo[["it"]]
  )
  expect_true(
    "   - Elena Supposta: edc10, project 9301, expires on 2026-11-15." %in%
      testo[["en"]]
  )
})


test_that("la riga con la data limite dice entro quando, e che cosa segue", {
  # eval
  messaggio <- report_message(
    rapporto_di(persone = list(persona(limite = "2026-12-18"))), novembre()
  )
  testo <- parti(messaggio)

  # test
  expect_true(paste0(
    "     Non e' mai entrata con l'account UBEP: deve entrare entro il ",
    "2026-12-18; dopo, la chiave consegnata puo' non valere piu' e, piu' ",
    "avanti, l'account viene disattivato."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "     Has never signed in with the UBEP account: must sign in by ",
    "2026-12-18; after that, the key that was handed over may no longer be ",
    "valid and, later, the account is deactivated."
  ) %in% testo[["en"]])
  # A quella data la regola sugli account mai usati sostituisce la chiave;
  # la disattivazione viene dopo (decisione di [cl] del 2026-12-02).
  # Con la data limite non si dice due volte che non e' entrata sul server.
  expect_false("     Su edc10 non e' mai entrata." %in% testo[["it"]])
  expect_false(any(grepl("Letto da Entra", testo[["it"]], fixed = TRUE)))
})


test_that("una data limite gia' passata non e' scritta come scadenza", {
  # eval
  # Account creato il 2026-08-03, rapporto del 1 novembre: la data limite
  # (59 giorni dopo) e' il 2026-10-01, passata.
  rapporto <- assemblato(servers = list(edc10 = server_muto()))
  messaggio <- report_message(
    rapporto[["referenti"]][[referente]], novembre()
  )
  testo <- parti(messaggio)
  oggi <- report_message(
    rapporto_di(persone = list(persona(limite = "2026-11-01"))), novembre()
  )

  # test
  voce <- rapporto[["referenti"]][[referente]][["senza_primo_accesso"]]
  expect_equal(voce[[1L]][["limite"]], "2026-10-01")
  expect_true(paste0(
    "     Non e' mai entrata con l'account UBEP: la data per il primo ",
    "accesso (2026-10-01) e' passata e la chiave consegnata puo' non valere ",
    "piu'. Per averne una nuova, rispondi alla mail delle chiavi, senza le ",
    "chiavi."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "     Has never signed in with the UBEP account: the date for the first ",
    "sign-in (2026-10-01) has passed and the key that was handed over may ",
    "no longer be valid. To get a new one, reply to the keys e-mail, without ",
    "the keys."
  ) %in% testo[["en"]])
  expect_false(any(grepl("deve entrare entro", testo[["it"]], fixed = TRUE)))
  expect_false(any(grepl("must sign in by", testo[["en"]], fixed = TRUE)))
  # The day itself is not past yet.
  expect_true(any(grepl(
    "deve entrare entro il 2026-11-01", parti(oggi)[["it"]], fixed = TRUE
  )))
  for (riga in c(testo[["it"]], testo[["en"]])) {
    expect_true(all(utf8ToInt(riga) < 128L))
  }
})


test_that("una coppia letta da Entra lo dice, in tutte e due le lingue", {
  # eval
  messaggio <- report_message(
    rapporto_di(persone = list(persona(fonte = "entra"))), novembre()
  )
  testo <- parti(messaggio)

  # test
  expect_true(
    "     Letto da Entra: il server non ha risposto." %in% testo[["it"]]
  )
  expect_true(
    "     Read from Entra: the server did not answer." %in% testo[["en"]]
  )
  expect_true("     Su edc10 non e' mai entrata." %in% testo[["it"]])
})


test_that("the mails carry no long dash and no character outside ASCII", {
  # eval
  messaggi <- list(
    report_message(rapporto_di(attivati_di(richiesta())), novembre()),
    report_message(rapporto_di(persone = list(persona())), novembre()),
    report_message(
      rapporto_di(persone = list(
        persona(limite = "2026-12-18"), persona(limite = "2026-10-01"),
        persona(fonte = "entra")
      )),
      novembre()
    ),
    # The report of a month lost, with and without accesses to list.
    report_late_message(attivati_di(richiesta()), novembre(), "2026-09"),
    report_late_message(attivati_di(richiesta())[0, ], novembre(), "2026-09")
  )

  # test
  for (messaggio in messaggi) {
    testo <- paste(messaggio[["subject"]], messaggio[["body"]])
    expect_false(grepl(intToUtf8(0x2014L), testo, fixed = TRUE))
    expect_true(all(utf8ToInt(testo) < 128L))
  }

  # The lines of the year without access, in both languages.
  voce_c <- report_idle_lines(rapporto_c(
    esteso = list(coppia_c()), gia = 2L,
    non_controllati = data.frame(
      server = "edc12", coppie = 3L, stringsAsFactors = FALSE
    )
  ))
  for (lingua in c("it", "en")) {
    testo <- paste(voce_c[[lingua]], collapse = "
")
    expect_false(grepl(intToUtf8(0x2014L), testo, fixed = TRUE))
    expect_true(all(utf8ToInt(testo) < 128L))
  }

  # The mail to IT, with the two sections of the servers not read and the
  # rows stopped on a disabled account.
  per_it <- report_it_message(per_it_con_ferme(), novembre())
  testo <- paste(per_it[["subject"]], per_it[["body"]])
  expect_true(grepl("Server non letti", testo, fixed = TRUE))
  expect_true(grepl("Richieste ferme", testo, fixed = TRUE))
  expect_false(grepl(intToUtf8(0x2014L), testo, fixed = TRUE))
  expect_true(all(utf8ToInt(testo) < 128L))

  # The expirations of the month.
  voce_scadenze <- report_expiring_lines(
    registro_di(richiesta(expiration = "2026-11-20")), novembre()
  )
  for (lingua in c("it", "en")) {
    testo <- paste(voce_scadenze[[lingua]], collapse = "
")
    expect_false(grepl(intToUtf8(0x2014L), testo, fixed = TRUE))
    expect_true(all(utf8ToInt(testo) < 128L))
  }
})


test_that("the mail to IT says what has no referent, by section", {
  # eval
  senza_referente <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42")
  )
  senza_referente[["creator"]] <- c("", "bruno.fittizio@ubep.unipd.it")
  senza_referente[["motivo"]] <- c("non_stabilito", "disabilitato")
  per_it <- list(
    senza_referente = senza_referente,
    non_giudicabili = list(c(
      persona(nome = "Elena Supposta", upn = "elena.supposta@ubep.unipd.it"),
      list(referente = referente, motivo = "disabilitato")
    )),
    senza_data = senza_referente[0, ]
  )

  messaggio <- report_it_message(per_it, novembre())
  testo <- parti(messaggio)

  # test
  expect_equal(messaggio[["n"]], 3L)
  expect_equal(messaggio[["forma"]], "da_guardare")
  expect_equal(
    messaggio[["subject"]],
    paste0(
      "[REDCap] Da guardare (3): rapporto REDCap per IT, ottobre 2026 // ",
      "To review (3): REDCap report for IT, October 2026"
    )
  )
  bilingue_ok(messaggio[["body"]])
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 3")
  expect_true(
    "1. Richieste senza un referente a cui mandare il rapporto (2)" %in%
      testo[["it"]]
  )
  expect_true(paste0(
    "   - Richiesta 41: Carla Inventata, carla.inventata@ubep.unipd.it: ",
    "edc10, progetto 9301. Il registro degli eventi non stabilisce a chi ",
    "appartiene la riga."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Richiesta 42: Carla Inventata, carla.inventata@ubep.unipd.it: ",
    "edc10, progetto 9301. Il referente della riga, ",
    "bruno.fittizio@ubep.unipd.it, ",
    "ha l'account disabilitato su Entra."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Request 41: Carla Inventata, carla.inventata@ubep.unipd.it: ",
    "edc10, project 9301. The event log does not establish whom the row ",
    "belongs to."
  ) %in% testo[["en"]])
  expect_true(paste0(
    "   - Request 42: Carla Inventata, carla.inventata@ubep.unipd.it: ",
    "edc10, project 9301. The row's referent, bruno.fittizio@ubep.unipd.it, ",
    "has a disabled account on Entra."
  ) %in% testo[["en"]])
  expect_true(
    "2. Persone che il rapporto non sa giudicare (1)" %in% testo[["it"]]
  )
  expect_true(paste0(
    "   - Elena Supposta, elena.supposta@ubep.unipd.it: account disabilitato ",
    "su Entra. Referente: ", referente, "; edc10, progetto 9301."
  ) %in% testo[["it"]])
  # An empty section is not announced.
  expect_false(any(startsWith(testo[["it"]], "3.")))
  expect_true(all(utf8ToInt(messaggio[["body"]]) < 128L))
})


test_that("IT riceve i server non letti con motivo e coppie ricadute", {
  # eval
  messaggio <- report_it_message(per_it_con_ferme(), novembre())
  testo <- parti(messaggio)

  # test
  expect_true(any(grepl("Server non letti (1)", testo[["it"]], fixed = TRUE)))
  expect_true(any(grepl(
    "edc12: modulo non aggiornato", testo[["it"]], fixed = TRUE
  )))
  expect_true(paste0(
    "   - edc12: modulo non aggiornato. Coppie persona-server ricadute su ",
    "Entra: 1; non controllate per l'anno senza accessi: 0."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - edc12: module not updated. Person-server pairs that fell back on ",
    "Entra: 1; not checked for the year without access: 0."
  ) %in% testo[["en"]])
})


test_that("il motivo di un server non letto e' detto in parole", {
  # eval
  motivi <- c(
    "TRASPORTO_CONTRATTO_DISALLINEATO", "TRASPORTO_NON_RAGGIUNGIBILE",
    "TRASPORTO_SEGRETO_NON_LEGGIBILE", "TRASPORTO_SEGRETO_RIFIUTATO",
    "TRASPORTO_ISTANZA_SENZA_MODULO", "INTERNO"
  )
  it <- list(server_non_letti = data.frame(
    server = c("edc10", "edc16", "edc12", "edc18", "edc14", "edc20"),
    motivo = motivi, entra = 0L,
    non_controllate = 2L, stringsAsFactors = FALSE
  ))

  testo <- parti(report_it_message(it, novembre()))

  # test
  riga <- function(server, lingua) {
    trimws(sub(
      "^ +- [a-z0-9]+: ", "",
      grep(paste0("- ", server, ": "), testo[[lingua]], value = TRUE)
    ))
  }
  expect_match(riga("edc10", "it"), "^modulo non aggiornato[.]")
  expect_match(riga("edc16", "it"), "^non raggiungibile[.]")
  expect_match(riga("edc12", "it"), "^segreto non leggibile[.]")
  expect_match(riga("edc18", "it"), "^segreto rifiutato dal server[.]")
  expect_match(
    riga("edc14", "it"), "^assente dall'inventario delle istanze col modulo[.]"
  )
  expect_match(riga("edc20", "it"), "^errore INTERNO[.]")
  expect_match(riga("edc10", "en"), "^module not updated[.]")
  expect_match(riga("edc20", "en"), "^error INTERNO[.]")
  expect_match(
    riga("edc20", "it"), "non controllate per l'anno senza accessi: 2"
  )
})


test_that("le righe ferme su un account disattivato arrivano a IT", {
  # eval
  messaggio <- report_it_message(per_it_con_ferme(), novembre())
  testo <- parti(messaggio)

  # test
  expect_true(any(grepl(
    "Richieste ferme su un account disattivato (3)", testo[["it"]],
    fixed = TRUE
  )))
  expect_true(any(grepl(
    "Requests stopped on a disabled account (3)", testo[["en"]], fixed = TRUE
  )))
  # Elena is not on edc10, which was read.
  expect_true(paste0(
    "   - Richiesta 51: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc10, progetto 9301. La persona non e' mai entrata su edc10."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Request 51: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc10, project 9301. The person has never entered edc10."
  ) %in% testo[["en"]])
  # Dario has entered it.
  expect_true(paste0(
    "   - Richiesta 52: Dario Ipotetico, dario.ipotetico@ubep.unipd.it: ",
    "edc10, progetto 9302. La persona e' gia' entrata su edc10."
  ) %in% testo[["it"]])
  # edc12 was not read: the mail says why nothing is said of the person.
  expect_true(paste0(
    "   - Richiesta 53: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc12, progetto 9303. Il server non ha risposto."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Request 53: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc12, project 9303. The server did not answer."
  ) %in% testo[["en"]])
})


test_that("il numero di una sezione nuova conta le righe che elenca", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    ferma(record_id = "51", username = dario,
          first_name = "Dario", last_name = "Ipotetico"),
    ferma(record_id = "52", username = dario,
          first_name = "Dario", last_name = "Ipotetico", project_id = "9302")
  )
  it <- assemblato(
    servers = list(edc10 = server_letto(entrata_su(carla))),
    registro = registro
  )[["it"]]

  m <- report_it_message(it, novembre())
  testo <- parti(m)

  # test
  # Two rows of one person: two lines, and the number says two.
  expect_true(any(grepl(
    "Richieste ferme su un account disattivato (2)", testo[["it"]],
    fixed = TRUE
  )))
  expect_equal(m[["n"]], 2L)
  expect_false(any(grepl("Server non letti", testo[["it"]], fixed = TRUE)))
})


test_that("la mail a IT ha la forma da guardare col numero dopo i due punti", {
  # eval
  m <- report_it_message(per_it_con_ferme(), novembre())
  testo <- parti(m)

  # test
  # One server not read, three rows stopped.
  expect_equal(m[["n"]], 4L)
  expect_equal(
    m[["subject"]],
    paste0(
      "[REDCap] Da guardare (4): rapporto REDCap per IT, ottobre 2026 // ",
      "To review (4): REDCap report for IT, October 2026"
    )
  )
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 4")
  expect_equal(testo[["en"]][[2L]], "TO REVIEW: 4")
  expect_equal(m[["forma"]], "da_guardare")
})


test_that("il solo server non letto fa partire IT con la sua sezione", {
  # eval
  a <- assemblato(servers = list(edc10 = server_muto("INTERNO")))

  m <- report_it_message(a[["it"]], novembre())
  testo <- parti(m)

  # test
  expect_equal(m[["n"]], 1L)
  expect_match(
    m[["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]: rapporto REDCap per IT"
  )
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 1")
  expect_true("1. Server non letti (1)" %in% testo[["it"]])
  expect_false(any(grepl("Richieste ferme", testo[["it"]], fixed = TRUE)))
  expect_false(any(startsWith(testo[["it"]], "2.")))
})


# --- the ledger of what was sent ---------------------------------------------

test_that("a month with no ledger yet has sent nothing", {
  cartella <- withr::local_tempdir()

  letto <- report_ledger_read(cartella, "2026-10")

  expect_true(letto[["ok"]])
  expect_equal(letto[["invii"]], list())
})


test_that("what is added to the ledger is read back as written", {
  # eval
  cartella <- withr::local_tempdir()
  vuoto <- report_ledger_read(cartella, "2026-10")
  primo <- report_ledger_add(cartella, "2026-10", vuoto, list(
    destinatario = referente, at = "2026-11-01 07:30",
    senza_primo_accesso = coppie("carla.inventata@ubep.unipd.it", "edc10"),
    senza_accessi = coppie("dario.ipotetico@ubep.unipd.it", "edc12")
  ))
  secondo <- report_ledger_add(cartella, "2026-10", primo[["ledger"]], list(
    destinatario = report_it_key(), at = "2026-11-01 07:30",
    senza_primo_accesso = coppie()
  ))

  letto <- report_ledger_read(cartella, "2026-10")

  # test
  expect_true(primo[["ok"]])
  expect_true(secondo[["ok"]])
  expect_equal(
    vapply(letto[["invii"]], `[[`, "", "destinatario"),
    c(referente, report_it_key())
  )
  expect_equal(
    letto[["invii"]][[1L]][["senza_primo_accesso"]],
    coppie("carla.inventata@ubep.unipd.it", "edc10")
  )
  expect_equal(
    letto[["invii"]][[1L]][["senza_accessi"]],
    coppie("dario.ipotetico@ubep.unipd.it", "edc12")
  )
  # A table of none stays a table of none, whether it was empty or absent.
  expect_equal(nrow(letto[["invii"]][[2L]][["senza_primo_accesso"]]), 0L)
  expect_equal(nrow(letto[["invii"]][[2L]][["senza_accessi"]]), 0L)
  # Nothing left behind by the write.
  expect_equal(list.files(cartella), "2026-10.json")
})


test_that("a ledger of the 0.22.0 holds for all of a person's servers", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines(
    paste0(
      '{"mese": "2026-10", "invii": [{',
      '"destinatario": "anna.esempio@ubep.unipd.it", ',
      '"at": "2026-11-01 07:30", ',
      '"senza_primo_accesso": ["carla.inventata@ubep.unipd.it"]}]}'
    ),
    file.path(cartella, "2026-10.json")
  )

  voce <- report_ledger_read(cartella, "2026-10")[["invii"]][[1L]]

  # test
  expect_equal(
    voce[["senza_primo_accesso"]],
    coppie("carla.inventata@ubep.unipd.it", "")
  )
  expect_equal(nrow(voce[["senza_accessi"]]), 0L)
})


test_that("a person without a server and one with it both read back", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines(
    paste0(
      '{"mese": "2026-10", "invii": [{"destinatario": "a@example.org", ',
      '"at": "2026-11-01 07:30", "senza_primo_accesso": [',
      '{"upn": "carla.inventata@ubep.unipd.it"}], "senza_accessi": [',
      '{"upn": "dario.ipotetico@ubep.unipd.it", "server": "edc12"}]}]}'
    ),
    file.path(cartella, "2026-10.json")
  )

  voce <- report_ledger_read(cartella, "2026-10")[["invii"]][[1L]]

  # test
  expect_equal(
    voce[["senza_primo_accesso"]],
    coppie("carla.inventata@ubep.unipd.it", "")
  )
  expect_equal(
    voce[["senza_accessi"]],
    coppie("dario.ipotetico@ubep.unipd.it", "edc12")
  )
})


test_that("a list of people of an unknown shape is a ledger unread", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines(
    paste0(
      '{"mese": "2026-10", "invii": [{"destinatario": "a@example.org", ',
      '"at": "2026-11-01 07:30", "senza_accessi": [1, 2]}]}'
    ),
    file.path(cartella, "2026-10.json")
  )

  letto <- report_ledger_read(cartella, "2026-10")

  # test
  expect_false(letto[["ok"]])
  expect_equal(letto[["errors"]], "RAPPORTO_INVII_ILLEGGIBILI")
})


test_that("a ledger that does not read stops the run from guessing", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines("{ non e' json", file.path(cartella, "2026-10.json"))
  writeLines('{"mese": "2026-09", "invii": []}',
             file.path(cartella, "2026-11.json"))

  # test
  # Read as empty, it would send every report of the month a second time.
  rotto <- report_ledger_read(cartella, "2026-10")
  expect_false(rotto[["ok"]])
  expect_equal(rotto[["errors"]], "RAPPORTO_INVII_ILLEGGIBILI")
  # A file whose month is not its name's is not trusted either.
  expect_false(report_ledger_read(cartella, "2026-11")[["ok"]])
})


test_that("earlier months are read back, later ones and other files are not", {
  # eval
  cartella <- withr::local_tempdir()
  for (mese in c("2026-08", "2026-09", "2026-10")) {
    report_ledger_add(
      cartella, mese, report_ledger_read(cartella, mese),
      list(destinatario = referente,
           at = paste0(report_shift_month(mese, 1L), "-01 07:30"),
           senza_primo_accesso = coppie())
    )
  }
  writeLines("appunti", file.path(cartella, "note.txt"))

  precedenti <- report_ledger_previous(cartella, "2026-10")

  # test
  expect_true(precedenti[["ok"]])
  expect_equal(
    vapply(precedenti[["invii"]], `[[`, "", "at"),
    c("2026-09-01 07:30", "2026-10-01 07:30")
  )
  assente <- file.path(cartella, "no")
  expect_true(report_ledger_previous(assente, "2026-10")[["ok"]])
})


test_that("a broken earlier month is named, and the others are read", {
  # eval
  cartella <- withr::local_tempdir()
  report_ledger_add(
    cartella, "2026-09", report_ledger_read(cartella, "2026-09"),
    list(destinatario = referente, at = "2026-10-01 07:30",
         senza_primo_accesso = coppie())
  )
  writeLines("{ rotto", file.path(cartella, "2026-08.json"))

  precedenti <- report_ledger_previous(cartella, "2026-10")

  # test
  expect_false(precedenti[["ok"]])
  expect_equal(precedenti[["errors"]], "RAPPORTO_STORICO_ILLEGGIBILE")
  expect_equal(precedenti[["illeggibili"]], "2026-08")
  expect_equal(
    vapply(precedenti[["invii"]], `[[`, "", "at"), "2026-10-01 07:30"
  )
})


# --- one run ----------------------------------------------------------------

# The month of these tests: Anna created two requests, one for Carla in
# August, who never signed in, and one for Dario in October; a third row has
# no creation in the log. Dario signed in.
scenario <- function() {
  list(
    registro = registro_di(
      richiesta(record_id = "41"),
      richiesta(record_id = "42", username = "dario.ipotetico@ubep.unipd.it",
                first_name = "Dario", last_name = "Ipotetico",
                project_id = "9302"),
      richiesta(record_id = "43", username = "dario.ipotetico@ubep.unipd.it",
                first_name = "Dario", last_name = "Ipotetico",
                project_id = "9303")
    ),
    creazioni = rbind(
      evento("2026-10-08 10:00", referente, "", record = "42",
             action = "Create record 42"),
      evento("2026-08-03 10:00", referente, "", record = "41",
             action = "Create record 41")
    ),
    # The whole log, whatever row is asked: what an instance that ignored
    # `record` would answer.
    eventi = rbind(
      evento("2026-10-08 23:03", canale, "applied_seal = 'bbbbbbbbbbbb'",
             record = "42"),
      evento("2026-10-01 23:03", canale, "applied_seal = 'cccccccccccc'",
             record = "43"),
      evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'",
             record = "41")
    ),
    # What `edc10` answers to `accounts`: Carla is not on it, Dario has
    # signed in. `edc12` has no row in the register and is never asked.
    conti = list(
      "edc10.example.org" = list(
        list(
          username = "carla.inventata@ubep.unipd.it", exists = FALSE,
          user_firstvisit = NULL, user_lastlogin = NULL,
          user_lastactivity = NULL
        ),
        list(
          username = "dario.ipotetico@ubep.unipd.it", exists = TRUE,
          user_firstvisit = "2026-10-09T08:00:00Z",
          user_lastlogin = "2026-10-20T09:00:00Z",
          user_lastactivity = "2026-10-20T09:30:00Z"
        )
      )
    )
  )
}

# Doubles for the four readings. `letto` and `log_letto` say whether the
# register and a row's log answer; `chiamate` counts the questions asked, the
# log's in `righe` and the servers' in `server`, host to the names asked. A
# scenario without `conti` is a module that does not read, as at contract 3.
doppie <- function(dati = scenario(), letto = TRUE, log_letto = TRUE,
                   rubrica = rubrica_mensile(), env = parent.frame()) {
  chiamate <- new.env()
  chiamate[["righe"]] <- character()
  chiamate[["server"]] <- list()
  guasto <- list(
    ok = FALSE, errors = "TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE",
    payload = NULL
  )
  testthat::local_mocked_bindings(
    register_records = function(url, token) {
      if (!letto) {
        return(c(guasto, list(records = NULL)))
      }
      list(
        ok = TRUE, errors = character(), payload = NULL,
        records = dati[["registro"]]
      )
    },
    register_log = function(url, token, since = NULL, logtype = NULL,
                            record = NULL) {
      if (!is.null(logtype)) {
        return(list(
          ok = TRUE, errors = character(), payload = NULL,
          log = dati[["creazioni"]]
        ))
      }
      chiamate[["righe"]] <- c(chiamate[["righe"]], record)
      if (!log_letto) {
        return(c(guasto, list(log = NULL)))
      }
      list(
        ok = TRUE, errors = character(), payload = NULL,
        log = dati[["eventi"]]
      )
    },
    directory_users = function(token, base_url) {
      list(ok = TRUE, errors = character(), payload = list(), users = rubrica)
    },
    module_accounts = function(server, secret, usernames, ...) {
      chiamate[["server"]][[server]] <- usernames
      if (is.null(dati[["conti"]])) {
        return(list(
          ok = FALSE, errors = "TRASPORTO_CONTRATTO_DISALLINEATO",
          payload = NULL, gate = NA_character_
        ))
      }
      list(
        ok = TRUE, errors = character(),
        payload = list(accounts = dati[["conti"]][[server]]),
        gate = "collaudata"
      )
    },
    .env = env
  )
  chiamate
}

posta_finta <- function(rifiuta = character()) {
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

it_prova <- "it-prova@example.org"

esegui <- function(cartella, posta = NULL, ora = "2026-11-01 06:30",
                   hosts = c(edc10 = "edc10.example.org",
                             edc12 = "edc12.example.org"),
                   secrets = c(edc10 = "s3cret", edc12 = "s3cret"), ...) {
  provisioning_report(
    register_url = "registro.example.org", register_token = "gettone",
    graph_token = "gettone", graph_url = "graph.example.org/v1.0",
    ledger_dir = cartella, now = as.POSIXct(ora, tz = "UTC"),
    mailer = posta[["mailer"]], copy_to = it_prova,
    hosts = hosts, secrets = secrets, ...
  )
}


test_that("the first run sends to the referent and to IT, and keeps track", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta)
  record <- report_record(esito, posta = TRUE)

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(vapply(mail, `[[`, "", "to"), c(referente, it_prova))
  # IT in copy on the referent's report, and nobody in copy on its own.
  expect_equal(mail[[1L]][["cc"]], it_prova)
  expect_null(mail[[2L]][["cc"]])
  expect_match(
    mail[[1L]][["subject"]], "^\\[REDCap\\] Da guardare [(]1[)]: accessi REDCap"
  )
  expect_match(
    mail[[2L]][["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]: rapporto REDCap"
  )

  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    vapply(invii, `[[`, "", "destinatario"), c(referente, report_it_key())
  )
  expect_equal(
    invii[[1L]][["senza_primo_accesso"]],
    coppie("carla.inventata@ubep.unipd.it", "edc10")
  )
  expect_equal(nrow(invii[[1L]][["senza_accessi"]]), 0L)
  expect_equal(invii[[1L]][["at"]], "2026-11-01 07:30")

  expect_equal(record[["mese"]], "2026-10")
  expect_true(record[["giorno_di_invio"]])
  expect_equal(record[["referenti"]], 2L)
  expect_equal(record[["mandati"]], 2L)
  expect_equal(record[["gia_mandati"]], 0L)
  expect_equal(record[["falliti"]], 0L)
  expect_equal(record[["in_ordine"]], 0L)
  expect_equal(record[["da_guardare"]], 2L)
  expect_equal(record[["voci_attivati"]], 1L)
  expect_equal(record[["voci_senza_primo_accesso"]], 1L)
  expect_equal(record[["senza_creatore"]], 1L)
  expect_true(record[["mese_completo"]])
  expect_false(record[["in_ritardo"]])
  expect_equal(record[["errori"]], character())
})


test_that("IT riceve la mail per una riga ferma, anche senza altro", {
  # eval
  dati <- scenario()
  # Ogni riga ha il suo referente e la sua data: per IT resta la sola riga
  # ferma su un account disattivato.
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-10-01 10:00", referente, "", record = "43",
           action = "Create record 43")
  )
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(ferma(
      record_id = "51", username = "elena.supposta@ubep.unipd.it",
      first_name = "Elena", last_name = "Supposta"
    ))
  )
  # Un server risponde per tutti i nomi chiesti: anche Elena, che non c'e'.
  dati[["conti"]][["edc10.example.org"]] <- c(
    dati[["conti"]][["edc10.example.org"]],
    list(list(
      username = "elena.supposta@ubep.unipd.it", exists = FALSE,
      user_firstvisit = NULL, user_lastlogin = NULL, user_lastactivity = NULL
    ))
  )
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta)

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(vapply(mail, `[[`, "", "to"), c(referente, it_prova))
  expect_match(
    mail[[2L]][["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]: rapporto REDCap per IT"
  )
  expect_true(grepl(
    "Richiesta 51: Elena Supposta, elena.supposta@ubep.unipd.it: edc10, ",
    mail[[2L]][["body"]], fixed = TRUE
  ))
  expect_true(grepl(
    "La persona non e' mai entrata su edc10.", mail[[2L]][["body"]],
    fixed = TRUE
  ))
  expect_equal(report_record(esito, posta = TRUE)[["senza_creatore"]], 0L)
})


test_that("i server non letti di IT sono le istanze non lette del record", {
  # eval
  dati <- scenario()
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-10-01 10:00", referente, "", record = "43",
           action = "Create record 43")
  )
  # Una riga ferma sola su edc12, che il modulo non legge.
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(ferma(
      record_id = "51", server = "edc12",
      username = "elena.supposta@ubep.unipd.it",
      first_name = "Elena", last_name = "Supposta"
    ))
  )
  dati[["conti"]][["edc12.example.org"]] <- NULL
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta)

  # test
  mail <- posta[["inviate"]][["mail"]]
  testo <- strsplit(mail[[2L]][["body"]], "
", fixed = TRUE)[[1L]]
  expect_equal(esito[["istanze_non_lette"]], 1L)
  expect_true("1. Server non letti (1)" %in% testo)
  expect_true(any(grepl("^   - edc12: ", testo)))
  expect_true(any(grepl(
    "edc12, progetto 9301. Il server non ha risposto.", testo, fixed = TRUE
  )))
})


test_that("the report asks the log of each active row once, and reads it", {
  # eval
  chiamate <- doppie()
  cartella <- withr::local_tempdir()

  esito <- esegui(cartella)

  # test
  expect_equal(chiamate[["righe"]], c("41", "42", "43"))
  # The double hands back the whole log on every question, and the report
  # still dated each row by its own events: Dario's October row is news,
  # Carla's August one is not.
  expect_equal(esito[["voci_attivati"]], 1L)
})


test_that("il rapporto chiede accounts ai server con righe, per i soli nomi", {
  # eval
  chiamate <- doppie()

  esito <- esegui(withr::local_tempdir())

  # test
  expect_equal(names(chiamate[["server"]]), "edc10.example.org")
  expect_setequal(
    chiamate[["server"]][["edc10.example.org"]],
    c("carla.inventata@ubep.unipd.it", "dario.ipotetico@ubep.unipd.it")
  )
  expect_named(esito[["server"]], "edc10")
  expect_true(esito[["server"]][["edc10"]][["letto"]])
  expect_equal(esito[["istanze_non_lette"]], 0L)
})


test_that("un server non letto non e' un errore e non ferma l'invio", {
  # eval
  doppie()
  posta <- posta_finta()

  esito <- esegui(
    withr::local_tempdir(), posta,
    secrets = c(edc10 = NA, edc12 = "s3cret")
  )
  record <- report_record(esito, posta = TRUE)

  # test
  expect_equal(record[["istanze_non_lette"]], 1L)
  expect_equal(record[["errori"]], character())
  expect_gt(record[["mandati"]], 0L)
  expect_true(esito[["letture_complete"]])
  expect_equal(
    esito[["server"]][["edc10"]][["motivo"]], "TRASPORTO_SEGRETO_NON_LEGGIBILE"
  )
})


test_that("un modulo che non risponde e' un server non letto, non un errore", {
  # eval
  dati <- scenario()
  dati[["conti"]] <- NULL
  doppie(dati)
  posta <- posta_finta()

  record <- report_record(
    esegui(withr::local_tempdir(), posta), posta = TRUE
  )

  # test
  expect_equal(record[["istanze_non_lette"]], 1L)
  expect_equal(record[["errori"]], character())
  expect_gt(record[["mandati"]], 0L)
})


test_that("la mail dice il server e la data passata, e il registro anche", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esegui(cartella, posta)

  # test
  anna <- posta[["inviate"]][["mail"]][[1L]][["body"]]
  # Carla's account was made on 3 August: the day for the first sign-in,
  # 1 October, is past on the 1st of November.
  expect_match(anna, paste0(
    "Non e' mai entrata con l'account UBEP: la data per il primo accesso ",
    "(2026-10-01) e' passata"
  ), fixed = TRUE)
  expect_false(grepl("deve entrare entro", anna, fixed = TRUE))
  expect_false(grepl("Letto da Entra", anna, fixed = TRUE))
})


test_that("un server non letto fa ricadere la mail su Entra, e lo dice", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(
    cartella, posta, secrets = c(edc10 = NA, edc12 = "s3cret")
  )

  # test
  anna <- posta[["inviate"]][["mail"]][[1L]][["body"]]
  expect_match(anna, "Letto da Entra: il server non ha risposto.", fixed = TRUE)
  expect_match(
    anna, "Read from Entra: the server did not answer.", fixed = TRUE
  )
  # La voce e' quella che Entra dice: Carla. Dario, per Entra, e' entrato.
  expect_equal(esito[["voci_senza_primo_accesso"]], 1L)
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    invii[[1L]][["senza_primo_accesso"]], coppie(carla, "edc10")
  )
})


test_that("una persona su due server conta due volte, e il registro lo sa", {
  # eval
  dati <- scenario()
  dati[["registro"]] <- rbind(
    dati[["registro"]][1L, ],
    registro_di(richiesta(record_id = "44", server = "edc12",
                          project_id = "9304"))
  )
  dati[["eventi"]] <- rbind(
    dati[["eventi"]],
    evento("2026-08-04 23:03", canale, "applied_seal = 'dddddddddddd'",
           record = "44")
  )
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-08-04 10:00", referente, "", record = "44",
           action = "Create record 44")
  )
  # Carla is on neither server.
  dati[["conti"]][["edc12.example.org"]] <- list(list(
    username = carla, exists = FALSE, user_firstvisit = NULL,
    user_lastlogin = NULL, user_lastactivity = NULL
  ))
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta)

  # test
  expect_equal(esito[["voci_senza_primo_accesso"]], 2L)
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    invii[[1L]][["senza_primo_accesso"]],
    coppie(c(carla, carla), c("edc10", "edc12"))
  )
  expect_match(
    posta[["inviate"]][["mail"]][[1L]][["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]"
  )
})


test_that("la voce C esce nel giro intero, nel record e nel registro", {
  # eval
  # Dario entra l'ultima volta il 2026-10-20; il 2027-11-01 e' passato un
  # anno, ed e' attivo dal 2026-10-01. Carla non e' sul server: voce B.
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta, ora = "2027-11-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  expect_equal(record[["voci_senza_accessi"]], 1L)
  expect_equal(record[["voci_senza_primo_accesso"]], 1L)
  invii <- report_ledger_read(cartella, "2027-10")[["invii"]]
  expect_equal(invii[[1L]][["senza_accessi"]], coppie(dario, "edc10"))
  expect_equal(invii[[1L]][["senza_primo_accesso"]], coppie(carla, "edc10"))
})


test_that("la voce C ricorda nel registro anche le coppie gia' segnalate", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()
  esegui(cartella, posta, ora = "2027-11-01 06:30")
  posta_dopo <- posta_finta()

  esito <- esegui(cartella, posta_dopo, ora = "2027-12-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  # Dario e' ancora fermo: non e' piu' per esteso, ma conta e si ricorda.
  expect_equal(record[["voci_senza_accessi"]], 0L)
  invii <- report_ledger_read(cartella, "2027-11")[["invii"]]
  expect_equal(invii[[1L]][["senza_accessi"]], coppie(dario, "edc10"))
})


test_that("le righe ferme su account disattivato entrano fra i nomi chiesti", {
  # eval
  dati <- scenario()
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(richiesta(
      record_id = "44", server = "edc12", project_id = "9304",
      username = "elena.supposta@ubep.unipd.it",
      outcome = "transport_error",
      outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO"
    ))
  )
  dati[["conti"]][["edc12.example.org"]] <- list(list(
    username = "elena.supposta@ubep.unipd.it", exists = TRUE,
    user_firstvisit = "2026-09-01T08:00:00Z", user_lastlogin = NULL,
    user_lastactivity = NULL
  ))
  chiamate <- doppie(dati)

  esito <- esegui(withr::local_tempdir())

  # test
  expect_equal(
    chiamate[["server"]][["edc12.example.org"]],
    "elena.supposta@ubep.unipd.it"
  )
  expect_equal(esito[["istanze_non_lette"]], 0L)
})


test_that("revisione 5: una riga ferma si trova fra piu' codici", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "51", outcome = "transport_error",
              outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO"),
    richiesta(record_id = "52", outcome = "transport_error",
              outcome_detail = paste0(
                "TRASPORTO_ACCOUNT_DISATTIVATO,TRASPORTO_NON_RAGGIUNGIBILE"
              )),
    richiesta(record_id = "53", outcome = "transport_error",
              outcome_detail = "TRASPORTO_NON_RAGGIUNGIBILE"),
    richiesta(record_id = "54", request_status = "revoked",
              outcome = "transport_error",
              outcome_detail = "TRASPORTO_ACCOUNT_DISATTIVATO")
  )

  # test
  expect_equal(report_stopped_rows(registro)[["record_id"]], c("51", "52"))
})


test_that("the next day sends nothing, and the month stays complete", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  esegui(cartella, posta_finta())
  posta <- posta_finta()

  record <- report_record(
    esegui(cartella, posta, ora = "2026-11-02 06:30"), posta = TRUE
  )

  # test
  expect_length(posta[["inviate"]][["mail"]], 0L)
  expect_false(record[["giorno_di_invio"]])
  expect_equal(record[["gia_mandati"]], 2L)
  expect_equal(record[["mandati"]], 0L)
  expect_true(record[["mese_completo"]])
  expect_false(record[["in_ritardo"]])
})


test_that("with the post off the run computes and writes no ledger of sends", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()

  primo <- report_record(esegui(cartella), posta = FALSE)
  secondo <- report_record(
    esegui(cartella, ora = "2026-11-02 06:30"), posta = FALSE
  )

  # test
  # What is due is kept, so a later day that cannot read still knows the
  # month; nothing is recorded as sent.
  expect_equal(list.files(cartella), "2026-10.dovuti.json")
  expect_false(primo[["posta"]])
  expect_true(primo[["giorno_di_invio"]])
  expect_equal(primo[["mandati"]], 0L)
  expect_equal(primo[["falliti"]], 0L)
  expect_false(primo[["mese_completo"]])
  # Nothing went out, and from the 2nd that is a month late.
  expect_false(primo[["in_ritardo"]])
  expect_true(secondo[["in_ritardo"]])
})


test_that("a redirected run sends to the test address, with its own ledger", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  record <- report_record(
    esegui(cartella, posta, redirect_to = "collaudo@example.org"),
    posta = TRUE
  )

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(
    vapply(mail, `[[`, "", "to"), rep("collaudo@example.org", 2L)
  )
  expect_null(mail[[1L]][["cc"]])
  expect_match(mail[[1L]][["body"]], "^\\[PROVA\\]")
  expect_match(mail[[1L]][["body"]], referente, fixed = TRUE)
  # Recorded in the real ledger, the real month would read as sent.
  expect_setequal(
    list.files(cartella), c("2026-10.collaudo.json", "2026-10.dovuti.json")
  )
  expect_true(record[["posta_dirottata"]])
})


test_that("a run with a forced month leaves the real month to be sent", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  collaudo <- posta_finta()

  # A field test at the end of October, forcing October, with the post on
  # and not even redirected.
  forzato <- report_record(
    esegui(cartella, collaudo, ora = "2026-10-20 08:00", month = "2026-10"),
    posta = TRUE
  )
  dopo_il_collaudo <- list.files(cartella)
  posta <- posta_finta()
  vero <- report_record(esegui(cartella, posta), posta = TRUE)

  # test
  expect_length(collaudo[["inviate"]][["mail"]], 2L)
  expect_equal(forzato[["mese"]], "2026-10")
  # A forced run speaks about another month, so it cannot say the real one is
  # late; the next run of the timer says the truth.
  expect_false(forzato[["in_ritardo"]])
  # On the 1st of November October's reports leave as if nothing had run.
  expect_length(posta[["inviate"]][["mail"]], 2L)
  expect_equal(vero[["gia_mandati"]], 0L)
  expect_equal(vero[["mandati"]], 2L)
  # A forced run writes nothing at all.
  expect_equal(dopo_il_collaudo, character())
  expect_setequal(
    list.files(cartella), c("2026-10.json", "2026-10.dovuti.json")
  )
})


test_that("a refused mail is retried the day after, and only that one", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  primo <- report_record(
    esegui(cartella, posta_finta(rifiuta = referente)), posta = TRUE
  )
  posta <- posta_finta()
  secondo <- report_record(
    esegui(cartella, posta, ora = "2026-11-02 06:30"), posta = TRUE
  )

  # test
  expect_equal(primo[["mandati"]], 1L)
  expect_equal(primo[["falliti"]], 1L)
  expect_equal(primo[["errori"]], "TRASPORTO_POSTA_RIFIUTATA")
  expect_false(primo[["mese_completo"]])
  expect_equal(vapply(posta[["inviate"]][["mail"]], `[[`, "", "to"), referente)
  expect_equal(secondo[["gia_mandati"]], 1L)
  expect_true(secondo[["mese_completo"]])
})


test_that("an unreadable register sends nothing, and judges the month known", {
  # eval
  # The 1st reads everything with the post off, so nothing leaves; the 2nd
  # cannot read the register, and judges the month on what the 1st found due.
  cartella <- withr::local_tempdir()
  doppie()
  esegui(cartella)
  doppie(letto = FALSE)
  posta <- posta_finta()

  record <- report_record(
    esegui(cartella, posta, ora = "2026-11-02 06:30"), posta = TRUE
  )

  # test
  expect_length(posta[["inviate"]][["mail"]], 0L)
  expect_false(record[["registro_letto"]])
  expect_true(record[["directory_letta"]])
  expect_equal(record[["errori"]], "TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE")
  expect_equal(record[["referenti"]], 2L)
  expect_equal(record[["falliti"]], 2L)
  expect_false(record[["mese_completo"]])
  expect_true(record[["in_ritardo"]])
})


test_that("a month never read whole is late from the 2nd", {
  # eval
  doppie(letto = FALSE)
  cartella <- withr::local_tempdir()

  record <- report_record(
    esegui(cartella, posta_finta(), ora = "2026-11-02 06:30"), posta = TRUE
  )

  # test
  # Nothing says what is due, so nothing is counted: `referenti` is 0 and
  # `mese_completo` is 0 = 0. That is not a month that left, and from the 2nd
  # it is late, or a month whose reading fails every day would never be.
  expect_equal(record[["referenti"]], 0L)
  expect_true(record[["mese_completo"]])
  expect_true(record[["in_ritardo"]])
})


test_that("a month whose logs never read is late from the 2nd, in Rome", {
  # eval
  # The register and the directory answer, an active row's log does not:
  # the alarm on absence watches the first two only.
  doppie(log_letto = FALSE)
  cartella <- withr::local_tempdir()

  terzo <- esegui(cartella, posta_finta(), ora = "2026-11-03 06:30")
  record <- report_record(terzo, posta = TRUE)
  primo <- report_record(
    esegui(cartella, posta_finta(), ora = "2026-11-01 06:30"), posta = TRUE
  )
  # 23:30 UTC on the 1st is 00:30 on the 2nd in Rome, the day lateness is
  # judged on.
  mezzanotte <- report_record(
    esegui(cartella, posta_finta(), ora = "2026-11-01 23:30"), posta = TRUE
  )

  # test
  expect_true(record[["registro_letto"]])
  expect_true(record[["directory_letta"]])
  expect_false(terzo[["letture_complete"]])
  expect_false(file.exists(file.path(cartella, "2026-10.dovuti.json")))
  expect_equal(record[["referenti"]], 0L)
  expect_true(record[["in_ritardo"]])
  expect_false(primo[["in_ritardo"]])
  expect_true(mezzanotte[["in_ritardo"]])
})


test_that("no endpoint for Graph is a directory not read, said as such", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()

  esito <- provisioning_report(
    register_url = "registro.example.org", register_token = "gettone",
    graph_token = "", graph_url = "", ledger_dir = cartella,
    now = as.POSIXct("2026-11-01 06:30", tz = "UTC")
  )
  record <- report_record(esito, posta = FALSE)

  # test
  expect_false(record[["directory_letta"]])
  expect_equal(record[["errori"]], "TRASPORTO_DIRECTORY_SENZA_ENDPOINT")
})


test_that("a row's log that does not answer holds the day's reports", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  esegui(cartella)
  doppie(log_letto = FALSE)
  posta <- posta_finta()

  record <- report_record(
    esegui(cartella, posta, ora = "2026-11-02 06:30"), posta = TRUE
  )

  # test
  expect_length(posta[["inviate"]][["mail"]], 0L)
  expect_equal(record[["errori"]], "TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE")
  expect_equal(record[["falliti"]], 2L)
  expect_false(record[["mese_completo"]])
})


test_that("a ledger that does not read sends nothing and is left as it is", {
  # eval
  doppie()
  cartella <- withr::local_tempdir()
  writeLines("{ rotto", file.path(cartella, "2026-10.json"))
  posta <- posta_finta()

  record <- report_record(esegui(cartella, posta), posta = TRUE)

  # test
  expect_length(posta[["inviate"]][["mail"]], 0L)
  expect_equal(readLines(file.path(cartella, "2026-10.json")), "{ rotto")
  expect_true("RAPPORTO_INVII_ILLEGGIBILI" %in% record[["errori"]])
  expect_false(record[["mese_completo"]])
})


test_that("a reused record id is reported to its creator of today", {
  # eval
  # Record 41 was a field test in July, deleted and made again by Anna in
  # August. Its July execution must neither date the request nor make the
  # field-test account a referent.
  dati <- scenario()
  dati[["registro"]] <- dati[["registro"]][1L, ]
  dati[["creazioni"]] <- rbind(
    evento("2026-08-03 10:00", referente, "", record = "41",
           action = "Create record 41"),
    evento("2026-07-01 10:00", "collaudo.prova@ubep.unipd.it", "",
           record = "41", action = "Create record 41")
  )
  dati[["eventi"]] <- rbind(
    evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'"),
    evento("2026-08-03 10:00", referente, "", action = "Create record 41"),
    evento("2026-07-20 12:00", "amministratore.prova@ubep.unipd.it", "",
           action = "Delete record 41"),
    evento("2026-07-01 23:03", canale, "applied_seal = 'eeeeeeeeeeee'"),
    evento("2026-07-01 10:00", "collaudo.prova@ubep.unipd.it", "",
           action = "Create record 41")
  )
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esegui(cartella, posta)

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(vapply(mail, `[[`, "", "to"), referente)
  expect_match(
    mail[[1L]][["body"]], "attivata il 2026-08-03, 90 giorni fa", fixed = TRUE
  )
})


# --- the record -------------------------------------------------------------

test_that("the record carries exactly the columns of its table, in order", {
  # eval
  doppie()
  record <- report_record(esegui(withr::local_tempdir()), posta = FALSE)

  # test
  # The rule on the incomplete record names these columns, and the
  # collection rule drops in silence any it does not know.
  expect_equal(names(record), c(
    "at", "mese", "giorno_di_invio", "registro_letto", "directory_letta",
    "istanze_non_lette", "posta", "posta_dirottata", "referenti", "mandati",
    "gia_mandati", "falliti", "in_ordine", "da_guardare", "voci_attivati",
    "voci_senza_primo_accesso", "voci_senza_accessi", "senza_creatore",
    "mese_completo", "in_ritardo", "soppressioni_lette",
    "soppressa_casella_it", "soppressi_referenti", "soppressi_recapiti",
    "soppressi_recapiti_nuovi", "bloccati_nuovi", "errori"
  ))
  expect_equal(record[["at"]], "2026-11-01 06:30")
  # Every server is read, and nobody is yet a year without access.
  expect_equal(record[["istanze_non_lette"]], 0L)
  expect_equal(record[["voci_senza_accessi"]], 0L)
  # `errori` stays an array with one code, as in the round's record.
  record[["errori"]] <- "TRASPORTO_POSTA_RIFIUTATA"
  expect_match(
    run_record_json(record), '"errori":["TRASPORTO_POSTA_RIFIUTATA"]',
    fixed = TRUE
  )
})


test_that("late means from the 2nd on, with the month not complete", {
  expect_false(report_late(1L, completo = FALSE, forzato = FALSE))
  expect_true(report_late(2L, completo = FALSE, forzato = FALSE))
  expect_true(report_late(28L, completo = FALSE, forzato = FALSE))
  expect_false(report_late(2L, completo = TRUE, forzato = FALSE))
  expect_false(report_late(2L, completo = FALSE, forzato = TRUE))
  # Who is due unknown: late from the 2nd as a month not complete is.
  expect_false(
    report_late(1L, completo = TRUE, forzato = FALSE, sconosciuti = TRUE)
  )
  expect_true(
    report_late(2L, completo = TRUE, forzato = FALSE, sconosciuti = TRUE)
  )
  expect_false(
    report_late(2L, completo = TRUE, forzato = TRUE, sconosciuti = TRUE)
  )
  # A month lost still missing a report is late from the first day, unless
  # the run is forced.
  expect_true(report_late(1L, completo = TRUE, forzato = FALSE, persi = 1L))
  expect_false(report_late(1L, completo = TRUE, forzato = TRUE, persi = 1L))
})


# --- what the adversarial review found -------------------------------------

test_that("an ambiguous log is told to IT as such, not as a missing seal", {
  # eval
  dati <- scenario()
  dati[["registro"]] <- dati[["registro"]][1L, ]
  dati[["eventi"]] <- rbind(
    evento("2026-10-02 23:03", "altro.account@ubep.unipd.it",
           "applied_seal = 'ffffffffffff'"),
    evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'")
  )
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esegui(cartella, posta)

  # test
  mail <- posta[["inviate"]][["mail"]]
  it <- mail[[which(vapply(mail, `[[`, "", "to") == it_prova)]]
  # Two accounts wrote the seal: saying there is none sends IT to look for
  # the wrong thing.
  expect_false(grepl(
    "non porta la scrittura del sigillo", it[["body"]], fixed = TRUE
  ))
  expect_match(it[["body"]], "piu' di un account", fixed = TRUE)
  expect_match(it[["body"]], "more than one account", fixed = TRUE)
})


test_that("a referent is told how many of theirs went to IT unjudged", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41",
              username = "elena.supposta@ubep.unipd.it",
              first_name = "Elena", last_name = "Supposta"),
    richiesta(record_id = "42", username = "dario.ipotetico@ubep.unipd.it"),
    richiesta(record_id = "43", username = "franco.presunto@ubep.unipd.it")
  )
  righe <- report_rows(
    registro, rep(referente, 3L),
    list("2026-08-03 23:03", "2026-08-03 23:03", character()), novembre()
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "elena.supposta@ubep.unipd.it",
          accountEnabled = FALSE)
  )

  rapporto <- report_assemble(righe, rubrica, novembre())
  messaggio <- report_message(rapporto[["referenti"]][[referente]], novembre())
  testo <- parti(messaggio)

  # test
  # Elena's account is disabled and Franco's row has no date: neither was
  # judged, and an all-clear that kept quiet about them would say too much.
  # The verdict and the number in the subject stay what was measured.
  expect_equal(rapporto[["referenti"]][[referente]][["non_giudicati"]], 2L)
  expect_match(messaggio[["subject"]], "^\\[REDCap\\] Tutto in ordine")
  expect_true(
    "Persone non giudicabili, segnalate a IT: 2." %in% testo[["it"]]
  )
  expect_true(
    "People that could not be judged, reported to IT: 2." %in% testo[["en"]]
  )
})


test_that("a person not judged is counted in a report to review too", {
  # eval
  messaggio <- report_message(
    c(rapporto_di(persone = list(persona())), list(non_giudicati = 1L)),
    novembre()
  )
  testo <- parti(messaggio)

  # test
  expect_match(messaggio[["subject"]], "^\\[REDCap\\] Da guardare [(]1[)]")
  expect_true(
    "   Persone non giudicabili, segnalate a IT: 1." %in% testo[["it"]]
  )
})


test_that("an account made after the activation dates the first-access item", {
  # eval
  # Activated on 3 August for one person; on 25 October the username was
  # corrected to Dario Nuovo, whose account the round created that day.
  registro <- registro_di(
    richiesta(record_id = "41", username = "dario.nuovo@ubep.unipd.it",
              first_name = "Dario", last_name = "Nuovo")
  )
  righe <- report_rows(
    registro, referente, list(c("2026-08-03 23:03", "2026-10-25 10:03")),
    novembre()
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "dario.nuovo@ubep.unipd.it",
          createdDateTime = "2026-10-25T08:00:00Z",
          lastPasswordChangeDateTime = "2026-10-25T08:00:00Z")
  )

  rapporto <- report_assemble(righe, rubrica, novembre())

  # test
  # Dario has had the access for seven days.
  expect_length(
    rapporto[["referenti"]][[referente]][["senza_primo_accesso"]], 0L
  )
})


test_that("a username changed by a modification restarts the thirty days", {
  # eval
  # Newest first. Executed on 3 August for Carla; on 25 October the referent
  # wrote another username, the round resolved it and executed the row again.
  # Dario's account is old and was never used.
  eventi <- rbind(
    evento("2026-10-25 23:03", canale, "applied_seal = 'bbbbbbbbbbbb'"),
    evento("2026-10-25 23:02", canale, "identity = 'existing'"),
    evento("2026-10-25 10:00", referente,
           "username = 'dario.vecchio@ubep.unipd.it'"),
    evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'"),
    evento("2026-08-03 23:02", canale,
           "username = 'carla.inventata@ubep.unipd.it', identity = 'created'"),
    evento("2026-08-03 10:00", referente, "record_id = '41'",
           action = "Create record 41")
  )
  registro <- registro_di(
    richiesta(record_id = "41", username = "dario.vecchio@ubep.unipd.it",
              first_name = "Dario", last_name = "Vecchio")
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "dario.vecchio@ubep.unipd.it",
          createdDateTime = "2024-05-01T08:00:00Z",
          lastPasswordChangeDateTime = "2024-05-01T08:00:00Z")
  )

  righe <- report_rows(
    registro, referente, list(report_executions(eventi, "41")), novembre(),
    since = list(report_person_since(eventi, "41"))
  )
  rapporto <- report_assemble(righe, rubrica, novembre())

  # test
  expect_equal(report_person_since(eventi, "41"), "2026-10-25 23:03")
  # The request is still the one activated in August, for the A item.
  expect_equal(righe[["attivata_il"]], "2026-08-03 23:03")
  expect_length(
    rapporto[["referenti"]][[referente]][["senza_primo_accesso"]], 0L
  )
})


test_that("the person's date is the first seal when the username never moved", {
  # eval
  eventi <- rbind(
    evento("2026-10-12 06:03", canale, "applied_seal = 'bbbbbbbbbbbb'"),
    evento("2026-10-11 15:20", referente, "role_name = 'data_entry'"),
    evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'"),
    evento("2026-08-03 23:02", canale,
           "username = 'carla.inventata@ubep.unipd.it'")
  )
  # A username written and not executed yet: no date for that person.
  in_attesa <- rbind(
    evento("2026-10-25 10:00", referente,
           "username = 'dario.vecchio@ubep.unipd.it'"),
    eventi
  )

  # test
  expect_equal(report_person_since(eventi, "41"), "2026-08-03 23:03")
  expect_equal(report_person_since(in_attesa, "41"), character())
})


test_that("a reading that fails on the 15th does not make a sent month late", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  primo <- report_record(esegui(cartella, posta_finta()), posta = TRUE)

  # On the 15th the register does not answer; October left whole on the 1st.
  doppie(letto = FALSE)
  quindici <- report_record(
    esegui(cartella, posta_finta(), ora = "2026-11-15 06:30"), posta = TRUE
  )

  # test
  expect_true(primo[["mese_completo"]])
  expect_equal(quindici[["gia_mandati"]], 2L)
  expect_equal(quindici[["referenti"]], 2L)
  # The design's own rule, on what the last whole reading found due.
  expect_true(quindici[["mese_completo"]])
  expect_false(quindici[["in_ritardo"]])
})


test_that("a redirected run on the real month does not send again each day", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  esegui(cartella, posta_finta(), redirect_to = "collaudo@example.org")
  secondo <- posta_finta()

  record <- report_record(
    esegui(cartella, secondo, ora = "2026-11-02 06:30",
           redirect_to = "collaudo@example.org"),
    posta = TRUE
  )
  vero <- posta_finta()
  esegui(cartella, vero, ora = "2026-11-02 06:30")

  # test
  expect_length(secondo[["inviate"]][["mail"]], 0L)
  expect_false(record[["giorno_di_invio"]])
  expect_equal(record[["gia_mandati"]], 2L)
  # The real ledger never saw the field test: the real run sends everything.
  expect_length(vero[["inviate"]][["mail"]], 2L)
})


test_that("a broken ledger of an old month blocks no later one", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  writeLines("{ rotto", file.path(cartella, "2026-08.json"))
  posta <- posta_finta()

  record <- report_record(esegui(cartella, posta), posta = TRUE)
  dicembre <- report_record(
    esegui(cartella, posta_finta(), ora = "2026-12-01 06:30"), posta = TRUE
  )

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_length(mail, 2L)
  expect_true("RAPPORTO_STORICO_ILLEGGIBILE" %in% record[["errori"]])
  # Carla was activated in August and could have been in the report nobody
  # can read: her mail says neither that it is the first time nor when else.
  expect_match(
    mail[[1L]][["body"]], "     edc10, progetto 9301.\n", fixed = TRUE
  )
  expect_false(grepl("Prima segnalazione", mail[[1L]][["body"]]))
  expect_equal(
    dicembre[["mandati"]] + dicembre[["gia_mandati"]], dicembre[["referenti"]]
  )
})


# The 1st of November and the 30th: October's report to the referent is
# refused, and the one to IT leaves. The 1st of December covers November.
ottobre_perso <- function(cartella) {
  esegui(cartella, posta_finta(rifiuta = referente))
  esegui(
    cartella, posta_finta(rifiuta = referente), ora = "2026-11-30 06:30"
  )
}

test_that("il primo giro che riesce manda il mese perso prima del corrente", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  ottobre_perso(cartella)

  posta <- posta_finta()
  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  mail <- posta[["inviate"]][["mail"]]
  oggetti <- vapply(mail, `[[`, "", "subject")
  expect_equal(
    oggetti[[1L]],
    paste0(
      "[REDCap] In ritardo, ottobre 2026: accessi REDCap // ",
      "Late, October 2026: REDCap access"
    )
  )
  bilingue_ok(mail[[1L]][["body"]])
  expect_match(oggetti[[2L]], "novembre 2026")
  expect_equal(vapply(mail, `[[`, "", "to"), c(referente, referente, it_prova))
  expect_equal(mail[[1L]][["cc"]], it_prova)
  # Only the month's activations, and a pointer to the report of the month.
  expect_match(mail[[1L]][["body"]], "^IN RITARDO, OTTOBRE 2026\n")
  expect_match(mail[[1L]][["body"]], "\nLATE, OCTOBER 2026\n")
  expect_match(mail[[1L]][["body"]], "Dario Ipotetico", fixed = TRUE)
  expect_match(
    mail[[1L]][["body"]], "nel rapporto di novembre 2026", fixed = TRUE
  )
  expect_false(grepl("Senza primo accesso", mail[[1L]][["body"]]))
  testo <- paste(oggetti[[1L]], mail[[1L]][["body"]])
  expect_false(grepl(intToUtf8(0x2014L), testo, fixed = TRUE))
  expect_true(all(utf8ToInt(testo) < 128L))

  # IT on the 1st of November, the referent on the 1st of December.
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    vapply(invii, `[[`, "", "at"), c("2026-11-01 07:30", "2026-12-01 07:30")
  )
  expect_equal(invii[[2L]][["destinatario"]], referente)
  expect_equal(nrow(invii[[2L]][["senza_primo_accesso"]]), 0L)
  expect_equal(nrow(invii[[2L]][["senza_accessi"]]), 0L)
  expect_equal(
    esito[["recuperati"]],
    data.frame(
      mese = "2026-10", destinatario = referente, esito = "mandato",
      stringsAsFactors = FALSE
    )
  )
  expect_equal(esito[["mesi_persi"]], character())
  expect_equal(
    esito[["rapporti"]][["mese"]], c("2026-10", "2026-11", "2026-11")
  )
  expect_equal(record[["mandati"]], 3L)
  expect_true(record[["mese_completo"]])
  expect_false(record[["in_ritardo"]])
  expect_false("RAPPORTO_MESE_PRECEDENTE_INCOMPLETO" %in% record[["errori"]])

  # The month is whole now: the next day sends nothing.
  dopo <- posta_finta()
  esegui(cartella, dopo, ora = "2026-12-02 06:30")
  expect_length(dopo[["inviate"]][["mail"]], 0L)
})


test_that("un recupero a meta' non fa sembrare completo il mese corrente", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  ottobre_perso(cartella)
  # In November Bruno has a row of his own too, and his mail is refused.
  dati <- scenario()
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(richiesta(
      record_id = "44", username = dario, first_name = "Dario",
      last_name = "Ipotetico", project_id = "9304"
    ))
  )
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-10-02 10:00", "bruno.fittizio@ubep.unipd.it", "",
           record = "44", action = "Create record 44")
  )
  dati[["eventi"]] <- rbind(
    dati[["eventi"]],
    evento("2026-10-02 23:03", canale, "applied_seal = 'dddddddddddd'",
           record = "44")
  )
  doppie(dati)

  posta <- posta_finta(rifiuta = "bruno.fittizio@ubep.unipd.it")
  record <- report_record(
    esegui(cartella, posta, ora = "2026-12-01 06:30"), posta = TRUE
  )

  # test
  # October's report of the referent, and November's of the referent and IT;
  # Bruno's is refused.
  expect_equal(record[["mandati"]], 3L)
  expect_equal(record[["falliti"]], 1L)
  expect_equal(record[["referenti"]], 3L)
  expect_false(record[["mese_completo"]])
})


test_that("un mese perso non recuperato rende in ritardo anche il primo giro", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  ottobre_perso(cartella)

  # The post refuses October's again today, and so November's referent.
  posta <- posta_finta(rifiuta = referente)
  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  expect_equal(esito[["mesi_persi"]], "2026-10")
  expect_equal(esito[["recuperati"]][["esito"]], "fallito")
  expect_equal(record[["falliti"]], 2L)
  # The first day: the month covered alone would not be late yet.
  expect_false(record[["mese_completo"]])
  expect_true(record[["in_ritardo"]])
  expect_true("RAPPORTO_MESE_PRECEDENTE_INCOMPLETO" %in% record[["errori"]])
})


test_that("settembre 2026 non si recupera, neanche con i dovuti salvati", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  # On the 1st and on the 31st of October September's report is refused.
  esegui(cartella, posta_finta(rifiuta = referente), ora = "2026-10-01 06:30")
  fine <- report_record(
    esegui(cartella, posta_finta(rifiuta = referente),
           ora = "2026-10-31 06:30"),
    posta = TRUE
  )
  report_due_write(cartella, "2026-09", referente, "2026-10-27 07:30")

  posta <- posta_finta()
  primo <- report_record(esegui(cartella, posta), posta = TRUE)

  # test
  # The month's own run is late, as it has always been.
  expect_true(fine[["in_ritardo"]])
  # On the 1st of November the run covers October: September is before the
  # first month of the report, and is neither sent nor said.
  oggetti <- vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  expect_false(any(grepl("settembre", oggetti)))
  expect_false(any(grepl("In ritardo", oggetti)))
  expect_false(primo[["in_ritardo"]])
  expect_false("RAPPORTO_MESE_PRECEDENTE_INCOMPLETO" %in% primo[["errori"]])
})


test_that("un mese senza dovuti salvati usa quelli di oggi, e li salva", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  # October has a ledger, with IT only, and no list of who was due.
  report_ledger_add(
    cartella, "2026-10", report_ledger_read(cartella, "2026-10"),
    list(destinatario = report_it_key(), at = "2026-11-01 07:30")
  )
  posta <- posta_finta()

  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")

  # test
  oggetti <- vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  expect_match(oggetti[[1L]], "^\\[REDCap\\] In ritardo, ottobre 2026")
  expect_equal(report_due_read(cartella, "2026-10")[["dovuti"]], referente)
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    vapply(invii, `[[`, "", "destinatario"), c(report_it_key(), referente)
  )
  expect_equal(esito[["mesi_persi"]], character())
})


test_that("una cartella di stato senza mesi vecchi non recupera niente", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  posta <- posta_finta()

  # A directory lost or made again: no file of any earlier month.
  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  oggetti <- vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  expect_false(any(grepl("In ritardo", oggetti)))
  expect_false(file.exists(file.path(cartella, "2026-10.dovuti.json")))
  expect_equal(esito[["mesi_persi"]], character())
  expect_false(record[["in_ritardo"]])
  vuota <- withr::local_tempdir()
  expect_length(report_lost_months(vuota, "2027-06")[["mesi"]], 0L)
  expect_length(
    report_lost_months(file.path(vuota, "no"), "2027-06")[["mesi"]], 0L
  )
})


test_that("un mese intero mancante fra due mesi con file si recupera", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  # October is on record and sent whole; November has no file at all.
  esegui(cartella, posta_finta(), ora = "2026-11-01 06:30")
  posta <- posta_finta()

  esito <- esegui(cartella, posta, ora = "2027-01-01 06:30")

  # test
  oggetti <- vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  expect_match(oggetti[[1L]], "^\\[REDCap\\] In ritardo, novembre 2026")
  expect_false(any(grepl("ottobre", oggetti)))
  expect_equal(esito[["recuperati"]][["mese"]], "2026-11")
  expect_equal(esito[["mesi_persi"]], character())
})


test_that("il recupero manda solo a chi non e' nel registro del mese perso", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  bruno <- "bruno.fittizio@ubep.unipd.it"
  report_due_write(
    cartella, "2026-10", c(referente, bruno, report_it_key()),
    "2026-11-01 07:30"
  )
  # Bruno and IT have their reports of October; the referent has not.
  for (chi in c(bruno, report_it_key())) {
    report_ledger_add(
      cartella, "2026-10", report_ledger_read(cartella, "2026-10"),
      list(destinatario = chi, at = "2026-11-01 07:30")
    )
  }
  posta <- posta_finta()

  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")

  # test
  mail <- posta[["inviate"]][["mail"]]
  in_ritardo <- Filter(
    function(m) grepl("^\\[REDCap\\] In ritardo", m[["subject"]]),
    mail
  )
  expect_equal(vapply(in_ritardo, `[[`, "", "to"), referente)
  expect_equal(esito[["recuperati"]][["destinatario"]], referente)
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(
    vapply(invii, `[[`, "", "destinatario"),
    c(bruno, report_it_key(), referente)
  )
  expect_equal(esito[["mesi_persi"]], character())
})


test_that("un registro non scrivibile ferma il recupero, senza perdite", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  bruno <- "bruno.fittizio@ubep.unipd.it"
  report_due_write(
    cartella, "2026-10", c(referente, bruno, report_it_key()),
    "2026-11-01 07:30"
  )
  report_ledger_add(
    cartella, "2026-10", report_ledger_read(cartella, "2026-10"),
    list(destinatario = report_it_key(), at = "2026-11-01 07:30")
  )
  # The ledger of October cannot be written; November's can.
  vero <- report_ledger_add
  testthat::local_mocked_bindings(
    report_ledger_add = function(dir, month, ledger, entry) {
      if (month == "2026-10") {
        return(list(
          ok = FALSE, errors = "RAPPORTO_INVII_NON_SCRITTI", ledger = ledger
        ))
      }
      vero(dir, month, ledger, entry)
    }
  )
  posta <- posta_finta()

  esito <- esegui(cartella, posta, ora = "2026-12-01 06:30")
  record <- report_record(esito, posta = TRUE)

  # test
  mail <- posta[["inviate"]][["mail"]]
  in_ritardo <- Filter(
    function(m) grepl("^\\[REDCap\\] In ritardo", m[["subject"]]),
    mail
  )
  # The first left, and the write failed: the second is not tried.
  expect_equal(vapply(in_ritardo, `[[`, "", "to"), referente)
  expect_equal(esito[["recuperati"]][["destinatario"]], c(referente, bruno))
  expect_equal(esito[["recuperati"]][["esito"]], c("mandato", "fallito"))
  expect_true("RAPPORTO_INVII_NON_SCRITTI" %in% record[["errori"]])
  expect_equal(esito[["mesi_persi"]], "2026-10")
  expect_true(record[["in_ritardo"]])
  expect_equal(record[["falliti"]], 1L)
  # November went on: the referent's and IT's reports left and are on record.
  expect_equal(record[["mandati"]], 3L)
  # The ledger of October is as it was, so the referent's late report is
  # sent again tomorrow: a duplicate accepted, never a report lost.
  invii <- report_ledger_read(cartella, "2026-10")[["invii"]]
  expect_equal(vapply(invii, `[[`, "", "destinatario"), report_it_key())
})


test_that("revisione 2: un giro forzato o dirottato non tocca i mesi persi", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  esegui(cartella, posta_finta(rifiuta = referente))
  posta <- posta_finta()

  esegui(
    cartella, posta, ora = "2026-12-01 06:30",
    redirect_to = "collaudo@example.org"
  )
  esegui(
    cartella, posta, ora = "2026-12-01 06:30", month = "2026-11",
    redirect_to = "collaudo@example.org"
  )
  forzato <- report_record(
    esegui(cartella, posta, ora = "2026-12-01 06:30", month = "2026-11"),
    posta = TRUE
  )

  # test
  oggetti <- vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  expect_false(any(grepl("In ritardo", oggetti)))
  # October keeps what the real run wrote: IT of the 1st of November.
  expect_length(report_ledger_read(cartella, "2026-10")[["invii"]], 1L)
  expect_false(file.exists(file.path(cartella, "2026-10.collaudo.json")))
  expect_false(forzato[["in_ritardo"]])
})


test_that("i mesi persi sono quelli da ottobre 2026 senza tutti i dovuti", {
  # eval
  cartella <- withr::local_tempdir()
  # September: before the first month. October: complete but for the referent.
  # November: no list kept. December: the list holds IT only.
  report_due_write(cartella, "2026-09", referente, "2026-10-27 07:30")
  report_due_write(
    cartella, "2026-10", c(referente, report_it_key()), "2026-11-01 07:30"
  )
  report_ledger_add(
    cartella, "2026-10", report_ledger_read(cartella, "2026-10"),
    list(destinatario = report_it_key(), at = "2026-11-01 07:30")
  )
  report_due_write(cartella, "2026-12", report_it_key(), "2027-01-01 07:30")

  persi <- report_lost_months(cartella, "2027-01")

  # test
  expect_true(persi[["ok"]])
  expect_equal(report_first_month(), "2026-10")
  expect_equal(
    vapply(persi[["mesi"]], `[[`, "", "mese"), c("2026-10", "2026-11")
  )
  expect_equal(
    persi[["mesi"]][[1L]][["dovuti"]], c(referente, report_it_key())
  )
  expect_null(persi[["mesi"]][[2L]][["dovuti"]])
  expect_length(persi[["mesi"]][[1L]][["ledger"]][["invii"]], 1L)
  expect_length(report_lost_months(cartella, "2026-10")[["mesi"]], 0L)
})


test_that("un registro o dei dovuti illeggibili non fanno recuperare il mese", {
  # eval
  cartella <- withr::local_tempdir()
  writeLines("{ rotto", file.path(cartella, "2026-10.json"))
  writeLines("{ rotto", file.path(cartella, "2026-11.dovuti.json"))

  persi <- report_lost_months(cartella, "2026-12")

  # test
  expect_false(persi[["ok"]])
  expect_setequal(
    persi[["errors"]],
    c("RAPPORTO_INVII_ILLEGGIBILI", "RAPPORTO_DOVUTI_ILLEGGIBILI")
  )
  expect_length(persi[["mesi"]], 0L)
})


test_that("il rapporto in ritardo dice il mese e rimanda a quello corrente", {
  # eval
  messaggio <- report_late_message(
    attivati_di(richiesta()), novembre(), "2026-09"
  )
  vuoto <- report_late_message(
    attivati_di(richiesta())[0, ], novembre(), "2026-09"
  )

  # test
  expect_equal(messaggio[["forma"]], "in_ritardo")
  expect_equal(messaggio[["n"]], 0L)
  expect_equal(
    messaggio[["subject"]],
    paste0(
      "[REDCap] In ritardo, settembre 2026: accessi REDCap // ",
      "Late, September 2026: REDCap access"
    )
  )
  expect_match(messaggio[["body"]], "^IN RITARDO, SETTEMBRE 2026\n")
  expect_match(messaggio[["body"]], "\nLATE, SEPTEMBER 2026\n")
  expect_match(messaggio[["body"]], "rapporto di ottobre 2026", fixed = TRUE)
  expect_match(messaggio[["body"]], "report of October 2026", fixed = TRUE)
  expect_match(
    messaggio[["body"]], "Accessi attivati nel mese (1)", fixed = TRUE
  )
  expect_match(
    vuoto[["body"]], "Accessi attivati nel mese: nessuno.", fixed = TRUE
  )
})


test_that("il proprietario di una riga e' quello della fine del mese chiesto", {
  # eval
  bruno <- "bruno.fittizio@ubep.unipd.it"
  log_41 <- rbind(
    evento("2026-10-02 10:00", canale, paste0("owned_by = '", bruno, "'"),
           record = "41"),
    evento("2026-11-10 10:00", canale, paste0("owned_by = '", carla, "'"),
           record = "41")
  )

  ottobre <- report_owners(
    list(log_41, NULL), c("41", "42"), c(referente, referente), "2026-10",
    canale
  )

  # test
  expect_equal(ottobre[[1L]], bruno)
  # A row whose log was not read stays with its creator.
  expect_equal(ottobre[[2L]], referente)
  expect_length(report_owners(list(), character(), character(), "2026-10"), 0L)
})


test_that("a month sent whole raises nothing the month after", {
  # eval
  cartella <- withr::local_tempdir()
  doppie()
  esegui(cartella, posta_finta(), ora = "2026-10-01 06:30")

  primo <- report_record(esegui(cartella, posta_finta()), posta = TRUE)

  # test
  expect_equal(primo[["errori"]], character())
})


test_that("the month is cut in Rome across both changes of the hour", {
  dove <- function(ora) report_month(as.POSIXct(ora, tz = "UTC"))

  expect_equal(dove("2027-03-31 21:59")[["mese"]], "2027-02")
  expect_equal(dove("2027-03-31 22:00")[["mese"]], "2027-03")
  expect_equal(dove("2026-10-31 22:59")[["mese"]], "2026-09")
  expect_equal(dove("2026-10-31 23:00")[["mese"]], "2026-10")
  expect_equal(dove("2026-11-01 23:00")[["giorno"]], 2L)
  expect_equal(dove("2026-12-01 06:30")[["letto"]], "2026-12-01 07:30")
  expect_equal(dove("2026-08-01 06:30")[["letto"]], "2026-08-01 08:30")
})


test_that("Graph times with fractions read, and the tolerance spans them", {
  rubrica <- directory_frame(list(conto(
    createdDateTime = "2026-09-12T08:00:00.9Z",
    lastPasswordChangeDateTime = "2026-09-12T08:01:00Z"
  )))

  expect_false(is.na(report_graph_time("2026-10-08T09:12:33.1234567Z")))
  expect_equal(
    report_first_access(rubrica, "carla.inventata@ubep.unipd.it"),
    "mai_entrata"
  )
})


test_that("the record serializes with the types of its table", {
  # eval
  doppie()
  record <- report_record(
    esegui(
      withr::local_tempdir(), posta_finta(),
      # Lists read and empty: every column of the suppressions has a value.
      suppressions = function() {
        list(ok = TRUE, errors = character(), voci = suppression_entries())
      }
    ),
    posta = TRUE
  )
  record[["errori"]] <- "TRASPORTO_POSTA_RIFIUTATA"
  json <- run_record_json(record)
  letto <- jsonlite::fromJSON(json, simplifyVector = FALSE)

  tipo <- function(value) {
    if (is.list(value)) {
      "dynamic"
    } else if (is.logical(value)) {
      "bool"
    } else if (is.character(value)) {
      "string"
    } else if (is.integer(value)) {
      "int"
    } else {
      class(value)[[1L]]
    }
  }

  # test
  expect_equal(vapply(letto, tipo, ""), c(
    at = "string", mese = "string", giorno_di_invio = "bool",
    registro_letto = "bool", directory_letta = "bool",
    istanze_non_lette = "int", posta = "bool", posta_dirottata = "bool",
    referenti = "int", mandati = "int", gia_mandati = "int", falliti = "int",
    in_ordine = "int", da_guardare = "int", voci_attivati = "int",
    voci_senza_primo_accesso = "int", voci_senza_accessi = "int",
    senza_creatore = "int", mese_completo = "bool", in_ritardo = "bool",
    soppressioni_lette = "bool", soppressa_casella_it = "bool",
    soppressi_referenti = "int", soppressi_recapiti = "int",
    soppressi_recapiti_nuovi = "int", bloccati_nuovi = "int",
    errori = "dynamic"
  ))
  expect_false(grepl("\\.[0-9]", json))
})


test_that("a ledger that cannot be written after a send costs a duplicate", {
  # eval
  doppie()
  testthat::local_mocked_bindings(
    report_ledger_add = function(dir, month, ledger, entry, ...) {
      list(ok = FALSE, errors = "RAPPORTO_INVII_NON_SCRITTI", ledger = ledger)
    }
  )
  posta <- posta_finta()

  record <- report_record(esegui(withr::local_tempdir(), posta), posta = TRUE)

  # test
  # The first report left; the run stops sending, and the second counts as
  # not sent.
  expect_length(posta[["inviate"]][["mail"]], 1L)
  expect_equal(record[["mandati"]], 1L)
  expect_equal(record[["falliti"]], 1L)
  expect_false(record[["mese_completo"]])
  expect_true("RAPPORTO_INVII_NON_SCRITTI" %in% record[["errori"]])
})


# --- whether the account was new ----------------------------------------------

test_that("a row's creation is read from the creation log, newest first", {
  # eval
  creazioni <- rbind(
    evento("2026-10-08 10:00", referente, "", record = "41",
           action = "Create record 41"),
    evento("2026-09-20 11:00", referente, "", record = "42",
           action = "Create record (import) 42"),
    evento("2026-08-15 10:00", "collaudo.prova@ubep.unipd.it", "",
           record = "41", action = "Create record 41")
  )

  # test
  # Record 41 has two lives; the one standing now was made on 8 October, by
  # the event `log_creators()` names its creator from.
  expect_equal(
    report_born(creazioni, c("41", "42", "43")),
    c("2026-10-08 10:00", "2026-09-20 11:00", "")
  )
})


test_that("an account is new when Entra made it after the row", {
  # eval
  # Measured in production on 2026-10-16: the round writes `created` once,
  # on the round after the creation, and `existing` from the next one on. An
  # account the channel made on 8 October carried `existing` a week later.
  registro <- registro_di(
    richiesta(record_id = "41", identity = "existing",
              username = "dario.nuovo@ubep.unipd.it",
              first_name = "Dario", last_name = "Nuovo"),
    richiesta(record_id = "42", identity = "existing", project_id = "9302",
              username = "bruno.fittizio@ubep.unipd.it",
              first_name = "Bruno", last_name = "Fittizio"),
    # An account Entra holds with no creation date, and a row whose creation
    # the log does not hold: neither sentence.
    richiesta(record_id = "43", identity = "created", project_id = "9303",
              username = "franco.presunto@ubep.unipd.it",
              first_name = "Franco", last_name = "Presunto"),
    richiesta(record_id = "44", identity = "created", project_id = "9304")
  )
  righe <- report_rows(
    registro, rep(referente, 4L), rep(list("2026-10-08 23:03"), 4L),
    novembre(),
    born = c("2026-10-08 10:00", "2026-10-08 10:00", "2026-10-08 10:00", "")
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "dario.nuovo@ubep.unipd.it",
          createdDateTime = "2026-10-08T16:05:00Z",
          lastPasswordChangeDateTime = "2026-10-08T16:05:00Z"),
    conto(userPrincipalName = "franco.presunto@ubep.unipd.it",
          createdDateTime = NULL)
  )

  rapporto <- report_assemble(righe, rubrica, novembre())
  testo <- parti(
    report_message(rapporto[["referenti"]][[referente]], novembre())
  )

  # test
  expect_equal(
    rapporto[["referenti"]][[referente]][["attivati"]][["account"]],
    c("nuovo", "esistente", "", "")
  )
  expect_true(paste0(
    "- Dario Nuovo, dario.nuovo@ubep.unipd.it: edc10, progetto 9301, ",
    "ruolo user, senza scadenza. Account nuovo."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "- Bruno Fittizio, bruno.fittizio@ubep.unipd.it: edc10, progetto 9302, ",
    "ruolo user, senza scadenza. Account gia' esistente."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "- Franco Presunto, franco.presunto@ubep.unipd.it: edc10, progetto 9303, ",
    "ruolo user, senza scadenza."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "- Dario Nuovo, dario.nuovo@ubep.unipd.it: edc10, project 9301, ",
    "role user, no end date. New account."
  ) %in% testo[["en"]])
})


test_that("the two births are compared to the minute, in Italian time", {
  # eval
  # The log stamps in Rome to the minute, Graph in UTC to the second. The row
  # was made at 10:00 in Rome, which is 08:00 UTC in October.
  registro <- registro_di(
    richiesta(record_id = "41", username = "dario.nuovo@ubep.unipd.it"),
    richiesta(record_id = "42", username = "bruno.fittizio@ubep.unipd.it")
  )
  righe <- report_rows(
    registro, rep(referente, 2L), rep(list("2026-10-08 23:03"), 2L),
    novembre(), born = rep("2026-10-08 10:00", 2L)
  )
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "dario.nuovo@ubep.unipd.it",
          createdDateTime = "2026-10-08T08:00:30Z"),
    conto(userPrincipalName = "bruno.fittizio@ubep.unipd.it",
          createdDateTime = "2026-10-08T07:59:59Z")
  )
  # The fixture's Bruno is replaced by this one.
  rubrica <- rubrica[!duplicated(rubrica[["userPrincipalName"]],
                                 fromLast = TRUE), ]

  rapporto <- report_assemble(righe, rubrica, novembre())

  # test
  # Same minute is not before; the minute before is.
  expect_equal(
    rapporto[["referenti"]][[referente]][["attivati"]][["account"]],
    c("nuovo", "esistente")
  )
})


test_that("a run tells a new account from the creation log and Entra", {
  # eval
  # Dario's row was made on 8 October and says `existing`, as the register
  # does a round after the creation; Entra made his account that evening.
  dati <- scenario()
  dati[["registro"]][["identity"]] <- "existing"
  rubrica <- rubrica_mensile(
    conto(userPrincipalName = "dario.ipotetico@ubep.unipd.it",
          createdDateTime = "2026-10-08T16:05:00Z",
          lastPasswordChangeDateTime = "2026-10-10T08:00:00Z")
  )
  # This Dario replaces the fixture's.
  rubrica <- rubrica[!duplicated(rubrica[["userPrincipalName"]],
                                 fromLast = TRUE), ]
  doppie(dati, rubrica = rubrica)
  posta <- posta_finta()

  esegui(withr::local_tempdir(), posta)

  # test
  anna <- posta[["inviate"]][["mail"]][[1L]][["body"]]
  expect_match(anna, paste0(
    "- Dario Ipotetico, dario.ipotetico@ubep.unipd.it: edc10, progetto 9302, ",
    "ruolo user, senza scadenza. Account nuovo."
  ), fixed = TRUE)
})


test_that("una riga passata a un altro referente va nel suo rapporto", {
  # eval
  dati <- scenario()
  dati[["eventi"]] <- rbind(
    evento("2026-10-20 05:00", canale,
           "owned_by = 'bruno.fittizio@ubep.unipd.it'", record = "41"),
    dati[["eventi"]]
  )
  doppie(dati)
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esegui(cartella, posta, channel_account = canale)

  # test
  mail <- posta[["inviate"]][["mail"]]
  a <- vapply(mail, `[[`, "", "to")
  expect_setequal(a, c(referente, "bruno.fittizio@ubep.unipd.it", it_prova))
  di_bruno <- mail[[match("bruno.fittizio@ubep.unipd.it", a)]][["body"]]
  expect_match(di_bruno, "carla.inventata@ubep.unipd.it", fixed = TRUE)
  expect_no_match(
    mail[[match(referente, a)]][["body"]], "carla.inventata", fixed = TRUE
  )
})


# alla data: il mese si chiude a mezzanotte di Roma
test_that("il rapporto di ottobre usa il proprietario della fine di ottobre", {
  # eval
  con_passaggio <- function(quando, account = canale) {
    dati <- scenario()
    dati[["eventi"]] <- rbind(
      evento(quando, canale, "owned_by = 'bruno.fittizio@ubep.unipd.it'",
             record = "41"),
      dati[["eventi"]]
    )
    doppie(dati)
    posta <- posta_finta()
    esegui(withr::local_tempdir(), posta, channel_account = account)
    vapply(posta[["inviate"]][["mail"]], `[[`, "", "to")
  }
  bruno <- "bruno.fittizio@ubep.unipd.it"

  # test
  expect_true(bruno %in% con_passaggio("2026-10-31 23:59"))
  expect_false(bruno %in% con_passaggio("2026-11-01 00:00"))
  # Without the configured account the row stays with its creator.
  expect_false(bruno %in% con_passaggio("2026-10-20 05:00", account = NULL))
})


# Whose row it is cannot be said: the report sends it to IT, and to no
# referent, the creator included.
test_that("una riga senza proprietario stabilito va a IT, non a un referente", {
  # eval
  # The channel wrote `owned_by` beside another field: where one value ends
  # cannot be told, `log_owner()` answers NA, and the row is still dated.
  dati <- scenario()
  dati[["eventi"]] <- rbind(
    evento("2026-10-20 05:00", canale,
           "owned_by = 'bruno.fittizio@ubep.unipd.it', dag_name = 'torino'",
           record = "41"),
    dati[["eventi"]]
  )
  doppie(dati)
  posta <- posta_finta()

  esito <- esegui(withr::local_tempdir(), posta, channel_account = canale)

  # test
  expect_true(is.na(log_owner(
    dati[["eventi"]], "41", referente, canale, before = "2026-11-01 00:00"
  )))
  mail <- posta[["inviate"]][["mail"]]
  a <- vapply(mail, `[[`, "", "to")
  expect_setequal(a, c(referente, it_prova))
  expect_no_match(
    mail[[match(referente, a)]][["body"]], "carla.inventata", fixed = TRUE
  )
  expect_match(
    mail[[match(it_prova, a)]][["body"]],
    paste0(
      "Richiesta 41: Carla Inventata, carla.inventata@ubep.unipd.it: ",
      "edc10, progetto 9301. Il registro degli eventi non stabilisce a chi ",
      "appartiene la riga."
    ),
    fixed = TRUE
  )
  # Row 43, with no creation, and now row 41.
  expect_equal(esito[["senza_creatore"]], 2L)
})


test_that("un'altra utenza che scrive owned_by non sposta la riga", {
  # eval
  # With the channel's account configured, a referent who imports `owned_by`
  # is ignored: the row stays with its creator, dated by the channel's seal.
  dati <- scenario()
  dati[["eventi"]] <- rbind(
    evento("2026-10-20 05:00", "bruno.fittizio@ubep.unipd.it",
           "owned_by = 'bruno.fittizio@ubep.unipd.it'", record = "41"),
    dati[["eventi"]]
  )
  doppie(dati)
  posta <- posta_finta()

  esegui(withr::local_tempdir(), posta, channel_account = canale)

  # test
  mail <- posta[["inviate"]][["mail"]]
  a <- vapply(mail, `[[`, "", "to")
  expect_setequal(a, c(referente, it_prova))
  expect_match(
    mail[[match(referente, a)]][["body"]], "carla.inventata", fixed = TRUE
  )
  expect_no_match(
    mail[[match(it_prova, a)]][["body"]], "Richiesta 41:", fixed = TRUE
  )
})


test_that("una scrittura dopo la fine del mese non cambia il proprietario", {
  # eval
  # The channel passed the row to Bruno in October; on 2 November a write of
  # `owned_by` with no author lands on it. On the whole log that write makes
  # the owner unknown; October's report, sent on the 3rd, must still read
  # October.
  bruno <- "bruno.fittizio@ubep.unipd.it"
  dati <- scenario()
  dati[["eventi"]] <- rbind(
    evento("2026-11-02 10:00", "",
           "owned_by = 'elena.supposta@ubep.unipd.it'", record = "41"),
    evento("2026-10-20 05:00", canale, paste0("owned_by = '", bruno, "'"),
           record = "41"),
    dati[["eventi"]]
  )
  doppie(dati)
  posta <- posta_finta()

  esegui(withr::local_tempdir(), posta, ora = "2026-11-03 06:30",
         channel_account = canale)

  # test
  expect_true(is.na(log_owner(dati[["eventi"]], "41", referente, canale)))
  mail <- posta[["inviate"]][["mail"]]
  a <- vapply(mail, `[[`, "", "to")
  expect_no_match(
    mail[[match(referente, a)]][["body"]], "carla.inventata", fixed = TRUE
  )
  # The row is still dated, and goes to the owner it had at the end of
  # October.
  expect_match(mail[[match(bruno, a)]][["body"]], "carla.inventata",
               fixed = TRUE)
})


test_that("il rapporto di dicembre usa il proprietario di fine dicembre", {
  # eval
  con_passaggio <- function(quando) {
    dati <- scenario()
    dati[["eventi"]] <- rbind(
      evento(quando, canale, "owned_by = 'bruno.fittizio@ubep.unipd.it'",
             record = "41"),
      dati[["eventi"]]
    )
    doppie(dati)
    posta <- posta_finta()
    esegui(withr::local_tempdir(), posta, ora = "2027-01-01 06:30",
           channel_account = canale)
    vapply(posta[["inviate"]][["mail"]], `[[`, "", "to")
  }
  bruno <- "bruno.fittizio@ubep.unipd.it"

  # test
  expect_true(bruno %in% con_passaggio("2026-12-31 23:59"))
  expect_false(bruno %in% con_passaggio("2027-01-01 00:00"))
})


test_that("con due account configurati il passaggio scritto dal vecchio vale", {
  # eval
  # The token's old account passed the row to Bruno before the token moved.
  vecchio <- "svc-canale-vecchio"
  bruno <- "bruno.fittizio@ubep.unipd.it"
  dati <- scenario()
  dati[["eventi"]] <- rbind(
    evento("2026-10-20 05:00", vecchio, paste0("owned_by = '", bruno, "'"),
           record = "41"),
    dati[["eventi"]]
  )
  doppie(dati)
  posta <- posta_finta()

  esegui(withr::local_tempdir(), posta, channel_account = c(canale, vecchio))

  # test
  mail <- posta[["inviate"]][["mail"]]
  a <- vapply(mail, `[[`, "", "to")
  expect_true(bruno %in% a)
  expect_match(
    mail[[match(bruno, a)]][["body"]], "carla.inventata", fixed = TRUE
  )
})


test_that("con l'account configurato una riga senza data non e' un log ambiguo", { # nolint: line_length_linter.
  # eval
  # The channel's seal on row 41 carries a time that does not read. With the
  # account configured no second account can blur the log, and that is the
  # only way an execution leaves the row undated.
  dati <- scenario()
  dati[["eventi"]][dati[["eventi"]][["record"]] == "41", "timestamp"] <-
    "3 agosto"
  doppie(dati)
  posta <- posta_finta()

  esegui(withr::local_tempdir(), posta, channel_account = canale)

  # test
  mail <- posta[["inviate"]][["mail"]]
  it <- mail[[match(it_prova, vapply(mail, `[[`, "", "to"))]][["body"]]
  expect_no_match(it, "piu' di un account", fixed = TRUE)
  expect_no_match(it, "more than one account", fixed = TRUE)
  expect_match(it, "con un orario che non si legge", fixed = TRUE)
  expect_match(it, "at a time that does not read", fixed = TRUE)
  expect_equal(
    report_rows(
      registro_di(richiesta(record_id = "41")), referente,
      list(NA_character_), novembre(), channel_known = TRUE
    )[["data_motivo"]],
    "orario_illeggibile"
  )
})


# --- rows executed and then stopped (0.25.0) ---------------------------------

# A row whose seal is the one of its own fields: executed, and touched by
# nobody since.
intatta <- function(...) {
  riga <- as.data.frame(richiesta(...), stringsAsFactors = FALSE)
  riga[["applied_seal"]] <- request_seal(riga)
  riga
}

bruno <- "bruno.fittizio@ubep.unipd.it"
elena <- "elena.supposta@ubep.unipd.it"
elena_nuova <- "elena.rinominata@ubep.unipd.it"

# The seal the channel writes on the version `log_eseguita()` logs: the
# creation's fields and the name the identity door wrote, every other intent
# field empty, as `log_executed_row()` rebuilds it; `...` changes some.
sigillo_log <- function(record, nome, ...) {
  campi <- setdiff(register_intent_fields(), "record_id")
  versione <- stats::setNames(as.list(rep("", length(campi))), campi)
  versione <- utils::modifyList(versione, list(
    server = "edc10", project_id = "9301", role_name = "user", username = nome
  ))
  versione <- utils::modifyList(versione, list(...))
  request_seal(as.data.frame(
    c(list(record_id = record), versione), stringsAsFactors = FALSE
  ))
}

# The log of a row the round executed in August for `nome`, newest first, with
# `sopra` on top: what happened after the execution. The seal is the one of
# the version logged, as the channel writes it.
log_eseguita <- function(record, nome, sigillo = sigillo_log(record, nome),
                         sopra = NULL, creatore = referente) {
  rbind(
    sopra,
    evento("2026-08-03 23:03", canale,
           paste0("applied_seal = '", sigillo, "'"), record = record),
    evento("2026-08-03 23:02", canale, paste0("username = '", nome, "'"),
           record = record),
    evento("2026-08-03 10:00", creatore,
           "server = 'edc10', project_id = '9301', role_name = 'user'",
           record = record, action = paste("Create record", record))
  )
}


test_that("a row executed and then stopped stays in the report", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42", outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    richiesta(record_id = "43", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb"),
    richiesta(record_id = "44", outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"),
    richiesta(record_id = "45", outcome = "data_error",
              outcome_detail = "DATO_COPPIA_CAMBIATA"),
    # Never executed: no access to look at, as before.
    richiesta(record_id = "46", outcome = "data_error",
              outcome_detail = "DATO_RUOLO_INESISTENTE", applied_seal = ""),
    # Revoked and stopped: not the referent's, IT gets it if anybody.
    richiesta(record_id = "47", request_status = "revoked",
              outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    # Stopped on a disabled account: IT's own section, as before.
    ferma(record_id = "48")
  )
  esecuzioni <- rep(list("2026-08-03 23:03"), nrow(registro))

  righe <- report_rows(
    registro, rep(referente, nrow(registro)), esecuzioni, novembre()
  )

  # test
  expect_equal(righe[["record_id"]], c("41", "42", "43", "44", "45"))
  expect_equal(
    righe[["outcome"]],
    c("applied", "data_error", "held", "transport_error", "data_error")
  )
})


test_that("the name executed comes from the register or from the log", {
  # eval
  registro <- registro_di(
    # Applied: the register, as always.
    richiesta(record_id = "41"),
    # Stopped with its seal where it was: the register is what was executed.
    intatta(record_id = "42", outcome = "data_error",
            outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    # Held on a changed role: the seal moved, the name is read from the log
    # and is the register's all the same.
    richiesta(record_id = "43", role_name = "data_entry", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb"),
    # The account changed on Entra: the identity door wrote the new name, the
    # one executed is the old one. The project was changed too, and the pair
    # executed is the one of the log.
    richiesta(record_id = "44", username = elena_nuova, first_name = "Elena",
              last_name = "Supposta", outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA",
              project_id = "9308"),
    # A log with no name written below the seal does not say.
    richiesta(record_id = "45", outcome = "data_error",
              outcome_detail = "DATO_COPPIA_CAMBIATA", project_id = "9309")
  )
  logs <- list(
    NULL,
    log_eseguita("42", carla, sigillo = registro[["applied_seal"]][[2L]]),
    log_eseguita("43", carla, sopra = evento(
      "2026-10-20 10:00", referente, "role_name = 'data_entry'",
      record = "43"
    )),
    log_eseguita("44", elena, sopra = evento(
      "2026-11-05 04:02", canale, paste0("username = '", elena_nuova, "'"),
      record = "44"
    )),
    evento("2026-08-03 23:03", canale, "applied_seal = 'aaaaaaaaaaaa'",
           record = "45")
  )

  eseguito <- report_executed_register(
    registro, logs, rep(referente, 5L), approvers = character(),
    channel_account = canale
  )

  # test
  expect_equal(
    eseguito[["username"]], c(carla, carla, carla, elena, "")
  )
  expect_equal(
    eseguito[["nome_eseguito"]], c("registro", "registro", "log", "log", "")
  )
  expect_equal(eseguito[["nome_motivo"]], c("", "", "", "", "log"))
  expect_equal(eseguito[["username_registro"]][[4L]], elena_nuova)
  # A name the log does not say leaves the row as the register holds it;
  # otherwise the project is the one the log says was executed.
  expect_equal(eseguito[["project_id"]], c(rep("9301", 4L), "9309"))
})


test_that("without the IT approvers the name executed is read all the same", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "44", username = elena_nuova,
              outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"),
    intatta(record_id = "42", outcome = "data_error",
            outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO")
  )
  logs <- list(
    log_eseguita("44", elena),
    log_eseguita("42", carla, sigillo = registro[["applied_seal"]][[2L]])
  )

  # A runner of the 0.24.0 passes no approvers. The version rebuilt from the
  # log and verified by the seal does not need them (0.26.0): the 0.25.0
  # left the name not known.
  eseguito <- report_executed_register(
    registro, logs, rep(referente, 2L), approvers = NULL,
    channel_account = canale
  )

  # test
  expect_equal(eseguito[["username"]], c(elena, carla))
  expect_equal(eseguito[["nome_eseguito"]], c("log", "registro"))
  expect_equal(eseguito[["nome_motivo"]], c("", ""))
})


test_that("the servers are asked the names executed, not the ones written", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "44", username = elena, outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"),
    # A name the log does not say is asked of nobody.
    richiesta(record_id = "45", username = "", outcome = "data_error",
              outcome_detail = "DATO_COPPIA_CAMBIATA"),
    # Revoked on a pair that moved: the revocation was not carried out.
    richiesta(record_id = "46", username = dario, server = "edc12",
              request_status = "revoked", outcome = "data_error",
              outcome_detail = "DATO_COPPIA_CAMBIATA"),
    # Never executed: nobody to ask about.
    richiesta(record_id = "47", username = "nessuno.prova@ubep.unipd.it",
              outcome = "data_error", applied_seal = "")
  )
  registro[["nome_eseguito"]] <- c("registro", "log", "", "log", "registro")

  # test
  expect_equal(
    report_server_asks(registro),
    list(edc10 = c(carla, elena), edc12 = dario)
  )
})


test_that("IT gets the stopped rows, the revocations not carried out too", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "42", outcome = "held"),
    richiesta(record_id = "43", request_status = "revoked",
              outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"),
    richiesta(record_id = "44", request_status = "revoked",
              outcome = "data_error", outcome_detail = "DATO_COPPIA_CAMBIATA"),
    # Revoked and stopped at the gate: not carried out either.
    richiesta(record_id = "45", request_status = "revoked",
              outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    # Never executed, and stopped on a disabled account: elsewhere or nowhere.
    richiesta(record_id = "46", outcome = "data_error", applied_seal = ""),
    ferma(record_id = "47")
  )

  ferme <- report_held_rows(registro, owners = c(
    referente, bruno, referente, bruno, referente, referente, referente
  ))

  # test
  expect_equal(ferme[["record_id"]], c("42", "43", "44", "45"))
  expect_equal(ferme[["creator"]], c(bruno, referente, bruno, referente))
})


test_that("the person is dated by the run of executions for that name", {
  # eval
  # Executed for Carla in August; the account was renamed on Entra and the
  # door wrote the new name, the row stopped; the name came back, the seal
  # with it, and the row is applied again without a new execution.
  rinominata <- log_eseguita("41", carla, sopra = evento(
    "2026-10-20 04:02", canale,
    "username = 'carla.rinominata@ubep.unipd.it'"
  ))
  ritorno <- rbind(
    evento("2026-11-03 04:02", canale, paste0("username = '", carla, "'")),
    rinominata
  )

  # test
  expect_equal(report_person_since(ritorno, "41", canale), "2026-08-03 23:03")
  # Stopped on the new name: the name executed dates it, the new one has no
  # execution at all.
  expect_equal(
    report_person_since(rinominata, "41", canale, username = carla),
    "2026-08-03 23:03"
  )
  expect_equal(report_person_since(rinominata, "41", canale), character())
})


test_that("the guard of the fill dates the person across a closure on a person gone from Entra (T14)", { # nolint: line_length_linter.
  # eval
  # Executed for Carla in August, revoked while Carla was gone from Entra and
  # closed by the channel under the empty name, set back to active and
  # executed again for the same name in September (item 14 of the limits,
  # 0.29.0).
  chiusa <- log_eseguita("41", carla, sopra = rbind(
    evento("2026-08-14 05:00", canale,
           "applied_seal = 'bbbbbbbbbbbb', seal_state = 'intact'"),
    evento("2026-08-14 05:00", canale, "username = '', identity = 'absent'"),
    evento("2026-08-13 10:00", referente, "request_status = 'revoked'")
  ))
  ancora <- rbind(
    evento("2026-09-10 05:00", canale,
           "applied_seal = 'cccccccccccc', seal_state = 'intact'"),
    evento("2026-09-10 05:00", canale,
           paste0("username = '", carla, "', identity = 'existing'")),
    evento("2026-09-09 10:00", referente, "request_status = 'active'"),
    chiusa
  )

  # test
  # The report keeps the default: the closure ends the run.
  expect_equal(report_person_since(ancora, "41", canale), "2026-09-10 05:00")
  expect_equal(
    report_person_since(chiusa, "41", canale, username = carla), character()
  )
  # The guard goes across it, to the first execution of the name.
  expect_equal(
    report_person_since(ancora, "41", canale, across_closures = TRUE),
    "2026-08-03 23:03"
  )
  expect_equal(
    report_person_since(chiusa, "41", canale, username = carla,
                        across_closures = TRUE),
    "2026-08-03 23:03"
  )
  expect_error(report_person_since(ancora, "41", canale, across_closures = NA))
})


test_that("an expired row nobody revoked is counted and not judged", {
  # eval
  # Carla never entered edc10, and both rows expired in October: the one the
  # round leaves applied from the 0.25.0, and the one the 0.24.0 stops on its
  # date.
  registro <- registro_di(
    richiesta(record_id = "41", expiration = "2026-10-15"),
    richiesta(record_id = "42", project_id = "9302",
              expiration = "2026-10-15", outcome = "data_error",
              outcome_detail = "DATO_SCADENZA_NON_VALIDA")
  )
  righe <- report_rows(
    registro, rep(referente, 2L), rep(list("2026-08-03 23:03"), 2L),
    novembre()
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto()),
    held = report_held_rows(registro, owners = rep(referente, 2L))
  )

  # test
  expect_equal(righe[["record_id"]], c("41", "42"))
  expect_true(referente %in% names(rapporto[["referenti"]]))
  expect_length(voci_b(rapporto), 0L)
  expect_equal(
    report_message(rapporto[["referenti"]][[referente]], novembre())[["forma"]],
    "in_ordine"
  )
})


test_that("a stopped row says its outcome where the referent sees it", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "42", outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    richiesta(record_id = "43", username = dario, first_name = "Dario",
              last_name = "Ipotetico", project_id = "9302", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb",
              expiration = "2026-11-20")
  )
  righe <- report_rows(
    registro, rep(referente, 2L),
    list("2026-08-03 23:03", "2026-10-08 23:03"), novembre()
  )
  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto(entrata_su(dario)))
  )

  testo <- parti(report_message(
    rapporto[["referenti"]][[referente]], novembre()
  ))

  # test
  # Carla never entered: the item says the request is stopped.
  expect_true(
    "     Richiesta ferma: progetto 9301, esito data_error." %in% testo[["it"]]
  )
  expect_true(
    "     Request stopped: project 9301, outcome data_error." %in% testo[["en"]]
  )
  # Dario's row expires this month and was activated in October.
  expect_true(any(grepl(
    "scade il 2026-11-20. Richiesta ferma, esito held.", testo[["it"]],
    fixed = TRUE
  )))
  expect_true(any(grepl(
    "expires on 2026-11-20. Request stopped, outcome held.", testo[["en"]],
    fixed = TRUE
  )))
  attivata <- testo[["it"]][startsWith(testo[["it"]], "- Dario")]
  expect_length(attivata, 1L)
  expect_match(attivata, "Richiesta ferma, esito held.$")
})


test_that("the mail to IT lists the stopped rows, with the access column", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "41"),
    richiesta(record_id = "44", username = elena, first_name = "Elena",
              last_name = "Supposta", outcome = "transport_error",
              outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"),
    richiesta(record_id = "45", username = dario, first_name = "Dario",
              last_name = "Ipotetico", request_status = "revoked",
              outcome = "data_error", outcome_detail = "DATO_COPPIA_CAMBIATA"),
    richiesta(record_id = "46", username = "", first_name = "Fabio",
              last_name = "Presunto", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb")
  )
  registro[["nome_eseguito"]] <- c("registro", "log", "log", "")
  registro[["nome_motivo"]] <- c("", "", "", "log")
  registro[["username_registro"]] <- c(
    carla, elena_nuova, dario, "fabio.presunto@ubep.unipd.it"
  )
  righe <- report_rows(
    registro, rep(referente, 4L), rep(list("2026-08-03 23:03"), 4L),
    novembre()
  )

  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto(
      entrata_su(carla), entrata_su(dario)
    )),
    held = report_held_rows(registro, owners = rep(referente, 4L))
  )
  testo <- parti(report_it_message(rapporto[["it"]], novembre()))

  # test
  expect_equal(rapporto[["it"]][["ferme"]][["entrata"]], c("no", "si", ""))
  # Fabio's name executed is not known: nobody judges an account for him.
  non_giudicati <- vapply(
    rapporto[["it"]][["non_giudicabili"]], `[[`, "", "nome"
  )
  expect_false("Fabio Presunto" %in% non_giudicati)
  expect_true(any(grepl(
    "Richieste ferme con un accesso eseguito (3)", testo[["it"]],
    fixed = TRUE
  )))
  expect_true(any(grepl(
    "Stopped requests with an access executed (3)", testo[["en"]],
    fixed = TRUE
  )))
  expect_true(paste0(
    "   - Richiesta 44: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc10, progetto 9301. Esito transport_error, ",
    "TRASPORTO_IDENTITA_CAMBIATA. La persona non e' mai entrata su edc10. ",
    "Referente: anna.esempio@ubep.unipd.it."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Richiesta 45: Dario Ipotetico, dario.ipotetico@ubep.unipd.it: ",
    "edc10, progetto 9301. Esito data_error, DATO_COPPIA_CAMBIATA. ",
    "Revocata, revoca non eseguita. La persona e' gia' entrata su edc10. ",
    "Referente: anna.esempio@ubep.unipd.it."
  ) %in% testo[["it"]])
  # The name the log does not say: no access column, and the reason.
  expect_true(paste0(
    "   - Richiesta 46: Fabio Presunto, nome eseguito non noto: ",
    "edc10, progetto 9301. Esito held, SIGILLO_DIVERSO. Il registro degli ",
    "eventi non dice con quale nome e' stata eseguita. ",
    "Referente: anna.esempio@ubep.unipd.it."
  ) %in% testo[["it"]])
  expect_true(paste0(
    "   - Request 46: Fabio Presunto, name executed not known: ",
    "edc10, project 9301. Outcome held, SIGILLO_DIVERSO. The event log ",
    "does not say which name it was executed with. ",
    "Referent: anna.esempio@ubep.unipd.it."
  ) %in% testo[["en"]])
})


test_that("a whole run reads the stopped rows and asks the name executed", {
  # eval
  # Row 44 is Bruno's: executed in August for Elena, whose account was then
  # renamed on Entra. The door wrote the new name, and the row stopped.
  dati <- scenario()
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(richiesta(
      record_id = "44", username = elena_nuova, first_name = "Elena",
      last_name = "Supposta", requested_by = bruno,
      outcome = "transport_error",
      outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"
    ))
  )
  dati[["creazioni"]] <- rbind(
    evento("2026-08-03 10:00", bruno, "", record = "44",
           action = "Create record 44"),
    dati[["creazioni"]]
  )
  dati[["eventi"]] <- rbind(
    dati[["eventi"]],
    log_eseguita("44", elena, creatore = bruno,
                 sopra = evento(
                   "2026-11-01 00:02", canale,
                   paste0("username = '", elena_nuova, "'"), record = "44"
                 ))
  )
  dati[["conti"]][["edc10.example.org"]] <- c(
    dati[["conti"]][["edc10.example.org"]],
    list(entrata_su(elena))
  )
  chiamate <- doppie(dati)
  posta <- posta_finta()

  esito <- esegui(
    withr::local_tempdir(), posta, channel_account = canale,
    approvers = character()
  )

  # test
  expect_true("44" %in% chiamate[["righe"]])
  asked <- chiamate[["server"]][["edc10.example.org"]]
  expect_true(elena %in% asked)
  expect_false(elena_nuova %in% asked)
  # Bruno is due a report now: his only row is stopped.
  expect_true(bruno %in% esito[["dovuti"]])
  mail <- posta[["inviate"]][["mail"]]
  it <- mail[[match(it_prova, vapply(mail, `[[`, "", "to"))]][["body"]]
  expect_match(it, "Richieste ferme con un accesso eseguito (1)", fixed = TRUE)
  expect_match(
    it, paste0(
      "Richiesta 44: Elena Supposta, elena.supposta@ubep.unipd.it: edc10, ",
      "progetto 9301. Esito transport_error, TRASPORTO_IDENTITA_CAMBIATA. ",
      "La persona e' gia' entrata su edc10. Referente: ", bruno, "."
    ), fixed = TRUE
  )
  # No new column in the record but the six of the suppressions (0.26.0).
  expect_equal(names(report_record(esito, posta = TRUE)), c(
    "at", "mese", "giorno_di_invio", "registro_letto", "directory_letta",
    "istanze_non_lette", "posta", "posta_dirottata", "referenti", "mandati",
    "gia_mandati", "falliti", "in_ordine", "da_guardare", "voci_attivati",
    "voci_senza_primo_accesso", "voci_senza_accessi", "senza_creatore",
    "mese_completo", "in_ritardo", "soppressioni_lette",
    "soppressa_casella_it", "soppressi_referenti", "soppressi_recapiti",
    "soppressi_recapiti_nuovi", "bloccati_nuovi", "errori"
  ))
})


test_that("a run without the approvers asks the name executed all the same", {
  # eval
  dati <- scenario()
  dati[["registro"]] <- rbind(
    dati[["registro"]],
    registro_di(richiesta(
      record_id = "44", username = elena_nuova, first_name = "Elena",
      last_name = "Supposta", outcome = "transport_error",
      outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"
    ))
  )
  dati[["creazioni"]] <- rbind(
    evento("2026-08-03 10:00", referente, "", record = "44",
           action = "Create record 44"),
    dati[["creazioni"]]
  )
  dati[["eventi"]] <- rbind(
    dati[["eventi"]], log_eseguita("44", elena)
  )
  chiamate <- doppie(dati)
  posta <- posta_finta()

  # The runner of the 0.24.0: no `approvers`.
  esegui(withr::local_tempdir(), posta, channel_account = canale)

  # test
  # The 0.25.0 asked nobody, the name read without the approvers being
  # possibly the one before a change IT approved; the verified version does
  # not need them.
  asked <- chiamate[["server"]][["edc10.example.org"]]
  expect_true(elena %in% asked)
  expect_false(elena_nuova %in% asked)
})


# --- corrections after the review (0.25.0) -----------------------------------

test_that("a row in two sections of the mail to IT counts once", {
  # eval
  # Stopped, and with no owner established: in "Richieste senza un referente"
  # and in "Richieste ferme" both.
  registro <- registro_di(
    richiesta(record_id = "42", outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    richiesta(record_id = "43", username = dario, first_name = "Dario",
              last_name = "Ipotetico", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb")
  )
  righe <- report_rows(
    registro, c("", referente), rep(list("2026-08-03 23:03"), 2L),
    novembre()
  )
  rapporto <- report_assemble(
    righe, rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto(entrata_su(carla), entrata_su(dario))),
    held = report_held_rows(registro, owners = c("", referente))
  )

  messaggio <- report_it_message(rapporto[["it"]], novembre())
  testo <- parti(messaggio)

  # test
  expect_equal(nrow(rapporto[["it"]][["senza_referente"]]), 1L)
  expect_equal(nrow(rapporto[["it"]][["ferme"]]), 2L)
  expect_equal(messaggio[["n"]], 2L)
  expect_equal(testo[["it"]][[1L]], "DA GUARDARE: 2")
  expect_match(messaggio[["subject"]], "^\\[REDCap\\] Da guardare [(]2[)]: ")
  # The sections still list what they list.
  expect_true(any(grepl(
    "Richieste ferme con un accesso eseguito (2)", testo[["it"]],
    fixed = TRUE
  )))
})



test_that("the referent reads a name executed not known as such", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "46", username = "", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb")
  )
  registro[["nome_eseguito"]] <- ""
  registro[["nome_motivo"]] <- "log"
  righe <- report_rows(
    registro, referente, list("2026-10-08 23:03"), novembre()
  )
  rapporto <- report_assemble(righe, rubrica_mensile(), novembre())

  testo <- parti(report_message(
    rapporto[["referenti"]][[referente]], novembre()
  ))

  # test
  expect_false(any(grepl("Carla Inventata, : ", unlist(testo), fixed = TRUE)))
  expect_true(any(startsWith(
    testo[["it"]], "- Carla Inventata, nome eseguito non noto: edc10, "
  )))
  expect_true(any(startsWith(
    testo[["en"]], "- Carla Inventata, name executed not known: edc10, "
  )))
})



test_that("a revocation of an executed row not carried out goes to IT", {
  # eval
  registro <- registro_di(
    # Stopped at the gate: the owner lost User Rights and revoked.
    richiesta(record_id = "45", request_status = "revoked",
              outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO"),
    # Waiting for the owner, revoked by somebody else.
    richiesta(record_id = "46", request_status = "revoked", outcome = "held",
              outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb"),
    # Carried out: the access is gone.
    richiesta(record_id = "47", request_status = "revoked"),
    # Never executed: no access to take away.
    richiesta(record_id = "48", request_status = "revoked",
              outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO",
              applied_seal = ""),
    # A disabled account stays in its own section, and nowhere twice.
    ferma(record_id = "49"),
    ferma(record_id = "50", request_status = "revoked")
  )

  ferme <- report_held_rows(registro, owners = rep(referente, 6L))

  # test
  expect_equal(ferme[["record_id"]], c("45", "46"))
  expect_equal(report_stopped_rows(registro)[["record_id"]], "49")
})


test_that("a revocation stopped at the gate is listed with the pair executed", {
  # eval
  registro <- registro_di(
    richiesta(record_id = "45", username = elena, first_name = "Elena",
              last_name = "Supposta", request_status = "revoked",
              outcome = "data_error",
              outcome_detail = "DATO_AMBITO_NON_AUTORIZZATO")
  )
  logs <- list(log_eseguita("45", elena, sopra = evento(
    "2026-11-05 10:00", referente, "request_status = 'revoked'",
    record = "45"
  )))
  eseguito <- report_executed_register(
    registro, logs, referente, approvers = character(),
    channel_account = canale
  )
  rapporto <- report_assemble(
    report_rows(eseguito, referente, list("2026-08-03 23:03"), novembre()),
    rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto(entrata_su(elena))),
    held = report_held_rows(eseguito, owners = referente)
  )

  testo <- parti(report_it_message(rapporto[["it"]], novembre()))

  # test
  expect_equal(eseguito[["nome_eseguito"]], "log")
  expect_equal(report_server_asks(eseguito), list(edc10 = elena))
  expect_true(paste0(
    "   - Richiesta 45: Elena Supposta, elena.supposta@ubep.unipd.it: ",
    "edc10, progetto 9301. Esito data_error, DATO_AMBITO_NON_AUTORIZZATO. ",
    "Revocata, revoca non eseguita. La persona e' gia' entrata su edc10. ",
    "Referente: anna.esempio@ubep.unipd.it."
  ) %in% testo[["it"]])
})



test_that("the report and the round read a written value with one reader", {
  # eval
  eventi <- rbind(
    evento("2026-08-03 23:02", canale,
           "username = 'luca.d'amico@ubep.unipd.it', identity = 'created'"),
    evento("2026-08-03 23:01", canale, "identity = 'created'"),
    evento("2026-08-03 23:00", canale, "username = 'ultimo@ubep.unipd.it'")
  )

  # test
  expect_equal(
    log_written_value(eventi, "username"),
    c("luca.d'amico@ubep.unipd.it", NA, "ultimo@ubep.unipd.it")
  )
  expect_false(exists("report_written_value", mode = "function"))
})


test_that("a revocation carried out and then touched is not stopped", {
  # eval
  # Revoked by the owner and carried out on 10 September; on 5 November a
  # referent who is not the owner writes the expiration, and the round holds
  # the row because its seal moved. The access is gone.
  eseguita <- intatta(
    record_id = "45", username = elena, first_name = "Elena",
    last_name = "Supposta", request_status = "revoked"
  )
  registro <- eseguita
  registro[["expiration"]] <- "2026-12-31"
  registro[["outcome"]] <- "held"
  registro[["outcome_detail"]] <- "SIGILLO_DIVERSO:bbbbbbbbbbbb"
  # The seal of the revoked version the log holds.
  sigillo <- sigillo_log("45", elena, request_status = "revoked")
  chiusa <- log_eseguita("45", elena, sopra = rbind(
    evento("2026-11-05 10:00", bruno, "expiration = '2026-12-31'",
           record = "45"),
    evento("2026-09-10 23:03", canale,
           paste0("applied_seal = '", sigillo, "'"), record = "45"),
    evento("2026-09-09 10:00", referente, "request_status = 'revoked'",
           record = "45")
  ))
  # The same revocation, never carried out: the log says nothing of it.
  aperta <- log_eseguita("45", elena, sopra = evento(
    "2026-11-05 10:00", referente, "request_status = 'revoked'",
    record = "45"
  ))

  eseguito <- report_executed_register(
    registro, list(chiusa), referente, approvers = character(),
    channel_account = canale
  )
  ancora <- report_executed_register(
    registro, list(aperta), referente, approvers = character(),
    channel_account = canale
  )

  # test
  expect_equal(nrow(report_held_rows(eseguito, owners = referente)), 0L)
  expect_length(report_server_asks(eseguito), 0L)
  expect_equal(
    report_held_rows(ancora, owners = referente)[["record_id"]], "45"
  )
})


# --- the version executed, verified by the seal (0.26.0) ---------------------

test_that("the server is asked the name executed, written by another and never approved (R4)", { # nolint: line_length_linter.
  # eval
  # Executed in August for Carla Vecchia; on 30 September Bruno, who is not
  # the owner, wrote Carla Inventata's name, with no approval (before
  # 2026-10-14), and the round executed it on 1 October. Today Anna changes
  # the role, the seal moves, and the row stops.
  vecchio <- "carla.vecchia@ubep.unipd.it"
  registro <- registro_di(richiesta(
    record_id = "48", username = carla, role_name = "data_entry",
    outcome = "data_error", outcome_detail = "DATO_COPPIA_CAMBIATA"
  ))
  log <- rbind(
    evento("2026-11-05 10:00", referente, "role_name = 'data_entry'",
           record = "48"),
    evento("2026-10-01 05:00", canale,
           paste0("applied_seal = '", sigillo_log("48", carla), "'"),
           record = "48"),
    evento("2026-09-30 10:00", bruno, paste0("username = '", carla, "'"),
           record = "48"),
    log_eseguita("48", vecchio)
  )

  eseguito <- report_executed_register(
    registro, list(log), referente, approvers = character(),
    channel_account = canale
  )

  # test
  # The 0.25.0 passed Bruno's write over as not covered, and asked the
  # server about the name of August.
  expect_equal(eseguito[["username"]], carla)
  expect_equal(eseguito[["nome_eseguito"]], "log")
  expect_equal(report_server_asks(eseguito), list(edc10 = carla))
})


test_that("a revocation written while the round ran stays stopped (G1)", {
  # eval
  # The owner revoked while the round that executed the row ran: after the
  # identity door, before the seal. The access executed is still there.
  registro <- registro_di(richiesta(
    record_id = "45", username = elena, first_name = "Elena",
    last_name = "Supposta", request_status = "revoked",
    expiration = "2026-12-31",
    outcome = "held", outcome_detail = "SIGILLO_DIVERSO:bbbbbbbbbbbb"
  ))
  log <- rbind(
    evento("2026-11-05 10:00", bruno, "expiration = '2026-12-31'",
           record = "45"),
    evento("2026-08-03 23:03", canale,
           paste0("applied_seal = '", sigillo_log("45", elena), "'"),
           record = "45"),
    evento("2026-08-03 23:02", referente, "request_status = 'revoked'",
           record = "45"),
    evento("2026-08-03 23:02", canale, paste0("username = '", elena, "'"),
           record = "45"),
    evento("2026-08-03 10:00", referente,
           "server = 'edc10', project_id = '9301', role_name = 'user'",
           record = "45", action = "Create record 45")
  )

  eseguito <- report_executed_register(
    registro, list(log), referente, approvers = character(),
    channel_account = canale
  )

  # test
  # Read below the seal, as the 0.25.0 read it, the revocation passed for
  # executed, and the row left the stopped ones with the access still on
  # the instance.
  expect_false(eseguito[["revoca_eseguita"]])
  expect_equal(
    report_held_rows(eseguito, owners = referente)[["record_id"]], "45"
  )
  expect_equal(report_server_asks(eseguito), list(edc10 = elena))
})


test_that("a version the log does not verify asks no server about any name", {
  # eval
  registro <- registro_di(richiesta(
    record_id = "44", username = elena_nuova, outcome = "transport_error",
    outcome_detail = "TRASPORTO_IDENTITA_CAMBIATA"
  ))
  # A seal no state of the log gives.
  log <- log_eseguita("44", elena, sigillo = "dddddddddddd")

  eseguito <- report_executed_register(
    registro, list(log), referente, approvers = character(),
    channel_account = canale
  )

  # test
  # Decided on 2026-11-12: the report does not fall back on the reading of
  # the 0.25.0, which the round keeps for the rule of the pair.
  expect_equal(eseguito[["username"]], "")
  expect_equal(eseguito[["nome_eseguito"]], "")
  expect_equal(eseguito[["nome_motivo"]], "log")
  expect_length(report_server_asks(eseguito), 0L)
})


# --- the suppressions of the mail service ------------------------------------

# What a reading of the suppression lists answers, from entries written as
# list, address and moment in UTC. Addresses on example.org.
soppressioni_finte <- function(...) {
  voci <- list(...)
  list(
    ok = TRUE, errors = character(),
    voci = do.call(rbind, c(
      list(suppression_entries()),
      lapply(voci, function(v) {
        suppression_entries(
          list(list(
            email = v[[2L]],
            created = as.numeric(as.POSIXct(v[[3L]], tz = "UTC")),
            reason = "550 5.1.1 finta"
          )),
          v[[1L]]
        )
      })
    ))
  )
}

# The run of 1 November with Carla's contact in Bounces since the evening
# before and IT's address in Global Unsubscribes for months. Carla's account
# was created by the channel, so the welcome went to her contact.
con_soppressioni <- function() {
  dati <- scenario()
  dati[["registro"]][["identity"]][[1L]] <- "created"
  dati[["registro"]][["contact_email"]][2:3] <- "dario.ipotetico@example.org"
  dati
}

carla_fuori <- "carla.inventata@example.org"

lettura_di_ieri <- function() {
  soppressioni_finte(
    c("bounces", carla_fuori, "2026-10-31 20:00"),
    c("unsubscribes", it_prova, "2026-05-01 10:00")
  )
}


test_that("the record says which recipients the mail service suppresses", {
  # eval
  doppie(con_soppressioni())

  esito <- esegui(
    withr::local_tempdir(), posta_finta(),
    suppressions = function() lettura_di_ieri()
  )
  record <- report_record(esito, posta = TRUE)

  # test
  expect_true(record[["soppressioni_lette"]])
  expect_true(record[["soppressa_casella_it"]])
  expect_equal(record[["soppressi_referenti"]], 0L)
  expect_equal(record[["soppressi_recapiti"]], 1L)
  expect_equal(record[["soppressi_recapiti_nuovi"]], 1L)
  expect_equal(record[["bloccati_nuovi"]], 0L)
  expect_equal(record[["errori"]], character())
  # The detail, with the addresses, is for the journal and not the record.
  expect_setequal(
    esito[["soppressioni"]][["indirizzo"]], c(carla_fuori, it_prova)
  )
  expect_false(grepl("@", run_record_json(record), fixed = TRUE))
})


test_that("an old entry is a state for the record and not news", {
  # eval
  doppie(con_soppressioni())

  esito <- esegui(
    withr::local_tempdir(),
    suppressions = function() {
      soppressioni_finte(c("bounces", carla_fuori, "2026-10-22 08:00"))
    }
  )
  record <- report_record(esito, posta = FALSE)

  # test
  expect_equal(record[["soppressi_recapiti"]], 1L)
  expect_equal(record[["soppressi_recapiti_nuovi"]], 0L)
  expect_false(record[["soppressa_casella_it"]])
})


test_that("a referent on a list is counted, a creator of nothing active not", {
  # eval
  dati <- con_soppressioni()
  dati[["registro"]][["owned_by"]] <- c(
    "bruno.fittizio@ubep.unipd.it", "", ""
  )
  doppie(dati)

  esito <- esegui(
    withr::local_tempdir(),
    suppressions = function() {
      soppressioni_finte(
        c("spam_reports", "Anna.Esempio@ubep.unipd.it ", "2026-09-01 08:00"),
        c("bounces", "bruno.fittizio@ubep.unipd.it", "2026-09-01 08:00"),
        c("bounces", "gina.immaginaria@ubep.unipd.it", "2026-09-01 08:00")
      )
    }
  )

  # test
  expect_equal(
    report_record(esito, posta = FALSE)[["soppressi_referenti"]], 2L
  )
})


test_that("a reading refused leaves the columns null and the rest as today", {
  # eval
  doppie()
  rifiutata <- function() {
    list(
      ok = FALSE, errors = "TRASPORTO_SOPPRESSIONI_NON_LEGGIBILI",
      voci = suppression_entries()
    )
  }
  nuove <- c(
    "soppressioni_lette", "soppressa_casella_it", "soppressi_referenti",
    "soppressi_recapiti", "soppressi_recapiti_nuovi", "bloccati_nuovi"
  )

  senza <- report_record(
    esegui(withr::local_tempdir(), posta_finta()), posta = TRUE
  )
  record <- report_record(
    esegui(withr::local_tempdir(), posta_finta(), suppressions = rifiutata),
    posta = TRUE
  )
  rotta <- report_record(
    suppressMessages(esegui(
      withr::local_tempdir(), posta_finta(),
      suppressions = function() stop("chiusura rotta")
    )),
    posta = TRUE
  )

  # test
  for (r in list(record, rotta)) {
    expect_false(r[["soppressioni_lette"]])
    for (colonna in nuove[-1L]) {
      expect_null(r[[colonna]])
      expect_true(colonna %in% names(r))
    }
    expect_equal(r[["errori"]], "TRASPORTO_SOPPRESSIONI_NON_LEGGIBILI")
    # The report goes on as without the reading.
    same <- setdiff(names(senza), c("errori", nuove))
    expect_equal(r[same], senza[same])
  }
  expect_match(
    run_record_json(record), '"soppressi_recapiti":null', fixed = TRUE
  )
})


test_that("a runner that passes no reading says the lists were not read", {
  # eval
  doppie()

  record <- report_record(esegui(withr::local_tempdir()), posta = FALSE)

  # test
  expect_false(record[["soppressioni_lette"]])
  expect_null(record[["soppressi_recapiti"]])
  expect_equal(record[["errori"]], character())
})


test_that("with the register not read only IT's address is judged", {
  # eval
  doppie(letto = FALSE)

  record <- report_record(
    esegui(
      withr::local_tempdir(), suppressions = function() lettura_di_ieri()
    ),
    posta = FALSE
  )

  # test
  expect_false(record[["soppressioni_lette"]])
  expect_true(record[["soppressa_casella_it"]])
  expect_null(record[["soppressi_referenti"]])
  expect_null(record[["soppressi_recapiti"]])
  expect_null(record[["bloccati_nuovi"]])
})


test_that("the mail to IT lists the recipients suppressed", {
  # eval
  doppie(con_soppressioni())
  posta <- posta_finta()
  esegui(
    withr::local_tempdir(), posta, suppressions = function() lettura_di_ieri()
  )
  doppie(con_soppressioni())
  senza <- posta_finta()
  esegui(withr::local_tempdir(), senza)

  a_chi <- function(p, chi) {
    mail <- p[["inviate"]][["mail"]]
    mail[[match(chi, vapply(mail, `[[`, "", "to"))]]
  }

  # test
  testo <- parti(a_chi(posta, it_prova))
  expect_true(any(grepl(
    "Recapiti in soppressione presso il servizio di posta (1)", testo[["it"]],
    fixed = TRUE
  )))
  expect_true(any(grepl(
    paste0(
      "Richiesta 41: Carla Inventata: edc10, progetto 9301. ", carla_fuori,
      " in Bounces dal 31 ottobre 2026."
    ),
    testo[["it"]], fixed = TRUE
  )))
  expect_true(any(grepl(
    "Recipients suppressed by the mail service (1)", testo[["en"]],
    fixed = TRUE
  )))
  expect_true(any(grepl(
    paste0(carla_fuori, " on Bounces since 31 October 2026."),
    testo[["en"]], fixed = TRUE
  )))
  expect_match(
    a_chi(posta, it_prova)[["subject"]],
    "^\\[REDCap\\] Da guardare [(]2[)]"
  )
  expect_match(
    a_chi(senza, it_prova)[["subject"]],
    "^\\[REDCap\\] Da guardare [(]1[)]"
  )
  expect_false(grepl(
    "soppressione", a_chi(senza, it_prova)[["body"]], fixed = TRUE
  ))
  # The referents' reports do not change.
  expect_identical(a_chi(posta, referente), a_chi(senza, referente))
})


test_that("a suppressed recipient alone makes the mail to IT due on day 1", {
  # eval
  dati <- con_soppressioni()
  # Every row has its referent: nothing else for IT.
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-10-01 10:00", referente, "", record = "43",
           action = "Create record 43")
  )
  doppie(dati)
  senza <- posta_finta()
  esegui(withr::local_tempdir(), senza)
  doppie(dati)
  posta <- posta_finta()
  esito <- esegui(
    withr::local_tempdir(), posta, suppressions = function() lettura_di_ieri()
  )

  # test
  destinatari <- function(p) vapply(p[["inviate"]][["mail"]], `[[`, "", "to")
  expect_false(it_prova %in% destinatari(senza))
  expect_true(it_prova %in% destinatari(posta))
  expect_true(report_it_key() %in% esito[["dovuti"]])
})


test_that("a suppression in mid month sends no mail to IT, due unchanged", {
  # eval
  # Found by the review of 2026-11-12 (R1). The sections are written with
  # the reading of the report's sending day; between two reports the signal
  # is the rule on the new entries.
  dati <- con_soppressioni()
  dati[["creazioni"]] <- rbind(
    dati[["creazioni"]],
    evento("2026-10-01 10:00", referente, "", record = "43",
           action = "Create record 43")
  )
  cartella <- withr::local_tempdir()

  # The 1st: no suppression, IT is not due and the month is complete.
  doppie(dati)
  primo <- esegui(
    cartella, posta_finta(),
    suppressions = function() soppressioni_finte()
  )
  # The 15th: Carla's contact bounced on the evening of the 14th.
  doppie(dati)
  quindici <- posta_finta()
  esito <- esegui(
    cartella, quindici, ora = "2026-11-15 06:30",
    suppressions = function() {
      soppressioni_finte(c("bounces", carla_fuori, "2026-11-14 20:00"))
    }
  )
  record <- report_record(esito, posta = TRUE)

  # test
  expect_false(report_it_key() %in% primo[["dovuti"]])
  expect_true(report_record(primo, posta = TRUE)[["mese_completo"]])
  expect_false(
    it_prova %in% vapply(quindici[["inviate"]][["mail"]], `[[`, "", "to")
  )
  expect_false(report_it_key() %in% esito[["dovuti"]])
  expect_false(
    report_it_key() %in% report_due_read(cartella, "2026-10")[["dovuti"]]
  )
  expect_false(record[["giorno_di_invio"]])
  expect_true(record[["mese_completo"]])
  # The rule on the new entries is what speaks between two reports.
  expect_equal(record[["soppressi_recapiti_nuovi"]], 1L)
})


test_that("the mail to IT names a referent the mail service suppresses", {
  # eval
  it <- list(
    referenti_soppressi = data.frame(
      indirizzo = "anna.esempio@ubep.unipd.it", lista = "spam_reports",
      creata = as.POSIXct("2026-09-01 08:00", tz = "UTC"),
      stringsAsFactors = FALSE
    )
  )

  # test
  testo <- parti(report_it_message(it, novembre()))
  expect_true(any(grepl(
    "1. Referenti in soppressione presso il servizio di posta (1)",
    testo[["it"]], fixed = TRUE
  )))
  expect_true(any(grepl(
    "anna.esempio@ubep.unipd.it in Spam Reports dal 1 settembre 2026.",
    testo[["it"]], fixed = TRUE
  )))
  expect_true(any(grepl(
    "anna.esempio@ubep.unipd.it on Spam Reports since 1 September 2026.",
    testo[["en"]], fixed = TRUE
  )))
})


test_that("una riga ferma sul nome riassegnato e' fra le ferme senza il nome eseguito", { # nolint: line_length_linter.
  # eval
  # Item 11 of the 0.27.0: the seal did not move, so the register holds the
  # name carried out, and that name belongs now to another account. Its
  # first sign-in and its account are somebody else's.
  registro <- registro_di(
    intatta(record_id = "45", username = elena, first_name = "Elena",
            last_name = "Supposta", outcome = "transport_error",
            outcome_detail = "TRASPORTO_NOME_RIASSEGNATO")
  )
  logs <- list(
    log_eseguita("45", elena, sigillo = registro[["applied_seal"]][[1L]])
  )
  eseguito <- report_executed_register(
    registro, logs, referente, approvers = character(),
    channel_account = canale
  )
  rapporto <- report_assemble(
    report_rows(eseguito, referente, list("2026-08-03 23:03"), novembre()),
    rubrica_mensile(), novembre(),
    servers = list(edc10 = server_letto(entrata_su(elena))),
    held = report_held_rows(eseguito, owners = referente)
  )
  testo <- parti(report_it_message(rapporto[["it"]], novembre()))

  # test
  expect_equal(eseguito[["username"]], "")
  expect_equal(eseguito[["nome_eseguito"]], "")
  expect_equal(eseguito[["nome_motivo"]], "account")
  expect_equal(eseguito[["username_registro"]], elena)
  expect_length(unlist(report_server_asks(eseguito)), 0L)
  expect_true(any(grepl(
    "Richieste ferme con un accesso eseguito (1)", testo[["it"]],
    fixed = TRUE
  )))
  riga <- grep("Richiesta 45:", testo[["it"]], value = TRUE, fixed = TRUE)
  expect_length(riga, 1L)
  expect_match(riga, "TRASPORTO_NOME_RIASSEGNATO", fixed = TRUE)
  expect_false(grepl(elena, riga, fixed = TRUE))
  expect_false(grepl("entrata", riga, fixed = TRUE))
})


# --- the rule on accounts never used (0.30.0) --------------------------------

id_regola_carla <- "00000000-0000-0000-0000-0000000000c1"

# The scenario with Carla's row tied to her account by its id.
scenario_regola <- function() {
  dati <- scenario()
  dati[["registro"]][["applied_entra_id"]] <- c(id_regola_carla, "", "")
  dati
}

righe_regola <- function(...) {
  testi <- c(...)
  data.frame(
    TimeGenerated = as.POSIXct(
      rep("2026-10-31 04:34", length(testi)), tz = "UTC"
    ),
    JobId = rep("00000000-0000-0000-0000-00000000a001", length(testi)),
    testo = testi, stringsAsFactors = FALSE
  )
}

reset_carla <- paste0(
  'D31-AZIONE {"tipo":"fatto","id":"', id_regola_carla,
  '","azione":"password","esito":"fatto"}'
)


test_that("without the rule configured the report reads no log of it", {
  # eval
  doppie(scenario_regola())
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- esegui(cartella, posta)

  # test
  expect_equal(esito[["errori"]], character())
  expect_equal(
    vapply(posta[["inviate"]][["mail"]], `[[`, "", "to"),
    c(referente, it_prova)
  )
  expect_false(grepl(
    "Regola sugli account", posta[["inviate"]][["mail"]][[2L]][["body"]],
    fixed = TRUE
  ))
  expect_equal(nrow(esito[["avvisi"]]), 0L)
})


test_that("a rule that does not read is REGOLA_NON_LEGGIBILE, and goes on", {
  # eval
  doppie(scenario_regola())
  cartella <- withr::local_tempdir()
  posta <- posta_finta()

  esito <- suppressMessages(esegui(
    cartella, posta, rule = function(timespan) stop("HTTP 403")
  ))
  rifiutata <- esegui(
    withr::local_tempdir(), posta_finta(),
    rule = function(timespan) {
      list(ok = FALSE, errors = "REGOLA_NON_LEGGIBILE", righe = NULL)
    }
  )

  # test
  expect_equal(esito[["errori"]], "REGOLA_NON_LEGGIBILE")
  expect_equal(rifiutata[["errori"]], "REGOLA_NON_LEGGIBILE")
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(vapply(mail, `[[`, "", "to"), c(referente, it_prova))
  expect_match(
    mail[[2L]][["body"]],
    "Regola sugli account mai usati, ottobre 2026: le azioni",
    fixed = TRUE
  )
  # The column of the record does not change: the code is in `errori`.
  expect_equal(
    report_record(esito, posta = TRUE)[["errori"]], "REGOLA_NON_LEGGIBILE"
  )
})


test_that("the rule's reset reaches the referent after the reports", {
  # eval
  doppie(scenario_regola())
  cartella <- withr::local_tempdir()
  posta <- posta_finta()
  chiesto <- new.env()

  esito <- esegui(cartella, posta, rule = function(timespan) {
    chiesto[["timespan"]] <- timespan
    list(ok = TRUE, errors = character(), righe = righe_regola(reset_carla))
  })
  domani <- esegui(
    cartella, posta, ora = "2026-11-02 06:30",
    rule = function(timespan) {
      list(ok = TRUE, errors = character(), righe = righe_regola(reset_carla))
    }
  )

  # test
  mail <- posta[["inviate"]][["mail"]]
  expect_equal(vapply(mail, `[[`, "", "to"), c(referente, it_prova, referente))
  expect_null(mail[[3L]][["cc"]])
  expect_match(
    mail[[3L]][["subject"]],
    "^\\[REDCap\\] Chiave d'ingresso non pi\u00f9 valida"
  )
  expect_match(
    mail[[3L]][["body"]], "- carla.inventata@ubep.unipd.it\n", fixed = TRUE
  )
  expect_match(
    mail[[2L]][["body"]],
    paste0(
      "Regola sugli account mai usati, ottobre 2026: 1 chiavi sostituite ",
      "(1 di account chiesti col canale)"
    ),
    fixed = TRUE
  )
  expect_equal(
    chiesto[["timespan"]], "2026-09-30T22:00:00Z/2026-11-01T06:30:00Z"
  )
  expect_equal(esito[["avvisi"]][["tipo"]], "reset")
  expect_equal(esito[["avvisi"]][["esito"]], "mandato")
  expect_equal(esito[["errori"]], character())
  # The next day nothing leaves again.
  expect_equal(nrow(domani[["avvisi"]]), 0L)
})


test_that("a forced month sends no notice", {
  # eval
  doppie(scenario_regola())
  posta <- posta_finta()

  esito <- esegui(
    withr::local_tempdir(), posta, month = "2026-10",
    redirect_to = "prova@example.org",
    rule = function(timespan) {
      list(ok = TRUE, errors = character(), righe = righe_regola(reset_carla))
    }
  )

  # test
  expect_equal(esito[["avvisi"]][["esito"]], "non_mandato")
  expect_false(any(grepl(
    "^\\[REDCap\\] Chiave d'ingresso",
    vapply(posta[["inviate"]][["mail"]], `[[`, "", "subject")
  )))
})
