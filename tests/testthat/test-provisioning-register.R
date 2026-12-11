register_row <- function(...) {
  defaults <- list(
    record_id = "1",
    server = "edc10",
    project_id = "9003",
    username = "mario.rossi@ubep.unipd.it",
    first_name = "Mario",
    last_name = "Rossi",
    contact_email = "mario.rossi@example.org",
    distinct_username = "",
    role_name = "data entry",
    dag_name = "centro-01",
    # Not a literal date. `validate_request()` refuses a last day in the past,
    # so a hard-coded one turns the whole file red on a calendar day, for a
    # reason that has nothing to do with the code. A test must go red when the
    # thing it watches breaks, and at no other time.
    expiration = as.character(redcap_today() + 30L),
    requested_by = "anna.bianchi@ubep.unipd.it",
    request_status = "active"
  )
  overrides <- list(...)
  defaults[names(overrides)] <- overrides
  as.data.frame(defaults, stringsAsFactors = FALSE)
}


test_that("request_from_row keeps the field names the pure layer speaks", {
  # eval
  request <- request_from_row(register_row())

  # test
  expect_equal(request[["username"]], "mario.rossi@ubep.unipd.it")
  expect_equal(request[["project_id"]], "9003")
  expect_equal(request[["role_name"]], "data entry")
  expect_equal(request[["dag_name"]], "centro-01")
  expect_equal(request[["contact_email"]], "mario.rossi@example.org")
  expect_equal(request[["server"]], "edc10")
})


test_that("request_from_row drops what is blank, never keeps an empty string", {
  # eval
  no_dag <- request_from_row(register_row(dag_name = ""))
  no_expiry <- request_from_row(register_row(expiration = NA_character_))
  padded <- request_from_row(register_row(role_name = "  data entry  "))

  # test
  # A dropped field and an empty string are not the same thing downstream:
  # provisioning_diff() reads an absent field as "not set", while "" would be a
  # value nobody asked for — and a DAG nobody asked for is an update, never a
  # noop.
  expect_null(no_dag[["dag_name"]])
  expect_false("dag_name" %in% names(no_dag))
  expect_null(no_expiry[["expiration"]])
  expect_equal(padded[["role_name"]], "data entry")
})


test_that("request_from_row carries no field the register does not send", {
  # eval
  request <- request_from_row(register_row())

  # test
  expect_setequal(
    names(request),
    c(
      "server", "username", "project_id", "role_name", "dag_name",
      "expiration", "contact_email"
    )
  )
})


test_that("register_to_desired splits by requested state", {
  # eval
  register <- rbind(
    register_row(record_id = "1"),
    register_row(
      record_id = "2", project_id = "9004", request_status = "revoked"
    )
  )
  split <- register_to_desired(register)

  # test
  expect_length(split[["desired"]], 1L)
  expect_length(split[["revoked"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "1")
  expect_equal(split[["revoked"]][[1]][["record_id"]], "2")
  expect_length(split[["errors"]], 0L)
})


test_that("a row without a username is not a pair, nor an error", {
  # eval
  register <- rbind(
    register_row(record_id = "1"),
    register_row(record_id = "2", username = "")
  )
  split <- register_to_desired(register)

  # test
  # The key is incomplete, so the row is not yet a pair: it stays out of the
  # desired state without any special case, which is the whole point of keying
  # on the username. It is waiting for the identity layer, not misfiled.
  expect_length(split[["desired"]], 1L)
  expect_length(split[["errors"]], 0L)
})


test_that("the oldest row of a repeated pair keeps its mandate", {
  # eval
  register <- rbind(
    register_row(record_id = "1", role_name = "data entry"),
    register_row(record_id = "2", role_name = "read only")
  )
  split <- register_to_desired(register)

  # test
  # The register still refuses to guess, but the guess it refused to make was
  # never between two equals: the first row is the one that may already hold a
  # granted access, and the second is the one that disobeyed "change the
  # existing request, do not file a second one". Failing closed on both put the
  # older row's access beyond reach of a revocation, which is the one thing a
  # register of mandates must never do.
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "1")
  expect_setequal(names(split[["errors"]]), "2")
  expect_equal(split[["errors"]][["2"]], "DATO_COPPIA_DUPLICATA")
})


test_that("a revocation is not blocked by a request filed after it", {
  # eval
  register <- rbind(
    register_row(record_id = "1", request_status = "revoked"),
    register_row(record_id = "2")
  )
  split <- register_to_desired(register)

  # test
  # The case the old rule got wrong, and the reason this one exists: an access
  # granted by row 1 could not be taken away once row 2 existed, because a
  # marked row never reaches the plan at all. Absence of a mandate with the
  # right still standing is the failure this whole register is built against.
  expect_length(split[["revoked"]], 1L)
  expect_equal(split[["revoked"]][[1]][["record_id"]], "1")
  expect_length(split[["desired"]], 0L)
  expect_equal(split[["errors"]][["2"]], "DATO_COPPIA_DUPLICATA")
})


test_that("one pair never lands in both desired and revoked", {
  # eval
  # Two rows, same pair, disagreeing about what should happen to it. This is
  # the combination that made `request_status` in the key unsafe: the round
  # builds its apply batches before its revoke batches and reads the real
  # state before either, so a pair in both lists is granted and then removed
  # in the same pass, silently, every four hours.
  register <- rbind(
    register_row(record_id = "1"),
    register_row(record_id = "2", request_status = "revoked")
  )
  split <- register_to_desired(register)

  # test
  key <- function(e) paste(e[["server"]], e[["project_id"]], e[["username"]])
  expect_length(
    intersect(
      vapply(split[["desired"]], key, character(1)),
      vapply(split[["revoked"]], key, character(1))
    ),
    0L
  )
})


test_that("age is the record id, not the order the rows arrive in", {
  # eval
  # The API does not promise an order, and a register read newest-first would
  # otherwise reverse who keeps the mandate.
  register <- rbind(
    register_row(record_id = "2", role_name = "read only"),
    register_row(record_id = "1", role_name = "data entry")
  )
  split <- register_to_desired(register)

  # test
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "1")
  expect_setequal(names(split[["errors"]]), "2")
})


test_that("record ids that are not numbers still order deterministically", {
  # eval
  # Auto-numbering makes them integers today, and nothing in the contract says
  # they must stay that way. A non-numeric id must not crash the comparison
  # nor make the winner depend on the read order.
  register <- rbind(
    register_row(record_id = "b"),
    register_row(record_id = "a")
  )
  split <- register_to_desired(register)

  # test
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "a")
  expect_setequal(names(split[["errors"]]), "b")
})


test_that("three rows on one pair leave the oldest and mark the two after it", {
  # eval
  register <- rbind(
    register_row(record_id = "7"),
    register_row(record_id = "10"),
    register_row(record_id = "9")
  )
  split <- register_to_desired(register)

  # test
  # Ten beside nine and seven is the case a string comparison gets wrong:
  # "10" sorts before "7".
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "7")
  expect_setequal(names(split[["errors"]]), c("9", "10"))
})


test_that("the same person in two different projects is not a duplicate", {
  # eval
  register <- rbind(
    register_row(record_id = "1", project_id = "9003"),
    register_row(record_id = "2", project_id = "9004")
  )
  split <- register_to_desired(register)

  # test
  expect_length(split[["desired"]], 2L)
  expect_length(split[["errors"]], 0L)
})


test_that("the key does not collapse two different pairs", {
  # eval
  register <- rbind(
    register_row(
      record_id = "1", project_id = "900", username = "3a@ubep.unipd.it"
    ),
    register_row(
      record_id = "2", project_id = "9003", username = "a@ubep.unipd.it"
    )
  )
  split <- register_to_desired(register)

  # test
  # Joined without a separator these two pairs read as the same string. The
  # separator is not decoration, and this is the test that says so.
  expect_length(split[["desired"]], 2L)
  expect_length(split[["errors"]], 0L)
})


test_that("register_to_desired reports the data errors of validation", {
  # eval
  register <- rbind(
    register_row(record_id = "1"),
    register_row(
      record_id = "2", project_id = "9004", expiration = "2020-01-01"
    )
  )
  split <- register_to_desired(register)

  # test
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["errors"]][["2"]], "DATO_SCADENZA_NON_VALIDA")
})


test_that("a revoked row is not refused for a last day that has passed", {
  # eval
  yesterday <- as.character(redcap_today() - 1L)
  register <- rbind(
    register_row(
      record_id = "1", request_status = "revoked", expiration = yesterday
    ),
    register_row(
      record_id = "2", project_id = "9004", expiration = yesterday
    )
  )
  split <- register_to_desired(register)

  # test
  # A revocation writes no last day, so the one the row still carries is not
  # a reason to keep the access. Refused, the row never reached the plan and
  # the right it asked to remove stayed for good: the date only gets older.
  # The active row with the same date is refused as before.
  expect_length(split[["revoked"]], 1L)
  expect_equal(split[["revoked"]][[1]][["record_id"]], "1")
  expect_null(split[["errors"]][["1"]])
  expect_equal(split[["errors"]][["2"]], "DATO_SCADENZA_NON_VALIDA")
  expect_length(split[["desired"]], 0L)
})


test_that("a row carried out and unchanged keeps a last day that has passed", {
  # eval
  yesterday <- as.character(redcap_today() - 1L)
  register <- rbind(
    register_row(record_id = "1", expiration = yesterday),
    register_row(record_id = "2", project_id = "9004", expiration = yesterday),
    register_row(
      record_id = "3", project_id = "9005", expiration = "31/12/2026"
    )
  )
  split <- register_to_desired(register, executed = c("1", "3"))

  # test
  # Row 1 was carried out with that last day and nobody changed it since: the
  # day passing is the expiration REDCap applies, and the row goes on to be
  # compared with the instance, converted as any other. Row 2 was never
  # carried out and is refused as before; row 3 was, and a value that is not
  # a date is refused all the same.
  expect_length(split[["desired"]], 1L)
  expect_equal(split[["desired"]][[1]][["record_id"]], "1")
  expect_equal(
    split[["desired"]][[1]][["expiration"]], as.character(redcap_today())
  )
  expect_null(split[["errors"]][["1"]])
  expect_equal(split[["errors"]][["2"]], "DATO_SCADENZA_NON_VALIDA")
  expect_equal(split[["errors"]][["3"]], "DATO_SCADENZA_NON_VALIDA")
  # Named, so that the round can tell a lapsed access it must not create
  # again from one it may compare.
  expect_equal(split[["lapsed"]], "1")
})


test_that("register_to_desired with no executed rows names no lapsed one", {
  # eval
  split <- register_to_desired(register_row())

  # test
  expect_equal(split[["lapsed"]], character())
})


test_that("the last day of access is converted once, at the border", {
  # eval
  last_day <- redcap_today() + 30L
  split <- register_to_desired(
    register_row(expiration = as.character(last_day))
  )

  # test
  # REDCap denies access when expiration <= TODAY, so the day it holds is
  # already out: a request that says "until the 31st" has to be stored as the
  # 1st. It is a one day error, which is to say the kind nobody sees until it
  # concerns the last day of a study.
  expect_equal(
    split[["desired"]][[1]][["expiration"]],
    as.character(last_day + 1L)
  )
})


test_that("outcome_payload carries the outcome and nothing else", {
  # eval
  payload <- outcome_payload(
    record_id = "1",
    outcome = "applied",
    detail = "",
    at = "2026-08-07 10:15",
    applied_as = "role_name=data entry; dag_name=centro-01"
  )

  # test
  # The body is where a bug could rewrite what people asked for. Keeping the
  # columns exact is the structural defense, the same shape as the planner that
  # computes without naming the write functions: it is checked, not promised.
  expect_setequal(
    names(payload),
    c("record_id", "outcome", "outcome_detail", "outcome_at", "applied_as")
  )
  expect_equal(nrow(payload), 1L)
})


test_that("the vocabulary has a word for a row that is held back", {
  # test
  # A row modified after it was applied is neither an error nor still to do.
  # `pending` would say nobody has looked at it, and the two `_error` words
  # would attribute a fault to somebody: the referent who filed it, or us.
  # Nothing went wrong -- the round looked, found the row changed, and stopped
  # on purpose. Only a word of its own can say that to the counter the round's
  # record carries, and to the person reading the outcome in the form.
  expect_true("held" %in% outcome_vocabulary())
})


test_that("outcome_payload refuses an outcome outside the vocabulary", {
  # test
  expect_error(outcome_payload(record_id = "1", outcome = "ok"))
})


test_that("outcome_payload ignores a request field handed to it by mistake", {
  # eval
  payload <- outcome_payload(record_id = "1", outcome = "pending")

  # test
  expect_false("role_name" %in% names(payload))
  expect_false("request_status" %in% names(payload))
  expect_false("username" %in% names(payload))
})


test_that("identity_payload fixes the three columns the job owns", {
  # eval
  body <- identity_payload("7", "mario.rossi@ubep.unipd.it", "existing")

  # test
  # The columns are fixed here and not assembled by the caller, so that a bug
  # cannot rewrite intent. It is decision 12 of the contract applied a second
  # time, to the second family of fields the round owns.
  expect_equal(names(body), c("record_id", "username", "identity"))
  expect_equal(nrow(body), 1L)
  expect_equal(body[["identity"]], "existing")
})


test_that("identity_payload refuses a word outside the vocabulary", {
  # test
  # Matched on a phrase the message owns rather than on the field name: with
  # the field name alone this assertion also passes on "could not find
  # function identity_payload", which is to say before the function exists.
  expect_error(
    identity_payload("7", "", "resolved"),
    "is not one of the six verdicts"
  )
})


test_that("identity_payload takes the empty verdict, which is not a missing", {
  # eval
  body <- identity_payload("7", "", "")

  # test
  # `""` is not an absent value here: it is the verdict "not resolved", which
  # is what a row stopped by a data error carries. It has to be writable, or a
  # row that stops would keep the username it earned back when it still
  # resolved -- and that username is exactly the thing that has become false.
  expect_equal(body[["identity"]], "")
  expect_equal(body[["username"]], "")
})


test_that("a collision carries its proposal rather than an empty username", {
  # eval
  body <- identity_payload("7", "mario.rossi.2@ubep.unipd.it", "collision")

  # test
  # Decision 5 was revised on 2026-08-15: its first draft blanked the username
  # on all three unresolved verdicts, as a second belt beyond the gate.
  # Decision 11 takes that reason away -- on a collision there **is** a
  # determined value to show, and it is the one a person has to act on. Keeping
  # it out of the register would have left it living only inside an e-mail.
  #
  # So the invariant is conditional, and it is the same condition the gate
  # checks: a username is authoritative if and only if `identity` is
  # `existing` or `created`.
  expect_equal(body[["username"]], "mario.rossi.2@ubep.unipd.it")
  expect_equal(body[["identity"]], "collision")
})


test_that("il sigillo ignora i campi che scrive il giro", {
  # eval
  prima <- request_seal(register_row())
  dopo <- request_seal(register_row(
    identity = "existing",
    outcome = "applied",
    outcome_detail = "",
    outcome_at = "2026-09-01 12:04",
    applied_as = "role_name=data entry; dag_name=; expiration="
  ))

  # test
  # The seal is what the round writes beside a row once it has applied it, and
  # what the next round compares the row against. If it moved when the round
  # wrote the outcome, every applied row would look modified one round later:
  # the mechanism would accuse itself, on every row, for ever.
  expect_equal(prima, dopo)
})


test_that("scrivere owned_by non muove il sigillo", {
  expect_identical(
    request_seal(register_row()),
    request_seal(register_row(owned_by = "bruno.verdi@ubep.unipd.it"))
  )
})


test_that("il sigillo non si muove quando qualcuno approva la modifica", {
  # eval
  prima <- request_seal(register_row())
  dopo <- request_seal(register_row(approved_seal = "9f3c1a7b04de"))

  # test
  # The approval carries the seal it approves, so if writing it moved the seal
  # the value would never match the row it was written for: the comparison
  # would chase itself and no change could ever be approved. The field is
  # therefore outside the seal -- and it is the first one that has to be,
  # while still being writable by a person, which is why "written by the
  # channel" and "outside the seal" stopped being the same list.
  expect_equal(prima, dopo)
})


test_that("il sigillo cambia se cambia cio' che e' stato chiesto", {
  # eval
  base <- register_row()
  ruolo <- request_seal(register_row(role_name = "read only"))
  revoca <- request_seal(register_row(request_status = "revoked"))
  gruppo <- request_seal(register_row(dag_name = ""))

  # test
  # One assertion per field would be a test per column and would still miss the
  # next one added. These three are the ones that change what is granted, to
  # whom, and whether it is granted at all.
  expect_false(identical(request_seal(base), ruolo))
  expect_false(identical(request_seal(base), revoca))
  expect_false(identical(request_seal(base), gruppo))
})


# A row the round sealed before `distinct_username` existed, with the value
# `request_seal()` gave it then: computed at `aeab3b6`, on the dictionary of
# twenty-one fields. A literal, so that it cannot follow the code it checks.
riga_sigillata_prima <- function(...) {
  utils::modifyList(
    list(
      record_id = "7", server = "edc10", project_id = "9003",
      username = "mario.rossi@ubep.unipd.it", identity = "existing",
      first_name = "Mario", last_name = "Rossi",
      contact_email = "mario.rossi@example.org", role_name = "data entry",
      dag_name = "centro-01", expiration = "2027-01-31",
      requested_by = "anna.bianchi@ubep.unipd.it", request_status = "active"
    ),
    list(...)
  )
}
sigillo_di_prima <- "dfe7cce0f4c7"


test_that("il campo della risposta vuoto non muove il sigillo di prima", {
  # eval
  senza <- as.data.frame(riga_sigillata_prima(), stringsAsFactors = FALSE)
  vuoto <- as.data.frame(
    riga_sigillata_prima(distinct_username = ""), stringsAsFactors = FALSE
  )
  spazi <- as.data.frame(
    riga_sigillata_prima(distinct_username = "  "), stringsAsFactors = FALSE
  )
  mancante <- as.data.frame(
    riga_sigillata_prima(distinct_username = NA_character_),
    stringsAsFactors = FALSE
  )

  # test
  # The field reaches every row of the live register empty on the day the
  # dictionary is imported. Had it moved the seal, every row the round ever
  # sealed would read as changed with nobody on record for it, and every one
  # would be held.
  expect_true("distinct_username" %in% register_intent_fields())
  expect_identical(request_seal(senza), sigillo_di_prima)
  expect_identical(request_seal(vuoto), sigillo_di_prima)
  expect_identical(request_seal(spazi), sigillo_di_prima)
  expect_identical(request_seal(mancante), sigillo_di_prima)
})


test_that("il campo della risposta pieno muove il sigillo", {
  # eval
  risposta <- as.data.frame(
    riga_sigillata_prima(distinct_username = "mario.rossi.2@ubep.unipd.it"),
    stringsAsFactors = FALSE
  )
  altra <- as.data.frame(
    riga_sigillata_prima(distinct_username = "mario.rossi.3@ubep.unipd.it"),
    stringsAsFactors = FALSE
  )

  # test
  # Written, it is an intent field like the others: who writes or empties it
  # changes the row.
  expect_false(identical(request_seal(risposta), sigillo_di_prima))
  expect_false(identical(request_seal(risposta), request_seal(altra)))
})


test_that("lo stesso valore in campi diversi da' sigilli diversi", {
  # eval
  # A second late field, which the dictionary does not have yet: the case
  # the name in front of the value exists for.
  local_mocked_bindings(
    register_intent_fields = function() {
      c(
        "record_id", "server", "project_id", "username", "first_name",
        "last_name", "contact_email", "distinct_username", "role_name",
        "dag_name", "expiration", "request_status", "second_answer"
      )
    },
    register_late_seal_fields = function() {
      c("distinct_username", "second_answer")
    }
  )
  primo <- as.data.frame(
    riga_sigillata_prima(distinct_username = "x", second_answer = ""),
    stringsAsFactors = FALSE
  )
  secondo <- as.data.frame(
    riga_sigillata_prima(distinct_username = "", second_answer = "x"),
    stringsAsFactors = FALSE
  )
  nessuno <- as.data.frame(
    riga_sigillata_prima(distinct_username = "", second_answer = ""),
    stringsAsFactors = FALSE
  )

  # test
  # Appended as the bare value, both rows would join into the same string.
  expect_false(identical(request_seal(primo), request_seal(secondo)))
  expect_identical(request_seal(nessuno), sigillo_di_prima)
})


test_that("ogni campo d'intenzione e' fra quelli sigillati da sempre o fra i tardivi", { # nolint: line_length_linter.
  # eval
  # The fields the seal covered when the first seal was written, and every
  # live seal is a hash of their values in this order.
  da_sempre <- c(
    "record_id", "server", "project_id", "username", "first_name",
    "last_name", "contact_email", "role_name", "dag_name", "expiration",
    "request_status"
  )

  # test
  # An intent field added later and left out of the late list would enter
  # the seal empty, and move every live seal with it: every executed row
  # would be held on the first round after the dictionary is imported.
  expect_setequal(
    register_intent_fields(), c(da_sempre, register_late_seal_fields())
  )
  expect_length(intersect(da_sempre, register_late_seal_fields()), 0L)
})


eventi_finti <- function(...) {
  righe <- list(...)
  if (length(righe) == 0L) {
    return(log_frame(list()))
  }
  log_frame(lapply(righe, function(r) {
    utils::modifyList(
      list(
        timestamp = "2026-09-01 02:45", username = "", action = "Update record",
        details = "", record = "1"
      ),
      r
    )
  }))
}


# Who REDCap authenticated when the row was made, as `log_creators()` reads it
# from the creation log: the one person a change by somebody else waits for.
creatrice <- "anna.bianchi@ubep.unipd.it"


test_that("an approval that does not carry the current seal does not count", {
  # eval
  detto <- seal_approved(
    register_row(approved_seal = "000000000000"),
    eventi_finti(list(
      username = creatrice, details = "approved_seal = '000000000000'"
    )),
    creatrice
  )

  # test
  # The approval names the version of the row it approves. A value that is not
  # this row's seal approves some other version -- an earlier change, or a
  # string somebody typed -- and letting it through would make one approval
  # stand for every change that came after it.
  expect_false(detto)
})


test_that("chi ha modificato la riga non puo' approvare la propria modifica", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  # Most recent first, which is the order REDCap answers in.
  detto <- seal_approved(
    riga,
    eventi_finti(
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "approved_seal = 'abc'"
      ),
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only'"
      )
    ),
    creatrice
  )

  # test
  # Otherwise the protection is a formality: whoever edits another referent's
  # row would tick the box on the way out, and the round would apply a change
  # nobody but its author ever saw.
  expect_false(detto)
})


test_that("un terzo che approva col sigillo giusto non sblocca la riga", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  detto <- seal_approved(
    riga,
    eventi_finti(
      list(
        username = "cinzia.rossi@ubep.unipd.it",
        details = "approved_seal = 'abc'"
      ),
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only'"
      )
    ),
    creatrice
  )

  # test
  # Somebody other than the author is not enough. The request is the
  # creator's, and the creator answers for it: the scope gate checks the
  # creator's rights on the project every round, and nobody else's. An
  # approval from a third referent would grant on the word of somebody whose
  # rights on that project nobody has looked at.
  expect_false(detto)
})


test_that("chi ha creato la riga la sblocca col sigillo giusto", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  detto <- seal_approved(
    riga,
    eventi_finti(
      list(username = creatrice, details = "approved_seal = 'abc'"),
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only'"
      )
    ),
    creatrice
  )

  # test
  # The other side of the tests above, and it has to be here or an
  # implementation that answered FALSE to everything would pass them all. A
  # protection that never lets anything through is not a protection, it is an
  # outage.
  expect_true(detto)
})


test_that("senza il creatore nessuna approvazione vale", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  detto <- seal_approved(
    riga,
    eventi_finti(list(username = creatrice, details = "approved_seal = 'abc'")),
    ""
  )

  # test
  # The creation log could not be read, or no longer names the row. "I could
  # not establish who made this" is not "whoever approved it made it".
  expect_false(detto)
})


test_that("seal_approved non concede quando il log non nomina chi ha modificato", { # nolint: line_length_linter.
  # eval
  # The approval alone, as a window of a day would have returned it: the edit
  # it approves is older than the window.
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  eventi <- eventi_finti(list(
    timestamp = "2026-08-13 23:00",
    username = "bruno.verdi@ubep.unipd.it",
    details = paste0("approved_seal = '", request_seal(riga), "'")
  ))

  # test
  # An author nobody can name is not a sign that anybody may approve.
  expect_equal(log_change_authors(eventi, "1"), character())
  expect_true(change_needs_approval(log_change_authors(eventi, "1"), creatrice))
  expect_false(seal_approved(riga, eventi, creatrice))
})


# The round's write when it applied the row, in an earlier pass: the seals
# door's event, which carries the seal and its state and nothing else.
applicata <- list(
  username = "svc-canale-ubep", action = "Update record (API) 1",
  details = "applied_seal = '000000000000', seal_state = 'intact'"
)


test_that("un'approvazione piu' vecchia dell'ultima esecuzione non vale", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  # Newest first: the creator's approval was carried out by the round, and
  # Bruno changed the row afterwards.
  detto <- seal_approved(
    riga,
    eventi_finti(
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only'"
      ),
      applicata,
      list(username = creatrice, details = "approved_seal = 'abc'")
    ),
    creatrice
  )

  # test
  # An approval is spent by the execution it allowed. `approved_seal` is
  # never blanked, so the value alone would approve again any later change
  # that brings the row back to it.
  expect_false(detto)
})


test_that("un'approvazione piu' vecchia della modifica di un altro non vale", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  sotto <- function(chi) {
    seal_approved(
      riga,
      eventi_finti(
        list(username = chi, details = "role_name = 'read only'"),
        list(username = creatrice, details = "approved_seal = 'abc'"),
        applicata
      ),
      creatrice
    )
  }

  # test
  # Written before the change, the approval cannot say the creator saw it:
  # it is a seal computed in advance. A change nobody signed is not the
  # creator's either.
  expect_false(sotto("bruno.verdi@ubep.unipd.it"))
  expect_false(sotto(""))
  # The creator's own later edit is no reason to refuse it: the value check
  # is what stops an approval of a version the creator then changed.
  expect_true(sotto(creatrice))
})


test_that("conta chi ha cambiato la riga dopo l'ultima esecuzione, e nessun altro", { # nolint: line_length_linter.
  # eval
  # Newest first. Bruno changed the row before the round applied it, and that
  # change was applied; after it, Cinzia and then Anna.
  detto <- log_change_authors(
    eventi_finti(
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      list(
        username = "svc-canale-ubep", action = "Update record (API) 1",
        details = "username = 'mario.rossi@ubep.unipd.it'"
      ),
      list(
        username = "cinzia.rossi@ubep.unipd.it",
        details = "role_name = 'read only'"
      ),
      applicata,
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "dag_name = 'centro-02'"
      ),
      list(
        username = creatrice, action = "Create record 1",
        details = "record_id = '1', requested_by = 'anna.bianchi@ubep.unipd.it'"
      )
    ),
    "1"
  )

  # test
  # What was applied was already somebody's responsibility. What stands
  # between the last execution and now is the change the round is about to
  # carry out, and the channel's own writes are not a change.
  expect_equal(detto, c(creatrice, "cinzia.rossi@ubep.unipd.it"))
})


test_that("una modifica di un altro sotto l'ultima esecuzione conta, se nessuno l'ha approvata", { # nolint: line_length_linter.
  # eval
  # Newest first. Bruno's edit is below the round's last seal: the round read
  # the row before it, and wrote the seal after it.
  eventi <- eventi_finti(
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    applicata,
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  detto <- log_pending_authors(eventi, "1", creatrice)

  # test
  # The last execution covers what the round read, and the round applies a
  # change by somebody other than the creator only once the creator has
  # approved it. Below the seal and with no approval above it, Bruno's edit
  # was never carried out with the creator's leave.
  expect_equal(log_uncovered_authors(eventi, "1", creatrice),
               "bruno.verdi@ubep.unipd.it")
  expect_equal(detto, c(creatrice, "bruno.verdi@ubep.unipd.it"))
  expect_true(change_needs_approval(detto, creatrice))
})


test_that("una modifica di un altro approvata e poi eseguita non conta piu'", {
  # eval
  approvata <- function(sigillo) {
    eventi_finti(
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      applicata,
      list(
        username = creatrice,
        details = paste0("approved_seal = '", sigillo, "'")
      ),
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only'"
      )
    )
  }

  # test
  # The creator approved the version the round then sealed: that execution
  # carried Bruno's edit out with her leave.
  expect_equal(
    log_uncovered_authors(approvata("000000000000"), "1", creatrice),
    character()
  )
  expect_equal(
    log_pending_authors(approvata("000000000000"), "1", creatrice), creatrice
  )
  # An approval of some other version does not cover it.
  expect_equal(
    log_uncovered_authors(approvata("111111111111"), "1", creatrice),
    "bruno.verdi@ubep.unipd.it"
  )
  # Nor does anything when the creator is not known.
  expect_true(
    is.na(log_uncovered_authors(approvata("000000000000"), "1", ""))
  )
})


test_that("con due esecuzioni il confine e' la piu' recente", {
  # eval
  # Newest first. Bruno changed the row, Anna approved it, the round applied
  # it; then Anna changed the expiration.
  eventi <- eventi_finti(
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    applicata,
    list(username = creatrice, details = "approved_seal = '000000000000'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "dag_name = 'centro-02'"
    ),
    applicata
  )

  # test
  # Every other log in these tests holds one execution, so none of them
  # tells the newest from the oldest. Counted from the oldest, Bruno's change
  # -- approved and carried out -- would come back as an author, and the
  # creator's own edit would wait for an approval.
  detto <- log_pending_authors(eventi, "1", creatrice)
  expect_equal(log_change_authors(eventi, "1"), creatrice)
  expect_equal(detto, creatrice)
  expect_false(change_needs_approval(detto, creatrice))
})


test_that("senza la scrittura del sigillo conta tutta la storia della riga", {
  # eval
  detto <- log_change_authors(
    eventi_finti(
      list(username = creatrice, details = "role_name = 'read only'"),
      list(
        username = creatrice, action = "Create record 1",
        details = "record_id = '1', requested_by = 'anna.bianchi@ubep.unipd.it'"
      )
    ),
    "1"
  )

  # test
  # Where the row's log no longer carries the round's last execution, the
  # change could be anywhere in what is left, so all of it counts: a wider
  # set of authors can only ask for an approval more often, never less.
  expect_equal(detto, creatrice)
})


test_that("due utenze che scrivono i campi del canale rendono ignoto l'autore", { # nolint: line_length_linter.
  # eval
  detto <- log_change_authors(
    eventi_finti(
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only', outcome = 'applied'"
      ),
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      applicata
    ),
    "1"
  )

  # test
  # The account that holds the round's token is one. A second account writing
  # what only the channel writes is something nobody planned -- a value that
  # reads as a field assignment, an import right granted after all -- and
  # taking it for the channel would drop its author from the change.
  expect_true(is.na(detto))
  expect_true(change_needs_approval(detto, creatrice))
})


test_that("una modifica d'intenzione senza autore rende ignoto l'autore", {
  # eval
  detto <- log_change_authors(
    eventi_finti(
      list(username = "", details = "role_name = 'read only'"),
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      applicata
    ),
    "1"
  )

  # test
  expect_true(is.na(detto))
})


test_that("una scrittura poi sovrascritta non conta", {
  # eval
  # Newest first. Bruno set the role, Anna set it again, and the row now
  # holds Anna's value.
  eventi <- eventi_finti(
    list(username = creatrice, details = "role_name = 'data entry'"),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'read only'"
    )
  )

  # test
  # What the round would carry out is Anna's value: Bruno's write is no longer
  # in the row, so it is not part of the change.
  expect_equal(
    log_change_authors(
      eventi, "1", current = register_row(role_name = "data entry")
    ),
    creatrice
  )
  expect_equal(log_change_authors(eventi, "1"), creatrice)
})


test_that("un campo tornato al valore eseguito non conta", {
  # eval
  # Newest first. Bruno moved the role away from what the round carried out
  # and then back to it.
  eventi <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'read only'"
    )
  )

  # test
  # The row asks for what was carried out already: nothing to carry out, and
  # nobody to ask. Without the row in hand the last write still counts.
  expect_equal(
    log_change_authors(
      eventi, "1", current = register_row(role_name = "read only")
    ),
    character()
  )
  expect_equal(log_change_authors(eventi, "1"), "bruno.verdi@ubep.unipd.it")
})


test_that("su una riga mai eseguita conta l'ultimo autore di ogni campo scritto", { # nolint: line_length_linter.
  # eval
  # Newest first, and no execution: Anna created the row, Cinzia changed the
  # role, Bruno emptied the group.
  eventi <- eventi_finti(
    list(username = "bruno.verdi@ubep.unipd.it", details = "dag_name = ''"),
    list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = "role_name = 'data entry'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = paste0(
        "record_id = '1', role_name = 'read only', dag_name = 'centro-02'"
      )
    )
  )

  # test
  # Every field written is part of what the round would carry out, and it
  # answers to whoever wrote it last: Bruno for the emptied group, Cinzia for
  # the role, Anna for `record_id`, which nobody wrote after her.
  expect_equal(
    log_change_authors(eventi, "1", current = register_row(dag_name = "")),
    c("bruno.verdi@ubep.unipd.it", "cinzia.rossi@ubep.unipd.it", creatrice)
  )
})


test_that("su una riga mai eseguita chi svuota un campo conta", {
  # eval
  # Newest first, and no execution: Anna created the row in a group, Bruno
  # emptied it.
  eventi <- eventi_finti(
    list(username = "bruno.verdi@ubep.unipd.it", details = "dag_name = ''"),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', dag_name = 'centro-01'"
    )
  )

  # test
  # An empty group is a user in no group: it decides what is granted, and on
  # a row never carried out there is no value to compare it with. Anna stays
  # for `record_id`.
  expect_equal(
    log_change_authors(eventi, "1", current = register_row(dag_name = "")),
    c("bruno.verdi@ubep.unipd.it", creatrice)
  )
})


test_that("un campo senza valore eseguito nel log conta se scritto dopo il sigillo", { # nolint: line_length_linter.
  # eval
  # Newest first. The creation wrote only the record id, so the role the
  # round carried out is not in the log; Bruno emptied it afterwards.
  eventi <- eventi_finti(
    list(username = "bruno.verdi@ubep.unipd.it", details = "role_name = ''"),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1'"
    )
  )

  # test
  # An unknown value carried out is not taken for an empty one: the field
  # counts because somebody wrote it since the execution.
  expect_equal(
    log_change_authors(eventi, "1", current = register_row(role_name = "")),
    "bruno.verdi@ubep.unipd.it"
  )
})


# The log cuts a value at its first apostrophe: compared with the log alone,
# `D'Angelo` and `D'Amico` would both read `D`, and Bruno's change would pass
# for no change.
test_that("un valore con l'apostrofo si confronta col registro e l'autore conta", { # nolint: line_length_linter.
  # eval
  eventi <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "last_name = 'D'Angelo'"
    ),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', last_name = 'D'Amico'"
    )
  )

  # test
  # The log cuts both values at the apostrophe, `D`, and would call them
  # equal. The current value comes from the register, which holds it whole.
  expect_equal(
    log_change_authors(
      eventi, "1", current = register_row(last_name = "D'Angelo")
    ),
    "bruno.verdi@ubep.unipd.it"
  )
})


test_that("un valore eseguito con l'apostrofo e' ignoto, e il campo scritto dopo conta", { # nolint: line_length_linter.
  # eval
  # Carried out as `D'Amico`, which the log reads `D`; Bruno then writes
  # exactly `D`.
  eventi <- eventi_finti(
    list(username = "bruno.verdi@ubep.unipd.it", details = "last_name = 'D'"),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', last_name = 'D'Amico', role_name = 'x'"
    )
  )

  # test
  # Compared with what the log reads, Bruno's value would equal the one
  # carried out and his change would vanish. Where the value ends cannot be
  # told, so it is unknown, and a field written since counts.
  for (account in list(NULL, "svc-canale-ubep")) {
    expect_equal(
      log_change_authors(
        eventi, "1", channel_account = account,
        current = register_row(last_name = "D")
      ),
      "bruno.verdi@ubep.unipd.it"
    )
  }
})


test_that("le autrici in attesa leggono la riga attuale", {
  # eval
  # Newest first. Bruno moved the role away from what the round carried out
  # and then back to it.
  eventi <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'read only'"
    )
  )

  # test
  expect_equal(
    log_pending_authors(
      eventi, "1", creatrice,
      current = register_row(role_name = "read only")
    ),
    character()
  )
})


test_that("solo una modifica tutta del creatore non chiede approvazione", {
  # eval, test
  # The one place the rule lives. A revocation follows it too, until it is
  # decided whether a referent with rights on the project may withdraw
  # somebody else's request without the creator.
  expect_false(change_needs_approval(creatrice, creatrice))
  expect_true(change_needs_approval("bruno.verdi@ubep.unipd.it", creatrice))
  expect_true(
    change_needs_approval(c(creatrice, "bruno.verdi@ubep.unipd.it"), creatrice)
  )
  expect_true(change_needs_approval(character(), creatrice))
  expect_true(change_needs_approval(NA_character_, creatrice))
  expect_true(change_needs_approval(creatrice, ""))
})


test_that("una richiesta mai eseguita aspetta solo se qualcun altro l'ha cambiata", { # nolint: line_length_linter.
  # eval, test
  # With no seal there is no evidence that the row moved, so a log that
  # names nobody says nobody changed it. What it does name is judged as on
  # an applied row.
  expect_false(change_needs_approval(character(), creatrice, sealed = FALSE))
  expect_false(change_needs_approval(creatrice, creatrice, sealed = FALSE))
  expect_true(change_needs_approval(
    c(creatrice, "bruno.verdi@ubep.unipd.it"), creatrice, sealed = FALSE
  ))
  expect_true(change_needs_approval(NA_character_, creatrice, sealed = FALSE))
  expect_true(change_needs_approval(character(), "", sealed = FALSE))
})


test_that("una revoca di chi gestisce il progetto non chiede approvazione", {
  # eval, test
  # Decided on 2026-10-15: taking an access away grants nothing, and whoever
  # holds User Rights on the project could have done it by hand.
  bruno <- "bruno.verdi@ubep.unipd.it"
  expect_false(change_needs_approval(
    bruno, creatrice, revocation = TRUE, managers = bruno
  ))
  expect_false(change_needs_approval(
    c(creatrice, bruno), creatrice, revocation = TRUE, managers = bruno
  ))
  # Every hand other than the creator's has to manage the project.
  expect_true(change_needs_approval(
    c(bruno, "cinzia.rossi@ubep.unipd.it"), creatrice,
    revocation = TRUE, managers = bruno
  ))
  # Managing the project frees a revocation, and nothing else.
  expect_true(change_needs_approval(bruno, creatrice, managers = bruno))
  expect_true(change_needs_approval(bruno, creatrice, revocation = TRUE))
  # What the log cannot say stays unknown, revocation or not.
  expect_true(change_needs_approval(
    NA_character_, creatrice, revocation = TRUE, managers = bruno
  ))
  expect_true(change_needs_approval(
    bruno, "", revocation = TRUE, managers = bruno
  ))
})


test_that("la revoca e' solo quella che chi non ha creato la riga ha scritto", {
  # eval
  bruno <- "bruno.verdi@ubep.unipd.it"
  solo_stato <- eventi_finti(
    list(username = bruno, details = "request_status = 'revoked'"),
    applicata
  )
  anche_ruolo <- eventi_finti(
    list(
      username = bruno,
      details = "request_status = 'revoked', role_name = 'read only'"
    ),
    applicata
  )
  riattivata <- eventi_finti(
    list(username = bruno, details = "request_status = 'active'"),
    applicata
  )
  # The creator's own edits are the creator's to make, and do not count here.
  con_creatrice <- eventi_finti(
    list(username = bruno, details = "request_status = 'revoked'"),
    list(username = creatrice, details = "role_name = 'read only'"),
    applicata
  )
  # Below the newest execution, and covered by the creator's approval of what
  # it carried out: not part of this change.
  prima <- eventi_finti(
    list(username = bruno, details = "request_status = 'revoked'"),
    applicata,
    list(username = creatrice, details = "approved_seal = '000000000000'"),
    list(username = bruno, details = "role_name = 'read only'")
  )
  # The same change with no approval above it was never carried out: an edit
  # made while a round ran, which waits for the creator as before.
  scoperta <- eventi_finti(
    list(username = bruno, details = "request_status = 'revoked'"),
    applicata,
    list(username = bruno, details = "role_name = 'read only'")
  )

  # test
  expect_true(log_revocation_only(solo_stato, "1", creatrice))
  expect_false(log_revocation_only(anche_ruolo, "1", creatrice))
  expect_false(log_revocation_only(riattivata, "1", creatrice))
  expect_true(log_revocation_only(con_creatrice, "1", creatrice))
  expect_true(log_revocation_only(prima, "1", creatrice))
  expect_false(log_revocation_only(scoperta, "1", creatrice))
  # Nobody but the creator wrote anything: there is no revocation by somebody
  # else to free.
  expect_false(log_revocation_only(
    eventi_finti(
      list(username = creatrice, details = "request_status = 'revoked'"),
      applicata
    ),
    "1", creatrice
  ))
  expect_false(log_revocation_only(solo_stato, "1", ""))
})


test_that("l'approvazione di IT vale come quella di chi ha creato la riga", {
  # eval
  it <- "it.redcap@ubep.unipd.it"
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  eventi <- eventi_finti(
    list(username = it, details = "approved_seal = 'abc'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    )
  )
  prima_della_modifica <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    list(username = it, details = "approved_seal = 'abc'")
  )

  # test
  # Decided on 2026-10-15, so that a request whose creator has left is not
  # stuck for ever, and keeps its creator on record.
  expect_true(seal_approved(riga, eventi, creatrice, approvers = it))
  # Only the accounts the machine names: without the list nobody else counts.
  expect_false(seal_approved(riga, eventi, creatrice))
  # The same conditions as any other approval: newer than what it approves.
  expect_false(
    seal_approved(riga, prima_della_modifica, creatrice, approvers = it)
  )
})


test_that("l'elenco di IT non dipende dalle maiuscole", {
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  eventi <- eventi_finti(
    list(username = "it.redcap@ubep.unipd.it", details = "approved_seal = 'a'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    )
  )

  # test
  # The list is typed by hand on the machine; REDCap logs the username as it
  # stores it. A capital letter must not make IT's approval silently void.
  expect_true(seal_approved(
    riga, eventi, creatrice, approvers = "IT.Redcap@ubep.unipd.it"
  ))
})


test_that("il canale e' chi ha scritto i campi che scrive solo lui", {
  # eval
  # Newest first. The channel's username rewrite carries `username` alone,
  # since REDCap logs only the fields an import changed: the event that names
  # the channel is the older one, the round that applied the row.
  detto <- log_channel_accounts(
    eventi_finti(
      list(
        username = "svc-canale-ubep", action = "Update record (API) 1",
        details = "username = 'mario.rossi@ubep.unipd.it'"
      ),
      list(
        username = "bruno.verdi@ubep.unipd.it",
        details = "role_name = 'read only', username = ''"
      ),
      list(
        username = "svc-canale-ubep", action = "Update record (API) 1",
        details = paste0(
          "outcome = 'applied', outcome_at = '2026-08-12 03:00', ",
          "applied_seal = '000000000000', seal_state = 'intact'"
        )
      ),
      list(
        username = "anna.bianchi@ubep.unipd.it", action = "Create record 1",
        details = "record_id = '1', requested_by = 'anna.bianchi@ubep.unipd.it'"
      )
    ),
    "1"
  )

  # test
  # No configuration names the channel's account, and none is needed: the
  # outcome fields are `@READONLY` on the form and the import right is granted
  # to nobody, so whoever wrote them is the account that holds the token.
  # `requested_by` is the one read-only field a person does write, through
  # `@USERNAME` when the row is created, and it does not count.
  expect_equal(detto, "svc-canale-ubep")
})


test_that("la riscrittura dello username da parte del canale non rende valida l'autoapprovazione", { # nolint: line_length_linter.
  # eval
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  # Newest first. Bruno changes the role and blanks the username, the round
  # writes back the username it resolves, Bruno approves.
  eventi <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = paste0("approved_seal = '", request_seal(riga), "'")
    ),
    list(
      username = "svc-canale-ubep", action = "Update record (API) 1",
      details = "username = 'mario.rossi@ubep.unipd.it'"
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only', username = ''"
    ),
    list(
      username = "svc-canale-ubep", action = "Update record (API) 1",
      details = "outcome = 'applied', applied_seal = '000000000000'"
    )
  )

  # test
  # `username` is an intent field, so the channel's rewrite is the newest
  # write of one. Read as a change, it would make the channel the author of
  # the edit, and anybody but the channel -- Bruno included -- its approver.
  expect_false(seal_approved(riga, eventi, creatrice))
})


test_that("the creator is who REDCap authenticated, not who the row names", {
  # eval
  # The forgery, written out: an import that hands `requested_by` a name that
  # is not the importer's. Measured on 2026-09-02 on edc10, this is exactly
  # what the Data Import Tool writes -- `@USERNAME` is an action tag, it
  # governs the form REDCap draws and an import draws none.
  detto <- log_creators(
    eventi_finti(list(
      username = "anna.bianchi@ubep.unipd.it",
      action = "Create record (import) 7",
      details = paste0(
        "record_id = '7', requested_by = 'mario.rossi@ubep.unipd.it', ",
        "server = 'edc05'"
      ),
      record = "7"
    )),
    "7"
  )

  # test
  # The two names are both in the event and only one of them is a fact. The
  # `username` column is who REDCap had authenticated when the row appeared,
  # and no value in the payload can move it; `requested_by` inside `details`
  # is the string the importer chose. A reader that took the second would
  # authorize Mario for what Anna did.
  expect_equal(detto, "anna.bianchi@ubep.unipd.it")
})


test_that("a row the log does not name is attributed to nobody", {
  # eval
  detto <- log_creators(eventi_finti(), "7")

  # test
  # REDCap purges its log on a schedule an instance sets, so a row filed long
  # enough ago can outlive the event that made it. That is not "nobody filed
  # it" and must not read as a name either: the empty string is the third
  # answer, and the caller is the one that decides a row it cannot attribute
  # waits rather than being refused against whoever filed it.
  expect_equal(detto, "")
})


test_that("an id used twice is answered for by the creation that stands", {
  # eval
  # Newest first, which is the order REDCap answers in.
  detto <- log_creators(
    eventi_finti(
      list(username = "bruno.verdi@ubep.unipd.it",
           action = "Create record 7", record = "7"),
      list(username = "anna.bianchi@ubep.unipd.it",
           action = "Create record 7", record = "7")
    ),
    "7"
  )

  # test
  # An id carries two creations when a record was deleted and made again, and
  # the row standing now is the one made last. Answering with the older event
  # would gate today's request on the rights of whoever filed a row that no
  # longer exists.
  expect_equal(detto, "bruno.verdi@ubep.unipd.it")
})


test_that("an edit does not pass for a creation if REDCap ignored the filter", {
  # eval
  # The order is REDCap's, newest first: the edit is more recent than the
  # creation. This is the log a caller would get if `logtype` had not been
  # honoured -- an unknown parameter is ignored rather than refused, so the
  # answer would come back complete and look exactly like a valid one.
  detto <- log_creators(
    eventi_finti(
      list(username = "bruno.verdi@ubep.unipd.it", action = "Update record 7",
           record = "7"),
      list(username = "anna.bianchi@ubep.unipd.it", action = "Create record 7",
           record = "7")
    ),
    "7"
  )

  # test
  # The filter is asked of REDCap and must not be trusted blind: a parameter
  # that is silently ignored is the family of failure this project keeps
  # meeting, and here it would hand the gate the name of whoever last touched
  # the row instead of whoever opened it. The guard reads the prose of
  # `action`, which is exactly what the primary mechanism refuses to do -- and
  # that is sound only because it fails CLOSED: if REDCap ever rewords the
  # string, no creation matches, the answer is empty, and the row is held
  # rather than judged on the wrong person.
  expect_equal(detto, "anna.bianchi@ubep.unipd.it")
})


# The account the round's token belongs to, as the runner configures it.
canale <- "svc-canale-ubep"

# The channel's write of the row's owner, as the owner door leaves it.
passaggio <- function(chi, ...) {
  list(
    username = canale, action = "Update record (API) 1",
    details = paste0("owned_by = '", chi, "'"), ...
  )
}


test_that("senza scritture del canale la riga e' del creatore", {
  eventi <- eventi_finti(applicata)
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
  expect_equal(log_owner(eventi, "1", "", canale), "")
})


test_that("il proprietario e' l'ultima owned_by scritta dal canale", {
  eventi <- eventi_finti(
    passaggio("bruno.verdi@ubep.unipd.it"), applicata, passaggio(creatrice)
  )
  expect_equal(
    log_owner(eventi, "1", creatrice, canale), "bruno.verdi@ubep.unipd.it"
  )
  # Typed by hand on the machine: a capital letter does not void it.
  expect_equal(
    log_owner(eventi, "1", creatrice, "SVC-Canale-Ubep"),
    "bruno.verdi@ubep.unipd.it"
  )
})


test_that("senza l'account del canale nessuna owned_by si crede", {
  eventi <- eventi_finti(passaggio("bruno.verdi@ubep.unipd.it"), applicata)
  expect_equal(log_owner(eventi, "1", creatrice), creatrice)
})


test_that("una owned_by scritta da un'altra utenza si ignora", {
  altra <- list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "owned_by = 'cinzia.rossi@ubep.unipd.it'"
  )
  # With the account configured the channel is that account and nobody else:
  # another account's write names no owner and does not hide the channel's.
  expect_equal(
    log_owner(eventi_finti(altra, applicata), "1", creatrice, canale),
    creatrice
  )
  expect_equal(
    log_owner(
      eventi_finti(altra, passaggio("davide.neri@ubep.unipd.it"), applicata),
      "1", creatrice, canale
    ),
    "davide.neri@ubep.unipd.it"
  )
  # Without the account the channel is guessed from what it writes, and two
  # accounts writing its fields leave the owner unknown.
  expect_true(is.na(log_owner(eventi_finti(altra, applicata), "1", creatrice)))
})


test_that("una owned_by senza autore sopra quella del canale rende ignoto il proprietario", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  for (chi in list("", NA_character_)) {
    vuota <- list(
      username = chi, details = "owned_by = 'cinzia.rossi@ubep.unipd.it'"
    )
    # It names nobody, and it is not another account: it could be the
    # channel's. It is the one write of `owned_by` the channel's account does
    # not settle.
    expect_equal(
      log_channel_accounts(eventi_finti(vuota, applicata), "1", canale), canale
    )
    expect_true(is.na(
      log_owner(eventi_finti(vuota, applicata), "1", creatrice, canale)
    ))
    expect_true(is.na(log_owner(
      eventi_finti(vuota, passaggio(bruno), applicata), "1", creatrice, canale
    )))
    # Below the channel's newest write it changes nothing.
    expect_equal(
      log_owner(
        eventi_finti(passaggio(bruno), vuota, applicata), "1", creatrice, canale
      ),
      bruno
    )
    # Nor does a blank author of another field of the channel.
    expect_equal(
      log_owner(
        eventi_finti(list(username = chi, details = "outcome = 'held'"),
                     applicata),
        "1", creatrice, canale
      ),
      creatrice
    )
  }
})


# Writing a channel field does not make an account the channel: recognized by
# what it writes, an import of owned_by would hand the row to whoever made it.
test_that("chi importa owned_by su una riga nuova non passa per il canale", {
  # Anna filed the row; before the round ever wrote on it, Bruno imported
  # owned_by alone. He is the only account that wrote a channel field.
  eventi <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "owned_by = 'bruno.verdi@ubep.unipd.it'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  # Recognized by what it writes, the channel would be Bruno.
  expect_equal(log_channel_accounts(eventi, "1"), "bruno.verdi@ubep.unipd.it")
  # Named by the configuration, the channel is the round's account even
  # where it has not written yet; Bruno's import is ignored, and the row
  # stays with Anna.
  expect_equal(log_channel_accounts(eventi, "1", canale), canale)
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
  expect_equal(
    log_pending_authors(eventi, "1", creatrice, channel_account = canale),
    creatrice
  )
})


test_that("la vita di prima di un id riusato non lascia il proprietario", {
  eventi <- eventi_finti(
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1'"
    ),
    passaggio("collaudo.prova@ubep.unipd.it"),
    list(
      username = "collaudo.prova@ubep.unipd.it", action = "Create record 1",
      details = "record_id = '1'"
    )
  )
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
})


test_that("un evento di un'altra riga non nomina il proprietario", {
  eventi <- eventi_finti(
    passaggio("bruno.verdi@ubep.unipd.it", record = "2"), applicata
  )
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
})


test_that("il proprietario alla data legge solo cio' che viene prima", {
  eventi <- eventi_finti(
    passaggio("bruno.verdi@ubep.unipd.it", timestamp = "2026-11-01 00:00"),
    passaggio("cinzia.rossi@ubep.unipd.it", timestamp = "2026-10-31 23:59"),
    applicata
  )
  expect_equal(
    log_owner(eventi, "1", creatrice, canale, before = "2026-11-01 00:00"),
    "cinzia.rossi@ubep.unipd.it"
  )
  expect_equal(
    log_owner(eventi, "1", creatrice, canale, before = "2026-10-31 23:59"),
    creatrice
  )
  storto <- eventi_finti(passaggio(creatrice, timestamp = "ieri"), applicata)
  expect_true(is.na(
    log_owner(storto, "1", creatrice, canale, before = "2026-11-01 00:00")
  ))
  # With seconds, a write of that same minute would read as before it.
  expect_error(
    log_owner(eventi, "1", creatrice, canale, before = "2026-11-01 00:00:00")
  )
})


test_that("la owned_by del canale si legge intera, anche con l'apostrofo", {
  # The log writes the value between apostrophes and does not escape one
  # inside it, and a UPN can hold one: read up to the first apostrophe, the
  # owner would be `luca.d`, and the round would write that back as stable.
  chi <- "luca.d'amico@ubep.unipd.it"
  expect_equal(
    log_owner(eventi_finti(passaggio(chi), applicata), "1", creatrice, canale),
    chi
  )
  # A write by the channel that leaves the field blank still names nobody,
  # and the one below it is read.
  expect_equal(
    log_owner(
      eventi_finti(passaggio(""), passaggio(chi), applicata),
      "1", creatrice, canale
    ),
    chi
  )
})


test_that("una owned_by del canale scritta con altri campi non stabilisce il proprietario", { # nolint: line_length_linter.
  # The owner door writes `owned_by` alone, so an event of the channel that
  # carries other fields is not one the round wrote through it, and where
  # one value ends and the next begins cannot be told apart from an
  # apostrophe inside a name.
  for (details in c(
    "owned_by = 'bruno.verdi@ubep.unipd.it', seal_state = 'intact'",
    "seal_state = 'intact', owned_by = 'bruno.verdi@ubep.unipd.it'"
  )) {
    eventi <- eventi_finti(
      list(
        username = canale, action = "Update record (API) 1", details = details
      ),
      applicata
    )
    expect_true(
      is.na(log_owner(eventi, "1", creatrice, canale)), info = details
    )
  }
})


eseguita <- function(sigillo) {
  list(
    username = "svc-canale-ubep", action = "Update record (API) 1",
    details = paste0(
      "applied_seal = '", sigillo, "', seal_state = 'approved'"
    )
  )
}


# The two writes of `owned_by` that leave the owner unknown: one with no
# author, one of the channel with another field beside it, as an import made
# by hand with the channel's token would leave it.
owned_by_storte <- list(
  senza_autore = list(
    username = "", details = "owned_by = 'bruno.verdi@ubep.unipd.it'"
  ),
  con_altri_campi = list(
    username = canale, action = "Update record (API) 1",
    details = "owned_by = 'bruno.verdi@ubep.unipd.it', seal_state = 'intact'"
  )
)

test_that("una owned_by del canale scritta da sola sopra una storta stabilisce il proprietario", { # nolint: line_length_linter.
  # The log never forgets the bad write, but the owner is read from the
  # newest write the channel made through the owner door: one written above
  # it, by hand with the channel's token, is read first and the bad one is
  # never reached. The way out the SOP did not describe (open point n. 4).
  for (nome in names(owned_by_storte)) {
    storta <- owned_by_storte[[nome]]
    expect_true(
      is.na(log_owner(eventi_finti(storta, applicata), "1", creatrice, canale)),
      info = nome
    )
    eventi <- eventi_finti(passaggio(creatrice), storta, applicata)
    expect_equal(
      log_owner(eventi, "1", creatrice, canale), creatrice, info = nome
    )
    # A write that leaves the field blank names nobody, and does not hide it.
    expect_true(
      is.na(log_owner(
        eventi_finti(passaggio(""), storta, applicata), "1", creatrice, canale
      )),
      info = nome
    )
  }
})


test_that("una owned_by storta sotto il penultimo sigillo ferma la riga, per disegno", { # nolint: line_length_linter.
  # Newest first. A bad write of `owned_by` landed while a round ran, after
  # it read the log and before it wrote its seal 111111111111; the round had
  # no owner to write, so nothing of the channel stands between the two.
  # The next round found the owner unknown, and IT wrote `owned_by` alone with
  # the channel's token, above the seal. Anna then changed the role, the
  # round carried it out under 222222222222, and now she changes the
  # expiration. The owner of today is Anna; the owner of the stretch between
  # the two seals is read below 111111111111, where the bad write is the
  # newest, and no write that can still come lands there.
  #
  # Accepted on 2026-10-27: the case is rare, and the round does not guess
  # an owner the log cannot establish. The row stays held, every change of
  # it with an unknown author, for as long as the log holds the bad write.
  # The way out is to delete the row and have a referent create it again.
  for (nome in names(owned_by_storte)) {
    eventi <- eventi_finti(
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      eseguita("222222222222"),
      list(username = creatrice, details = "role_name = 'read only'"),
      passaggio(creatrice),
      eseguita("111111111111"),
      owned_by_storte[[nome]],
      list(
        username = creatrice, action = "Create record 1",
        details = "record_id = '1', role_name = 'data entry'"
      )
    )
    expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
    # The owner of the stretch below 111111111111 stays unknown, and so the
    # author of Anna's own change does too: it waits, and no later write
    # reaches the stretch to release it.
    expect_true(
      is.na(log_pending_authors(
        eventi, "1", creatrice, channel_account = canale
      )),
      info = nome
    )
  }
})


# Newest first, below what each test adds on top: Bruno changed the role,
# Anna approved 111111111111, the round passed the row to Bruno and then
# sealed it, owned_by below the seal as the round writes them.
passata <- function(...) {
  eventi_finti(
    ...,
    eseguita("111111111111"),
    passaggio("bruno.verdi@ubep.unipd.it"),
    list(username = creatrice, details = "approved_seal = '111111111111'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    applicata
  )
}

riga_passata <- function(...) {
  register_row(
    role_name = "read only", expiration = "2027-01-31",
    applied_seal = "111111111111", ...
  )
}

test_that("dopo il passaggio la modifica dell'ultimo non chiede approvazione", {
  eventi <- passata(list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "expiration = '2027-01-31'"
  ))
  expect_false(seal_needs_approval(
    riga_passata(), eventi, creatrice, channel_account = canale
  ))
})

test_that("dopo il passaggio la modifica del creatore aspetta l'ultimo", {
  riga <- riga_passata()
  riga[["approved_seal"]] <- request_seal(riga)
  sopra <- function(chi) {
    passata(
      list(username = chi, details = "approved_seal = 'x'"),
      list(username = creatrice, details = "expiration = '2027-01-31'")
    )
  }
  expect_true(seal_needs_approval(
    riga, sopra(creatrice), creatrice, channel_account = canale
  ))
  expect_false(seal_approved(
    riga, sopra(creatrice), creatrice, channel_account = canale
  ))
  expect_true(seal_approved(
    riga, sopra("bruno.verdi@ubep.unipd.it"), creatrice,
    channel_account = canale
  ))
  expect_true(seal_approved(
    riga, sopra("it.prova@ubep.unipd.it"), creatrice,
    approvers = "it.prova@ubep.unipd.it", channel_account = canale
  ))
  # Without the configured account no owned_by is believed: Anna owns it.
  expect_false(seal_needs_approval(riga, sopra(creatrice), creatrice))
})

# A stretch of the row's life is judged with the owner who had it then, not
# with the creator: read with the creator, an approval given by the owner of
# that stretch looks like a stranger's.
test_that("il tratto prima di un passaggio si legge col proprietario di allora", { # nolint: line_length_linter.
  # Newest first. Bruno owns the row since the execution sealed
  # 111111111111; Cinzia changed it, Bruno approved 222222222222, the round
  # passed the row to Cinzia and sealed it, owned_by below the seal.
  eventi <- eventi_finti(
    eseguita("222222222222"),
    passaggio("cinzia.rossi@ubep.unipd.it"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "approved_seal = '222222222222'"
    ),
    list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = "dag_name = 'centro-02'"
    ),
    eseguita("111111111111"),
    passaggio("bruno.verdi@ubep.unipd.it"),
    list(username = creatrice, details = "approved_seal = '111111111111'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    applicata
  )
  # Read with the creator, Bruno's approval would be a stranger's and
  # Cinzia's change would come back uncovered, holding the row again.
  expect_equal(
    log_uncovered_authors(eventi, "1", creatrice, channel_account = canale),
    character()
  )
  expect_equal(
    log_uncovered_authors(passata(), "1", creatrice, channel_account = canale),
    character()
  )
})

test_that("dopo il passaggio la revoca del creatore e' una revoca d'altri", {
  eventi <- passata(
    list(username = creatrice, details = "request_status = 'revoked'")
  )
  expect_true(
    log_revocation_only(eventi, "1", creatrice, channel_account = canale)
  )
})

test_that("seal_approved inoltra l'account del canale al log", {
  riga <- register_row()
  riga[["approved_seal"]] <- request_seal(riga)
  approva <- function(chi) {
    list(
      username = chi,
      details = paste0("approved_seal = '", riga[["approved_seal"]], "'")
    )
  }
  # Newest first. The round passed the row to Bruno, who approves its seal.
  eventi <- eventi_finti(
    approva("bruno.verdi@ubep.unipd.it"),
    passaggio("bruno.verdi@ubep.unipd.it"), applicata
  )
  # Only with the account is the passage believed and Bruno the owner.
  expect_true(seal_approved(riga, eventi, creatrice, channel_account = canale))
  expect_false(seal_approved(riga, eventi, creatrice))

  # Anna filed the row and approved its seal; before the round ever wrote on
  # it, Bruno imported owned_by alone. With the account his import is
  # ignored and Anna's approval stands.
  importata <- eventi_finti(
    approva(creatrice),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "owned_by = 'bruno.verdi@ubep.unipd.it'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  expect_true(
    seal_approved(riga, importata, creatrice, channel_account = canale)
  )
  expect_true(
    log_approval_stands(importata, "1", creatrice, channel_account = canale)
  )
})

# correzione 1
test_that("chi esce scrivendo durante il giro che passa la riga resta autore", {
  # Newest first. Bruno owns the row since 111111111111; Cinzia changed the
  # group, Bruno approved 222222222222, then wrote the group himself while
  # the round ran, and the round passed the row to Cinzia and sealed it.
  eventi <- eventi_finti(
    eseguita("222222222222"),
    passaggio("cinzia.rossi@ubep.unipd.it"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "dag_name = 'centro-99'"
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "approved_seal = '222222222222'"
    ),
    list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = "dag_name = 'centro-02'"
    ),
    eseguita("111111111111"),
    passaggio("bruno.verdi@ubep.unipd.it"),
    list(username = creatrice, details = "approved_seal = '111111111111'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    applicata
  )
  riga <- register_row(
    role_name = "read only", dag_name = "centro-99",
    applied_seal = "222222222222"
  )
  # Below the seal, his write reads as the value carried out: only the
  # stretch can name it, and only with the owner of today.
  expect_equal(
    log_pending_authors(
      eventi, "1", creatrice, channel_account = canale, current = riga
    ),
    "bruno.verdi@ubep.unipd.it"
  )
  expect_true(
    seal_needs_approval(riga, eventi, creatrice, channel_account = canale)
  )
  # An approval of the seal carried out does not release the version that
  # holds Bruno's group, even from Cinzia; her approval of this one does.
  vecchia <- riga
  vecchia[["approved_seal"]] <- "222222222222"
  sua <- rbind(
    eventi_finti(list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = "approved_seal = '222222222222'"
    )),
    eventi
  )
  expect_false(seal_approved(vecchia, sua, creatrice, channel_account = canale))
  nuova <- riga
  nuova[["approved_seal"]] <- request_seal(nuova)
  sua <- rbind(
    eventi_finti(list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = paste0("approved_seal = '", nuova[["approved_seal"]], "'")
    )),
    eventi
  )
  expect_true(seal_approved(nuova, sua, creatrice, channel_account = canale))
})

test_that("il tratto distingue il proprietario di allora da quello di oggi", {
  # Newest first. Bruno owns the row since 111111111111; Cinzia changed the
  # group and Davide the role, Bruno approved 222222222222 over both, and the
  # round passed the row to Davide and sealed it. Read with Davide, today's
  # owner, Bruno's approval would cover nothing and Cinzia would come back.
  eventi <- eventi_finti(
    eseguita("222222222222"),
    passaggio("davide.neri@ubep.unipd.it"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "approved_seal = '222222222222'"
    ),
    list(
      username = "davide.neri@ubep.unipd.it",
      details = "role_name = 'data entry'"
    ),
    list(
      username = "cinzia.rossi@ubep.unipd.it",
      details = "dag_name = 'centro-02'"
    ),
    eseguita("111111111111"),
    passaggio("bruno.verdi@ubep.unipd.it"),
    list(username = creatrice, details = "approved_seal = '111111111111'"),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    applicata
  )
  expect_equal(
    log_uncovered_authors(eventi, "1", creatrice, channel_account = canale),
    character()
  )
})

test_that("la modifica approvata ed eseguita passa la riga a chi l'ha scritta", { # nolint: line_length_linter.
  chi <- function(..., account = canale) {
    log_next_owner(
      eventi_finti(..., applicata), "1", creatrice,
      approvers = "it.prova@ubep.unipd.it", channel_account = account
    )
  }
  bruno <- "bruno.verdi@ubep.unipd.it"
  cinzia <- "cinzia.rossi@ubep.unipd.it"
  it <- "it.prova@ubep.unipd.it"
  ok <- list(username = creatrice, details = "approved_seal = 'x'")
  expect_equal(
    chi(ok, list(username = bruno, details = "role_name = 'a'")), bruno
  )
  # Without the configured account nobody passes the row.
  expect_equal(
    chi(ok, list(username = bruno, details = "role_name = 'a'"),
        account = NULL),
    creatrice
  )
  expect_equal(
    chi(list(username = creatrice, details = "role_name = 'a'")), creatrice
  )
  expect_equal(chi(ok, list(username = it, details = "dag_name = 'b'")), it)
  expect_equal(
    chi(ok, list(username = cinzia, details = "dag_name = 'b'"),
        list(username = bruno, details = "role_name = 'a'")),
    cinzia
  )
  expect_equal(
    chi(list(username = creatrice, details = "dag_name = 'b'"), ok,
        list(username = bruno, details = "role_name = 'a'")),
    creatrice
  )
})

test_that("una revoca, libera o approvata, non passa la riga", {
  revoca <- list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "request_status = 'revoked'"
  )
  ok <- list(username = creatrice, details = "approved_seal = 'x'")
  expect_equal(
    log_next_owner(
      eventi_finti(revoca, applicata), "1", creatrice, channel_account = canale
    ),
    creatrice
  )
  expect_equal(
    log_next_owner(
      eventi_finti(ok, revoca, applicata), "1", creatrice,
      channel_account = canale
    ),
    creatrice
  )
})

test_that("chi ha scritto solo la revoca non prende la riga di un altro", {
  revoca <- list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "request_status = 'revoked'"
  )
  cinzia <- list(
    username = "cinzia.rossi@ubep.unipd.it", details = "dag_name = 'b'"
  )
  ok <- list(username = creatrice, details = "approved_seal = 'x'")
  # Bruno writes last, but only the withdrawal: the row goes to Cinzia.
  expect_equal(
    log_next_owner(
      eventi_finti(ok, revoca, cinzia, applicata), "1", creatrice,
      channel_account = canale
    ),
    "cinzia.rossi@ubep.unipd.it"
  )
  # Bruno also changed the role in the same stretch: not a withdrawal alone.
  expect_equal(
    log_next_owner(
      eventi_finti(
        ok, revoca, cinzia,
        list(
          username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'a'"
        ),
        applicata
      ),
      "1", creatrice, channel_account = canale
    ),
    "bruno.verdi@ubep.unipd.it"
  )
})

test_that("una modifica scoperta sotto il sigillo non e' una revoca", {
  revoca <- list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "request_status = 'revoked'"
  )
  ok <- list(username = creatrice, details = "approved_seal = 'x'")
  chi <- function(sotto) {
    log_next_owner(
      eventi_finti(
        ok, revoca, applicata,
        list(username = sotto, details = "role_name = 'a'")
      ),
      "1", creatrice, channel_account = canale
    )
  }
  # Cinzia's change below the seal is in the version carried out; Bruno only
  # withdrew above it.
  expect_equal(
    chi("cinzia.rossi@ubep.unipd.it"), "cinzia.rossi@ubep.unipd.it"
  )
  # Bruno's own change below the seal makes him more than a withdrawal.
  expect_equal(chi("bruno.verdi@ubep.unipd.it"), "bruno.verdi@ubep.unipd.it")
})

test_that("dopo un passaggio la riga passa ancora a chi scrive per ultimo", {
  eventi <- passata(
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "approved_seal = 'x'"
    ),
    list(username = "cinzia.rossi@ubep.unipd.it", details = "dag_name = 'b'")
  )
  expect_equal(
    log_next_owner(eventi, "1", creatrice, channel_account = canale),
    "cinzia.rossi@ubep.unipd.it"
  )
})

test_that("un log che non dice gli autori non stabilisce il proprietario", {
  eventi <- eventi_finti(
    list(username = "", details = "role_name = 'a'"), applicata
  )
  # The owner is known: it is the authors the log cannot name.
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
  expect_true(
    is.na(log_next_owner(eventi, "1", creatrice, channel_account = canale))
  )
})

test_that("con l'account configurato un altro che scrive i campi del canale e' solo un autore", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  eventi <- eventi_finti(
    list(
      username = bruno, details = "role_name = 'read only', outcome = 'applied'"
    ),
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    applicata
  )
  # Without the account two accounts write the channel's fields and nobody
  # can be named; with it, Bruno's change of the role is his, as any other.
  expect_true(is.na(log_change_authors(eventi, "1")))
  expect_equal(
    log_change_authors(eventi, "1", channel_account = canale),
    c(bruno, creatrice)
  )
})

test_that("un referente che importa outcome e owned_by su una riga eseguita non la ferma", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  # Newest first. A referent imports a CSV that carries the channel's
  # columns, with values of its own, over a row the round applied.
  eventi <- eventi_finti(
    list(
      username = bruno, timestamp = "2026-10-02 09:00",
      details = paste0("outcome = 'held', owned_by = '", bruno, "'")
    ),
    applicata
  )
  # The owner stays, nobody changed what the row asks for, and the
  # execution keeps its date.
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
  expect_equal(
    log_pending_authors(eventi, "1", creatrice, channel_account = canale),
    character()
  )
  expect_equal(
    log_next_owner(eventi, "1", creatrice, channel_account = canale), creatrice
  )
  expect_equal(report_executions(eventi, "1", canale), "2026-09-01 02:45")
  # Without the account the channel cannot be told apart from the referent.
  expect_true(is.na(log_owner(eventi, "1", creatrice)))
})

test_that("con due account configurati le scritture del vecchio restano del canale", { # nolint: line_length_linter.
  vecchio <- "svc-canale-vecchio"
  bruno <- "bruno.verdi@ubep.unipd.it"
  dal_vecchio <- function(evento) {
    utils::modifyList(evento, list(username = vecchio))
  }
  # Newest first. The token's old account passed the row to Bruno and sealed
  # it, then wrote back the username on a round that held the row.
  eventi <- eventi_finti(
    dal_vecchio(list(
      action = "Update record (API) 1",
      details = "username = 'mario.rossi@ubep.unipd.it'"
    )),
    dal_vecchio(applicata),
    dal_vecchio(passaggio(bruno))
  )
  entrambi <- c(canale, " SVC-Canale-Vecchio ")
  expect_setequal(
    log_channel_accounts(eventi, "1", entrambi), c(canale, vecchio)
  )
  expect_equal(log_owner(eventi, "1", creatrice, entrambi), bruno)
  expect_equal(
    log_change_authors(eventi, "1", channel_account = entrambi), character()
  )
  # With the new account alone, the old one is another account: its passage
  # is ignored, and its write of an intent field is a change of its own.
  expect_equal(log_owner(eventi, "1", creatrice, canale), creatrice)
  expect_equal(
    log_change_authors(eventi, "1", channel_account = canale), vecchio
  )
})

test_that("l'account del canale non ammette un elenco vuoto o voci vuote", {
  eventi <- eventi_finti(applicata)
  for (account in list(character(), "", c(canale, ""), c(canale, "  "),
                       c(canale, NA), 1L)) {
    expect_error(
      log_channel_accounts(eventi, "1", account), "channel_account",
      info = format(account)
    )
  }
})

# A seal written by another account is not an execution: with the account
# configured, the last execution is the channel's newest write of the seal.
sigillo_di <- function(chi, details = "applied_seal = 'ffffffffffff'") {
  list(username = chi, details = details)
}

test_that("un sigillo scritto da un altro account non nasconde la sua modifica", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  # Newest first. Bruno writes the role and a seal of his own, in one event
  # or in two.
  insieme <- eventi_finti(
    sigillo_di(
      bruno, "role_name = 'read only', applied_seal = 'ffffffffffff'"
    ),
    applicata
  )
  separati <- eventi_finti(
    sigillo_di(bruno),
    list(username = bruno, details = "role_name = 'read only'"),
    applicata
  )
  for (eventi in list(insieme, separati)) {
    expect_equal(
      log_change_authors(eventi, "1", channel_account = canale), bruno
    )
    expect_equal(
      log_pending_authors(eventi, "1", creatrice, channel_account = canale),
      bruno
    )
    expect_equal(
      log_uncovered_authors(eventi, "1", creatrice, channel_account = canale),
      character()
    )
  }
  # Without the account Bruno is a second writer of the channel's fields.
  expect_true(is.na(log_change_authors(insieme, "1")))
})

test_that("un sigillo scritto da un altro account non spende un'approvazione", {
  bruno <- "bruno.verdi@ubep.unipd.it"
  # Newest first. Bruno changed the role, Anna approved, and Bruno then
  # wrote a seal: it is no execution, and Anna's approval still stands.
  eventi <- eventi_finti(
    sigillo_di(bruno),
    list(username = creatrice, details = "approved_seal = 'x'"),
    list(username = bruno, details = "role_name = 'read only'"),
    applicata
  )
  expect_true(
    log_approval_stands(eventi, "1", creatrice, channel_account = canale)
  )
})

test_that("un sigillo scritto da un altro account non toglie il passaggio a chi ha cambiato", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  ok <- list(username = creatrice, details = "approved_seal = 'x'")
  eventi <- eventi_finti(
    ok,
    sigillo_di(
      bruno, "role_name = 'read only', applied_seal = 'ffffffffffff'"
    ),
    applicata
  )
  expect_equal(
    log_next_owner(eventi, "1", creatrice, channel_account = canale), bruno
  )
})

test_that("un sigillo scritto da un altro account non nasconde la sua revoca", {
  bruno <- "bruno.verdi@ubep.unipd.it"
  eventi <- eventi_finti(
    sigillo_di(
      bruno, "request_status = 'revoked', applied_seal = 'ffffffffffff'"
    ),
    applicata
  )
  expect_true(
    log_revocation_only(eventi, "1", creatrice, channel_account = canale)
  )
})

test_that("il sigillo creduto e' l'ultimo scritto dal canale", {
  bruno <- "bruno.verdi@ubep.unipd.it"
  eventi <- eventi_finti(sigillo_di(bruno), applicata)
  expect_equal(log_channel_seal(eventi, "1", canale), "000000000000")
  expect_equal(
    log_channel_seal(eventi, "1", c("SVC-Canale-Ubep", "svc-vecchio")),
    "000000000000"
  )
  # Never sealed by the channel: a row never carried out.
  expect_equal(
    log_channel_seal(eventi_finti(sigillo_di(bruno)), "1", canale), ""
  )
  expect_error(log_channel_seal(eventi, "1", NULL))
})

test_that("il canale configurato e' assente solo da un registro gia' sigillato", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  sigillato <- eventi_finti(
    list(username = bruno, details = "role_name = 'read only'"), applicata
  )
  expect_false(log_channel_absent(sigillato, canale))
  expect_false(
    log_channel_absent(sigillato, c("svc-nuovo", "SVC-Canale-Ubep"))
  )
  expect_true(log_channel_absent(sigillato, "svc-nuovo"))
  # Nothing sealed yet: no channel to have seen.
  nuovo <- eventi_finti(list(username = bruno, details = "role_name = 'x'"))
  expect_false(log_channel_absent(nuovo, "svc-nuovo"))
  expect_error(log_channel_absent(sigillato, NULL))
})

test_that("un'esecuzione ha la forma della porta dei sigilli, non un valore che la cita", { # nolint: line_length_linter.
  bruno <- "bruno.verdi@ubep.unipd.it"
  # Newest first. An outcome of the channel whose `applied_as` holds the
  # text of a seal, read back from a group name somebody chose; below it,
  # Bruno's change of the role, and the round's real execution.
  citazione <- list(
    username = canale, action = "Update record (API) 1",
    details = paste0(
      "outcome = 'applied', applied_as = 'role_name=data entry; ",
      "dag_name=applied_seal = 'ffffffffffff'; expiration='"
    )
  )
  eventi <- eventi_finti(
    citazione, list(username = bruno, details = "role_name = 'read only'"),
    applicata
  )
  # The outcome executed nothing: the seal believed is the door's, and
  # Bruno's change still stands above the last execution.
  expect_equal(log_channel_seal(eventi, "1", canale), "000000000000")
  expect_equal(log_change_authors(eventi, "1", channel_account = canale), bruno)
  # The door's own forms: the seal with its state, or the seal alone.
  for (porta in c("applied_seal = 'aaaaaaaaaaaa', seal_state = 'approved'",
                  "seal_state = 'intact', applied_seal = 'aaaaaaaaaaaa'",
                  "applied_seal = 'aaaaaaaaaaaa'")) {
    sigillata <- eventi_finti(
      list(username = canale, details = porta), applicata
    )
    expect_equal(
      log_channel_seal(sigillata, "1", canale), "aaaaaaaaaaaa", info = porta
    )
  }
})

# Newest first, below what each test adds on top: the round sealed Anna's own
# change of the role with 222222222222, and Cinzia wrote the role while that
# round ran, so below its seal, with no approval above her write.
scoperta <- function(...) {
  eventi_finti(
    ...,
    eseguita("222222222222"),
    list(
      username = "cinzia.rossi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    list(username = creatrice, details = "role_name = 'read only'"),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
}

test_that("una scrittura scoperta che il proprietario riscrive non conta piu'", { # nolint: line_length_linter.
  cinzia <- "cinzia.rossi@ubep.unipd.it"
  # Anna changes the role and puts it back to the value carried out, so the
  # row matches the seal again and no round seals it anew; then she revokes.
  eventi <- scoperta(
    list(username = creatrice, details = "request_status = 'revoked'"),
    list(username = creatrice, details = "role_name = 'read only'"),
    list(username = creatrice, details = "role_name = 'zz'")
  )
  revocata <- register_row(role_name = "read only", request_status = "revoked")
  for (account in list(NULL, canale)) {
    # While her write is still in the row, Cinzia is uncovered.
    expect_equal(
      log_uncovered_authors(
        scoperta(), "1", creatrice, channel_account = account
      ),
      cinzia
    )
    # Written over by Anna, it is no longer part of what the round carries
    # out: read as before, it would stay uncovered for good, and the gate
    # would ask Cinzia's rights for Anna's own revocation.
    expect_equal(
      log_uncovered_authors(eventi, "1", creatrice, channel_account = account),
      character()
    )
    autori <- log_pending_authors(
      eventi, "1", creatrice, channel_account = account, current = revocata
    )
    expect_equal(autori, creatrice)
    expect_false(change_needs_approval(autori, creatrice))
  }
})

test_that("chi riscrive sopra il sigillo il valore di una scrittura scoperta ne e' autore", { # nolint: line_length_linter.
  davide <- "davide.neri@ubep.unipd.it"
  riga <- register_row(role_name = "admin")
  # Above the seal Davide moves the role and brings it to Cinzia's value,
  # over his own move or over Anna's.
  for (prima in c(davide, creatrice)) {
    eventi <- scoperta(
      list(username = davide, details = "role_name = 'admin'"),
      list(username = prima, details = "role_name = 'zz'")
    )
    for (account in list(NULL, canale)) {
      # Cinzia's write is no longer the row's, and the value below the seal
      # is hers, which no execution carried out: it is not the value carried
      # out, so Davide's write counts.
      expect_equal(
        log_uncovered_authors(
          eventi, "1", creatrice, channel_account = account
        ),
        character()
      )
      expect_equal(
        log_pending_authors(
          eventi, "1", creatrice, channel_account = account, current = riga
        ),
        davide
      )
    }
  }
  # Covered by Anna's approval, Cinzia's value was carried out with her
  # leave: a field brought back to it names nobody.
  coperta <- eventi_finti(
    list(username = davide, details = "role_name = 'admin'"),
    list(username = davide, details = "role_name = 'zz'"),
    eseguita("222222222222"),
    list(username = creatrice, details = "approved_seal = '222222222222'"),
    list(
      username = "cinzia.rossi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    applicata
  )
  expect_equal(
    log_pending_authors(
      coperta, "1", creatrice, channel_account = canale, current = riga
    ),
    character()
  )
})


# A record id used twice, newest first as REDCap answers. Id 1 was a field
# test: created, applied by the round, and changed by Bruno after its seal.
# The register was emptied on 2026-09-01, and the id came back as a request
# Anna filed. `...` is what happened to her row after it was created, newest
# first; `eseguita` says whether the round has applied it.
id_riusato <- function(..., eseguita = TRUE, cancellazione = "",
                       canale_prima = "svc-canale-ubep") {
  nuova <- c(
    list(...),
    if (eseguita) list(applicata),
    list(list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    ))
  )
  vecchia <- list(
    list(
      username = "amministratore.prova@ubep.unipd.it",
      action = "Delete record 1", details = cancellazione
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    list(
      username = canale_prima, action = "Update record (API) 1",
      details = "outcome = 'applied', applied_seal = 'eeeeeeeeeeee'"
    ),
    list(
      username = "collaudo.prova@ubep.unipd.it", action = "Create record 1",
      details = "record_id = '1', role_name = 'read only'"
    )
  )
  do.call(eventi_finti, c(nuova, vecchia))
}


test_that("la vita attuale di una riga comincia dalla sua ultima creazione", {
  # eval
  vita <- log_current_life(id_riusato())
  importata <- log_current_life(eventi_finti(
    list(username = creatrice, details = "role_name = 'read only'"),
    list(username = creatrice, action = "Create record (import) 1"),
    list(username = "collaudo.prova@ubep.unipd.it", action = "Create record 1")
  ))

  # test
  # The creation is the first event of the row that stands now, and stays.
  # What is below it, the deletion included, belonged to another row.
  expect_equal(vita[["action"]], c("Update record (API) 1", "Create record 1"))
  expect_equal(vita[["username"]], c("svc-canale-ubep", creatrice))
  # The same act from an import, measured on 2026-09-02.
  expect_equal(importata[["username"]], c(creatrice, creatrice))
})


test_that("una riga a vita unica si legge come prima", {
  # eval
  # The shape every log in this file had before ids were reused: one
  # creation, at the bottom.
  eventi <- eventi_finti(
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    applicata,
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "role_name = 'read only'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  creata <- eventi_finti(list(
    username = creatrice, action = "Create record 1",
    details = "record_id = '1', role_name = 'data entry'"
  ))

  # test
  # Nothing is cut, so every reader answers as it did before the cut.
  expect_identical(log_current_life(eventi), eventi)
  expect_identical(log_current_life(creata), creata)
  expect_equal(
    log_pending_authors(eventi, "1", creatrice),
    c(creatrice, "bruno.verdi@ubep.unipd.it")
  )
  # A row only created has its creator for author, and that is no change
  # anybody else made.
  expect_equal(log_pending_authors(creata, "1", creatrice), creatrice)
  expect_false(change_needs_approval(creatrice, creatrice, sealed = FALSE))
})


test_that("un log senza creazione si legge intero, anche con una cancellazione", { # nolint: line_length_linter.
  # eval
  # The wording of a deletion was never measured. An event that reads like
  # one, inside the row that stands now, must not cut it: below it may stand
  # a change by somebody else, and cut there that change would be carried
  # out with nobody asked.
  in_mezzo <- eventi_finti(
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    list(
      username = "amministratore.prova@ubep.unipd.it",
      action = "Delete record 1", details = ""
    ),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "role_name = 'admin'"
    ),
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  # And a log that does not hold the creation of the row that stands now,
  # or holds no creation at all, the deletion still there: purged, or
  # worded in a way nobody measured. It is read whole, as before the cut.
  senza_la_nuova <- id_riusato()[-2L, , drop = FALSE]
  senza_creazioni <- id_riusato()[-c(2L, 6L), , drop = FALSE]

  # test
  expect_identical(log_current_life(in_mezzo), in_mezzo)
  expect_true(change_needs_approval(
    log_pending_authors(in_mezzo, "1", creatrice), creatrice
  ))
  expect_identical(log_current_life(senza_la_nuova), senza_la_nuova)
  expect_identical(log_current_life(senza_creazioni), senza_creazioni)
})


test_that("una riga con l'id riusato non eredita gli autori della vita di prima", { # nolint: line_length_linter.
  # eval, test
  # Bruno changed the field test after its seal, and nobody approved it. The
  # round never carried that out, and never will: the row is gone. Read as
  # part of Anna's row, it stood in the stretch below her first execution
  # and held every change she made to her own request. With the deletion
  # logged with or without its details.
  for (cancellazione in c("", "record_id = '1'")) {
    applicata_ora <- id_riusato(cancellazione = cancellazione)
    expect_equal(log_change_authors(applicata_ora, "1"), character())
    expect_equal(
      log_uncovered_authors(applicata_ora, "1", creatrice), character()
    )
    expect_equal(
      log_pending_authors(applicata_ora, "1", creatrice), character()
    )

    # Anna changes her applied request: the change is hers alone.
    cambiata <- id_riusato(
      list(username = creatrice, details = "expiration = '2027-01-31'"),
      cancellazione = cancellazione
    )
    autori <- log_pending_authors(cambiata, "1", creatrice)
    expect_equal(autori, creatrice)
    expect_false(change_needs_approval(autori, creatrice))

    # A manager revokes it: still a revocation and nothing else.
    revocata <- id_riusato(
      list(
        username = "cinzia.rossi@ubep.unipd.it",
        details = "request_status = 'revoked'"
      ),
      cancellazione = cancellazione
    )
    expect_true(log_revocation_only(revocata, "1", creatrice))
  }
})


test_that("una richiesta nuova con l'id riusato e non ancora eseguita non aspetta nessuno", { # nolint: line_length_linter.
  # eval
  nuova <- id_riusato(eseguita = FALSE)

  # test
  # Before the cut: Anna, Bruno and whoever ran the field test, and the first
  # real request after the register was emptied held on its first round.
  autori <- log_pending_authors(nuova, "1", creatrice)
  expect_equal(autori, creatrice)
  expect_false(change_needs_approval(autori, creatrice, sealed = FALSE))
})


test_that("un'altra utenza che serviva la vita di prima non rende ignoto l'autore", { # nolint: line_length_linter.
  # eval
  # The field test ran under a different token, so the channel's fields were
  # written by a second account. Counted on the whole log, two accounts
  # write what only the channel writes, and nobody can be named.
  eventi <- id_riusato(
    list(username = creatrice, details = "expiration = '2027-01-31'"),
    canale_prima = "svc-collaudo-prova"
  )

  # test
  expect_equal(log_channel_accounts(eventi, "1"), "svc-canale-ubep")
  expect_equal(log_pending_authors(eventi, "1", creatrice), creatrice)
})


test_that("una modifica di un altro nella vita attuale ferma ancora la riga", { # nolint: line_length_linter.
  # eval
  bruno <- "bruno.verdi@ubep.unipd.it"
  cambio <- list(username = bruno, details = "role_name = 'admin'")

  # test
  # The cut takes away another row's history and nothing of this one's.
  # After the round applied Anna's row:
  dopo <- id_riusato(cambio)
  expect_equal(log_pending_authors(dopo, "1", creatrice), bruno)
  expect_true(change_needs_approval(
    log_pending_authors(dopo, "1", creatrice), creatrice
  ))

  # while the round was applying it, below its first seal and above the
  # creation, with no approval of Anna's:
  durante <- id_riusato()
  durante <- rbind(durante[1L, ], eventi_finti(cambio), durante[-1L, ])
  expect_equal(log_uncovered_authors(durante, "1", creatrice), bruno)
  expect_true(change_needs_approval(
    log_pending_authors(durante, "1", creatrice), creatrice
  ))

  # and before the round ever applied it.
  prima <- id_riusato(cambio, eseguita = FALSE)
  expect_equal(log_pending_authors(prima, "1", creatrice), c(bruno, creatrice))
  expect_true(change_needs_approval(
    log_pending_authors(prima, "1", creatrice), creatrice, sealed = FALSE
  ))
})


test_that("owner_payload porta il proprietario e nient'altro", {
  corpo <- owner_payload("1", "bruno.verdi@ubep.unipd.it")
  expect_equal(names(corpo), c("record_id", "owned_by"))
  expect_error(owner_payload("1", ""))
  expect_error(owner_payload("1", NA_character_))
})


# The log of a row in collision, newest first: Anna filed it, and the round
# wrote its verdict with the proposal it had made, signed by the account that
# holds its token. `sopra` stands above the round's write, `sotto` between the
# creation and the round's write.
collisione <- function(sopra = list(), sotto = list(),
                       proposta = "mario.rossi.2@ubep.unipd.it") {
  do.call(eventi_finti, c(
    sopra,
    list(list(
      username = "svc-canale-ubep", action = "Update record (API) 1",
      details = paste0(
        "username = '", proposta, "', identity = 'collision'"
      )
    )),
    sotto,
    list(list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', first_name = 'Mario', last_name = 'Rossi'"
    ))
  ))
}


risposta <- function(chi = creatrice,
                     valore = "mario.rossi.2@ubep.unipd.it") {
  list(username = chi, details = paste0("distinct_username = '", valore, "'"))
}


test_that("la risposta di un altro referente su una riga mai eseguita aspetta il proprietario", { # nolint: line_length_linter.
  # eval
  eventi <- collisione(sopra = list(risposta("bruno.verdi@ubep.unipd.it")))
  autori <- log_pending_authors(
    eventi, "1", creatrice, channel_account = "svc-canale-ubep",
    current = register_row(
      username = "mario.rossi.2@ubep.unipd.it",
      distinct_username = "mario.rossi.2@ubep.unipd.it"
    )
  )

  # test
  # The answer is an intent field, and whoever writes it is an author of the
  # row: an account would be made on the word of somebody the row does not
  # answer to. Anna stays an author for the fields she wrote at the creation.
  expect_equal(autori, c("bruno.verdi@ubep.unipd.it", creatrice))
  expect_true(change_needs_approval(autori, creatrice, sealed = FALSE))
})


test_that("una risposta scritta prima della proposta non vale", {
  # eval
  # Filled in when the row was filed, before anybody knew the composed name
  # was taken: whoever knows the convention of the suffixes can guess the
  # proposal without having looked at who holds the name.
  eventi <- collisione(sotto = list(risposta()))

  # test
  expect_false(log_answer_stands(
    eventi, "1", "mario.rossi.2@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
  expect_false(log_answer_stands(eventi, "1", "mario.rossi.2@ubep.unipd.it"))
})


test_that("una risposta scritta dopo la proposta vale", {
  # eval
  eventi <- collisione(sopra = list(risposta()))

  # test
  # Above the round's write of the proposal, folded as the proposal is folded.
  # Without the configured account the channel is the account that wrote
  # the verdict.
  expect_true(log_answer_stands(
    eventi, "1", " Mario.Rossi.2@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
  expect_true(log_answer_stands(eventi, "1", "mario.rossi.2@ubep.unipd.it"))
  # A proposal the channel never wrote, or written by somebody else, is no
  # question the answer could have come after.
  expect_false(log_answer_stands(
    eventi, "1", "mario.rossi.3@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
  expect_false(log_answer_stands(
    eventi, "1", "mario.rossi.2@ubep.unipd.it",
    channel_account = "un-altro-canale"
  ))
  # Nor is a log that holds no answer at all.
  expect_false(log_answer_stands(
    collisione(), "1", "mario.rossi.2@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
})


test_that("una risposta alla proposta di prima non vale per quella nuova", {
  # eval
  # The referent answered `.2`; then `.2` was taken, and the round wrote `.3`.
  prima <- collisione(
    sopra = list(
      list(
        username = "svc-canale-ubep", action = "Update record (API) 1",
        details = "username = 'mario.rossi.3@ubep.unipd.it'"
      ),
      risposta()
    )
  )
  # And then the referent pasted the new one.
  dopo <- rbind(
    eventi_finti(risposta(valore = "mario.rossi.3@ubep.unipd.it")), prima
  )

  # test
  expect_false(log_answer_stands(
    prima, "1", "mario.rossi.3@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
  expect_true(log_answer_stands(
    dopo, "1", "mario.rossi.3@ubep.unipd.it",
    channel_account = "svc-canale-ubep"
  ))
})


# The seal of a version of row 1: every intent field empty but the ones
# given, as `log_executed_row()` rebuilds a version from a log that never
# wrote them. The seal the channel would have written on it.
sigillo_versione <- function(..., record_id = "1") {
  campi <- setdiff(register_intent_fields(), "record_id")
  versione <- stats::setNames(as.list(rep("", length(campi))), campi)
  versione <- utils::modifyList(versione, list(...))
  request_seal(as.data.frame(
    c(list(record_id = record_id), versione), stringsAsFactors = FALSE
  ))
}

# The version the creation of `eseguita_su()` and its identity door hold.
versione_creata <- function(...) {
  do.call(sigillo_versione, utils::modifyList(
    list(
      server = "edc10", project_id = "9003",
      username = "mario.rossi@ubep.unipd.it", first_name = "Mario",
      last_name = "Rossi", contact_email = "mario.rossi@example.org",
      role_name = "data entry", request_status = "active"
    ),
    list(...)
  ))
}

# A row Anna filed for Mario on edc10, project 9003, that the round resolved
# and carried out, newest first: the seals door's event, the identity door's
# write of the username below it, and the creation at the bottom, carrying
# the fields as REDCap logs them, `campo = 'valore'`. The seal is the one of
# that version, as the channel writes it.
eseguita_su <- function(...,
                        username = "mario.rossi@ubep.unipd.it",
                        sigillo = versione_creata(username = username)) {
  eventi_finti(
    ...,
    list(
      username = canale, action = "Update record (API) 1",
      details = paste0(
        "applied_seal = '", sigillo, "', seal_state = 'intact'"
      )
    ),
    list(
      username = canale, action = "Update record (API) 1",
      details = paste0("username = '", username, "', identity = 'existing'")
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = paste0(
        "record_id = '1', server = 'edc10', project_id = '9003', ",
        "first_name = 'Mario', last_name = 'Rossi', ",
        "contact_email = 'mario.rossi@example.org', role_name = 'data entry', ",
        "request_status = 'active'"
      )
    )
  )
}

# The pair carried out, from the version the seal verifies; `NA` where there
# is none.
eseguiti_dal_log <- function(eventi, account = canale,
                             campi = c("server", "project_id", "username")) {
  versione <- log_executed_row(eventi, "1", account)
  vapply(campi, function(campo) {
    if (is.null(versione)) NA_character_ else versione[["row"]][[campo]]
  }, character(1))
}

test_that("i valori eseguiti sono quelli sotto l'ultimo sigillo del canale", {
  # eval
  # Above the seal Bruno moved the row to edc12 and project 9004.
  eventi <- eseguita_su(list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "server = 'edc12', project_id = '9004'"
  ))

  # test
  # What was carried out is what stands below the channel's last seal: the
  # creation for the pair, the identity door for the person. A write above
  # it is a change, not what was carried out.
  for (account in list(NULL, canale)) {
    expect_equal(
      eseguiti_dal_log(eventi, account),
      c(
        server = "edc10", project_id = "9003",
        username = "mario.rossi@ubep.unipd.it"
      )
    )
  }
})


test_that("senza un sigillo del canale non c'e' un valore eseguito", {
  # eval
  mai <- eventi_finti(list(
    username = creatrice, action = "Create record 1",
    details = "record_id = '1', server = 'edc10', project_id = '9003'"
  ))
  importato <- rbind(
    eventi_finti(list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "applied_seal = '000000000000', seal_state = 'intact'"
    )),
    mai
  )

  # test
  # A row the channel never sealed is a row never carried out, whatever the
  # field holds; a seal a referent imported carried out nothing.
  expect_true(all(is.na(eseguiti_dal_log(mai, NULL))))
  expect_true(all(is.na(
    eseguiti_dal_log(importato)
  )))
})


test_that("un nome utente eseguito con l'apostrofo si legge intero", {
  # eval
  eventi <- eseguita_su(username = "luca.d'amico@ubep.unipd.it")

  # test
  # Cut at the first apostrophe it would read `luca.d`, and every round would
  # find a username different from the one carried out.
  expect_equal(
    eseguiti_dal_log(eventi)[[
      "username"
    ]],
    "luca.d'amico@ubep.unipd.it"
  )
})


test_that("un campo che il log non porta sotto il sigillo e' ignoto", {
  # eval
  eventi <- eventi_finti(
    applicata,
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1'"
    )
  )

  # test
  expect_true(all(is.na(
    eseguiti_dal_log(eventi)
  )))
})


test_that("una scrittura fatta durante il giro non e' il valore eseguito", {
  # eval
  # Cinzia wrote the server while the round that sealed the row ran: below
  # its seal, above the reading. The round carried out the value it had
  # read, the creation's, and sealed that.
  eventi <- eventi_finti(
    eseguita(sigillo_versione(
      server = "edc10", project_id = "9003",
      username = "mario.rossi@ubep.unipd.it"
    )),
    list(
      username = "cinzia.rossi@ubep.unipd.it", details = "server = 'edc12'"
    ),
    list(
      username = canale, action = "Update record (API) 1",
      details = "username = 'mario.rossi@ubep.unipd.it', identity = 'existing'"
    ),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', server = 'edc10', project_id = '9003'"
    )
  )

  # test
  expect_equal(
    eseguiti_dal_log(eventi)[[
      "server"
    ]],
    "edc10"
  )
})


eseguiti <- c(
  server = "edc10", project_id = "9003",
  username = "mario.rossi@ubep.unipd.it"
)
ora <- function(...) {
  utils::modifyList(list(server = "edc10", project_id = "9003"), list(...))
}

test_that("istanza o progetto diversi da quelli eseguiti cambiano la coppia", {
  # test
  # Decided on 2026-11-09: a row the channel carried out does not change its
  # pair, whoever wrote the change. `09003` is the project `9003`.
  spostata <- pair_change(
    eseguiti, ora(server = "edc12"), "mario.rossi@ubep.unipd.it", FALSE, FALSE
  )
  expect_equal(spostata[["code"]], "DATO_COPPIA_CAMBIATA")
  expect_equal(spostata[["changed"]], "server")
  expect_equal(
    pair_change(
      eseguiti, ora(project_id = "9004"), "mario.rossi@ubep.unipd.it",
      FALSE, FALSE
    )[["changed"]],
    "project_id"
  )
  expect_equal(
    pair_change(
      eseguiti, ora(project_id = " 09003 "), "mario.rossi@ubep.unipd.it",
      FALSE, FALSE
    )[["code"]],
    ""
  )
})


test_that("un'altra persona scritta da un referente cambia la coppia", {
  # test
  # The person fields written by somebody, resolved to another account or to
  # somebody to create: the referent moved the row to another person.
  expect_equal(
    pair_change(
      eseguiti, ora(), "giulia.verdi@ubep.unipd.it", FALSE, TRUE
    )[["changed"]],
    "person"
  )
  expect_equal(
    pair_change(eseguiti, ora(), "", TRUE, TRUE)[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  # An author the log cannot name is a write all the same.
  expect_equal(
    pair_change(eseguiti, ora(), "", TRUE, NA)[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  # The same person, written again: nothing moved.
  expect_equal(
    pair_change(
      eseguiti, ora(), "Mario.Rossi@ubep.unipd.it", FALSE, TRUE
    )[["code"]],
    ""
  )
})


test_that("un account cambiato su Entra senza scritture ferma la riga per IT", {
  # test
  # Renamed, deleted or renamed in its first or last name on Entra, with
  # nobody writing the person in the row: the round does not move a row it
  # carried out, nor makes somebody for it, and the cause is IT's.
  rinominato <- pair_change(
    eseguiti, ora(), "mario.rossi.2@ubep.unipd.it", FALSE, FALSE
  )
  expect_equal(rinominato[["code"]], "TRASPORTO_IDENTITA_CAMBIATA")
  expect_equal(
    pair_change(eseguiti, ora(), "", TRUE, FALSE)[["code"]],
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  # A creation is never allowed on such a row, even when the log does not
  # say which username was carried out.
  ignoti <- eseguiti
  ignoti[["username"]] <- NA_character_
  expect_equal(
    pair_change(ignoti, ora(), "", TRUE, FALSE)[["code"]],
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  # A resolution that names nobody (ambiguous, a collision not answered) is
  # left to the identity's own code; an unknown username carried out decides
  # nothing.
  expect_equal(pair_change(eseguiti, ora(), "", FALSE, TRUE)[["code"]], "")
  expect_equal(
    pair_change(
      ignoti, ora(), "mario.rossi.2@ubep.unipd.it", FALSE, FALSE
    )[["code"]],
    ""
  )
  # The pair, when it moved too, comes first: it is the referent's to undo.
  expect_equal(
    pair_change(
      eseguiti, ora(server = "edc12"), "mario.rossi.2@ubep.unipd.it",
      FALSE, FALSE
    )[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
})


test_that("una revoca su una persona che il tenant non tiene piu' non e' un cambio", { # nolint: line_length_linter.
  # test
  # Decided on 2026-11-10: nobody to take the access from, nobody to create,
  # and the row closes before the instances as it did. Written by a
  # referent, the person moved all the same; a pair that moved still stops.
  expect_equal(
    pair_change(eseguiti, ora(), "", TRUE, FALSE, revoked = TRUE)[["code"]],
    ""
  )
  expect_equal(
    pair_change(eseguiti, ora(), "", TRUE, TRUE, revoked = TRUE)[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  expect_equal(
    pair_change(
      eseguiti, ora(server = "edc12"), "", TRUE, FALSE, revoked = TRUE
    )[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  # Another account that exists is no closing: revoking it would take away
  # an access the row never gave.
  expect_equal(
    pair_change(
      eseguiti, ora(), "mario.rossi.2@ubep.unipd.it", FALSE, FALSE,
      revoked = TRUE
    )[["code"]],
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
})


test_that("un nome utente eseguito vuoto non e' un'altra persona", {
  # test
  # A revocation closed before anybody was resolved is sealed with an empty
  # username: the row was carried out for nobody, and the person born later
  # is not somebody it moved to.
  vuoto <- eseguiti
  vuoto[["username"]] <- ""
  expect_equal(
    pair_change(
      vuoto, ora(), "nadia.nuova@ubep.unipd.it", FALSE, FALSE,
      revoked = TRUE
    )[["code"]],
    ""
  )
})


test_that("seal_holds_but_revocation sees a revocation and nothing else", {
  # eval
  active <- register_row()
  revoked <- register_row(request_status = "revoked")
  carried <- request_seal(active)
  closed <- request_seal(revoked)
  register <- rbind(
    revoked,
    revoked,
    register_row(request_status = "revoked", role_name = "read only"),
    active,
    revoked,
    revoked
  )
  sealed <- c(carried, closed, carried, carried, "", closed)
  seals <- list(
    carried, c(closed, carried), carried, carried, character(), closed
  )
  holds <- seal_holds_but_revocation(register, sealed, seals)

  # test
  # Row 1: carried out while active, and the revocation is the one change
  # since. Row 2: the revocation was carried out too, and the seal has not
  # moved at all. Row 3: the role moved with it. Row 4 asks for no
  # revocation. Row 5 the channel never sealed. Row 6: the seal has not
  # moved, but the channel only ever sealed the row revoked: a request
  # withdrawn before its person was created, which never granted anything.
  expect_equal(holds, c(TRUE, TRUE, FALSE, FALSE, FALSE, FALSE))
})


test_that("log_channel_seals reads every seal of the channel, newest first", {
  # eval
  bruno <- "bruno.verdi@ubep.unipd.it"
  eventi <- eventi_finti(
    list(
      username = canale,
      details = "applied_seal = '111111111111', seal_state = 'intact'"
    ),
    sigillo_di(bruno),
    applicata
  )

  # test
  # The seal Bruno imported is not one of the channel's.
  expect_equal(
    log_channel_seals(eventi, "1", canale), c("111111111111", "000000000000")
  )
  expect_equal(log_channel_seals(eventi_finti(sigillo_di(bruno)), "1", canale),
               character())
  expect_error(log_channel_seals(eventi, "1", NULL))
})


# What the outcome door of the channel leaves in the log: *Read back as*
# names the role, the group and the last day inside its own value, in the
# form `round_applied_as()` writes. Measured on 2026-11-12 (M1b): events read
# as a write of `role_name`, on every row of the register.
letto_dal_canale <- function(scadenza = "", dopo = "") {
  list(
    username = canale, action = "Update record (API) 1",
    details = paste0(
      "outcome = 'applied', outcome_at = '2026-10-23 23:03', ",
      "applied_as = 'role_name=data entry; dag_name=centro-01; expiration=",
      scadenza, "'", dopo
    )
  )
}


test_that("un campo nominato dentro il valore di un altro non e' una scrittura", { # nolint: line_length_linter.
  # eval
  vuota <- eventi_finti(letto_dal_canale())
  piena <- eventi_finti(letto_dal_canale("2027-01-31"))
  seguita <- eventi_finti(letto_dal_canale(dopo = ", seal_state = 'intact'"))

  # test
  # REDCap writes `field = 'value'`, the fields apart by a comma: a field
  # name counts at the start of `details` or after that comma, never inside
  # the value of another field.
  for (eventi in list(vuota, piena, seguita)) {
    for (campo in c("role_name", "dag_name", "expiration")) {
      expect_false(log_wrote(eventi, campo), info = campo)
      expect_equal(log_value(eventi, campo), "", info = campo)
      expect_true(is.na(log_written_value(eventi, campo)), info = campo)
    }
    expect_true(log_wrote(eventi, "applied_as"))
    expect_true(log_wrote(eventi, "outcome"))
  }
  expect_equal(
    log_written_value(piena, "applied_as"),
    "role_name=data entry; dag_name=centro-01; expiration=2027-01-31"
  )
})


test_that("un campo scritto all'inizio o dopo la virgola si legge ancora", {
  # eval
  eventi <- eventi_finti(
    list(details = "role_name = 'read only', dag_name = 'centro-02'"),
    list(details = "record_id = '1',\nexpiration = '2027-01-31'"),
    list(details = "last_name = 'D'Angelo', username = 'mario.dangelo@ubep.unipd.it'"), # nolint: line_length_linter.
    list(details = "  role_name='data entry'")
  )

  # test
  expect_equal(log_wrote(eventi, "role_name"), c(TRUE, FALSE, FALSE, TRUE))
  expect_equal(log_wrote(eventi, "dag_name"), c(TRUE, FALSE, FALSE, FALSE))
  expect_equal(log_wrote(eventi, "expiration"), c(FALSE, TRUE, FALSE, FALSE))
  expect_equal(log_wrote(eventi, "username"), c(FALSE, FALSE, TRUE, FALSE))
  expect_equal(
    log_value(eventi, "role_name"), c("read only", "", "", "data entry")
  )
  expect_equal(log_value(eventi, "expiration"), c("", "2027-01-31", "", ""))
  expect_equal(
    log_written_value(eventi, "username"),
    c(NA, NA, "mario.dangelo@ubep.unipd.it", NA)
  )
  expect_equal(log_written_value(eventi, "last_name")[[3L]], "D'Angelo")
})


test_that("un ruolo riportato al valore eseguito non ha autore sopra un esito del canale", { # nolint: line_length_linter.
  # eval
  bruno <- "bruno.verdi@ubep.unipd.it"
  # Newest first: Bruno changed the role and brought it back; below the
  # seal, the outcome the same round wrote, then the creation.
  eventi <- eventi_finti(
    list(username = bruno, details = "role_name = 'data entry'"),
    list(username = bruno, details = "role_name = 'read only'"),
    eseguita("111111111111"),
    letto_dal_canale(),
    list(
      username = creatrice, action = "Create record 1",
      details = "record_id = '1', role_name = 'data entry'"
    )
  )
  autori <- function(ruolo) {
    log_change_authors(
      eventi, "1", fields = "role_name", channel_account = canale,
      current = register_row(role_name = ruolo), creator = creatrice
    )
  }

  # test
  # The value carried out is the creation's: the outcome only quotes it.
  # Read as the newest write below the seal, it made the value carried out
  # unknown, and Bruno the author of a change that is no longer in the row.
  expect_equal(autori("data entry"), character())
  expect_equal(autori("read only"), bruno)
})


# ---- The version carried out, rebuilt from the log, verified by the seal ----

# The identity door's write of the username, as the channel leaves it.
porta <- function(username = "mario.rossi@ubep.unipd.it") {
  list(
    username = canale, action = "Update record (API) 1",
    details = paste0("username = '", username, "', identity = 'existing'")
  )
}

# Anna's creation of the row, as REDCap logs it.
creazione <- list(
  username = creatrice, action = "Create record 1",
  details = paste0(
    "record_id = '1', server = 'edc10', project_id = '9003', ",
    "first_name = 'Mario', last_name = 'Rossi', ",
    "contact_email = 'mario.rossi@example.org', role_name = 'data entry', ",
    "request_status = 'active'"
  )
)


test_that("la versione eseguita si ricostruisce dal log e il sigillo la verifica", { # nolint: line_length_linter.
  # eval
  # Above the seal Bruno moved the row: a change, not what was carried out.
  eventi <- eseguita_su(list(
    username = "bruno.verdi@ubep.unipd.it",
    details = "server = 'edc12', project_id = '9004'"
  ))
  detta <- log_executed_row(eventi, "1", canale)

  # test
  expect_equal(detta[["seal"]], versione_creata())
  expect_equal(request_seal(detta[["row"]]), detta[["seal"]])
  expect_equal(detta[["at"]], 2L)
  expect_equal(detta[["cut"]], 3L)
  expect_equal(detta[["row"]][["record_id"]], "1")
  expect_equal(detta[["row"]][["server"]], "edc10")
  expect_equal(detta[["row"]][["project_id"]], "9003")
  expect_equal(detta[["row"]][["username"]], "mario.rossi@ubep.unipd.it")
  expect_equal(detta[["row"]][["role_name"]], "data entry")
  # A field the log never wrote was empty when the round read it: the seal
  # says so.
  expect_equal(detta[["row"]][["dag_name"]], "")
  expect_equal(detta[["row"]][["expiration"]], "")
  expect_setequal(names(detta[["row"]]), register_intent_fields())
})


test_that("un sigillo che nessun taglio da' lascia la riga non verificata", {
  # eval
  # A seal no version of this log gives: a format of the log the reading
  # does not know, a log cut short, a seal the fixture made up.
  eventi <- eseguita_su(sigillo = "000000000000")

  # test
  expect_null(log_executed_row(eventi, "1", canale))
  # Decided on 2026-11-12: for the rule of the pair, the reading of the
  # 0.25.0 stands where the reconstruction does not.
  expect_equal(
    log_executed_unverified(
      eventi, "1", creatrice, channel_account = canale
    )[["server"]],
    "edc10"
  )
})


test_that("senza esecuzione o col canale ignoto non c'e' versione eseguita", {
  # eval
  mai <- eventi_finti(creazione)
  importato <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = paste0(
        "applied_seal = '", versione_creata(), "', seal_state = 'intact'"
      )
    ),
    porta(), creazione
  )
  # Without the account, two accounts writing the channel's fields.
  ambiguo <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "outcome = 'applied'"
    ),
    eseguita(versione_creata()), porta(), creazione
  )

  # test
  expect_null(log_executed_row(mai, "1", canale))
  expect_null(log_executed_row(importato, "1", canale))
  expect_null(log_executed_row(ambiguo, "1", NULL))
  expect_false(is.null(log_executed_row(ambiguo, "1", canale)))
})


test_that("un cambio di progetto eseguito senza approvazione e' il progetto eseguito (A4)", { # nolint: line_length_linter.
  # eval
  # Newest first. Bruno moved the row to project 9004, with no approval
  # above his write (the history before 2026-10-14, or IT correcting a row
  # by hand), and the round carried it out under the seal of 9004. Then
  # Anna changed the role.
  eventi <- eventi_finti(
    list(username = creatrice, details = "role_name = 'read only'"),
    eseguita(versione_creata(project_id = "9004")),
    list(
      username = "bruno.verdi@ubep.unipd.it", details = "project_id = '9004'"
    ),
    eseguita(versione_creata()),
    porta(),
    creazione
  )

  # test
  expect_equal(
    eseguiti_dal_log(eventi)[[
      "project_id"
    ]],
    "9004"
  )
  # The reading of the 0.25.0 passed Bruno's write over as uncovered.
  expect_equal(
    log_executed_unverified(
      eventi, "1", creatrice, channel_account = canale
    )[["project_id"]],
    "9003"
  )
})


test_that("la scrittura del proprietario durante il giro non e' eseguita (B)", {
  # eval
  # Newest first: Anna moved the row to edc12 while the round ran, after the
  # identity door and before the seal. The round carried out edc10.
  eventi <- eventi_finti(
    eseguita(versione_creata()),
    list(username = creatrice, details = "server = 'edc12'"),
    porta(),
    creazione
  )

  # test
  expect_equal(
    eseguiti_dal_log(eventi)[[
      "server"
    ]],
    "edc10"
  )
  # Read as the 0.25.0 read it, the owner's write is covered, and the
  # instance carried out would be edc12.
  expect_equal(
    log_executed_unverified(
      eventi, "1", creatrice, channel_account = canale
    )[["server"]],
    "edc12"
  )
})


test_that("la persona scritta durante il giro non e' quella eseguita (B2)", {
  # eval
  eventi <- eventi_finti(
    eseguita(versione_creata()),
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = paste0(
        "first_name = 'Giulia', last_name = 'Verdi', ",
        "contact_email = 'giulia.verdi@example.org'"
      )
    ),
    porta(),
    creazione
  )
  detta <- log_executed_row(eventi, "1", canale)[["row"]]

  # test
  expect_equal(detta[["first_name"]], "Mario")
  expect_equal(detta[["last_name"]], "Rossi")
  expect_equal(detta[["contact_email"]], "mario.rossi@example.org")
})


test_that("la revoca scritta durante il giro non e' eseguita (G1)", {
  # eval
  durante <- eventi_finti(
    eseguita(versione_creata()),
    list(username = creatrice, details = "request_status = 'revoked'"),
    porta(),
    creazione
  )
  # The revocation carried out by the next round, then touched (V5).
  eseguita_poi_toccata <- eventi_finti(
    list(
      username = "bruno.verdi@ubep.unipd.it",
      details = "expiration = '2027-01-31'"
    ),
    eseguita(versione_creata(request_status = "revoked")),
    list(username = creatrice, details = "request_status = 'revoked'"),
    eseguita(versione_creata()),
    porta(),
    creazione
  )

  # test
  expect_equal(
    log_executed_row(durante, "1", canale)[["row"]][["request_status"]],
    "active"
  )
  expect_equal(
    log_executed_row(
      eseguita_poi_toccata, "1", canale
    )[["row"]][["request_status"]],
    "revoked"
  )
})


test_that("il nome eseguito e' quello della porta del giro, sopra il taglio", { # nolint: line_length_linter.
  # eval
  # Newest first. The round read the row, Anna changed the role, the
  # identity door wrote the name it resolved, the round sealed: the seal
  # covers the role as read and the name resolved.
  nuovo <- "mario.rossi2@ubep.unipd.it"
  porta_sopra <- eventi_finti(
    eseguita(versione_creata(username = nuovo)),
    porta(nuovo),
    list(username = creatrice, details = "role_name = 'read only'"),
    porta(),
    creazione
  )
  # An account renamed on Entra after the execution: a later round's door
  # wrote the new name above the seal, and did not carry the row out.
  rinominato <- eventi_finti(
    porta(nuovo), eseguita(versione_creata()), porta(), creazione
  )

  # test
  detta <- log_executed_row(porta_sopra, "1", canale)[["row"]]
  expect_equal(detta[["username"]], nuovo)
  expect_equal(detta[["role_name"]], "data entry")
  expect_equal(
    log_executed_row(rinominato, "1", canale)[["row"]][["username"]],
    "mario.rossi@ubep.unipd.it"
  )
})


test_that("il log e il rapporto leggono un valore nello stesso punto", {
  # eval
  # A form of the log the register does not share, made up for the test:
  # the apostrophe as an HTML entity. `log_value_as_register()` is where it
  # would be undone, once a measure found it.
  nome <- "luca.d'amico@ubep.unipd.it"
  eventi <- eventi_finti(
    eseguita(versione_creata(username = nome)),
    porta("luca.d&#39;amico@ubep.unipd.it"),
    creazione
  )

  # test
  # Not undone, no cut gives the seal, and the report does not see the name
  # carried out.
  expect_null(log_executed_row(eventi, "1", canale))
  expect_length(
    report_person_since(eventi, "1", canale, username = nome), 0L
  )
  local_mocked_bindings(log_value_as_register = function(value, field) {
    gsub("&#39;", "'", value, fixed = TRUE)
  })
  # Undone in the one place, both read it.
  expect_equal(
    log_executed_row(eventi, "1", canale)[["row"]][["username"]], nome
  )
  expect_equal(
    report_person_since(eventi, "1", canale, username = nome),
    "2026-09-01 02:45"
  )
})


test_that("una revoca esce dal registro sul nome eseguito solo nel perimetro", {
  # eval
  eseguita <- c(
    server = "edc10", project_id = "9003",
    username = "mario.rossi@ubep.unipd.it"
  )
  revocata <- list(
    server = "edc10", project_id = "09003", request_status = "revoked"
  )
  esce <- function(executed = eseguita, current = revocata, certain = TRUE,
                   creating = FALSE, granted = "mario.rossi@ubep.unipd.it") {
    revocation_exits(executed, current, certain, creating, granted)
  }

  # test
  expect_true(esce())
  # A name the channel never carried out active on the row (RC1).
  expect_false(esce(granted = character()))
  expect_false(esce(granted = "mario.rossi.2@ubep.unipd.it"))
  expect_false(esce(current = utils::modifyList(
    revocata, list(request_status = "active")
  )))
  expect_false(esce(certain = FALSE))
  expect_false(esce(creating = TRUE))
  expect_false(esce(executed = NULL))
  expect_false(esce(executed = c(eseguita[1:2], username = "")))
  expect_false(esce(executed = c(eseguita[1:2], username = NA)))
  expect_false(esce(current = utils::modifyList(
    revocata, list(server = "edc12")
  )))
  expect_false(esce(current = utils::modifyList(
    revocata, list(project_id = "9004")
  )))
})


test_that("i nomi concessi sono quelli delle versioni attive sigillate dal canale", { # nolint: line_length_linter.
  # eval
  # Newest first: the round revoked Mario together with a change of role,
  # after carrying him out active.
  eseguita_attiva <- eventi_finti(
    eseguita(versione_creata(
      request_status = "revoked", role_name = "read only"
    )),
    list(
      username = creatrice,
      details = "role_name = 'read only', request_status = 'revoked'"
    ),
    eseguita(versione_creata()),
    porta(),
    creazione
  )
  # A request withdrawn before its person was created: sealed revoked under
  # the name the round would have created, and never active.
  ritirata <- eventi_finti(
    eseguita(versione_creata(
      request_status = "revoked", username = "mario.rossi.2@ubep.unipd.it"
    )),
    porta("mario.rossi.2@ubep.unipd.it"),
    list(username = creatrice, details = "request_status = 'revoked'"),
    creazione
  )

  # test
  expect_equal(
    log_granted_names(eseguita_attiva, "1", canale),
    "mario.rossi@ubep.unipd.it"
  )
  expect_length(log_granted_names(ritirata, "1", canale), 0L)
  expect_error(log_granted_names(ritirata, "1", NULL))
})


# ---- The Entra account of a row (item 11, 0.27.0) ----

id_a <- "00000000-0000-0000-0000-00000000000a"
id_b <- "00000000-0000-0000-0000-00000000000b"
nome_eseguito <- "mario.rossi@ubep.unipd.it"

# The channel's write of the Entra account, as its door leaves it.
id_scritto <- function(id = id_a, chi = canale, ...) {
  list(
    username = chi, action = "Update record (API) 1",
    details = paste0("applied_entra_id = '", id, "'"), ...
  )
}

# A sweep of the accounts given, in the shape `directory_users()` answers.
spazzata <- function(...) {
  directory_frame(lapply(list(...), function(account) {
    utils::modifyList(
      list(
        id = id_a, userPrincipalName = nome_eseguito,
        createdDateTime = "2026-01-01T00:00:00Z", accountEnabled = TRUE
      ),
      account
    )
  }))
}


test_that("l'id creduto e' l'ultima scrittura del canale nella forma della porta", { # nolint: line_length_linter.
  # eval
  eventi <- eventi_finti(
    id_scritto(id_b, timestamp = "2026-09-02 05:00"),
    id_scritto(id_a),
    list(username = canale, action = "Create record 1", details = "")
  )

  # test
  expect_equal(log_channel_entra_id(eventi, "1", canale), id_b)
  expect_equal(log_channel_entra_id(eventi, "1", "SVC-Canale-Ubep"), id_b)
  expect_equal(log_channel_entra_id(eventi_finti(), "1", canale), "")
})


test_that("un id scritto da un referente non e' creduto", {
  # eval
  eventi <- eventi_finti(
    id_scritto(id_b, chi = creatrice),
    id_scritto(id_a)
  )

  # test
  expect_equal(log_channel_entra_id(eventi, "1", canale), id_a)
  expect_equal(
    log_channel_entra_id(
      eventi_finti(id_scritto(chi = creatrice)), "1", canale
    ),
    ""
  )
})


test_that("una scrittura dell'id senza autore rende l'id ignoto", {
  # eval
  eventi <- eventi_finti(id_scritto(id_b, chi = ""), id_scritto(id_a))

  # test
  # It could be the channel's: the answer is unknown, and nothing is checked
  # nor written for the row.
  expect_true(is.na(log_channel_entra_id(eventi, "1", canale)))
})


test_that("una scrittura del canale fuori dalla forma della porta rende l'id ignoto", { # nolint: line_length_linter.
  # eval
  eventi <- eventi_finti(
    list(
      username = canale,
      details = paste0("applied_entra_id = '", id_b, "', outcome = 'applied'")
    ),
    id_scritto(id_a)
  )

  # test
  expect_true(is.na(log_channel_entra_id(eventi, "1", canale)))
})


test_that("una scrittura vuota del canale fa leggere quella sotto", {
  # eval
  eventi <- eventi_finti(id_scritto(""), id_scritto(id_a))

  # test
  expect_equal(log_channel_entra_id(eventi, "1", canale), id_a)
})


test_that("l'id di una vita precedente della riga non vale", {
  # eval
  eventi <- eventi_finti(
    list(username = creatrice, action = "Create record 1", details = ""),
    id_scritto(id_a),
    list(username = creatrice, action = "Create record 1", details = "")
  )

  # test
  expect_equal(log_channel_entra_id(eventi, "1", canale), "")
})


test_that("il corpo dell'id porta solo record_id e applied_entra_id", {
  # test
  corpo <- entra_id_payload("1", id_a)
  expect_equal(names(corpo), c("record_id", "applied_entra_id"))
  expect_equal(corpo[["applied_entra_id"]], id_a)
  expect_equal(entra_id_payload("1", "")[["applied_entra_id"]], "")
  expect_error(entra_id_payload("1", NA_character_))
  expect_error(entra_id_payload("1", "a'b"))
})


test_that("il nome eseguito di un altro account e' il nome riassegnato", {
  # test
  expect_equal(
    entra_account_change(nome_eseguito, id_a, spazzata(list(id = id_b))),
    list(code = "TRASPORTO_NOME_RIASSEGNATO", upn = "")
  )
  # Not on a revoked row, which governs its pair.
  expect_equal(
    entra_account_change(
      nome_eseguito, id_a, spazzata(list(id = id_b)), revoked = TRUE
    )[["code"]],
    ""
  )
  # A guest holding the name counts: a username is unique in the tenant.
  expect_equal(
    entra_account_change(
      " Mario.Rossi@ubep.unipd.it ", id_a,
      spazzata(list(id = id_b, userType = "Guest"))
    )[["code"]],
    "TRASPORTO_NOME_RIASSEGNATO"
  )
})


test_that("l'account dell'id sotto un altro nome e' la rinomina", {
  # eval
  nuovo <- "mario.rossi.nuovo@ubep.unipd.it"

  # test
  expect_equal(
    entra_account_change(
      nome_eseguito, id_a, spazzata(list(userPrincipalName = nuovo))
    ),
    list(code = "TRASPORTO_ACCOUNT_RINOMINATO", upn = nuovo)
  )
  expect_equal(
    entra_account_change(
      nome_eseguito, toupper(id_a),
      spazzata(list(userPrincipalName = nuovo)), revoked = TRUE
    )[["code"]],
    "TRASPORTO_ACCOUNT_RINOMINATO"
  )
})


test_that("lo stesso account, uno cancellato o una spazzata strana non danno codici", { # nolint: line_length_linter.
  # test
  nessuno <- list(code = "", upn = "")
  expect_equal(entra_account_change(nome_eseguito, id_a, spazzata(list())),
               nessuno)
  expect_equal(
    entra_account_change(
      nome_eseguito, id_a,
      spazzata(list(userPrincipalName = "altro@x.it", id = id_b))
    ),
    nessuno
  )
  expect_equal(
    entra_account_change(
      nome_eseguito, id_a, spazzata(list(id = id_b), list(id = id_a))
    ),
    nessuno
  )
  expect_equal(
    entra_account_change(
      nome_eseguito, id_a,
      spazzata(
        list(userPrincipalName = "a@x.it"), list(userPrincipalName = "b@x.it")
      )
    ),
    nessuno
  )
  expect_equal(entra_account_change("", id_a, spazzata(list())), nessuno)
})


test_that("la persona scritta sulla riga chiusa che risolve su un altro account da' il codice per IT (C2, 0.31.0)", { # nolint: line_length_linter.
  # test
  diverso <- "TRASPORTO_ACCOUNT_DIVERSO"
  expect_equal(
    closed_account_change(nome_eseguito, id_a, spazzata(list(id = id_b))),
    diverso
  )
  # The identifier compared as the sweep folds it.
  expect_equal(
    closed_account_change(
      "Mario.Rossi@UBEP.unipd.it", toupper(id_a), spazzata(list(id = id_b))
    ),
    diverso
  )
  # The account of the identifier: a correction of the same person.
  expect_equal(
    closed_account_change(nome_eseguito, id_a, spazzata(list())), ""
  )
  # Nobody holding the name, two holding it, a holder with no identifier,
  # no name: nothing.
  expect_equal(
    closed_account_change(
      nome_eseguito, id_a,
      spazzata(list(userPrincipalName = "altro@x.it", id = id_b))
    ),
    ""
  )
  expect_equal(
    closed_account_change(
      nome_eseguito, id_a, spazzata(list(id = id_b), list(id = id_a))
    ),
    ""
  )
  expect_equal(
    closed_account_change(nome_eseguito, id_a, spazzata(list(id = ""))), ""
  )
  expect_equal(closed_account_change("", id_a, spazzata(list(id = id_b))), "")
  expect_error(closed_account_change(nome_eseguito, "", spazzata(list())))
})


test_that("il riempimento prende l'account nato prima della fine del minuto del sigillo", { # nolint: line_length_linter.
  # eval
  # 2026-08-12 05:00 in Rome is 03:00 in UTC, summer time.
  prima <- spazzata(list(createdDateTime = "2026-08-12T03:00:59Z"))
  dopo <- spazzata(list(createdDateTime = "2026-08-12T03:01:00Z"))
  inverno <- spazzata(list(createdDateTime = "2026-01-12T04:00:30Z"))

  # test
  expect_equal(
    entra_fill(nome_eseguito, prima, "2026-08-12 05:00"),
    list(id = id_a, code = "", undecided = FALSE)
  )
  expect_equal(
    entra_fill(nome_eseguito, dopo, "2026-08-12 05:00"),
    list(id = "", code = "TRASPORTO_NOME_RIASSEGNATO", undecided = FALSE)
  )
  expect_equal(
    entra_fill(nome_eseguito, dopo, "2026-08-12 05:00", revoked = TRUE),
    list(id = "", code = "", undecided = FALSE)
  )
  # Winter time: 05:00 in Rome is 04:00 in UTC.
  expect_equal(
    entra_fill(nome_eseguito, inverno, "2026-01-12 05:00")[["id"]], id_a
  )
  expect_equal(
    entra_fill(nome_eseguito, inverno, "2026-01-12 04:59")[["code"]],
    "TRASPORTO_NOME_RIASSEGNATO"
  )
})


test_that("il riempimento dice quando non sa decidere, e quando non ha niente da dire (T13)", { # nolint: line_length_linter.
  # eval
  # Item 14 of the limits, 0.29.0. Both write nothing and stop nothing on
  # an ordinary row, and the next round tries again; on a row closed on a
  # person gone from Entra and set back to active, "cannot decide" stops the
  # row for IT, and "nothing to say" leaves it to the rule of the pair.
  indeciso <- list(id = "", code = "", undecided = TRUE)
  niente <- list(id = "", code = "", undecided = FALSE)
  quando <- "2026-08-12 05:00"

  # test
  # No instant of the first execution, or one that does not read.
  expect_equal(entra_fill(nome_eseguito, spazzata(list()), character()),
               indeciso)
  expect_equal(entra_fill(nome_eseguito, spazzata(list()), NA_character_),
               indeciso)
  expect_equal(entra_fill(nome_eseguito, spazzata(list()), NA), indeciso)
  expect_equal(entra_fill(nome_eseguito, spazzata(list()), "2026-08-12"),
               indeciso)
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list()), "2026-02-30 05:00"), indeciso
  )
  # Two accounts holding the name: a sweep this package does not understand.
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list(), list(id = id_b)), quando),
    indeciso
  )
  # One holder whose creation does not read, or whose identifier the door
  # would refuse.
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list(createdDateTime = "")), quando),
    indeciso
  )
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list(createdDateTime = "ieri")), quando),
    indeciso
  )
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list(id = "o'brien")), quando),
    indeciso
  )
  expect_equal(
    entra_fill(nome_eseguito, spazzata(list(id = "")), quando), indeciso
  )
  # Nobody holds the name, whatever the log says, or there is no name.
  expect_equal(
    entra_fill(
      nome_eseguito, spazzata(list(userPrincipalName = "altro@x.it")), quando
    ),
    niente
  )
  expect_equal(
    entra_fill(
      nome_eseguito, spazzata(list(userPrincipalName = "altro@x.it")),
      character()
    ),
    niente
  )
  expect_equal(entra_fill("", spazzata(list()), quando), niente)
  expect_equal(entra_fill("", spazzata(list()), NA_character_), niente)
  # On a revoked row the account born after is no stop either.
  expect_false(entra_fill(
    nome_eseguito, spazzata(list(createdDateTime = "2026-09-01T08:00:00Z")),
    quando, revoked = TRUE
  )[["undecided"]])
})


test_that("i codici dell'account vengono dopo la coppia e prima dell'identita' cambiata", { # nolint: line_length_linter.
  # test
  expect_equal(
    pair_change(
      eseguiti, ora(), "mario.rossi@ubep.unipd.it", FALSE, FALSE,
      account = "TRASPORTO_NOME_RIASSEGNATO"
    ),
    list(code = "TRASPORTO_NOME_RIASSEGNATO", changed = "account")
  )
  expect_equal(
    pair_change(
      eseguiti, ora(), "mario.rossi.nuovo@ubep.unipd.it", FALSE, FALSE,
      account = "TRASPORTO_ACCOUNT_RINOMINATO"
    ),
    list(code = "TRASPORTO_ACCOUNT_RINOMINATO", changed = "account")
  )
  expect_equal(
    pair_change(
      eseguiti, ora(server = "edc12"), "mario.rossi@ubep.unipd.it", FALSE,
      FALSE, account = "TRASPORTO_NOME_RIASSEGNATO"
    )[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  expect_equal(
    pair_change(
      eseguiti, ora(), "giulia.verdi@ubep.unipd.it", FALSE, TRUE,
      account = "TRASPORTO_ACCOUNT_RINOMINATO"
    )[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  # The code of the closed row revoked (C2, 0.31.0): after the pair, with
  # the person rewritten.
  expect_equal(
    pair_change(
      eseguiti, ora(), "mario.rossi@ubep.unipd.it", FALSE, TRUE,
      revoked = TRUE, account = "TRASPORTO_ACCOUNT_DIVERSO"
    ),
    list(code = "TRASPORTO_ACCOUNT_DIVERSO", changed = "account")
  )
  expect_equal(
    pair_change(
      eseguiti, ora(), "giulia.verdi@ubep.unipd.it", FALSE, TRUE,
      revoked = TRUE, account = "TRASPORTO_ACCOUNT_DIVERSO"
    )[["code"]],
    "DATO_COPPIA_CAMBIATA"
  )
  expect_error(pair_change(
    eseguiti, ora(), "", FALSE, FALSE, account = "ALTRO"
  ))
})


test_that("il riempimento non rende un id con un apice, che la porta rifiuterebbe", { # nolint: line_length_linter.
  # eval
  # RE4 of the review of the unit E: the same guard as the first execution.
  # Graph gives GUIDs; an apostrophe would make `entra_id_payload()` stop
  # the round after the outcome and before the seals.
  storto <- spazzata(list(id = "o'brien"))

  # test
  expect_equal(
    entra_fill(nome_eseguito, storto, "2026-08-12 05:00"),
    list(id = "", code = "", undecided = TRUE)
  )
})
