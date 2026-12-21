# httr2::req_body_form() percent-encodes every pre-encoded scalar at build
# time and marks the result AsIs (see the same helper in
# test-provisioning-register-api.R). The register travels form-encoded, so
# every field the register double dispatches on -- `content`, `action`,
# and the `data` payload of an import -- has to be read through this one
# place. The module travels JSON-encoded and is not affected: `operation` and
# `dry_run` on an instance request compare directly.
form_field_value <- function(value) {
  utils::URLdecode(as.character(value))
}

# A last day of access still ahead whenever the tests run: the rounds that
# carry out a change refuse a date that has passed, and a fixed one would
# turn the tests red the day it does.
scadenza_futura <- as.character(redcap_today() + 90L)

# A round that runs today. The round judges every date on the day of its
# `at`, so a test whose dates are relative to today runs its round today:
# with the fixed `at` of `giro()` it would judge them months before. 03:00
# UTC is on Rome's date, whatever the hour the tests run at.
giro_di_oggi <- paste(redcap_today(), "03:00")


# One mock stands in for all three adapters and dispatches on the URL: the
# register speaks to /api/ with a token in the body, the instances to the
# module endpoint, Microsoft Graph to its own host. Keeping a single mock is
# what lets a test assert "no write ever left this machine" — three separate
# doubles could each only speak for themselves.
inviate <- list()


canale_mock <- function(registro, istanza, directory, creazione) {
  function(req) {
    # A mock lives inside httr2's request loop, so this is the one place the
    # captured wire log has to reach out of its own call frame.
    inviate[[length(inviate) + 1L]] <<- req # nolint: assignment_linter.
    if (grepl("graph.example.org", req[["url"]], fixed = TRUE)) {
      # The sweep and the creation share a host and are told apart by their
      # method, which is also how a test says "nothing was created" without
      # having to say "nothing spoke to Graph" -- the sweep speaks every round.
      if (identical(req[["method"]], "POST")) {
        return(creazione(req))
      }
      return(httr2::response(
        status_code = 200L, body = charToRaw(directory())
      ))
    }
    body <- if (grepl("prefix=ubep_provisioning", req[["url"]], fixed = TRUE)) {
      # A double that takes `url` answers each instance on its own: the
      # round asks the production instances apart from the benches.
      if ("url" %in% names(formals(istanza))) {
        istanza(req[["body"]][["data"]], url = req[["url"]])
      } else {
        istanza(req[["body"]][["data"]])
      }
    } else {
      registro(req[["body"]][["data"]])
    }
    httr2::response(status_code = 200L, body = charToRaw(body))
  }
}


scritture <- function() {
  Filter(function(req) {
    data <- req[["body"]][["data"]]
    isFALSE(data[["dry_run"]]) &&
      isTRUE(data[["operation"]] %in% c("apply", "revoke"))
  }, inviate)
}


# Everything the round sent to an instance, whatever it asked for. The
# distinction from `scritture()` is what lets a test say "this row was never
# even looked up", which is the claim the identity gate makes.
interrogazioni <- function() {
  Filter(function(req) {
    grepl("prefix=ubep_provisioning", req[["url"]], fixed = TRUE)
  }, inviate)
}


# The same, without the questions about names (0.26.0, item 4 (b')): a row
# that could create makes the round ask the production instances `accounts`
# and read them whole, before any verdict, and that is not a question about
# the row's pair.
interrogazioni_sulle_coppie <- function() {
  Filter(function(req) {
    data <- req[["body"]][["data"]]
    !identical(data[["operation"]], "accounts") &&
      !(identical(data[["operation"]], "state") &&
          length(data[["requests"]] %||% list()) == 0L)
  }, interrogazioni())
}


# The register now takes two kinds of import through the same API call, and
# they must stay tellable apart on the wire: what the round resolved about who
# a row means, and what happened to it. `campi` is how a test names which one
# it is asking about, and passing none keeps the old meaning, any import at
# all.
importazioni <- function(campi = NULL) {
  Filter(function(req) {
    data <- req[["body"]][["data"]]
    if (!identical(form_field_value(data[["action"]]), "import")) {
      return(FALSE)
    }
    if (is.null(campi)) {
      return(TRUE)
    }
    sent <- jsonlite::fromJSON(
      form_field_value(data[["data"]]), simplifyVector = FALSE
    )
    length(sent) > 0L && setequal(names(sent[[1]]), campi)
  }, inviate)
}


# What the register was actually told about the identities, as a frame. A test
# that asserted only on what the round returned would be reading the round's
# own account of itself.
identita_scritte <- function() {
  bodies <- lapply(
    importazioni(c("record_id", "username", "identity")),
    function(req) {
      jsonlite::fromJSON(
        form_field_value(req[["body"]][["data"]][["data"]]),
        simplifyVector = TRUE
      )
    }
  )
  if (length(bodies) == 0L) {
    return(NULL)
  }
  do.call(rbind, bodies)
}


# What the register was actually told about the seals, as a frame. A third
# door beside the outcome and the identity, and separate for the reason the
# other two are separate: the seal must never ride with an outcome. An outcome
# body carrying a seal column would rewrite the seal on every outcome -- and a
# `data_error` on an already applied row would blank it, quietly taking the
# protection off the one kind of row that has it.
sigilli_scritti <- function() {
  bodies <- lapply(
    importazioni(c("record_id", "applied_seal", "seal_state")),
    function(req) {
      jsonlite::fromJSON(
        form_field_value(req[["body"]][["data"]][["data"]]),
        simplifyVector = TRUE
      )
    }
  )
  if (length(bodies) == 0L) {
    return(NULL)
  }
  do.call(rbind, bodies)
}


# What the register was actually told about the row owners, as a frame: the
# fourth door, which carries `owned_by` and nothing else.
proprietari_scritti <- function() {
  corpi <- lapply(importazioni(c("record_id", "owned_by")), function(req) {
    jsonlite::fromJSON(
      form_field_value(req[["body"]][["data"]][["data"]]),
      simplifyVector = TRUE
    )
  })
  if (length(corpi) == 0L) NULL else do.call(rbind, corpi)
}


# One directory record, in the shape Graph puts on the wire. `auto_unbox` makes
# a length-one value a scalar, which is how Graph writes it, and `I()` is what
# keeps `otherMails` an array even when it holds exactly one address.
graph_user <- function(...) {
  utils::modifyList(
    list(
      id = "00000000-0000-0000-0000-000000000001",
      userPrincipalName = "mario.rossi@ubep.unipd.it",
      givenName = "Mario",
      surname = "Rossi",
      mail = NULL,
      otherMails = I(character()),
      officeLocation = "mario.rossi@example.org",
      jobTitle = NULL,
      createdDateTime = "2026-01-01T00:00:00Z",
      accountEnabled = TRUE,
      userType = "Member"
    ),
    list(...)
  )
}


# The tenant a round sweeps. The default holds exactly the person the default
# register row names, so a test that is not about the identity gets a row that
# resolves and reaches the instance, which is what every test written before
# this step assumed without being able to say so.
directory_doppia <- function(...) {
  users <- list(...)
  if (length(users) == 0L) {
    users <- list(graph_user())
  }
  function() {
    as.character(jsonlite::toJSON(list(value = users), auto_unbox = TRUE))
  }
}


# A tenant that holds nobody. Not an error and not the same as a sweep that
# failed: every row resolves `absent`, which is the verdict that would open the
# creation branch.
directory_vuota <- function() {
  function() '{"value":[]}'
}


dizionario_json <- function() {
  packaged <- register_dictionary(c("edc10", "edc12"))
  blank <- function(values) {
    values <- as.character(values)
    values[is.na(values)] <- ""
    values
  }
  as.character(jsonlite::toJSON(
    lapply(seq_len(nrow(packaged)), function(i) {
      list(
        field_name = blank(packaged[["Variable / Field Name"]])[[i]],
        field_type = blank(packaged[["Field Type"]])[[i]],
        select_choices_or_calculations =
          blank(packaged[["Choices, Calculations, OR Slider Labels"]])[[i]],
        field_annotation = blank(packaged[["Field Annotation"]])[[i]]
      )
    }),
    auto_unbox = TRUE
  ))
}


# `eventi` defaults to an empty log rather than to no answer at all: a round
# that could not read the log and a round that read an empty one decide
# opposite things, and every test written before row protection existed means
# the second.
# `creazioni` defaults to "every row was created by whoever it names as its
# requester", which is what a row filed from the form actually looks like:
# `@USERNAME` fills that field in with the account REDCap authenticated, so
# the two agree. A test about the forgery is a test where they disagree, and
# it says so by passing `creazioni` itself.
# `proprietari` is the answer to the owners' log, `logtype = "record"`, and
# defaults to the creations alone: a log where the channel never wrote
# `owned_by`, so every row belongs to whoever created it.
registro_doppio <- function(records, eventi = "[]", creazioni = NULL,
                            proprietari = NULL) {
  if (is.null(creazioni)) {
    righe <- tryCatch(
      jsonlite::fromJSON(records, simplifyVector = FALSE),
      error = function(e) list()
    )
    creazioni <- as.character(jsonlite::toJSON(
      lapply(righe, function(riga) {
        list(
          timestamp = "2026-08-14 01:00",
          username = riga[["requested_by"]] %||% "",
          action = paste0("Create record ", riga[["record_id"]] %||% ""),
          details = "",
          record = riga[["record_id"]] %||% ""
        )
      }),
      auto_unbox = TRUE
    ))
  }
  if (is.null(proprietari)) {
    proprietari <- creazioni
  }
  function(data) {
    if (identical(form_field_value(data[["content"]]), "metadata")) {
      return(dizionario_json())
    }
    if (identical(form_field_value(data[["content"]]), "log")) {
      if (identical(form_field_value(data[["logtype"]] %||% ""), "record")) {
        return(proprietari)
      }
      # The two log questions are not the same question, and a double that
      # answered both from one fixture would let a test about edits quietly
      # stand in for a test about creations. `logtype` is what tells them
      # apart on the wire, so it is what tells them apart here.
      if (!is.null(data[["logtype"]])) {
        return(creazioni)
      }
      return(eventi)
    }
    if (identical(form_field_value(data[["action"]]), "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      return(paste0('{"count":', length(sent), "}"))
    }
    records
  }
}


# The defaults of an exported row, reachable on their own so a test can build
# the frame the register will hold and not only the JSON it answers with.
record_default <- function(row) {
  # `username` and `identity` are blank, which is the ordinary state of a
  # freshly filed row and what the work instruction asks for: the round fills
  # them in from the tenant. A fixture that carried the UPN would be a row
  # that had already been resolved, and would test the round against its own
  # output instead of against what a referent writes.
  defaults <- list(
    record_id = "1", server = "edc10", project_id = "9003",
    username = "", identity = "",
    first_name = "Mario", last_name = "Rossi",
    contact_email = "mario.rossi@example.org", distinct_username = "",
    role_name = "data entry", dag_name = "", expiration = "",
    requested_by = "anna.bianchi@ubep.unipd.it", owned_by = "",
    request_status = "active",
    outcome = "", outcome_detail = "", outcome_at = "", applied_as = "",
    applied_seal = "", applied_entra_id = "", seal_state = "",
    approved_seal = ""
  )
  defaults[names(row)] <- row
  defaults
}


record_json <- function(...) {
  as.character(jsonlite::toJSON(
    lapply(list(...), record_default), auto_unbox = TRUE
  ))
}


# The row as the register will hold it once this round has written back what
# it resolved -- which is what the seal has to be computed from.
riga_come_registro <- function(...) {
  as.data.frame(record_default(list(...)), stringsAsFactors = FALSE)
}


# The instance answers a `state` with the rows it was configured with, and an
# `apply`/`revoke` with one entry per request it actually received — which is
# what the module does, and what lets the round map an entry back to the
# record that asked for it. A double that echoed a fixed list instead would
# keep passing after that mapping broke.
#
# And `accounts`, contract 4, with one entry per name asked: `noti` are the
# names `redcap_user_information` holds, compared as the module compares
# them, without case and blanks at the edges. A double at contract 3 answers
# `accounts` with its contract, as a module not updated does, and the client
# reads it as `TRASPORTO_CONTRATTO_DISALLINEATO`.
istanza_doppia <- function(..., contract = 4L, noti = character()) {
  rows <- lapply(list(...), function(row) {
    defaults <- list(
      username = "anna.bianchi@ubep.unipd.it", project_id = 9003L,
      role_name = NULL, dag_name = NULL, expiration = NULL, user_rights = 1L
    )
    defaults[names(row)] <- row
    defaults
  })

  intestazione <- list(
    contract_version = contract,
    redcap_version = "17.3.3", redcap_major = 17L,
    module_version = "0.10.0", version_gate = "collaudata",
    surface_fingerprint = "16faf46d5ab1",
    allowlist_fingerprint = "aabbccddeeff"
  )

  function(data) {
    if (identical(data[["operation"]], "accounts")) {
      voci <- lapply(data[["requests"]] %||% list(), function(request) {
        nome <- as.character(request[["username"]])
        list(
          username = nome,
          exists = tolower(trimws(nome)) %in% tolower(trimws(noti)),
          user_firstvisit = NULL, user_lastlogin = NULL,
          user_lastactivity = NULL
        )
      })
      return(as.character(jsonlite::toJSON(c(intestazione, list(
        dry_run = TRUE, accounts = voci, errors = list()
      )), auto_unbox = TRUE, null = "null")))
    }
    results <- if (identical(data[["operation"]], "state")) {
      rows
    } else {
      lapply(data[["requests"]] %||% list(), function(request) {
        revoking <- identical(data[["operation"]], "revoke")
        list(
          username = request[["username"]],
          project_id = as.integer(request[["project_id"]]),
          outcome = if (revoking) "revocato" else "creato",
          before = list(role_name = NULL, dag_name = NULL, expiration = NULL),
          after = if (revoking) {
            list(role_name = NULL, dag_name = NULL, expiration = NULL)
          } else {
            list(
              role_name = request[["role_name"]],
              dag_name = request[["dag_name"]],
              expiration = request[["expiration"]]
            )
          },
          errors = list()
        )
      })
    }

    as.character(jsonlite::toJSON(c(intestazione, list(
      dry_run = data[["dry_run"]],
      results = results, summary = list(), errors = list()
    )), auto_unbox = TRUE, null = "null"))
  }
}


# The only double that changes when it is written to. A write is meant to be
# followed by a read-back, so a fixture whose reality never moves cannot tell
# the difference between "read it back" and "reported what it intended". Used
# below to exercise exactly that discipline: the round has to see the second
# state read differ from the first before it can call anything applied. The
# grown row's expiration is one the apply request never carried -- REDCap can
# accept a value and store another, and a test whose grown row only ever
# echoed back what was asked would pass just as well built from the write
# response's own plan as from a genuine re-read.
#
# `richiedenti` manage the project, one state row each with User Rights; the
# gate judges whoever wrote what the round carries out, so a test about a
# change by somebody other than the owner names them here. `senza_diritti` are
# users of the project who do not manage it.
istanza_che_scrive <- function(richiedenti = "anna.bianchi@ubep.unipd.it",
                               senza_diritti = character(),
                               contract = 4L,
                               noti = character()) {
  written <- FALSE
  utente <- function(chi, diritti) {
    list(
      username = chi, project_id = 9003L,
      role_name = NULL, dag_name = NULL, expiration = NULL,
      user_rights = diritti
    )
  }
  requesters <- c(
    lapply(richiedenti, utente, diritti = 1L),
    lapply(senza_diritti, utente, diritti = 0L)
  )

  function(data) {
    if (identical(data[["operation"]], "apply") && isFALSE(data[["dry_run"]])) {
      written <<- TRUE
    }
    rows <- requesters
    if (written) {
      rows[[length(rows) + 1L]] <- list(
        username = "mario.rossi@ubep.unipd.it", project_id = 9003L,
        role_name = "data entry", dag_name = NULL, expiration = "2027-01-01",
        user_rights = 0L
      )
    }
    do.call(
      istanza_doppia, c(rows, list(contract = contract, noti = noti))
    )(data)
  }
}


# Everything the round sent to Graph asking it to make somebody exist.
creazioni <- function() {
  Filter(function(req) {
    grepl("graph.example.org", req[["url"]], fixed = TRUE) &&
      identical(req[["method"]], "POST")
  }, inviate)
}


creazione_riuscita <- function() {
  function(req) {
    httr2::response(
      status_code = 201L,
      headers = list(`Content-Type` = "application/json"),
      body = charToRaw('{"id":"00000000-0000-0000-0000-00000000000a"}')
    )
  }
}


# `channel_account` is the account `registro_con_log()` signs the round's
# writes with; a test that wants the package without it passes `NULL`.
#
# `oggi` is what the clock says, in Rome, whenever the round reads it without
# an instant: by default the day of `at`, a round that runs on the day it is
# dated, computed here and not by the package. A test of a round whose day
# turns passes the days the successive readings give, the last one repeated.
# An `at` that does not read leaves the clock alone.
giro <- function(registro,
                 istanza,
                 directory = directory_doppia(),
                 creazione = creazione_riuscita(),
                 channel_account = "svc-canale-ubep",
                 at = "2026-08-14 03:00",
                 oggi = NULL,
                 ...) {
  inviate <<- list() # nolint: assignment_linter.
  # The doubles are built on the real clock, before it is faked: a date a
  # test writes relative to today, `redcap_today() - 1L` in a fixture, would
  # otherwise be computed on `oggi` when the round first reads the fixture.
  force(registro)
  force(istanza)
  force(directory)
  force(creazione)
  if (is.null(oggi)) {
    oggi <- as.Date(format(
      as.POSIXct(at, format = "%Y-%m-%d %H:%M", tz = "UTC"),
      "%Y-%m-%d", tz = "Europe/Rome"
    ))
  }
  if (!anyNA(oggi)) {
    vero <- redcap_today
    letture <- 0L
    testthat::local_mocked_bindings(
      redcap_today = function(now) {
        if (!missing(now)) {
          return(vero(now))
        }
        letture <<- letture + 1L # nolint: assignment_linter.
        as.Date(oggi[[min(letture, length(oggi))]])
      }
    )
  }
  httr2::with_mocked_responses(
    canale_mock(registro, istanza, directory, creazione),
    provisioning_reconcile(
      register_url = "registro.example.org",
      register_token = "t0ken",
      hosts = c(edc10 = "edc10.example.org", edc12 = "edc12.example.org"),
      secrets = c(edc10 = "s3cret", edc12 = "s3cret"),
      graph_token = "gr4ph",
      graph_url = "graph.example.org/v1.0",
      instances = c("edc10", "edc12"),
      channel_account = channel_account,
      at = at,
      ...
    )
  )
}


# An instance that cannot be reached at all. Written as a double rather than as
# a mock of its own so that Graph and the register keep being served from the
# one place they are served from everywhere else.
istanza_muta <- function() {
  function(data) stop("Could not resolve host")
}


# An instance that answers the planning read and loses the one that follows a
# write. The counter is what makes the two reads distinguishable: `applied` is
# a claim about the second, and there is no other way to take it away.
istanza_senza_rilettura <- function() {
  letture <- 0L
  function(data) {
    if (identical(data[["operation"]], "state")) {
      letture <<- letture + 1L # nolint: assignment_linter.
      if (letture > 1L) stop("Could not resolve host")
    }
    istanza_doppia(list())(data)
  }
}


test_that("the job never writes on a row the gate did not pass", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(
      list(username = "anna.bianchi@ubep.unipd.it", user_rights = 0L)
    ),
    dry_run = FALSE
  )

  # test
  # The guard this whole cycle owes the design. The requester is a user of the
  # project and cannot manage its users, so they could not have granted this
  # access by hand — and the channel must not become the way they can. Asserted
  # on the wire and not on a branch: nothing that writes left this machine.
  expect_length(scritture(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
})


test_that("a project_id that is not a number is named, not turned into a scope refusal", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", username = "", project_id = "9003abc")
    )),
    istanza_doppia(list())
  )

  # test
  # Without this the row reaches the gate, matches no granted key, and comes
  # back "you may not ask for that project" — a sentence the referent can only
  # act on by requesting a permission they already have. The row is not a pair
  # (no username yet, which is the ordinary state in this version), so nothing
  # upstream validated it.
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_PROGETTO_INESISTENTE"
  )
})


test_that("a decimal project_id is named, not coerced into a real one", {
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", username = "", project_id = "9003.7")
    )),
    istanza_doppia(list())
  )

  # test
  # as.integer("9003.7") is 9003L, not NA, so is.na() alone lets it through
  # as if 9003 had been asked for -- and 9003 exists in the fixture, so the
  # row would reach the gate and come back a scope refusal on a project
  # nobody asked about. The digit check is what still names it a data error.
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_PROGETTO_INESISTENTE"
  )
})


test_that("an instance that did not answer is not asked the gate's question", {
  # eval
  esito <- giro(registro_doppio(record_json(list())), istanza_muta())

  # test
  # Writing this as a data error would tell a referent "you are not authorized"
  # when the truth is "I could not ask". The row stays in the desired state and
  # the next round picks it up, which is what a transport error means.
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_NON_RAGGIUNGIBILE"
  )
})


test_that("a module too old to report the permission puts the row back in the queue", { # nolint: line_length_linter.
  # eval
  vecchia <- function(data) {
    body <- istanza_doppia(list())(data)
    parsed <- jsonlite::fromJSON(body, simplifyVector = FALSE)
    parsed[["results"]] <- lapply(parsed[["results"]], function(row) {
      row[["user_rights"]] <- NULL
      row
    })
    as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE, null = "null"))
  }
  esito <- giro(registro_doppio(record_json(list())), vecchia, dry_run = FALSE)

  # test
  # Measured on 2026-08-14: on 0.9.1 the field comes back on zero rows out of
  # seventeen. The instance answered, but not this question — and the gate
  # interrogates answers, never absences. IT gets the copy of the alert, which
  # is what puts the cause in front of somebody who can remove it.
  expect_length(scritture(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_AMBITO_NON_LEGGIBILE"
  )
})


test_that("a permission unreadable on one row alone also queues the row", { # nolint: line_length_linter.
  # eval
  senza_valore <- function(data) {
    body <- istanza_doppia(list())(data)
    parsed <- jsonlite::fromJSON(body, simplifyVector = FALSE)
    parsed[["results"]] <- lapply(parsed[["results"]], function(row) {
      # `[` with list(NULL) keeps the key and empties the value; `[[<- NULL`
      # would delete it, which is the *other* fault — the one above, where the
      # module never reports the field at all.
      row["user_rights"] <- list(NULL)
      row
    })
    as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE, null = "null"))
  }
  esito <- giro(
    registro_doppio(record_json(list())), senza_valore, dry_run = FALSE
  )

  # test
  # One granularity below the test above, and the same rule: the instance
  # answered and this row's permission is not an answer. A role deleted
  # underneath a row reads as null, and calling that "not authorized" sends a
  # referent who may well hold the permission to argue about an authorization
  # nobody can see. It is a refusal either way — what changes is who is told
  # and whether the row comes back.
  expect_length(scritture(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_PERMESSO_NON_LEGGIBILE"
  )
})


test_that("a server the channel does not serve is a transport error", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(record_id = "1", server = "edc07"))),
    istanza_doppia(list())
  )

  # test
  # The register offers thirteen instances and the module is on three. A row
  # for one of the other ten is not a badly filled request: it is a thing the
  # channel cannot do yet, and saying so keeps it pending instead of closing it
  # against whoever asked.
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_ISTANZA_SENZA_MODULO"
  )
})


test_that("a drifted dictionary stops the round before it reads a record", {
  # eval
  storto <- function(data) {
    if (identical(form_field_value(data[["content"]]), "metadata")) {
      parsed <- jsonlite::fromJSON(dizionario_json(), simplifyVector = FALSE)
      parsed <- lapply(parsed, function(field) {
        if (identical(field[["field_name"]], "outcome")) {
          field[["field_annotation"]] <- ""
        }
        field
      })
      return(as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE)))
    }
    registro_doppio(record_json(list()))(data)
  }
  esito <- giro(storto, istanza_doppia(list()))

  # test
  # A `@READONLY` that fell means a requester may have typed `applied` into the
  # outcome, so the register could be carrying a success nobody produced —
  # exactly the field the round is about to read to decide it has nothing to
  # do. Nothing is read and nothing is written.
  expect_true(esito[["fermato"]])
  expect_true(esito[["schema"]][["blocks"]])
  expect_length(importazioni(), 0L)
  expect_equal(nrow(esito[["esiti"]]), 0L)
})


test_that("an extra field on the form is reported and stops nothing", {
  # eval
  in_piu <- function(data) {
    if (identical(form_field_value(data[["content"]]), "metadata")) {
      parsed <- jsonlite::fromJSON(dizionario_json(), simplifyVector = FALSE)
      parsed[[length(parsed) + 1L]] <- list(
        field_name = "note_interne", field_type = "notes",
        select_choices_or_calculations = "", field_annotation = ""
      )
      return(as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE)))
    }
    registro_doppio(record_json(list()))(data)
  }
  esito <- giro(in_piu, istanza_doppia(list()))

  # test
  expect_false(esito[["fermato"]])
  expect_equal(
    esito[["schema"]][["tolerated"]], "DIZIONARIO_CAMPO_IN_PIU:note_interne"
  )
})


test_that("a request in scope is simulated and never written", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list())
  )
  simulate <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # Rollout point 1 is "dry_run only, over everything", and this is what the
  # referents read before anything writes: what would happen, in their own row.
  expect_length(scritture(), 0L)
  expect_length(simulate, 1L)
  expect_true(simulate[[1]][["body"]][["data"]][["dry_run"]])
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("an instance that echoes an entry nobody asked for does not abort the round", { # nolint: line_length_linter.
  # eval
  # The key that maps an echoed entry back to its record_id is rebuilt from
  # what the instance reports, with no normalization -- so one entry more
  # than was sent, for a pair the batch never carried, is not exotic. The
  # lookup this reads from has to answer "not mine" instead of raising: a
  # named atomic vector's `[[` throws "subscript out of bounds" on a miss,
  # which would abort the round and lose every outcome it had already
  # computed, for every instance, before anything reached the register.
  rumorosa <- function(data) {
    body <- istanza_doppia(list())(data)
    if (!identical(data[["operation"]], "apply")) {
      return(body)
    }
    parsed <- jsonlite::fromJSON(body, simplifyVector = FALSE)
    parsed[["results"]][[length(parsed[["results"]]) + 1L]] <- list(
      username = "estranea@ubep.unipd.it", project_id = 9099L,
      outcome = "creato",
      before = list(role_name = NULL, dag_name = NULL, expiration = NULL),
      after = list(
        role_name = "data entry", dag_name = NULL, expiration = NULL
      ),
      errors = list()
    )
    as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE, null = "null"))
  }
  esito <- giro(registro_doppio(record_json(list())), rumorosa)

  # test
  # One row went in, one row must come out: the extra entry is ignored, not
  # merged into a row, and its presence must not keep the real one from
  # being reported either.
  expect_equal(nrow(esito[["esiti"]]), 1L)
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("no record is written twice in one round", {
  # eval
  # Three projects rather than one, because the resolution now fills the same
  # UPN into every row that names the same person: two rows on one project
  # would be a duplicated pair, which is a fourth verdict and not the one this
  # test is about.
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", project_id = "9003"),
      list(record_id = "2", server = "edc07", project_id = "9004"),
      list(record_id = "3", project_id = "9005", expiration = "1999-01-01")
    )),
    istanza_doppia(list())
  )

  # test
  # A row can meet more than one verdict in one round — a form error and then
  # its instance being unreachable — and the register takes one outcome per
  # record. Two rows with the same record_id in one import body is a write
  # whose result depends on the order REDCap happens to apply them in.
  expect_false(any(duplicated(esito[["esiti"]][["record_id"]])))
})


test_that("the round fills the username from the tenant and the row becomes a pair", { # nolint: line_length_linter.
  # eval
  esito <- giro(registro_doppio(record_json(list())), istanza_doppia(list()))
  scritte <- identita_scritte()
  chieste <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # What the whole sub-project is for. The referent leaves `username` blank,
  # which is what the work instruction asks of them; the round resolves who the
  # row means against the tenant, writes the canonical UPN beside the verdict
  # that authorizes it, and only then is there a pair to act on. Before this
  # the row simply sat there, because the channel's only test of a pair was
  # whether somebody had typed a name into the form.
  expect_equal(scritte[["identity"]], "existing")
  expect_equal(scritte[["username"]], "mario.rossi@ubep.unipd.it")
  expect_length(chieste, 1L)
  expect_equal(
    chieste[[1]][["body"]][["data"]][["requests"]][[1]][["username"]],
    "mario.rossi@ubep.unipd.it"
  )
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("an identity nobody confirmed keeps the row away from every instance", { # nolint: line_length_linter.
  # eval
  # A namesake is enough, and it is the criterion of 2026-08-15: an account
  # carrying this surname whose contact address is not the one given. Nothing
  # here can tell "the same person, with an address we did not know" from
  # "somebody else with the same name", and only the referent can.
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_doppia(graph_user(officeLocation = "altro.rossi@example.org"))
  )

  # test
  # The gate is what this task exists to install, and this is the claim it
  # makes: not "the write was refused" but "the instance was never asked". A
  # row whose identity nobody has confirmed is not a pair, so there is nothing
  # to look up and nothing to compare against.
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_RECAPITO_NON_IDENTIFICA"
  )
  expect_equal(identita_scritte()[["identity"]], "ambiguous")
  expect_equal(identita_scritte()[["username"]], "")
})


test_that("a collision stops the row and leaves the proposal where a person reads it", { # nolint: line_length_linter.
  # eval
  # Under the surname criterion a collision is no longer a namesake — that is
  # caught earlier and comes back `ambiguous`. What is left is crooked data in
  # the tenant: an account whose UPN reads `mario.rossi` while its surname says
  # somebody else, so the UPN this row would compose is taken by a record that
  # does not answer to the name.
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_doppia(graph_user(
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ))
  )

  # test
  # The proposal goes into the register beside the verdict, which is decision
  # 11: without it the row hands a person two questions and no material. The
  # gate still stops it — a proposal is not a confirmation — and the code is
  # the one sub-project 5 will write the message from. It carries the
  # proposal, so a proposal that moves sends the message again. The round
  # asks the instances about the names it could propose, and nothing about
  # the row's pair.
  expect_length(interrogazioni_sulle_coppie(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]],
    "DATO_IDENTITA_IN_COLLISIONE:mario.rossi.2@ubep.unipd.it"
  )
  expect_equal(identita_scritte()[["identity"]], "collision")
  expect_equal(
    identita_scritte()[["username"]], "mario.rossi.2@ubep.unipd.it"
  )
})


test_that("a deactivated account keeps the row away from the instance and passes it to IT", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_doppia(graph_user(accountEnabled = FALSE))
  )

  # test
  # The person exists and cannot sign in: no right is granted, so no access
  # message leaves, and nobody is created in their place. The row waits under
  # a `TRASPORTO_` code and comes back by itself once IT has reactivated the
  # account. Its outcome goes to the row's owner with IT in copy, or to IT
  # alone when the round does not read the log, as here, where no other row
  # needs it. The channel enables nothing: the only call to Graph is the sweep.
  expect_length(interrogazioni(), 0L)
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_ACCOUNT_DISATTIVATO"
  )
  expect_equal(identita_scritte()[["identity"]], "disabled")
  expect_equal(
    identita_scritte()[["username"]], "mario.rossi@ubep.unipd.it"
  )
})


test_that("a revocation still reaches the instance when the account is deactivated", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list(request_status = "revoked"))),
    istanza_doppia(
      list(),
      list(username = "mario.rossi@ubep.unipd.it", project_id = 9003L)
    ),
    directory_doppia(graph_user(accountEnabled = FALSE))
  )
  revoche <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "revoke")
  }, interrogazioni())

  # test
  # Taking a right away does not need the person to sign in. Stopped at the
  # gate, the revocation would leave the right in REDCap with nothing in the
  # channel able to remove it, which is not what happened while a deactivated
  # account still read as `existing`.
  expect_equal(identita_scritte()[["identity"]], "disabled")
  expect_length(revoche, 1L)
  expect_equal(
    revoche[[1]][["body"]][["data"]][["requests"]][[1]][["username"]],
    "mario.rossi@ubep.unipd.it"
  )
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("an absence leaves the row pending and mails nobody about it", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota()
  )

  # test
  # An empty tenant is not a failed sweep: it answered, and what it said is
  # "nobody is there". `absent` is the one verdict the round acts on by itself,
  # so closing the row as a data error would mail a referent about something
  # nobody has to touch — which is how an alert stops being read.
  #
  # The instance **is** asked, and that is the difference `absent` makes among
  # the three verdicts the gate holds back: the question is about the
  # requester's rights, not about the person, and the answer is what decides
  # whether anybody may be made to exist. What must not happen is a write, and
  # a simulated round does not create either.
  expect_gt(length(interrogazioni()), 0L)
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
  expect_equal(esito[["esiti"]][["outcome_detail"]], "")
  expect_equal(identita_scritte()[["identity"]], "absent")
})


test_that("a row the resolution stopped reports the reason, and sheds the username it had", { # nolint: line_length_linter.
  # eval
  # A row that resolved on some earlier round and whose contact address has
  # since been emptied. The register therefore carries a username and a verdict
  # this round can no longer stand behind.
  esito <- giro(
    registro_doppio(record_json(list(
      contact_email = "",
      username = "mario.rossi@ubep.unipd.it", identity = "existing"
    ))),
    istanza_doppia(list())
  )

  # test
  # The resolution's own code travels through instead of a generic summary: a
  # row stopped before any verdict already knows exactly what is wrong with it,
  # and `DATO_RECAPITO_ASSENTE` is a sentence the referent can act on in one
  # gesture. And the empty verdict is written, not skipped: it is what takes
  # away the username the row earned back when it still resolved, which is the
  # value that has become false.
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(esito[["esiti"]][["outcome_detail"]], "DATO_RECAPITO_ASSENTE")
  expect_equal(identita_scritte()[["identity"]], "")
  expect_equal(identita_scritte()[["username"]], "")
})


test_that("a row stopped before any verdict keeps the username its filer typed", { # nolint: line_length_linter.
  # eval
  # The mirror of the test above, and the half that was missing. There the row
  # carried a verdict, so its username was the round's own writing and had to
  # go with it. Here nothing has ever resolved this row, so what sits in the
  # field is what the referent typed -- an address in the domain that is not
  # the contact address, also in the domain, which decision 12 refuses.
  esito <- giro(
    registro_doppio(record_json(list(
      contact_email = "spike.uno@ubep.unipd.it",
      username = "altro.utente@ubep.unipd.it"
    ))),
    istanza_doppia(list()),
    directory_doppia(graph_user(
      userPrincipalName = "spike.uno@ubep.unipd.it",
      givenName = "Spike", surname = "Uno",
      officeLocation = "spike.uno@example.org"
    ))
  )

  # test
  # Nothing is written back at all, and that is the property rather than a
  # side effect: the row is already where the resolution leaves it, so there is
  # no change to import. Before this the round emptied the field every pass and
  # then read its own emptiness back as a blank the referent had left, which is
  # how one row collected two different diagnoses without anybody touching it.
  expect_null(identita_scritte())
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_RECAPITO_INTERNO_DIVERGENTE"
  )
})


test_that("the gate reads the verdict the round just computed, never the stored one", { # nolint: line_length_linter.
  # eval
  # Decision 2, and the reason the resolution is a step of this round rather
  # than a job of its own: the register says this row was resolved four hours
  # ago and the tenant now says it is ambiguous.
  esito <- giro(
    registro_doppio(record_json(list(identity = "existing"))),
    istanza_doppia(list()),
    directory_doppia(graph_user(officeLocation = "altro.rossi@example.org"))
  )

  # test
  # A round that gated on the stored value would act on a verdict nobody
  # confirmed this pass — and on a failed sweep, on one nobody confirmed at
  # all. It is also the renamed-login case of sub-project 6 seen from here: the
  # row was `existing` and stops being so, and detecting that is all this
  # sub-project owes it.
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(identita_scritte()[["identity"]], "ambiguous")
})


test_that("an identity that did not move is not written back", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(
      username = "mario.rossi@ubep.unipd.it", identity = "existing"
    ))),
    istanza_doppia(list())
  )

  # test
  # The same filter the outcomes have had since the beginning, over the other
  # family of fields: without it every quiet night rewrites every row, and the
  # register's Logging — which is where this project keeps the history of who
  # changed what — fills up with edits nobody made.
  expect_length(importazioni(c("record_id", "username", "identity")), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("a real write is followed by a read-back, and applied_as comes from it", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE
  )
  riletture <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "state")
  }, inviate)

  # test
  # `applied` has to mean "read back", not "no error returned": an outcome that
  # only said the second would be the same thing as the four spike cases that
  # reported true while doing something else. So the round asks twice — once to
  # plan, once to see — and the second read is what applied_as carries. The
  # expiration asserted here is one the apply request never sent: only a
  # genuine re-read can produce it, never the write response's own plan.
  expect_length(scritture(), 1L)
  expect_length(riletture, 2L)
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
  expect_match(esito[["esiti"]][["applied_as"]], "expiration=2027-01-01")
})


test_that("una scrittura vera su un modulo al 4 si applica e si rilegge", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(contract = 4L),
    dry_run = FALSE
  )

  # test
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
})


test_that("a write that cannot be read back is not called applied", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_senza_rilettura(),
    dry_run = FALSE
  )

  # test
  # The write may well have landed. What is missing is the evidence, and
  # `applied` is a claim about evidence. The row goes back in the queue and the
  # next round re-applies it, which is harmless: the diff finds it conforming
  # and classifies it noop.
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_RILETTURA_FALLITA"
  )
  expect_equal(esito[["esiti"]][["applied_as"]], "")
})


test_that("two projects on one instance are two writes, never one", {
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", project_id = "9003"),
      list(record_id = "2", project_id = "9004")
    )),
    # The requester manages both projects, or the gate would refuse the second
    # row and there would be one write to count instead of two.
    istanza_doppia(list(project_id = 9003L), list(project_id = 9004L)),
    dry_run = FALSE
  )
  progetti <- lapply(scritture(), function(req) {
    unique(vapply(
      req[["body"]][["data"]][["requests"]],
      function(r) as.integer(r[["project_id"]]), integer(1)
    ))
  })

  # test
  # api.php refuses a mixed-project write with 400 and INTERNO, before touching
  # anything. A job that took that refusal would look like a broken instance,
  # and the diagnosis would start from the wrong end.
  expect_length(scritture(), 2L)
  expect_true(all(vapply(progetti, length, integer(1)) == 1L))
})


test_that("a diff miss does not leak into to_apply through an index shift", { # nolint: line_length_linter.
  # eval
  # provisioning_diff() always emits a row per desired entry -- see its own
  # union() of keys -- so a key miss cannot happen through the real diff, and
  # this cannot be reached honestly by feeding it a crafted register. Reached
  # here instead by mocking provisioning_diff() itself, the one seam that can
  # produce what a miss looks like to provisioning_reconcile(), without
  # touching the function under test.
  testthat::local_mocked_bindings(
    provisioning_diff = function(desired, actual) {
      # Only the second entry gets a row -- the first is the miss acted()
      # will find no key for.
      second <- desired[[2]]
      data.frame(
        username = as.character(second[["username"]]),
        project_id = as.integer(second[["project_id"]]),
        action = "aggiornato",
        stringsAsFactors = FALSE
      )
    }
  )

  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", project_id = "9003"),
      list(record_id = "2", project_id = "9004")
    )),
    istanza_doppia(list(project_id = 9003L), list(project_id = 9004L))
  )
  simulate <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # base::Filter() is unlist(lapply()) followed by x[which(ind)]: a
  # logical(0) element does not drop its own slot, it shifts every index
  # after it. The first entry (project 9003) is the miss; the second
  # (project 9004) is the one the mocked diff calls "aggiornato". The batch
  # has to carry only the second -- never the miss, and never both.
  expect_length(simulate, 1L)
  progetti <- unique(vapply(
    simulate[[1]][["body"]][["data"]][["requests"]],
    function(r) as.integer(r[["project_id"]]), integer(1)
  ))
  expect_equal(progetti, 9004L)
})


test_that("an apply the re-read never shows is not called applied", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    dry_run = FALSE
  )

  # test
  # The write came back with no error code -- exactly the shape of the spike
  # cases that reported success while doing something else. `istanza_doppia`
  # is a stateless double: its `state` answer never grows to include the pair
  # an `apply` just claimed to create, because nothing actually moved. The
  # cause is ours to chase, not the requester's, so the row returns to the
  # queue instead of closing on a claim nobody verified.
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_SCRITTURA_NON_CONFERMATA"
  )
})


test_that("a revoke the re-read still shows is not called applied", {
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1", request_status = "revoked")
    )),
    istanza_doppia(
      list(),
      list(username = "mario.rossi@ubep.unipd.it", project_id = 9003L)
    ),
    dry_run = FALSE
  )

  # test
  # The revoke's own response can say "revocato" with no error and still be
  # wrong: `istanza_doppia`'s `state` answer keeps reporting the pair it was
  # configured with regardless of what was written, so the re-read finds
  # exactly what the revoke was supposed to remove. Confirmation for a revoke
  # means absence, and absence is exactly what did not happen here.
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_SCRITTURA_NON_CONFERMATA"
  )
})


# An instance that holds the pair until a revoke is written for real, and
# then no longer does: the read-back after the revoke is what `applied` and
# `absent` are claims about, so the double has to move.
istanza_che_revoca <- function() {
  revocato <- FALSE
  function(data) {
    if (identical(data[["operation"]], "revoke") &&
          isFALSE(data[["dry_run"]])) {
      revocato <<- TRUE # nolint: assignment_linter.
    }
    rows <- list(list())
    if (!revocato) {
      rows <- c(rows, list(list(
        username = "mario.rossi@ubep.unipd.it", project_id = 9003L,
        role_name = "data entry"
      )))
    }
    do.call(istanza_doppia, rows)(data)
  }
}


test_that("a revoked row is revoked even when its last day has passed", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(
      request_status = "revoked",
      expiration = as.character(redcap_today() - 1L)
    ))),
    istanza_che_revoca(),
    dry_run = FALSE,
    at = giro_di_oggi
  )

  # test
  # The last day is checked because an apply would write it. A revoke writes
  # none, and refusing the row for it left the right on the instance with no
  # way for the register to remove it: the date never comes back.
  revocazioni <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "revoke")
  }, scritture())
  expect_length(revocazioni, 1L)
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
  expect_equal(esito[["esiti"]][["applied_as"]], "absent")
})


test_that("a requester whose access to the project has expired is refused", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list(expiration = as.character(redcap_today() - 1L))),
    dry_run = FALSE,
    at = giro_di_oggi
  )

  # test
  # The expiration travels in the module's own state reply, the one the gate
  # already reads, so a requester who holds User Rights on a project whose
  # access has expired is judged as one who holds none.
  expect_length(scritture(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
})


test_that("an active row whose last day has passed is still refused", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(
      expiration = as.character(redcap_today() - 1L)
    ))),
    istanza_che_revoca(),
    dry_run = FALSE,
    at = giro_di_oggi
  )

  # test
  # What the revocation fix must not touch: an active row past its last day
  # is a data error, and nothing is written to the instance for it.
  expect_length(scritture(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_SCADENZA_NON_VALIDA"
  )
})


test_that("a simulated write carries the module's own intention in applied_as", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list())
  )

  # test
  # A dry run changes nothing on the instance, so there is nothing to read
  # back: applied_as has to come from what the module says it would have
  # done, not from a state nobody wrote.
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
  expect_match(esito[["esiti"]][["applied_as"]], "role_name=data entry")
})


test_that("a sweep that failed is a transport error on every row, and nobody is asked", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1"),
      list(record_id = "2", server = "edc12", project_id = "9004")
    )),
    istanza_doppia(list()),
    function() stop("Could not resolve host")
  )

  # test
  # "I could not ask" is not "you are not the one". Every row goes back in the
  # queue and the next round picks it up, and no instance is interrogated at
  # all: the identity the register still carries was confirmed by some earlier
  # round and by nothing in this one, so acting on it would be acting on a
  # verdict nobody produced this pass. It is decision 2 read in the direction
  # that costs something.
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], rep("transport_error", 2L))
  expect_equal(
    esito[["esiti"]][["outcome_detail"]],
    rep("TRASPORTO_DIRECTORY_NON_RAGGIUNGIBILE", 2L)
  )
  expect_null(identita_scritte())
  expect_equal(nrow(esito[["istanze"]]), 0L)
})


test_that("a stopped row takes no transport error from its neighbour's instance", { # nolint: line_length_linter.
  # eval
  # Two rows on one instance, one resolved and one the gate stops, and the
  # instance is down. This is what the old "a row still waiting for an
  # identity" test protected, restated for the world where the round resolves
  # instead of waiting: before the transport outcome was restricted to rows the
  # round could actually have acted on, every register row for the server
  # collected TRASPORTO_NON_RAGGIUNGIBILE regardless of never having been
  # asked for.
  #
  # The second row is a namesake of the first with another contact address,
  # so the gate stops it as `ambiguous`. It used to be a person the tenant does
  # not hold, which the gate does not stop: that row waits for a creation, and
  # since 0.19.0 it takes the instance's code like a pair does.
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1"),
      list(record_id = "2", contact_email = "altro.rossi@example.org",
           project_id = "9004")
    )),
    istanza_muta()
  )
  esiti <- esito[["esiti"]]

  # test
  expect_equal(
    esiti[["outcome"]][esiti[["record_id"]] == "1"], "transport_error"
  )
  expect_equal(esiti[["outcome"]][esiti[["record_id"]] == "2"], "data_error")
  expect_equal(
    esiti[["outcome_detail"]][esiti[["record_id"]] == "2"],
    "DATO_RECAPITO_NON_IDENTIFICA"
  )
})


# A post that takes every message. The creation branch runs only with one:
# without it the key would die with the process, so a test that wants the
# round to reach a creation, or to prove that something else stopped it, has
# to switch the post on first, or it would pass on the missing post alone.
posta_accesa <- function(to, cc, subject, body, attachments = NULL) {
  list(ok = TRUE, errors = character())
}


test_that("an absence in scope is created, under the name the round found free", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # The name has to be the one the resolution checked, and the way to be sure
  # of that is that nothing composes it twice: the verdict carries it out and
  # the adapter is handed it. A second composition would let a round check that
  # one name is free and create another.
  expect_length(creazioni(), 1L)
  expect_equal(
    creazioni()[[1]][["body"]][["data"]][["userPrincipalName"]],
    "mario.rossi@ubep.unipd.it"
  )
  # The row stays `absent` this pass and becomes `created` at the next one,
  # which is decision 4 working as written: `created` is the row whose previous
  # verdict was `absent` and that now matches, and that memory lives in the
  # register. Nothing here has to remember anything.
  expect_equal(identita_scritte()[["identity"]], "absent")
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
})


test_that("a simulated round makes nobody exist", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    mailer = posta_accesa
  )

  # test
  # `UBEP_SCRITTURA` off means the round says what it would do, and creating a
  # person is not saying anything. It is the same line the instance writes are
  # on, and the one place it could have been forgotten: a creation is not a
  # write on an instance, so nothing else in the round would have stopped it.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
})


test_that("nobody is created while the post is off, and the round says so", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE
  )
  record <- round_record(esito, scrittura = TRUE, posta = FALSE)

  # test
  # `UBEP_SCRITTURA=1` with `UBEP_POSTA` off. The account would be born and
  # its key would have no road out: the post is the only one, and without it
  # the key dies with the process. So the row waits, as it waits for a silent
  # instance, and the round's record carries why. The code can only come
  # from the creation step, which is what proves the row got that far: the
  # instance answered, the gate let it through, and only the post stopped it.
  expect_length(creazioni(), 0L)
  expect_gt(length(interrogazioni()), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% esito[["errori"]])
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% record[["errori"]])
  expect_equal(nrow(esito[["credenziali"]]), 0L)
})


# A mailer shaped as the one the runner in `/opt` may still be: the package
# is installed before the runner, or the other way round, and a closure of the
# previous release does not know `attachments`.
posta_vecchia <- function(to, cc, subject, body) {
  list(ok = TRUE, errors = character())
}


test_that("nobody is created when the mailer cannot carry the welcome's attachments", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_vecchia
  )
  record <- round_record(esito, scrittura = TRUE, posta = TRUE)

  # test
  # The runner still has `function(to, cc, subject, body)`: the welcome would
  # die on the unused argument after the account was born, and the welcome
  # and the key with it. The gate before the creation says so instead, with
  # the code of a post that is not there.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% esito[["errori"]])
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% record[["errori"]])
  expect_equal(nrow(esito[["credenziali"]]), 0L)
})


test_that("a mailer that takes `...` is let through the gate", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, ...) {
      list(ok = TRUE, errors = character())
    }
  )

  # test
  expect_length(creazioni(), 1L)
  expect_false("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% esito[["errori"]])
})


test_that("nobody is created when an attachment of the welcome is missing or is not the approved one", { # nolint: line_length_linter.
  # eval
  verifica <- mail_welcome_attachments_check
  allegati <- mail_welcome_attachments()
  casi <- list(
    mancante = function(cartella) NULL,
    diverso = function(cartella) {
      for (allegato in allegati) {
        writeBin(charToRaw("not the approved bytes"), file.path(
          cartella, allegato[["file"]]
        ))
      }
    }
  )
  esiti <- lapply(names(casi), function(caso) {
    cartella <- withr::local_tempdir()
    casi[[caso]](cartella)
    testthat::local_mocked_bindings(
      mail_welcome_attachments_check = function() verifica(cartella)
    )
    esito <- NULL
    # The gate tells the journal which file stopped it: captured here, so
    # that the test says what it reads and the console stays quiet.
    giornale <- testthat::capture_messages(
      esito <- giro(
        registro_doppio(record_json(list())),
        istanza_doppia(list()),
        directory_vuota(),
        dry_run = FALSE,
        mailer = posta_accesa
      )
    )
    list(
      esito = esito, nati = length(creazioni()),
      giornale = paste(giornale, collapse = "")
    )
  })
  names(esiti) <- names(casi)

  # test
  # A welcome lost is not sent again, and the file is the one thing a
  # runner that starts cannot know has changed since: the round that is about
  # to create asks again, and waits if the file is not the approved one.
  for (r in esiti) {
    expect_equal(r[["nati"]], 0L)
    expect_equal(r[["esito"]][["esiti"]][["outcome"]], "pending")
    expect_true(
      "TRASPORTO_CREAZIONE_SENZA_POSTA" %in% r[["esito"]][["errori"]]
    )
  }
  primo <- allegati[[1L]][["file"]]
  expect_match(
    esiti[["mancante"]][["giornale"]],
    paste0("allegato del benvenuto mancante: ", primo), fixed = TRUE
  )
  expect_match(
    esiti[["diverso"]][["giornale"]],
    paste0("allegato del benvenuto diverso dall'approvato: ", primo),
    fixed = TRUE
  )
})


test_that("the gate on the attachments says in the journal which file stopped it", { # nolint: line_length_linter.
  # eval
  verifica <- mail_welcome_attachments_check
  cartella <- withr::local_tempdir()
  testthat::local_mocked_bindings(
    mail_welcome_attachments_check = function() verifica(cartella)
  )
  esito <- NULL
  giornale <- testthat::capture_messages(
    esito <- giro(
      registro_doppio(record_json(list())),
      istanza_doppia(list()),
      directory_vuota(),
      dry_run = FALSE,
      mailer = posta_accesa
    )
  )

  # test
  # The record carries the code of a post that is off, and nothing else: which
  # file was missing, or not the approved one, is in the journal.
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% esito[["errori"]])
  expect_match(
    paste(giornale, collapse = ""),
    mail_welcome_attachments()[[1L]][["file"]], fixed = TRUE
  )
})


test_that("a round with nobody to create does not complain about the post", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The code names a creation that was withheld, not a switch that is off:
  # with nobody to create, writing with the post off is the configuration the
  # runner documents, and it must not fail every round.
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
  expect_false("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% esito[["errori"]])
})


test_that("nobody is created for a row whose requester could not have granted it", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(
      list(username = "anna.bianchi@ubep.unipd.it", user_rights = 0L)
    ),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Guard D on the wire. Making an identity exist is a bigger act than granting
  # a right on one, so it cannot be bounded by less. This is also why the round
  # had to be rearranged: an `absent` row is not a pair, so before this it
  # stopped at the identity gate and never reached the instance that answers
  # the scope question at all.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
})


test_that("nobody is born from a request revoked before it was ever served", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(request_status = "revoked"))),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # `request_status` used to reach only `register_to_desired()`, so the creation
  # branch hung off the verdict alone and a row somebody had revoked still made
  # the person exist. The two are not the same question -- a revocation speaks
  # about the access and the verdict about who somebody is -- but nobody who
  # revokes an unserved request expects an account to be born from it, and the
  # register's own field note promises the opposite of a deletion: "absence is
  # not a request".
  #
  # It closes rather than waiting, and `applied` is the word this round already
  # uses for it: a revocation of a right that is not there is settled the same
  # way, with the read-back saying `absent`. Asking for absence and finding it
  # is a success, and `pending` would leave open for ever a row nobody will
  # touch again.
  expect_length(creazioni(), 0L)
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
  expect_equal(esito[["esiti"]][["applied_as"]], "absent")
})


test_that("a revocation of somebody who was never made is simulated on a dry run", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list(request_status = "revoked"))),
    istanza_doppia(list()),
    directory_vuota()
  )

  # test
  # The outcome is read off `dry_run` like every other settled row and is not
  # fixed at `applied` here: a simulated round reports what it would have
  # concluded, and a register that said `applied` while `UBEP_SCRITTURA` was off
  # would carry a success no round produced.
  expect_equal(esito[["esiti"]][["outcome"]], "simulated")
})


test_that("nobody is created while the instance that would say so is silent", {
  # eval
  # Both instances benches, so the question about names asks nobody and the
  # row reaches the gate on the scope question, the one guard for a row on a
  # silent instance. Left to production, the silence stops the row at the
  # name question before and the gate is never tried.
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_muta(),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa,
    banchi = c("edc10", "edc12")
  )

  # test
  # An instance that did not answer has not said "yes" and has not said "no".
  # Fail closed: the row waits, and the next round asks again. Creating on an
  # unanswered question would make the gate a thing that holds only while the
  # network does. It waits as a transport error, the next test says why.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
})


test_that("a person to create on a silent instance waits with the instance's code", { # nolint: line_length_linter.
  # eval
  # Both instances benches, so the question about names asks nobody: a
  # silent production stops the row before, on
  # `TRASPORTO_NOME_NON_VERIFICATO` (0.26.0, item 4 (b')).
  muta <- giro(
    registro_doppio(record_json(list())),
    istanza_muta(),
    directory_vuota(),
    banchi = c("edc10", "edc12")
  )
  senza_modulo <- giro(
    registro_doppio(record_json(list(server = "edc07"))),
    istanza_doppia(list()),
    directory_vuota()
  )

  # test
  # The row is `absent`, so it is not a pair and never enters the plan; it
  # reaches the instance only for the scope question. Left `pending`, it
  # waited without limit and without a word: the referent had the first
  # message and nothing after it, and nothing told us an instance was silent
  # for that row. It now waits the way a pair on the same instance waits, as a
  # transport error under the instance's own code, which comes back to the
  # queue every round and reaches us.
  expect_equal(identita_scritte()[["identity"]], "absent")
  expect_equal(muta[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    muta[["esiti"]][["outcome_detail"]], "TRASPORTO_NON_RAGGIUNGIBILE"
  )
  expect_equal(senza_modulo[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    senza_modulo[["esiti"]][["outcome_detail"]],
    "TRASPORTO_ISTANZA_SENZA_MODULO"
  )
})


test_that("a creation that failed leaves the row absent, with the reason on it", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    function(req) {
      httr2::response(
        status_code = 403L,
        headers = list(`Content-Type` = "application/json"),
        body = charToRaw('{"error":{"code":"Authorization_RequestDenied"}}')
      )
    },
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # The row keeps the verdict it had -- there is still nobody there -- and
  # carries the reason, so the next round retries. Idempotent by construction:
  # if the account did come into being despite the error, the sweep finds it
  # and the row becomes `created` without anything being created twice.
  expect_equal(identita_scritte()[["identity"]], "absent")
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_CREAZIONE_RIFIUTATA"
  )
})


test_that("a creation whose answer was lost counts as a lost key and welcome", {
  # eval
  persa <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    function(req) stop("Operation timed out"),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  record <- round_record(persa, scrittura = TRUE, posta = TRUE)
  rifiutata <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    function(req) {
      httr2::response(
        status_code = 403L,
        headers = list(`Content-Type` = "application/json"),
        body = charToRaw('{"error":{"code":"Authorization_RequestDenied"}}')
      )
    },
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # The POST went out and nothing came back. If Graph made the account, its
  # key was drawn in this process and dies with it: next round the sweep finds
  # the account, the row becomes `created` and then `applied`, and a person
  # holds rights on an account whose key nobody knows, with no alarm. So the
  # round counts it now as a key and a welcome lost -- the alarm on the lost
  # key is the one that sends IT to reset it -- and names the creation code
  # among its errors and on the row, which is where IT finds the person.
  expect_length(creazioni(), 1L)
  expect_equal(persa[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    persa[["esiti"]][["outcome_detail"]],
    "TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE"
  )
  expect_identical(record[["credenziali_perse"]], 1L)
  expect_identical(record[["benvenuti_persi"]], 1L)
  expect_identical(record[["credenziali_recapitate"]], 0L)
  expect_true("TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE" %in% record[["errori"]])
  expect_equal(nrow(persa[["credenziali"]]), 0L)
  # Graph's own refusal says nobody was born, and there is no key to lose.
  expect_identical(rifiutata[["posta"]][["credenziali_perse"]], 0L)
  expect_identical(rifiutata[["posta"]][["benvenuti_persi"]], 0L)
})


test_that("a person is not created for a request whose last day has passed", {
  # eval
  oggetti <- character()
  esito <- giro(
    registro_doppio(record_json(list(expiration = "1999-01-01"))),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      oggetti <<- c(oggetti, subject) # nolint: assignment_linter.
      list(ok = TRUE, errors = character())
    }
  )

  # test
  # A row whose person does not exist yet is not a pair, so it never went
  # through `validate_request()`: the account was born, the welcome and the
  # key left, and the error appeared one round later, on a person who now
  # exists for a request that could never be served. The code is the one the
  # validation gives, so it proves the row was validated before the creation
  # and not stopped somewhere else.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_SCADENZA_NON_VALIDA"
  )
  expect_equal(nrow(esito[["credenziali"]]), 0L)
  expect_false(any(grepl("Il tuo account UBEP", oggetti, fixed = TRUE)))
})


test_that("a person asked for twice on one project is created once", {
  # eval
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1"), list(record_id = "2")
    )),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  esiti <- esito[["esiti"]]

  # test
  # The pair the two rows will make once the person exists is one pair, and
  # the register already has a rule for that: the oldest row keeps it and the
  # others are duplicates. Applied only after the creation, it let both rows
  # try to make the same account in the same round.
  expect_length(creazioni(), 1L)
  expect_equal(esito[["credenziali"]][["record_id"]], "1")
  expect_equal(esiti[["outcome"]][esiti[["record_id"]] == "2"], "data_error")
  expect_equal(
    esiti[["outcome_detail"]][esiti[["record_id"]] == "2"],
    "DATO_COPPIA_DUPLICATA"
  )
})


# Graph as it answers a creation: a name it already holds is refused, which
# is what a second POST of the same name in one round meets.
graph_che_ricorda <- function() {
  nati <- character()
  function(req) {
    upn <- req[["body"]][["data"]][["userPrincipalName"]]
    if (upn %in% nati) {
      return(httr2::response(
        status_code = 400L,
        headers = list(`Content-Type` = "application/json"),
        body = charToRaw(paste0(
          '{"error":{"code":"Request_BadRequest","message":"Another object ',
          "with the same value for property userPrincipalName already ",
          'exists."}}'
        ))
      ))
    }
    nati <<- c(nati, upn) # nolint: assignment_linter.
    creazione_riuscita()(req)
  }
}


# The messages a round sent, `to` and `subject`, for a test that has to tell
# them apart before `posta_raccolta()` is defined.
posta_contata <- function() {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, subject = subject
      )
      list(ok = TRUE, errors = character())
    },
    mandate = function() mandate
  )
}


# Two rows waiting for an account on two projects, which the gate lets
# through on Anna's rights on both: the default person on 9003, and on 9004
# the same person, with what `...` changes.
due_righe_nuove <- function(...) {
  registro_doppio(record_json(
    list(record_id = "1"),
    utils::modifyList(list(record_id = "2", project_id = "9004"), list(...))
  ))
}


test_that("la stessa persona nuova su due progetti nasce una volta sola", {
  # eval
  posta <- posta_contata()
  esito <- giro(
    due_righe_nuove(),
    istanza_doppia(list(), list(project_id = 9004L)),
    directory_vuota(),
    graph_che_ricorda(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )
  esiti <- esito[["esiti"]]
  oggetti <- vapply(posta[["mandate"]](), `[[`, "", "subject")

  # test
  # One person, one account: one POST, one welcome, one key. The second row
  # waits as the first does, with no creation of its own to fail.
  expect_length(creazioni(), 1L)
  expect_equal(esito[["posta"]][["benvenuti_recapitati"]], 1L)
  expect_equal(esito[["posta"]][["credenziali_recapitate"]], 1L)
  expect_equal(sum(startsWith(oggetti, "[REDCap] Il tuo account UBEP")), 1L)
  expect_equal(esiti[["outcome"]], c("pending", "pending"))
  expect_equal(esiti[["outcome_detail"]], c("", ""))
  expect_equal(identita_scritte()[["identity"]], c("absent", "absent"))

  # eval
  # The next round, with the account in the tenant.
  giro(
    registro_doppio(record_json(
      list(record_id = "1", identity = "absent"),
      list(record_id = "2", project_id = "9004", identity = "absent")
    )),
    istanza_doppia(list(), list(project_id = 9004L)),
    directory_doppia(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Both rows find the account the round made for the person, as rows whose
  # account was created.
  expect_equal(identita_scritte()[["identity"]], c("created", "created"))
  expect_length(creazioni(), 0L)
})


test_that("una creazione condivisa che fallisce ferma tutte le righe della persona", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    due_righe_nuove(),
    istanza_doppia(list(), list(project_id = 9004L)),
    directory_vuota(),
    function(req) stop("Operation timed out"),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  esiti <- esito[["esiti"]]

  # test
  # One POST, so one key that may be lost; both rows carry the creation's
  # code, since the creation was theirs too, and both retry next round.
  expect_length(creazioni(), 1L)
  expect_equal(esito[["posta"]][["credenziali_perse"]], 1L)
  expect_equal(esito[["posta"]][["benvenuti_persi"]], 1L)
  expect_setequal(esiti[["record_id"]], c("1", "2"))
  expect_equal(
    esiti[["outcome_detail"]], rep("TRASPORTO_CREAZIONE_NON_RAGGIUNGIBILE", 2L)
  )
})


test_that("due persone nuove con lo stesso nome non fanno due POST dello stesso nome", { # nolint: line_length_linter.
  # eval
  posta <- posta_contata()
  esito <- giro(
    due_righe_nuove(contact_email = "altro.rossi@example.org"),
    istanza_doppia(list(), list(project_id = 9004L)),
    directory_vuota(),
    graph_che_ricorda(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )
  esiti <- esito[["esiti"]]
  benvenuti <- Filter(
    function(m) startsWith(m[["subject"]], "[REDCap] Il tuo account UBEP"),
    posta[["mandate"]]()
  )

  # test
  # Both names are free and they are the same name. The first row makes it;
  # the second waits, with no creation of its own and no error: whether it is
  # the same person with another address or a namesake is not the round's to
  # say.
  expect_length(creazioni(), 1L)
  expect_equal(
    creazioni()[[1]][["body"]][["data"]][["otherMails"]][[1]],
    "mario.rossi@example.org"
  )
  expect_equal(vapply(benvenuti, `[[`, "", "to"), "mario.rossi@example.org")
  expect_equal(esito[["posta"]][["credenziali_recapitate"]], 1L)
  expect_equal(esiti[["outcome"]], c("pending", "pending"))
  expect_equal(esiti[["outcome_detail"]], c("", ""))

  # eval
  # The next round, with the first person's account in the tenant.
  seguente <- giro(
    registro_doppio(record_json(
      list(record_id = "1", identity = "absent"),
      list(
        record_id = "2", project_id = "9004", identity = "absent",
        contact_email = "altro.rossi@example.org"
      )
    )),
    istanza_doppia(list(), list(project_id = 9004L)),
    directory_doppia(),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  esiti <- seguente[["esiti"]]

  # test
  # The second row now meets a namesake with another address, the case the
  # referent and IT settle.
  expect_length(creazioni(), 0L)
  expect_equal(
    esiti[["outcome_detail"]][esiti[["record_id"]] == "2"],
    "DATO_RECAPITO_NON_IDENTIFICA"
  )
})


# An instance that knows only some roles and refuses the others the way the
# module does. `Applier::resolveNames()` runs on a simulation too, so a dry-run
# apply already names a role the project does not have.
istanza_con_ruoli <- function(ruoli, ...) {
  base <- istanza_doppia(...)
  function(data) {
    body <- base(data)
    if (!identical(data[["operation"]], "apply")) {
      return(body)
    }
    parsed <- jsonlite::fromJSON(body, simplifyVector = FALSE)
    parsed[["results"]] <- lapply(parsed[["results"]], function(entry) {
      ruolo <- entry[["after"]][["role_name"]]
      if (!is.null(ruolo) && !ruolo %in% ruoli) {
        entry[["outcome"]] <- "errore"
        entry[["errors"]] <- list(list(
          code = "DATO_RUOLO_INESISTENTE",
          message = "role is not defined in this project"
        ))
      }
      entry
    })
    as.character(jsonlite::toJSON(parsed, auto_unbox = TRUE, null = "null"))
  }
}


test_that("a person is not created for a role the project does not have", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(role_name = "ruolo che non c'e'"))),
    istanza_con_ruoli("data entry", list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  prove <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)
  controllo <- giro(
    registro_doppio(record_json(list())),
    istanza_con_ruoli("data entry", list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Whether the role exists is the instance's to say, and only a write tells
  # it -- so the round rehearses the grant the person will get, as a dry run,
  # under the name it is about to create, before the person exists. The code
  # can only have come from that rehearsal, and the control shows the same
  # instance letting a role it knows through to the creation.
  expect_length(prove, 1L)
  expect_true(prove[[1]][["body"]][["data"]][["dry_run"]])
  expect_equal(
    prove[[1]][["body"]][["data"]][["requests"]][[1]][["username"]],
    "mario.rossi@ubep.unipd.it"
  )
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(esito[["esiti"]][["outcome_detail"]], "DATO_RUOLO_INESISTENTE")
  expect_equal(nrow(esito[["credenziali"]]), 0L)
  expect_equal(nrow(controllo[["credenziali"]]), 1L)
  expect_equal(controllo[["esiti"]][["outcome"]], "pending")
})


test_that("a simulated round already says the role does not exist", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(role_name = "ruolo che non c'e'"))),
    istanza_con_ruoli("data entry", list()),
    directory_vuota()
  )

  # test
  # The simulation is where the referents read what the round would do, and a
  # rehearsal that cannot refuse what the performance refuses cannot warn.
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_equal(esito[["esiti"]][["outcome_detail"]], "DATO_RUOLO_INESISTENTE")
})


test_that("a rehearsal the instance does not answer makes nobody exist", {
  # eval
  # The instance answers the state read and then stops answering.
  a_meta <- function(data) {
    if (identical(data[["operation"]], "apply")) {
      stop("Could not resolve host")
    }
    istanza_doppia(list())(data)
  }
  esito <- giro(
    registro_doppio(record_json(list())),
    a_meta,
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Not validated is not valid: the row waits, under the code of the call
  # that did not come back, and the next round rehearses again.
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_NON_RAGGIUNGIBILE"
  )
})


test_that("the credential leaves by one road and is on none of the others", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )
  credenziale <- esito[["credenziali"]][["credential"]][[1]]
  record <- round_record(esito, scrittura = TRUE, posta = TRUE)
  altrove <- c(
    unlist(esito[["esiti"]]),
    unlist(lapply(importazioni(), function(req) {
      form_field_value(req[["body"]][["data"]][["data"]])
    })),
    unlist(record)
  )

  # test
  # It comes out of the call that made the account and goes to sub-project 5,
  # which will deliver it. Everywhere else is a place it would outlive the act:
  # the register is read by referents, the telemetry record is shipped to a
  # workspace and kept, and standard output is what the timer collects. Checked
  # against what actually left the machine rather than against a branch, the
  # way the guard on out-of-scope writes is.
  expect_equal(nchar(credenziale), 24L)
  expect_equal(esito[["credenziali"]][["record_id"]], "1")
  expect_false(any(grepl(credenziale, altrove, fixed = TRUE)))
  expect_false("credenziali" %in% names(record))
})


campi_esito <- c(
  "record_id", "outcome", "outcome_detail", "outcome_at", "applied_as"
)


posta_che_rifiuta <- function(to, cc, subject, body, attachments = NULL) {
  list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
}


test_that("una riga la cui mail non parte non entra nel corpo dell'import", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE,
    mailer = posta_che_rifiuta
  )

  # test
  # This is the invariant of the whole file: send first, write after. A row the
  # referent was not told about does not become history in the register, so the
  # next round finds it changed again and tries once more. The queue is the
  # register itself.
  expect_length(importazioni(campi_esito), 0L)
  expect_equal(esito[["scritte"]], 0L)
  expect_true("TRASPORTO_POSTA_RIFIUTATA" %in% esito[["errori"]])
  expect_equal(esito[["posta"]][["posta_fallite"]], 1L)
})


test_that("senza mailer il giro si comporta come prima di questo file", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The default has to be silence, or installing the package would start a
  # mail on the next timer.
  expect_length(importazioni(campi_esito), 1L)
  expect_equal(esito[["posta"]][["posta_partite"]], 0L)
  expect_false(esito[["posta"]][["posta_dirottata"]])
})


test_that("una mail partita apre la strada alla scrittura della sua riga", {
  # eval
  mandate <- 0L
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      # The grant also sends the access message, which has no row to open.
      if (!e_di_accesso(subject)) {
        mandate <<- mandate + 1L # nolint: assignment_linter.
      }
      list(ok = TRUE, errors = character())
    }
  )

  # test
  expect_equal(mandate, 1L)
  expect_length(importazioni(campi_esito), 1L)
  expect_equal(esito[["posta"]][["posta_partite"]], 1L)
})


test_that("il messaggio nomina l'identita' che questo giro ha stabilito", {
  # eval
  corpo <- NULL
  giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      # The mail of the round, not the access message the grant also sends.
      if (!e_di_accesso(subject)) {
        corpo <<- body # nolint: assignment_linter.
      }
      list(ok = TRUE, errors = character())
    }
  )

  # test
  # The fixture files the row the way a referent does, with `username` and
  # `identity` blank. The round resolves them and writes them through the
  # identity door *before* the mail leaves, so the entry speaks of the
  # identity this same round produced: an account found, on a row never
  # worked, so no key comes.
  expect_match(
    corpo, "accesso concesso. L'account c'era gi\u00e0, quindi nessuna chiave.",
    fixed = TRUE
  )
})


test_that("il giro passa al benvenuto l'host dell'istanza della riga", {
  # eval
  mandate <- list()
  giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, subject = subject, body = body
      )
      list(ok = TRUE, errors = character())
    }
  )
  a <- function(chi, oggetto) {
    Filter(function(m) {
      identical(m[["to"]], chi) && grepl(oggetto, m[["subject"]], fixed = TRUE)
    }, mandate)
  }

  # test
  # The address is not composed from `server` and not written anywhere in the
  # package: the round already holds the inventory's map, and this is the test
  # that it hands it on. Forgetting to would cost nothing visible -- the
  # welcome leaves without the two lines -- which is why it is pinned here.
  benvenuto <- a("mario.rossi@example.org", "Il tuo account UBEP")
  chiave <- a("anna.bianchi@ubep.unipd.it", "Chiave d'ingresso da consegnare")
  expect_length(benvenuto, 1L)
  expect_length(chiave, 1L)
  expect_match(
    benvenuto[[1L]][["body"]], "REDCap si apre da: https://edc10.example.org/",
    fixed = TRUE
  )
  expect_false(grepl("example.org", chiave[[1L]][["body"]], fixed = TRUE))
})


test_that("un benvenuto perso arriva fino al record del giro", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      if (identical(to, "mario.rossi@example.org")) {
        return(list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA"))
      }
      list(ok = TRUE, errors = character())
    }
  )
  record <- round_record(esito, scrittura = TRUE, posta = TRUE)

  # test
  # Counted where the key is counted, and carried by the same road: the
  # round's `posta`, then the record the alarm reads.
  expect_true("POSTA_BENVENUTO_PERSO" %in% esito[["errori"]])
  expect_identical(record[["benvenuti_persi"]], 1L)
  expect_identical(record[["benvenuti_recapitati"]], 0L)
  expect_identical(record[["credenziali_recapitate"]], 1L)
  expect_identical(record[["posta_fallite"]], 0L)
  # The outcome of the row that made the account still goes in.
  expect_length(importazioni(campi_esito), 1L)
})


test_that("senza mailer il giro porta anche i benvenuti a zero", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  expect_identical(esito[["posta"]][["benvenuti_recapitati"]], 0L)
  expect_identical(esito[["posta"]][["benvenuti_persi"]], 0L)
})


test_that("senza mailer il giro porta anche gli accessi a zero", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  expect_identical(esito[["posta"]][["accessi_recapitati"]], 0L)
  expect_identical(esito[["posta"]][["accessi_persi"]], 0L)
})


test_that("una riga cambiata dopo l'applicazione non si riapplica da sola", {
  # eval
  # The round's seal, in the owners' log it reads the seal from: with the
  # channel's account configured, the field alone says nothing.
  sigillato <- as.character(jsonlite::toJSON(list(list(
    timestamp = "2026-08-12 05:00", username = "svc-canale-ubep",
    action = "Update record (API) 1",
    details = "applied_seal = '000000000000'", record = "1"
  )), auto_unbox = TRUE))
  esito <- giro(
    registro_doppio(
      record_json(list(
        record_id = "1", outcome = "applied",
        applied_seal = "000000000000"
      )),
      proprietari = sigillato
    ),
    istanza_doppia(list()),
    dry_run = FALSE
  )

  # test
  # The seal the round wrote does not match what the row asks for now, so
  # somebody edited it after it was applied. Applying again would grant
  # whatever the edit says, on the authority of a round that ran before the
  # edit existed -- and REDCap has no per-row ownership to stop it, which is
  # the whole reason this branch exists.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  # Not merely "nothing was written": the row never reached an instance at
  # all. A held row is stopped where `withdrawn` is stopped, before the desired
  # state is built, so no instance is ever asked about it.
  expect_length(scritture(), 0L)
  expect_length(interrogazioni(), 0L)
})


test_that("il giro sigilla la riga che ha appena applicato", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(record_id = "1"))),
    istanza_che_scrive(),
    dry_run = FALSE
  )
  scritto <- sigilli_scritti()

  # test
  # Without this the protection never starts: a row carrying no seal is a row
  # that cannot have been modified after it was applied, so every row would
  # stay unprotected for ever and the branch above would never fire once.
  expect_equal(as.character(scritto[["record_id"]]), "1")
  expect_true(nzchar(as.character(scritto[["applied_seal"]])))
  expect_equal(as.character(scritto[["seal_state"]]), "intact")
})


test_that("lo username che il giro risolve non fa sembrare cambiata la riga", {
  # eval
  esito <- giro(
    registro_doppio(record_json(list(record_id = "1"))),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The round resolves `username` and writes it back in the same pass, so the
  # register holds a different value after the round than the one the round
  # read. `username` is inside the seal -- it has to be, since changing it
  # changes who gets the access -- so a seal computed from the row as read
  # would stop matching the moment the round's own write landed, and every
  # applied row would come back `held` one round later. The mechanism would
  # accuse itself, systematically, on the ordinary path.
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]),
    request_seal(riga_come_registro(
      record_id = "1", username = "mario.rossi@ubep.unipd.it"
    ))
  )
})


# The event log as REDCap answers it, newest first.
eventi_json <- function(...) {
  as.character(jsonlite::toJSON(lapply(list(...), function(e) {
    utils::modifyList(
      list(
        timestamp = "2026-09-01 02:45", username = "", action = "Update record",
        details = "", record = "1"
      ),
      e
    )
  }), auto_unbox = TRUE))
}


test_that("l'approvazione di chi ha creato la riga la sblocca, e la risigilla", { # nolint: line_length_linter.
  # eval
  # Two seals, and the test is worth writing because they differ. What the
  # approval has to carry is the seal of the row **as the register holds it**,
  # username still blank; what the round writes back afterwards is the seal of
  # the row once this same pass has resolved the username into it.
  approvato <- request_seal(riga_come_registro(record_id = "1"))
  risigillato <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  esito <- giro(
    registro_doppio(
      record_json(list(
        record_id = "1",
        applied_seal = "000000000000", approved_seal = approvato
      )),
      eventi = eventi_json(
        list(
          username = "anna.bianchi@ubep.unipd.it",
          details = paste0("approved_seal = '", approvato, "'")
        ),
        list(
          username = "bruno.verdi@ubep.unipd.it",
          details = "role_name = 'data entry'"
        )
      )
    ),
    # Bruno wrote the change, so the gate judges Bruno's rights.
    istanza_che_scrive(richiedenti = c(
      "anna.bianchi@ubep.unipd.it", "bruno.verdi@ubep.unipd.it"
    )),
    dry_run = FALSE
  )

  # test
  # The other half of the protection, and the half that has to work or the
  # register fills up with rows nobody can ever clear. The approval carries
  # this row's seal and comes from whoever created the row, who is not who
  # changed it, so the round applies it -- and seals the row again, at its new
  # value, so the approval covers this change and stops there.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), risigillato
  )
  # `approved` and not `intact`: the two say different things about the same
  # row, and only one of them is true here. `intact` is what a row carries
  # when nobody has ever contested it, and this row was contested and cleared
  # -- writing `intact` would leave the register unable to tell the two apart
  # one round after the protection fired, which is the state the log would
  # then be the only witness of.
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "approved")
})


test_that("il giro dopo non retrocede una riga approvata a intatta", {
  # eval
  # The row as it stands once the approval has already been applied: seal in
  # force, `approved` beside it, username resolved so this round has nothing
  # to rewrite. Nobody has touched it since.
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  esito <- giro(
    registro_doppio(
      record_json(list(
        record_id = "1", username = "mario.rossi@ubep.unipd.it",
        identity = "existing", outcome = "applied",
        applied_seal = fermo, seal_state = "approved"
      ))
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The row really is applied on this pass, and the assertion below is worth
  # nothing without it: a fixture the round stops earlier -- on the identity,
  # as the first draft of this test did -- writes no seal either, and would
  # pass while proving nothing.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")

  # Nothing goes through the seal door at all. The seal has not moved and the
  # state must not either: a state recomputed as `intact` on every ordinary
  # round would erase the approval one pass after it was granted, and the
  # third value would name a state that lasts four hours.
  expect_null(sigilli_scritti())
})


# Creation events in the shape REDCap answers a `logtype = "record_add"` with.
# `details` carries the forged name on purpose: it is where an importer's
# chosen `requested_by` actually lands, and a reader that took it from there
# would be reading the payload instead of the authentication.
creazioni_finte <- function(...) {
  as.character(jsonlite::toJSON(
    lapply(list(...), function(evento) {
      utils::modifyList(
        list(
          timestamp = "2026-08-14 01:00",
          username = "anna.bianchi@ubep.unipd.it",
          action = "Create record (import) 1",
          details = "record_id = '1'",
          record = "1"
        ),
        evento
      )
    }),
    auto_unbox = TRUE
  ))
}


# The register as REDCap answers its event log, which the double above does
# not: `beginTime` keeps only the events from that hour on, in the instance's
# clock, and `record` only that row's. And every import the round makes
# becomes an event signed by the account that holds the token, on top of the
# log, carrying only the fields it changed -- which is what REDCap does, so a
# round that wrote something before reading the log reads its own write, and
# reads it without the fields that did not move. `storia` is what happened
# before the round, newest first. Asked for the owners' log, it answers with
# every row's events and the creations below them.
registro_con_log <- function(records,
                             storia = list(),
                             canale = "svc-canale-ubep",
                             creazioni = NULL) {
  base <- registro_doppio(records, creazioni = creazioni)
  scritti <- list()
  righe <- jsonlite::fromJSON(records, simplifyVector = FALSE)
  names(righe) <- vapply(
    righe, function(r) as.character(r[["record_id"]]), character(1)
  )
  completa <- function(e) {
    utils::modifyList(
      list(
        timestamp = "2026-08-14 02:45", username = "",
        action = "Update record", details = "", record = "1"
      ),
      e
    )
  }
  function(data) {
    if (identical(form_field_value(data[["action"]]), "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      for (r in sent) {
        id <- as.character(r[["record_id"]])
        campi <- Filter(function(campo) {
          !identical(
            as.character(righe[[id]][[campo]] %||% ""),
            as.character(r[[campo]])
          )
        }, setdiff(names(r), "record_id"))
        if (length(campi) == 0L) {
          next
        }
        righe[[id]][campi] <<- r[campi] # nolint: assignment_linter.
        scritti <<- c(list(list( # nolint: assignment_linter.
          timestamp = "2026-08-14 05:00", username = canale,
          action = paste0("Update record (API) ", id),
          details = paste0(
            campi, " = '", vapply(r[campi], as.character, ""), "'",
            collapse = ", "
          ),
          record = id
        )), scritti)
      }
    }
    # The owners' log, `logtype = "record"`: every row's events with no
    # window, newest first, and the creations at the bottom, as REDCap holds
    # them under the oldest stamps.
    if (identical(form_field_value(data[["content"]]), "log") &&
          identical(form_field_value(data[["logtype"]] %||% ""), "record")) {
      nati <- jsonlite::fromJSON(
        base(list(content = "log", logtype = "record_add")),
        simplifyVector = FALSE
      )
      if (!is.null(names(nati))) {
        nati <- list()
      }
      return(as.character(jsonlite::toJSON(
        c(lapply(c(scritti, storia), completa), nati), auto_unbox = TRUE
      )))
    }
    if (identical(form_field_value(data[["content"]]), "log") &&
          is.null(data[["logtype"]])) {
      inizio <- form_field_value(data[["beginTime"]] %||% "")
      riga <- form_field_value(data[["record"]] %||% "")
      eventi <- Filter(
        function(e) {
          (!nzchar(inizio) || e[["timestamp"]] >= inizio) &&
            (!nzchar(riga) || identical(e[["record"]], riga))
        },
        lapply(c(scritti, storia), completa)
      )
      return(as.character(jsonlite::toJSON(eventi, auto_unbox = TRUE)))
    }
    base(data)
  }
}


# What the round asked of the event log, creations aside: one list per call,
# with the window and the record it named, `""` where it named none.
log_chiesti <- function() {
  lapply(
    Filter(function(req) {
      data <- req[["body"]][["data"]]
      identical(form_field_value(data[["content"]] %||% ""), "log") &&
        is.null(data[["logtype"]])
    }, inviate),
    function(req) {
      data <- req[["body"]][["data"]]
      list(
        beginTime = form_field_value(data[["beginTime"]] %||% ""),
        record = form_field_value(data[["record"]] %||% "")
      )
    }
  )
}


test_that("una modifica di due giorni fa e' ancora di chi l'ha fatta", {
  # eval
  # Bruno edits the row applied on the 12th at 22:00, instance time; the
  # rounds after hold it. On the 13th at 23:00 Bruno himself pastes the seal.
  # A round of the 14th at 03:00 UTC that asked for the last 24 hours would
  # see the approval and not the edit, find nobody who made the change, and
  # take Bruno's approval as somebody else's. The username is already the one
  # the round resolves, so the round writes nothing before reading the log.
  approvato <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  esito <- giro(
    registro_con_log(
      record_json(list(
        record_id = "1", username = "mario.rossi@ubep.unipd.it",
        identity = "existing", outcome = "applied",
        applied_seal = "000000000000", seal_state = "intact",
        approved_seal = approvato
      )),
      storia = list(
        list(
          timestamp = "2026-08-13 23:00",
          username = "bruno.verdi@ubep.unipd.it",
          details = paste0("approved_seal = '", approvato, "'")
        ),
        list(
          timestamp = "2026-08-12 22:00",
          username = "bruno.verdi@ubep.unipd.it",
          details = "role_name = 'data entry'"
        )
      )
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The log is asked for the row and for all of it: who changed a row since
  # it was applied does not stop mattering after a day.
  expect_equal(log_chiesti(), list(list(beginTime = "", record = "1")))
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


# What the round wrote when it applied the row, in an earlier pass: the seals
# door's event, the one that names the channel's account in the row's log as
# the mark of an execution.
esecuzione <- function(sigillo = "000000000000") {
  list(
    timestamp = "2026-08-12 05:00", username = "svc-canale-ubep",
    action = "Update record (API) 1",
    details = paste0(
      "applied_seal = '", sigillo, "', seal_state = 'intact'"
    )
  )
}


test_that("la riscrittura dello username da parte del canale non sblocca chi ha modificato", { # nolint: line_length_linter.
  # eval
  # Bruno changes the role of a row the round applied and blanks its username.
  # The round resolves the username again and writes it back before it reads
  # the log, so the newest write of an intent field is the channel's.
  riga <- list(
    record_id = "1", identity = "existing", outcome = "applied",
    role_name = "read only", username = "", applied_seal = "000000000000",
    seal_state = "intact"
  )
  attuale <- request_seal(do.call(riga_come_registro, riga))
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(c(riga, list(approved_seal = attuale)))),
      storia = list(
        list(
          username = "bruno.verdi@ubep.unipd.it",
          details = paste0("approved_seal = '", attuale, "'")
        ),
        list(
          username = "bruno.verdi@ubep.unipd.it",
          details = "role_name = 'read only', username = ''"
        ),
        esecuzione()
      )
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # Precondition: the round did rewrite the username, which is the write that
  # lands in the log under the channel's name.
  expect_equal(
    as.character(identita_scritte()[["username"]]), "mario.rossi@ubep.unipd.it"
  )
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("con il campo nuovo vuoto nessuna riga sigillata diventa held", {
  # eval
  # A row the round carried out before `distinct_username` existed, sealed
  # then with the value `request_seal()` gave it: computed at `aeab3b6`, a
  # literal so that it cannot follow the code it checks. The register exports
  # the new field empty, as it will on every row on the day of the import.
  prima <- "ae079ddd2c78"
  esito <- giro(
    registro_con_log(
      record_json(list(
        record_id = "1", username = "mario.rossi@ubep.unipd.it",
        identity = "existing", outcome = "applied", applied_seal = prima,
        seal_state = "intact", distinct_username = ""
      )),
      storia = list(esecuzione(prima))
    ),
    istanza_doppia(
      list(),
      list(
        username = "mario.rossi@ubep.unipd.it", role_name = "data entry",
        user_rights = 0L
      )
    ),
    dry_run = FALSE
  )

  # test
  # The seal has not moved, so the row is not held and its seal is not
  # written again: the round finds the right in place and settles it.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_null(sigilli_scritti())
  expect_length(scritture(), 0L)
})


# A row the round applied in an earlier pass and somebody changed since: the
# role is not the one sealed. The username is already the one the round
# resolves, so nothing is written before the log is read.
riga_cambiata <- function(...) {
  utils::modifyList(
    list(
      record_id = "1", username = "mario.rossi@ubep.unipd.it",
      identity = "existing", outcome = "applied", role_name = "read only",
      applied_seal = "000000000000", seal_state = "intact"
    ),
    list(...)
  )
}


sigillo_cambiata <- function(...) {
  request_seal(do.call(riga_come_registro, riga_cambiata(...)))
}


# One round over that row. `storia` is what people did after the round applied
# it, newest first; the execution itself is appended below it.
giro_cambiata <- function(storia,
                          approvato = "",
                          istanza = istanza_che_scrive(),
                          riga = riga_cambiata(),
                          creazioni = NULL,
                          ...) {
  giro(
    registro_con_log(
      record_json(utils::modifyList(riga, list(approved_seal = approvato))),
      storia = c(storia, list(esecuzione())),
      creazioni = creazioni
    ),
    istanza,
    dry_run = FALSE,
    ...
  )
}


cambio <- function(chi, details = "role_name = 'read only'", ...) {
  list(username = chi, details = details, ...)
}


approvazione <- function(chi, sigillo = sigillo_cambiata(), ...) {
  list(username = chi, details = paste0("approved_seal = '", sigillo, "'"), ...)
}


anna <- "anna.bianchi@ubep.unipd.it"
bruno <- "bruno.verdi@ubep.unipd.it"
cinzia <- "cinzia.rossi@ubep.unipd.it"


test_that("chi ha creato la riga la cambia, e il giro la esegue subito", {
  # eval
  esito <- giro_cambiata(list(cambio(anna)))

  # test
  # Anna's own request, changed by Anna: nobody else's work was touched, so
  # nobody else has anything to approve. The round carries it out and seals
  # the new version, as after any execution.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), sigillo_cambiata()
  )
  # `intact`: the row was changed, not contested.
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "intact")
})


test_that("chi cambia la riga di un altro la ferma finche' chi l'ha creata non approva", { # nolint: line_length_linter.
  # eval
  esito <- giro_cambiata(list(cambio(bruno)))

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "modified")
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), "000000000000"
  )
})


test_that("l'approvazione di chi ha cambiato la riga non vale", {
  # eval
  esito <- giro_cambiata(
    list(approvazione(bruno), cambio(bruno)),
    approvato = sigillo_cambiata()
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("l'approvazione di un terzo non vale", {
  # eval
  esito <- giro_cambiata(
    list(approvazione(cinzia), cambio(bruno)),
    approvato = sigillo_cambiata()
  )

  # test
  # Cinzia did not make the change and did not make the request either. The
  # one person a change to Anna's request waits for is Anna.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("l'approvazione di chi ha creato la riga vale", {
  # eval
  esito <- giro_cambiata(
    list(approvazione(anna), cambio(bruno)),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno))
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "approved")
})


test_that("chi ha creato la riga la cambia dopo una modifica approvata ed eseguita, e il giro la esegue", { # nolint: line_length_linter.
  # eval
  # Newest first. Bruno changed the row, Anna approved it, a round applied it
  # and sealed 111111111111; then Anna changed the expiration.
  esito <- giro_cambiata(
    list(
      cambio(anna, paste0("expiration = '", scadenza_futura, "'")),
      esecuzione("111111111111"),
      approvazione(anna, "111111111111"),
      cambio(bruno)
    ),
    riga = riga_cambiata(
      expiration = scadenza_futura, applied_seal = "111111111111"
    )
  )

  # test
  # Bruno's change is behind the newest execution and was carried out with
  # Anna's leave. What is left is Anna's own edit, carried out at once.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
})


test_that("chi ha creato la riga e la cambia dopo un altro non fa sua la modifica dell'altro", { # nolint: line_length_linter.
  # eval
  # Bruno changes the role, Anna then changes the expiration. The version the
  # round would carry out holds Bruno's change too.
  esito <- giro_cambiata(
    list(cambio(anna, "expiration = '2027-01-31'"), cambio(bruno)),
    riga = riga_cambiata(expiration = "2027-01-31")
  )

  # test
  # A later edit by the creator is not an approval: it does not say she saw
  # what Bruno did, and an approval is the one act that does. Waiting for the
  # seal costs her a paste; reading her edit as consent would carry out a
  # change to her request that nobody approved.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


# The revokes the round sent for real, and the usernames the state read asked
# about: the scope gate can judge only the rights the instance was asked for.
revoche <- function() {
  Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "revoke")
  }, scritture())
}


chiesti_allo_stato <- function() {
  unique(unlist(lapply(interrogazioni(), function(req) {
    data <- req[["body"]][["data"]]
    if (!identical(data[["operation"]], "state")) {
      return(character())
    }
    vapply(data[["requests"]] %||% list(), function(p) {
      as.character(p[["username"]])
    }, character(1))
  })))
}


# A row Anna filed, applied, and now revoked; the instance holds the person.
revocata <- function(...) {
  riga_cambiata(role_name = "data entry", request_status = "revoked", ...)
}


con_mario <- function(...) {
  c(
    list(...),
    list(list(
      username = "mario.rossi@ubep.unipd.it", role_name = "data entry",
      user_rights = 0L
    ))
  )
}


test_that("chi gestisce il progetto revoca la richiesta di un altro senza approvazione", { # nolint: line_length_linter.
  # eval
  esito <- giro_cambiata(
    list(cambio(bruno, "request_status = 'revoked'")),
    riga = revocata(),
    istanza = do.call(istanza_doppia, con_mario(
      list(), list(username = bruno, user_rights = 1L)
    ))
  )

  # test
  # Decided on 2026-10-15: taking an access away grants nothing, and Bruno
  # could have removed Mario from the project by hand. The double keeps the
  # row it was asked to remove, so the read-back does not confirm the revoke;
  # what this pins is that it was sent, and that Bruno's rights were asked.
  expect_false(as.character(esito[["esiti"]][["outcome"]]) == "held")
  expect_length(revoche(), 1L)
  expect_true(bruno %in% chiesti_allo_stato())
})


test_that("chi non gestisce il progetto non revoca la richiesta di un altro", {
  # eval
  esito <- giro_cambiata(
    list(cambio(bruno, "request_status = 'revoked'")),
    riga = revocata(),
    istanza = do.call(istanza_doppia, con_mario(
      list(), list(username = bruno, user_rights = 0L)
    ))
  )

  # test
  # Without User Rights on the project the exception does not apply, and the
  # revocation is a change like any other: it waits for Anna.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    paste0("SIGILLO_DIVERSO:", sigillo_cambiata(
      role_name = "data entry", request_status = "revoked"
    ))
  )
  expect_length(scritture(), 0L)
  # Held at the gate, the row keeps its seal and its state says it moved.
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "modified")
})


test_that("una revoca che cambia anche il ruolo aspetta chi ha creato la riga", { # nolint: line_length_linter.
  # eval
  esito <- giro_cambiata(
    list(cambio(
      bruno, "request_status = 'revoked', role_name = 'data entry'"
    )),
    riga = revocata(),
    istanza = do.call(istanza_doppia, con_mario(
      list(), list(username = bruno, user_rights = 1L)
    ))
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("la revoca libera non chiede i diritti di chi ha creato la riga", {
  # eval
  # Anna no longer manages the project; Bruno does, and revokes.
  esito <- giro_cambiata(
    list(cambio(bruno, "request_status = 'revoked'")),
    riga = revocata(),
    istanza = do.call(istanza_doppia, con_mario(
      list(user_rights = 0L), list(username = bruno, user_rights = 1L)
    ))
  )

  # test
  # The revocation stands on Bruno's authority, which is the one the gate
  # asks: Anna had no hand in it.
  expect_false(
    as.character(esito[["esiti"]][["outcome_detail"]]) ==
      "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 1L)
})


test_that("diritti illeggibili di chi revoca tengono la riga in coda", {
  # eval
  esito <- giro_cambiata(
    list(cambio(bruno, "request_status = 'revoked'")),
    riga = revocata(),
    istanza = do.call(istanza_doppia, con_mario(
      list(), list(username = bruno, user_rights = NULL)
    ))
  )

  # test
  # A permission nobody could read is ours to fix, as on the ordinary gate.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_PERMESSO_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
})


test_that("chi gestisce il progetto revoca una richiesta di un altro non ancora eseguita", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      record_json(list(
        record_id = "1", username = "mario.rossi@ubep.unipd.it",
        identity = "existing", request_status = "revoked"
      )),
      storia = list(cambio(bruno, "request_status = 'revoked'"))
    ),
    do.call(istanza_doppia, con_mario(
      list(), list(username = bruno, user_rights = 1L)
    )),
    dry_run = FALSE
  )

  # test
  expect_false(as.character(esito[["esiti"]][["outcome"]]) == "held")
  expect_length(revoche(), 1L)
})


test_that("l'approvazione di IT sblocca la modifica di un altro", {
  # eval
  it <- "it.redcap@ubep.unipd.it"
  esito <- giro_cambiata(
    list(approvazione(it), cambio(bruno)),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno)),
    approvers = it
  )

  # test
  # Decided on 2026-10-15: IT approves any change, so a request whose creator
  # left is not stuck, and keeps its creator on record.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "approved")
})


test_that("senza l'elenco di IT nessun altro approva", {
  # eval
  esito <- giro_cambiata(
    list(approvazione("it.redcap@ubep.unipd.it"), cambio(bruno)),
    approvato = sigillo_cambiata()
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
})


test_that("un'esecuzione approvata da IT copre la modifica che ha eseguito", {
  # eval
  # Newest first: Bruno changed the role, IT approved, the round carried it
  # out under seal 111111111111; then Anna, the creator, changed the
  # expiration.
  it <- "it.redcap@ubep.unipd.it"
  esito <- giro_cambiata(
    list(
      cambio(anna, paste0("expiration = '", scadenza_futura, "'")),
      esecuzione("111111111111"),
      approvazione(it, "111111111111"),
      cambio(bruno)
    ),
    riga = riga_cambiata(
      expiration = scadenza_futura, applied_seal = "111111111111"
    ),
    approvers = it
  )

  # test
  # IT's approval covered Bruno's change as the creator's would have: what
  # remains is Anna's own edit, which needs nobody.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
})


test_that("una revoca libera gia' eseguita non fa aspettare chi riattiva", {
  # eval
  # Bruno revoked, the round carried it out under the seal of the revoked
  # row; then Anna, the creator, set the request back to active.
  revocata_eseguita <- sigillo_cambiata(
    role_name = "data entry", request_status = "revoked"
  )
  esito <- giro_cambiata(
    list(
      cambio(anna, "request_status = 'active'"),
      esecuzione(revocata_eseguita),
      cambio(bruno, "request_status = 'revoked'")
    ),
    riga = riga_cambiata(
      role_name = "data entry", request_status = "active",
      applied_seal = revocata_eseguita
    )
  )

  # test
  # A revocation alone grants nothing, so it does not stay "uncovered" below
  # the execution that carried it out: the change is Anna's alone.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
})


test_that("la revoca altrui di una persona assente non si chiude senza cancello", { # nolint: line_length_linter.
  # eval
  # The tenant no longer holds the person, so the row is `absent` and
  # revoked: there is no pair, and no instance would be asked about Bruno.
  esito <- giro(
    registro_con_log(
      record_json(riga_cambiata(request_status = "revoked")),
      storia = list(cambio(bruno, "request_status = 'revoked'"), esecuzione())
    ),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE
  )

  # test
  # The exception is decided at the gate, on Bruno's rights. A row that never
  # reaches the gate waits for its creator, as before the exception existed.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
})


test_that("chi ha creato la riga revoca la propria richiesta subito", {
  # eval
  revocata <- riga_cambiata(
    role_name = "data entry", request_status = "revoked"
  )
  esito <- giro_cambiata(
    list(cambio(anna, "request_status = 'revoked'")),
    istanza = istanza_doppia(
      list(),
      list(
        username = "mario.rossi@ubep.unipd.it", role_name = "data entry",
        user_rights = 0L
      )
    ),
    riga = revocata
  )

  # test
  # The revoke is carried out: the double keeps the row it was asked to
  # remove, so the read-back still shows it and the round does not call the
  # revoke applied -- what this test pins is that it was sent at all.
  expect_false(as.character(esito[["esiti"]][["outcome"]]) == "held")
  expect_true(any(vapply(interrogazioni(), function(req) {
    identical(req[["body"]][["data"]][["operation"]], "revoke")
  }, logical(1))))
})


test_that("chi approva non ha bisogno dei diritti: un proprietario che li ha persi cede la riga", { # nolint: line_length_linter.
  # eval
  # Anna approves Bruno's change, and Anna no longer manages the project;
  # Bruno does.
  esito <- giro_cambiata(
    list(approvazione(anna), cambio(bruno)),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = bruno, senza_diritti = anna)
  )

  # test
  # The gate judges whoever wrote what the round carries out, and approving
  # is not writing: it adds no power to the change. So an owner who lost the
  # rights can still let a manager's change through, instead of leaving the
  # row stuck with an owner whose rights nothing can bring back.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
})


test_that("un terzo con pieni diritti sul progetto non approva la richiesta di un altro", { # nolint: line_length_linter.
  # eval
  esito <- giro_cambiata(
    list(approvazione(cinzia), cambio(bruno)),
    approvato = sigillo_cambiata(),
    istanza = istanza_doppia(
      list(),
      list(username = cinzia, user_rights = 1L)
    )
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("una modifica di due giorni fa approvata da chi ha creato la riga si esegue", { # nolint: line_length_linter.
  # eval
  esito <- giro_cambiata(
    list(
      approvazione(anna, timestamp = "2026-08-13 23:00"),
      cambio(bruno, timestamp = "2026-08-12 22:00")
    ),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno))
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
})


test_that("una modifica di due giorni fa resta di chi l'ha fatta anche dopo una del creatore", { # nolint: line_length_linter.
  # eval
  # Bruno changed the role on the 12th at 22:00, instance time; Anna changed
  # the expiration on the 13th at 23:00; nobody approved. The round runs on
  # the 14th at 03:00 UTC.
  esito <- giro_cambiata(
    list(
      cambio(anna, "expiration = '2027-01-31'", timestamp = "2026-08-13 23:00"),
      cambio(bruno, timestamp = "2026-08-12 22:00")
    ),
    riga = riga_cambiata(expiration = "2027-01-31")
  )

  # test
  # A window of a day, whether asked of REDCap or applied to what it
  # answered, keeps Anna's edit and loses Bruno's and the execution below
  # it: the change would be Anna's alone and would be carried out. Asserting
  # on the request is not enough, so this asserts on what the round did.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("una modifica che il log non attribuisce aspetta chi ha creato la riga", { # nolint: line_length_linter.
  # eval
  # The seal moved and the row's log says nobody changed it since the round
  # applied it: a log purged in between, a field the dictionary gained.
  ferma <- giro_cambiata(list())
  fermi <- scritture()
  approvata <- giro_cambiata(
    list(approvazione(anna)),
    approvato = sigillo_cambiata()
  )

  # test
  # Nobody established is not the creator established: the row waits, and
  # the creator can release it the ordinary way.
  expect_equal(as.character(ferma[["esiti"]][["outcome"]]), "held")
  expect_length(fermi, 0L)
  expect_equal(as.character(approvata[["esiti"]][["outcome"]]), "applied")
})


test_that("un'approvazione gia' eseguita non vale per la modifica dopo", {
  # eval
  # Newest first. Bruno set the role, Anna approved it and the round applied
  # it; Anna set it back to data entry herself and the round applied that;
  # now Bruno sets it again. `approved_seal` still holds Anna's old approval,
  # and the row is back to the version it approves.
  in_uso <- sigillo_cambiata(role_name = "data entry")
  esito <- giro_cambiata(
    list(
      cambio(bruno), esecuzione(in_uso),
      cambio(anna, "role_name = 'data entry'"),
      esecuzione(sigillo_cambiata()), approvazione(anna), cambio(bruno)
    ),
    approvato = sigillo_cambiata(),
    riga = riga_cambiata(applied_seal = in_uso)
  )

  # test
  # That approval was spent when the round carried it out. Taken again, one
  # value would approve every later change that brings the row back to it,
  # and the creator would never be asked nor told.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("un'approvazione gia' eseguita non riattiva una richiesta revocata", {
  # eval
  revocata <- sigillo_cambiata(request_status = "revoked")
  esito <- giro_cambiata(
    list(
      cambio(bruno, "request_status = 'active'"), esecuzione(revocata),
      cambio(anna, "request_status = 'revoked'"),
      esecuzione(sigillo_cambiata()), approvazione(anna), cambio(bruno)
    ),
    approvato = sigillo_cambiata(),
    riga = riga_cambiata(applied_seal = revocata)
  )

  # test
  # Anna withdrew the access; Bruno turning it back on is a change to her
  # request like any other, whatever she approved before she withdrew it.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("un'approvazione scritta prima della modifica non la approva", {
  # eval
  # The seal is a public sha256 of the intent fields, so it can be computed
  # for a version that does not exist yet: Anna pastes it, Bruno then makes
  # the row match it.
  esito <- giro_cambiata(
    list(cambio(bruno), approvazione(anna)),
    approvato = sigillo_cambiata()
  )

  # test
  # An approval says the creator saw the change, and nobody sees a change
  # before it is made.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("una modifica fatta mentre il giro girava non diventa di chi ha creato la riga", { # nolint: line_length_linter.
  # eval
  # Newest first. A round read the row with role data entry; while it was
  # sweeping the tenant Bruno set read only; the round applied what it had
  # read and wrote its seal last, above Bruno's edit. Anna then changed the
  # expiration.
  letta <- sigillo_cambiata(role_name = "data entry")
  esito <- giro_cambiata(
    list(
      cambio(anna, "expiration = '2027-01-31'"), esecuzione(letta),
      cambio(bruno)
    ),
    riga = riga_cambiata(expiration = "2027-01-31", applied_seal = letta)
  )

  # test
  # The seal covers the row the round read, not the one it found when it
  # wrote. Bruno's edit sits below it in the log and the round never applied
  # it: dropped as already executed, Anna's later edit would carry it out as
  # hers.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("chi cambia una richiesta di un altro non ancora eseguita la ferma", { # nolint: line_length_linter.
  # eval
  # Anna filed the row; before any round applied it, Bruno, who manages
  # nothing on 9003, set the role to admin. The row carries no seal, whether
  # no round has reached it yet or the last one left it in the queue.
  esiti <- vapply(c("", "pending", "transport_error"), function(prima) {
    esito <- giro(
      registro_doppio(
        record_json(
          list(record_id = "1", role_name = "admin", outcome = prima)
        ),
        eventi = eventi_json(
          list(username = bruno, details = "role_name = 'admin'")
        )
      ),
      istanza_che_scrive(),
      dry_run = FALSE
    )
    paste(as.character(esito[["esiti"]][["outcome"]]), length(scritture()))
  }, character(1))

  # test
  # Carried out, the change would run on Anna's authority -- hers are the
  # rights the gate checks -- and nobody asked her. A request is its
  # creator's before the round applies it as much as after.
  expect_equal(unname(esiti), rep("held 0", 3L))
})


test_that("chi ha creato una richiesta non ancora eseguita la cambia, e il giro la esegue", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(
      record_json(list(record_id = "1")),
      eventi = eventi_json(
        list(username = anna, details = "role_name = 'data entry'"),
        list(
          username = anna, action = "Create record 1",
          details = "record_id = '1', role_name = 'read only'"
        )
      )
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
})


test_that("una richiesta nuova con l'id di una riga cancellata non eredita chi aveva cambiato quella", { # nolint: line_length_linter.
  # eval
  # REDCap reuses the ids of deleted records. Id 1 was a field test, applied
  # and then changed by Bruno; the register was emptied, and the id came
  # back as Anna's request. Asked for record 1, REDCap answers with both
  # lives, newest first, and the creation log holds both creations.
  vecchia_vita <- list(
    list(
      username = "amministratore.prova@ubep.unipd.it",
      action = "Delete record 1", details = "record_id = '1'"
    ),
    list(username = bruno, details = "role_name = 'admin'"),
    list(
      username = "svc-canale-ubep", action = "Update record (API) 1",
      details = "outcome = 'applied', applied_seal = 'eeeeeeeeeeee'"
    ),
    list(
      username = "collaudo.prova@ubep.unipd.it", action = "Create record 1",
      details = "record_id = '1', role_name = 'read only'"
    )
  )
  creata <- list(
    username = anna, action = "Create record 1",
    details = "record_id = '1', role_name = 'data entry'"
  )
  giro_con <- function(...) {
    giro(
      registro_doppio(
        record_json(list(record_id = "1")),
        eventi = do.call(eventi_json, c(list(...), list(creata), vecchia_vita)),
        creazioni = creazioni_finte(
          list(username = anna, action = "Create record 1"),
          list(
            username = "collaudo.prova@ubep.unipd.it",
            action = "Create record 1"
          )
        )
      ),
      istanza_che_scrive(),
      dry_run = FALSE
    )
  }

  # test
  # Read whole, the log named Bruno, the field test's creator and whoever
  # deleted it, and the first real request on a reused id was held on its
  # first round, waiting for an approval of changes made to another row.
  esito <- giro_con()
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)

  # Bruno's hand in Anna's row, and not in the old one, still holds it.
  esito <- giro_con(list(
    username = bruno, details = "contact_email = 'mario.rossi@example.org'"
  ))
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


test_that("l'approvazione di chi l'ha creata sblocca una richiesta non ancora eseguita", { # nolint: line_length_linter.
  # eval
  riga <- list(
    record_id = "1", username = "mario.rossi@ubep.unipd.it",
    identity = "existing", role_name = "read only"
  )
  approvato <- request_seal(do.call(riga_come_registro, riga))
  esito <- giro(
    registro_doppio(
      record_json(c(riga, list(approved_seal = approvato))),
      eventi = eventi_json(
        list(
          username = anna,
          details = paste0("approved_seal = '", approvato, "'")
        ),
        list(username = bruno, details = "role_name = 'read only'")
      )
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)),
    dry_run = FALSE
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(sigilli_scritti()[["seal_state"]]), "approved")
})


test_that("un log illeggibile non lascia eseguire una richiesta non ancora eseguita", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_doppio(
      record_json(list(record_id = "1")),
      eventi = '{"error":"You do not have Logging rights"}'
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # Whether somebody else changed the request is the log's to say, and the
  # log did not answer: the row waits, under a code that says the failure is
  # ours and not a change to approve, and the reason reaches the round's
  # record, where IT reads it.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
})


test_that("un registro degli eventi illeggibile non lascia valere l'approvazione", { # nolint: line_length_linter.
  # eval
  approvato <- request_seal(riga_come_registro(record_id = "1"))
  esito <- giro(
    registro_doppio(
      record_json(list(
        record_id = "1",
        applied_seal = "000000000000", approved_seal = approvato
      )),
      eventi = '{"error":"You do not have Logging rights"}'
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The approval is there and it is the right one, and it still does not
  # count: without the log the round cannot tell whether it came from somebody
  # other than whoever made the change, and that is the whole condition. "I
  # could not ask who did this" is not "somebody else approved it" -- between
  # the two ways of being wrong, this is the one that does not grant.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_length(scritture(), 0L)
})


# Every message the round sends, as the mailer received it.
posta_raccolta <- function() {
  mandate <- list()
  list(
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, cc = cc, subject = subject, body = body
      )
      list(ok = TRUE, errors = character())
    },
    mandate = function() mandate
  )
}


test_that("la riga trattenuta si annuncia a chi l'ha creata, non a chi la riga nomina", { # nolint: line_length_linter.
  # eval
  # `requested_by` names Carla; the creation log says Anna made the row. The
  # two agree on every row filed from the form, and an import is what makes
  # them disagree.
  posta <- posta_raccolta()
  giro_cambiata(
    list(cambio(bruno)),
    riga = riga_cambiata(requested_by = "carla.neri@ubep.unipd.it"),
    creazioni = creazioni_finte(list(username = anna)),
    mailer = posta[["mailer"]]
  )

  # test
  # The message asks its reader to approve, and only the creator can: sent to
  # anybody else it asks for an act that will not count.
  destinatari <- vapply(posta[["mandate"]](), `[[`, "", "to")
  expect_equal(destinatari, anna)
  # And it names who changed the row, read from the row's log.
  expect_match(
    posta[["mandate"]]()[[1L]][["body"]],
    paste(bruno, "ha modificato la richiesta"), fixed = TRUE
  )
})


test_that("una seconda modifica a una riga trattenuta porta al creatore il sigillo nuovo", { # nolint: line_length_linter.
  # eval
  # The first round holds Bruno's change and tells Anna its seal.
  prima <- posta_raccolta()
  esito_prima <- giro_cambiata(list(cambio(bruno)), mailer = prima[["mailer"]])
  # Then Bruno changes the role again, before Anna has approved anything. The
  # register carries what the first round wrote.
  dopo <- posta_raccolta()
  esito_dopo <- giro_cambiata(
    list(cambio(bruno, "role_name = 'data manager'"), cambio(bruno)),
    riga = riga_cambiata(
      role_name = "data manager", outcome = "held",
      outcome_detail = as.character(esito_prima[["esiti"]][["outcome_detail"]]),
      seal_state = "modified"
    ),
    mailer = dopo[["mailer"]]
  )

  # test
  # The seal Anna holds approves a version of the row that no longer exists.
  # Without a message carrying the new one she cannot approve the row at all:
  # it would stay held with nobody told why.
  expect_equal(as.character(esito_dopo[["esiti"]][["outcome"]]), "held")
  mandate <- dopo[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_match(
    mandate[[1L]][["body"]], sigillo_cambiata(role_name = "data manager"),
    fixed = TRUE
  )
  # The seal is in the outcome detail too, which is what makes the row count
  # as changed, and what a referent who lost the message finds on the row.
  expect_equal(
    as.character(esito_dopo[["esiti"]][["outcome_detail"]]),
    paste0("SIGILLO_DIVERSO:", sigillo_cambiata(role_name = "data manager"))
  )
})


test_that("una riga trattenuta che non cambia non riscrive al creatore", {
  # eval
  prima <- posta_raccolta()
  esito_prima <- giro_cambiata(list(cambio(bruno)), mailer = prima[["mailer"]])
  dopo <- posta_raccolta()
  giro_cambiata(
    list(cambio(bruno)),
    riga = riga_cambiata(
      outcome = "held",
      outcome_detail = as.character(esito_prima[["esiti"]][["outcome_detail"]]),
      seal_state = "modified"
    ),
    mailer = dopo[["mailer"]]
  )

  # test
  # One message per version of the row, not one per round.
  expect_length(prima[["mandate"]](), 1L)
  expect_length(dopo[["mandate"]](), 0L)
})


test_that("il sigillo della riga trattenuta e' quello che la riga avra' dopo il giro", { # nolint: line_length_linter.
  # eval
  # Bruno blanks the username and changes the role; the round writes the
  # username back in this same pass, before the message leaves.
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    list(cambio(bruno, "role_name = 'read only', username = ''")),
    riga = riga_cambiata(username = ""),
    mailer = posta[["mailer"]]
  )

  # test
  # Anna reads the message after the round, on a row that carries the
  # resolved username: a seal of the row as read would never match it.
  atteso <- sigillo_cambiata()
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    paste0("SIGILLO_DIVERSO:", atteso)
  )
  expect_match(posta[["mandate"]]()[[1L]][["body"]], atteso, fixed = TRUE)
})


test_that("senza il creatore la riga cambiata non chiede un'approvazione", {
  # eval
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(
      record_json(list(record_id = "1", applied_seal = "000000000000")),
      creazioni = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_che_scrive(),
    dry_run = FALSE,
    mailer = posta[["mailer"]],
    copy_to = "it@example.org"
  )

  # test
  # The creator could not be read this round, so the row has no owner and
  # nobody can approve until it is. A held message would ask the reader for a
  # seal that approves nothing and claim to reach the owner when it does not:
  # the row takes the code the gate gives a row with no author, the message
  # says it is ours, and it goes to IT alone, whom it tells so. `requested_by`
  # (here `anna`) is not a fallback.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  mandate <- posta[["mandate"]]()
  expect_equal(vapply(mandate, `[[`, "", "to"), "it@example.org")
  expect_no_match(
    mandate[[1L]][["body"]], "Approve this change", fixed = TRUE
  )
  expect_match(
    mandate[[1L]][["body"]], "Il canale non ha stabilito il proprietario",
    fixed = TRUE
  )
})


test_that("la mail di un log illeggibile non chiede di incollare un sigillo", {
  # eval
  posta <- posta_raccolta()
  giro(
    registro_doppio(
      record_json(list(record_id = "1", applied_seal = "000000000000")),
      eventi = '{"error":"You do not have Logging rights"}'
    ),
    istanza_che_scrive(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )

  # test
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  # The entry of `TRASPORTO_AUTORE_NON_LEGGIBILE`, without a seal to paste.
  expect_match(
    corpo, "il registro degli eventi non dice chi \u00e8 il proprietario",
    fixed = TRUE
  )
  expect_no_match(corpo, "Approve this change", fixed = TRUE)
  expect_no_match(corpo, "ha modificato la richiesta", fixed = TRUE)
})


test_that("un log illeggibile arriva fino al record del giro", {
  # eval
  esito <- giro(
    registro_doppio(
      record_json(list(record_id = "1", applied_seal = "000000000000")),
      eventi = '{"error":"You do not have Logging rights"}'
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # The row says what failed only in general, `TRASPORTO_AUTORE_NON_LEGGIBILE`.
  # Why the log could not be read is the register's answer, and it has to
  # reach whoever reads the round's record, or the row waits in silence.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
  expect_true(
    "TRASPORTO_REGISTRO_RIFIUTATO" %in%
      round_record(esito, scrittura = TRUE, posta = FALSE)[["errori"]]
  )
})


test_that("un log delle creazioni illeggibile arriva fino al record del giro", {
  # eval
  esito <- giro(
    registro_doppio(
      record_json(list()),
      creazioni = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_doppia(list()),
    dry_run = FALSE
  )

  # test
  # The row carries its own code, `TRASPORTO_AUTORE_NON_LEGGIBILE`. The reason
  # the log could not be read is the register's answer, and only the round's
  # record can carry it.
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
})


test_that("the gate judges whoever filed the row, not whoever the row says filed it", { # nolint: line_length_linter.
  # eval
  # `requested_by` names Anna, who manages this project and whose request
  # would be served. The log says Carla made the row, and Carla manages
  # nothing here. Measured on 2026-09-02: an import writes that field
  # verbatim, so the register alone cannot tell these two situations apart.
  esito <- giro(
    registro_doppio(
      record_json(list()),
      creazioni = creazioni_finte(
        list(username = "carla.neri@ubep.unipd.it")
      )
    ),
    istanza_doppia(list()),
    dry_run = FALSE
  )

  # test
  # The assertion is on the gate's own code and not merely on "nothing was
  # written", and that is deliberate. A row can fail to be written for a dozen
  # reasons that have nothing to do with the gate, and a test satisfied by
  # absence would pass just as well if the row had died before ever reaching
  # it -- which is how yesterday's blind test passed. `DATO_AMBITO_NON_
  # AUTORIZZATO` can only have been produced by the gate, so it proves the row
  # got there.
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_equal(esito[["esiti"]][["outcome"]], "data_error")
  expect_length(scritture(), 0L)
})


test_that("a creation log that could not be read holds the row, it does not refuse it", { # nolint: line_length_linter.
  # eval
  # The register answers the creation question with a refusal -- the service
  # account lost its Logging right, say, which is a thing that happens to a
  # right somebody granted by hand.
  esito <- giro(
    registro_doppio(
      record_json(list()),
      creazioni = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_doppia(list()),
    dry_run = FALSE
  )

  # test
  # The row must not be written, and that much a `DATO_` code would also
  # achieve. What it must not do is tell the referent they are not authorized:
  # they filed a correct request, they may well hold the permission, and what
  # is broken is inside REDCap where only we can reach it. `DATO_` closes the
  # row against them and mails them; `TRASPORTO_` keeps it queued and mails
  # us. It is the same distinction `scope_errors()` already makes for a
  # permission it could not read, and for the same reason.
  expect_length(scritture(), 0L)
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
})


test_that("a row held for an unreadable log makes nobody exist either", {
  # eval
  # The tenant holds nobody, so the row resolves `absent` and it is the
  # creation branch that would act on it -- the branch that runs last, after
  # the gate, and that no earlier assertion in this cycle covers.
  esito <- giro(
    registro_doppio(
      record_json(list()),
      creazioni = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Making the person is the one act of the round that cannot be undone by
  # running it again: an account exists afterwards. The rule the design states
  # for it is that whoever could not have granted the project by hand must not
  # be able to make the person to grant it to either -- and a round that
  # cannot say who filed the row cannot say that person could.
  expect_length(creazioni(), 0L)
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
})


# A row filed through the Data Import Tool, whose account the round makes. The
# creation log names Anna, who imported it and whose rights the gate judges;
# `requested_by` is whatever the CSV carried, which REDCap writes verbatim.
giro_importato <- function(requested_by) {
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(
      record_json(list(requested_by = requested_by)),
      creazioni = creazioni_finte(list(username = anna))
    ),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )
  mandate <- posta[["mandate"]]()
  a <- function(oggetto) {
    vapply(
      Filter(function(m) grepl(oggetto, m[["subject"]]), mandate),
      function(m) m[["to"]], character(1)
    )
  }
  list(
    esito = esito,
    tutti = vapply(mandate, function(m) m[["to"]], character(1)),
    chiave = a("^\\[REDCap\\] Chiave d'ingresso da consegnare"),
    richiesta = a("^\\[REDCap\\] (Serve un tuo intervento|In corso|Fatto)")
  )
}


test_that("la chiave di una riga importata va a chi l'ha creata", {
  # eval
  visto <- giro_importato("nominato.da.import@example.org")

  # test
  # The account is born on the creator's authority, the gate having judged
  # the creator's rights; the key goes back to the same person. An import
  # naming somebody else, the person themselves included, does not move it.
  expect_length(creazioni(), 1L)
  expect_equal(visto[["chiave"]], anna)
  expect_equal(visto[["richiesta"]], anna)
  expect_false("nominato.da.import@example.org" %in% visto[["tutti"]])
  expect_identical(visto[["esito"]][["posta"]][["credenziali_recapitate"]], 1L)
})


test_that("una riga importata senza requested_by non perde la chiave", {
  # eval
  visto <- giro_importato("")

  # test
  # With the empty field as its address, the key left for nobody: an account
  # born that nobody could get into, `POSTA_CREDENZIALE_PERSA`.
  expect_length(creazioni(), 1L)
  expect_equal(visto[["chiave"]], anna)
  expect_equal(visto[["richiesta"]], anna)
  expect_identical(visto[["esito"]][["posta"]][["credenziali_recapitate"]], 1L)
  expect_identical(visto[["esito"]][["posta"]][["credenziali_perse"]], 0L)
  expect_false("POSTA_CREDENZIALE_PERSA" %in% visto[["esito"]][["errori"]])
  expect_false("POSTA_SENZA_DESTINATARIO" %in% visto[["esito"]][["errori"]])
})


test_that("il giro non scrive requested_by nel registro", {
  # eval
  giro_importato("")

  # test
  # The channel does not write the fields of a request, and the seal covers
  # them: the creator travels in memory, to the gate and to the post.
  scritti <- unlist(lapply(importazioni(), function(req) {
    sent <- jsonlite::fromJSON(
      form_field_value(req[["body"]][["data"]][["data"]]),
      simplifyVector = FALSE
    )
    unlist(lapply(sent, names))
  }))
  expect_true("outcome" %in% scritti)
  expect_false("requested_by" %in% scritti)
})


# The channel's write of the row's owner, as the owner door leaves it: signed
# by the account `giro()` configures, below the execution of the round that
# decided the passage.
passaggio <- function(chi, ...) {
  utils::modifyList(
    list(
      timestamp = "2026-08-12 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 1",
      details = paste0("owned_by = '", chi, "'")
    ),
    list(...)
  )
}


# Newest first: Bruno changed Anna's row, Anna approved, a round carried it
# out under seal 111111111111 and passed the row to Bruno. What the test adds
# stands above that execution.
dopo_passaggio <- function(...) {
  c(
    list(...),
    list(
      esecuzione("111111111111"), passaggio(bruno),
      approvazione(anna, "111111111111"), cambio(bruno)
    )
  )
}


test_that("dopo il passaggio la modifica dell'ultimo si esegue subito", {
  # eval
  esito <- giro_cambiata(
    dopo_passaggio(
      cambio(bruno, paste0("expiration = '", scadenza_futura, "'"))
    ),
    riga = riga_cambiata(
      expiration = scadenza_futura, applied_seal = "111111111111"
    ),
    istanza = istanza_che_scrive(richiedenti = bruno)
  )

  # test
  # The row is Bruno's now, so his own change needs nobody, and the gate
  # judges his rights, not Anna's.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
})


test_that("dopo il passaggio la modifica del creatore aspetta l'ultimo", {
  # eval
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    dopo_passaggio(cambio(anna, "expiration = '2027-01-31'")),
    riga = riga_cambiata(
      expiration = "2027-01-31", applied_seal = "111111111111"
    ),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno)),
    mailer = posta[["mailer"]]
  )

  # test
  # Having created the row no longer makes it Anna's: her change is somebody
  # else's, and the message asking for the approval goes to Bruno.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_equal(vapply(posta[["mandate"]](), `[[`, "", "to"), bruno)
})


test_that("il cancello giudica ogni giro i diritti dell'ultimo", {
  # eval
  # The row stands as the round left it after the passage: sealed, approved,
  # nobody has touched it since. Bruno owns it; only Anna manages 9003.
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  righe <- record_json(list(
    record_id = "1", username = "mario.rossi@ubep.unipd.it",
    identity = "existing", outcome = "applied", applied_seal = fermo,
    seal_state = "approved"
  ))
  storia <- list(
    esecuzione(fermo), passaggio(bruno), approvazione(anna, fermo),
    cambio(bruno), esecuzione()
  )
  solo_anna <- giro(
    registro_con_log(righe, storia = storia), istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  # Nothing changed, and the gate still asks every round: an owner who lost
  # the rights stops the row as the creator did before the passage.
  expect_equal(
    as.character(solo_anna[["esiti"]][["outcome_detail"]]),
    "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(scritture(), 0L)
})


test_that("il cancello chiede i diritti di chi ha scritto la modifica, non di chi l'ha approvata", { # nolint: line_length_linter.
  # eval
  senza_bruno <- giro_cambiata(
    list(approvazione(anna), cambio(bruno)),
    approvato = sigillo_cambiata(), istanza = istanza_che_scrive()
  )
  chiesti <- chiesti_allo_stato()
  con_bruno <- giro_cambiata(
    list(approvazione(anna), cambio(bruno)),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = bruno)
  )

  # test
  # Whoever wrote what is carried out must be able to do it by hand. Anna's
  # approval adds no power to Bruno's change, so it is Bruno who is asked.
  expect_equal(
    as.character(senza_bruno[["esiti"]][["outcome_detail"]]),
    "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_true(bruno %in% chiesti)
  expect_equal(as.character(con_bruno[["esiti"]][["outcome"]]), "applied")
})


test_that("una modifica approvata senza autore stabilito non si esegue", {
  # eval
  # The approval is Anna's and stands, but the change below it has a blank
  # author: nobody whose rights the gate could ask.
  esito <- giro_cambiata(
    list(approvazione(anna), cambio("")),
    approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno))
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
})


test_that("il valore di owned_by nel registro non si crede", {
  # eval
  # The field names Bruno, and the channel never wrote it: an import did.
  posta <- posta_raccolta()
  giro_cambiata(
    list(cambio(anna)), riga = riga_cambiata(owned_by = bruno),
    istanza = istanza_che_scrive(), mailer = posta[["mailer"]]
  )

  # test
  # The row is Anna's, read from the log: her change is carried out on her
  # rights, and the outcome goes to her. The access message the grant also
  # sends goes to the person the row names, and Bruno gets nothing at all.
  mandate <- posta[["mandate"]]()
  di_accesso <- vapply(
    mandate, function(m) e_di_accesso(m[["subject"]]), NA
  )
  expect_length(scritture(), 1L)
  expect_equal(vapply(mandate[!di_accesso], `[[`, "", "to"), anna)
  expect_equal(
    vapply(mandate[di_accesso], `[[`, "", "to"), "mario.rossi@example.org"
  )
  expect_false(bruno %in% vapply(mandate, `[[`, "", "to"))
})


# A row applied and untouched since, whose owner the log no longer says: the
# newest write of `owned_by` has no author, or is the channel's with another
# field beside it, as an import made by hand with the channel's token leaves
# it. `sopra` is what stands above that write, newest first.
riga_senza_proprietario <- function(storta, sopra = list()) {
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  registro_con_log(
    record_json(list(
      record_id = "1", username = "mario.rossi@ubep.unipd.it",
      identity = "existing", outcome = "applied", applied_seal = fermo,
      seal_state = "intact", owned_by = anna
    )),
    storia = c(sopra, list(storta, esecuzione(fermo), passaggio(anna)))
  )
}

owned_by_storte <- list(
  senza_autore = list(
    username = "", details = paste0("owned_by = '", anna, "'")
  ),
  con_altri_campi = list(
    username = "svc-canale-ubep", action = "Update record (API) 1",
    details = paste0("owned_by = '", anna, "', seal_state = 'intact'")
  )
)


test_that("una owned_by storta ferma la riga, e il giro non scrive nulla che la sblocchi", { # nolint: line_length_linter.
  for (nome in names(owned_by_storte)) {
    # eval
    # The same register for two rounds: the first round's writes are in the
    # log the second one reads.
    registro <- riga_senza_proprietario(owned_by_storte[[nome]])
    esiti <- lapply(1:2, function(volta) {
      esito <- giro(registro, istanza_che_scrive(), dry_run = FALSE)
      list(
        dettaglio = as.character(esito[["esiti"]][["outcome_detail"]]),
        proprietari = proprietari_scritti(),
        scritture = length(scritture())
      )
    })

    # test
    # Nothing the round does on its own reaches the bad write: with no owner
    # it writes no `owned_by`, and the row comes back on the same code.
    for (esito in esiti) {
      expect_equal(
        esito[["dettaglio"]], "TRASPORTO_AUTORE_NON_LEGGIBILE", info = nome
      )
      expect_null(esito[["proprietari"]], info = nome)
      expect_equal(esito[["scritture"]], 0L, info = nome)
    }
  }
})


test_that("una owned_by scritta da sola col token del canale sblocca la riga", {
  for (nome in names(owned_by_storte)) {
    # eval
    # IT imports `owned_by` alone with the channel's token, above the bad
    # write. REDCap logs no write that leaves a value as it was, so on a
    # field already showing the owner it takes two imports, another value
    # and then the owner; the newer is the one read.
    esito <- giro(
      riga_senza_proprietario(
        owned_by_storte[[nome]],
        sopra = list(
          passaggio(anna, timestamp = "2026-08-13 10:01"),
          passaggio(bruno, timestamp = "2026-08-13 10:00")
        )
      ),
      istanza_che_scrive(),
      dry_run = FALSE
    )

    # test
    # The owner is read from the newest write of the channel, and the bad
    # write below it is never reached.
    expect_equal(
      as.character(esito[["esiti"]][["outcome"]]), "applied", info = nome
    )
    expect_equal(length(scritture()), 1L, info = nome)
  }
})


test_that("il giro chiede il log dei proprietari una volta, senza finestra", {
  # eval
  giro(registro_doppio(record_json(list())), istanza_che_scrive())
  chiesti <- Filter(function(req) {
    identical(
      form_field_value(req[["body"]][["data"]][["logtype"]] %||% ""), "record"
    )
  }, inviate)

  # test
  # The owner is the newest write of the channel, however old: a window would
  # lose a passage decided before it and give the row back to its creator.
  expect_length(chiesti, 1L)
  expect_null(chiesti[[1L]][["body"]][["data"]][["beginTime"]])
  expect_null(chiesti[[1L]][["body"]][["data"]][["record"]])
})


test_that("un log dei proprietari illeggibile tiene le righe, non le rifiuta", {
  # eval
  esito <- giro(
    registro_doppio(
      record_json(list()),
      proprietari = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  # Nobody established is not the creator established: the row waits under
  # a code that says the failure is ours, and the reason reaches the record.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
  # The register's answer to the owners' log, the only log that failed here.
  expect_match(
    esito[["errori"]], "^TRASPORTO_REGISTRO_RIFIUTATO$", all = FALSE
  )
})


test_that("senza il log delle creazioni il log dei proprietari non si chiede", {
  # eval
  giro(
    registro_doppio(
      record_json(list()),
      creazioni = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_doppia(list()),
    dry_run = FALSE
  )
  chiesti <- function(tipo) {
    Filter(function(req) {
      identical(
        form_field_value(req[["body"]][["data"]][["logtype"]] %||% ""), tipo
      )
    }, inviate)
  }

  # test
  # The owner falls back on the creator, so without the creators the owners'
  # log could answer nothing the round would act on.
  expect_length(chiesti("record_add"), 1L)
  expect_length(chiesti("record"), 0L)
})


test_that("senza l'account del canale nessuna riga passa", {
  # eval
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    dopo_passaggio(cambio(bruno, "expiration = '2027-01-31'")),
    riga = riga_cambiata(
      expiration = "2027-01-31", applied_seal = "111111111111"
    ),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno)),
    mailer = posta[["mailer"]], channel_account = NULL
  )

  # test
  # Anna is still the owner: Bruno's change waits for her.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_equal(vapply(posta[["mandate"]](), `[[`, "", "to"), anna)
})


test_that("chi importa owned_by su una riga nuova non la prende", {
  # eval
  # Anna filed the row; before any round, Bruno imported owned_by alone.
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(list(record_id = "1", owned_by = bruno)),
      storia = list(list(
        username = bruno, details = paste0("owned_by = '", bruno, "'")
      ))
    ),
    istanza_che_scrive(), dry_run = FALSE,
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # The channel is the configured account, and Bruno's import is ignored:
  # the row is Anna's, carried out on her rights, its outcome goes to her,
  # and the round writes her back into the field.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
  mandate <- posta[["mandate"]]()
  di_accesso <- vapply(
    mandate, function(m) e_di_accesso(m[["subject"]]), NA
  )
  expect_equal(unique(vapply(mandate[!di_accesso], `[[`, "", "to")), anna)
  expect_false(bruno %in% vapply(mandate, `[[`, "", "to"))
})


test_that("una spazzata fallita manda l'esito a IT, con il referente non stabilito", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list(record_id = "1"))),
    istanza_doppia(list()),
    function() stop("Could not resolve host"),
    dry_run = FALSE,
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # The round stopped before reading the log, so nobody owns the row this
  # round: the outcome goes to IT alone, and says so in both languages.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  mandate <- posta[["mandate"]]()
  expect_equal(vapply(mandate, `[[`, "", "to"), "it@example.org")
  expect_match(
    mandate[[1L]][["body"]], "Il canale non ha stabilito il proprietario",
    fixed = TRUE
  )
  expect_match(
    mandate[[1L]][["body"]], "The channel couldn't establish who owns",
    fixed = TRUE
  )
})


test_that("l'esito di un account disattivato va al proprietario con IT in copia", { # nolint: line_length_linter.
  # eval
  # A second row, whose person is found and can sign in, is what makes the
  # round read the log: with the deactivated row alone nothing would need it.
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(
      list(record_id = "1"),
      list(
        record_id = "2", first_name = "Luca", last_name = "Verdi",
        contact_email = "luca.verdi@example.org"
      )
    )),
    istanza_doppia(list()),
    directory_doppia(
      graph_user(accountEnabled = FALSE),
      graph_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "luca.verdi@ubep.unipd.it",
        givenName = "Luca", surname = "Verdi",
        officeLocation = "luca.verdi@example.org"
      )
    ),
    dry_run = FALSE, mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  mandate <- posta[["mandate"]]()
  della_riga <- Filter(function(m) {
    grepl("\n- Richiesta 1:", m[["body"]], fixed = TRUE)
  }, mandate)
  di_accesso <- Filter(function(m) e_di_accesso(m[["subject"]]), mandate)

  # test
  # The row's owner is its creator, Anna, who reads the outcome with IT in
  # copy. Nothing reaches the person: no access was granted, so no message
  # tells them they have one.
  esiti <- esito[["esiti"]]
  expect_equal(
    as.character(esiti[["outcome_detail"]][esiti[["record_id"]] == "1"]),
    "TRASPORTO_ACCOUNT_DISATTIVATO"
  )
  expect_length(della_riga, 1L)
  expect_equal(della_riga[[1L]][["to"]], "anna.bianchi@ubep.unipd.it")
  expect_equal(della_riga[[1L]][["cc"]], "it@example.org")
  expect_no_match(
    della_riga[[1L]][["body"]], "Il canale non ha stabilito il proprietario",
    fixed = TRUE
  )
  expect_false("mario.rossi@example.org" %in% vapply(mandate, `[[`, "", "to"))
  expect_false(any(vapply(di_accesso, function(m) {
    grepl("mario.rossi", m[["body"]], fixed = TRUE)
  }, NA)))
})


test_that("senza il log l'esito di un account disattivato va solo a IT", {
  # eval
  posta <- posta_raccolta()
  giro(
    registro_doppio(record_json(list(record_id = "1"))),
    istanza_doppia(list()),
    directory_doppia(graph_user(accountEnabled = FALSE)),
    dry_run = FALSE, mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  mandate <- posta[["mandate"]]()

  # test
  # No row of the round needs the log, so the row has no owner this round and
  # the outcome goes to IT alone, saying so. No access message leaves.
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], "it@example.org")
  expect_null(mandate[[1L]][["cc"]])
  expect_match(
    mandate[[1L]][["body"]], "Il canale non ha stabilito il proprietario",
    fixed = TRUE
  )
  expect_match(
    mandate[[1L]][["body"]], "il suo account \u00e8 disattivato", fixed = TRUE
  )
})


test_that("una riga cambiata senza proprietario stabilito non si trattiene", {
  # eval
  # Bruno changes the role of Anna's applied row, and a write of owned_by
  # with no author stands above it: the log cannot say whose the row is.
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    list(
      cambio("", paste0("owned_by = '", bruno, "'")),
      cambio(bruno)
    ),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno)),
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # A held message asks the owner for an approval; with no owner it would
  # say both that it goes to IT alone and that it goes to whoever owns the
  # row. The row is not held: it waits under our code, and the message says
  # only the first.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
  mandate <- posta[["mandate"]]()
  expect_equal(vapply(mandate, `[[`, "", "to"), "it@example.org")
  expect_match(
    mandate[[1L]][["body"]], "Il canale non ha stabilito il proprietario",
    fixed = TRUE
  )
  expect_no_match(
    mandate[[1L]][["body"]], "va al referente della riga", fixed = TRUE
  )
})


test_that("un account del canale vuoto, di soli spazi o mancante ferma il giro", { # nolint: line_length_linter.
  # eval and test
  # A blank name would make every row's channel nobody's: it is a missing
  # configuration, and the round stops before it asks the register anything.
  for (account in list("", "  ", NA, NA_character_, character(),
                       c("svc-canale-ubep", ""))) {
    expect_error(
      giro(
        registro_doppio(record_json(list())), istanza_che_scrive(),
        channel_account = account
      ),
      "channel_account",
      info = format(account)
    )
    expect_length(inviate, 0L)
  }
})


test_that("il cancello giudica ogni autore della modifica, non solo il primo", {
  # eval
  # Anna filed the row and set its expiration; before any round applied it,
  # Bruno set the role, and then Anna approved. Both wrote what the round
  # would carry out, Bruno last, so he is the first author the log names.
  riga <- list(
    record_id = "1", username = "mario.rossi@ubep.unipd.it",
    identity = "existing", role_name = "read only", expiration = scadenza_futura
  )
  approvato <- request_seal(do.call(riga_come_registro, riga))
  giro_con <- function(richiedenti) {
    giro(
      registro_doppio(
        record_json(c(riga, list(approved_seal = approvato))),
        eventi = eventi_json(
          list(
            username = anna,
            details = paste0("approved_seal = '", approvato, "'")
          ),
          list(username = bruno, details = "role_name = 'read only'"),
          list(
            username = anna,
            details = paste0("expiration = '", scadenza_futura, "'")
          )
        )
      ),
      istanza_che_scrive(richiedenti = richiedenti),
      dry_run = FALSE
    )
  }
  solo_bruno <- giro_con(bruno)
  scritte_solo_bruno <- scritture()
  tutti <- giro_con(c(anna, bruno))

  # test
  # Anna no longer manages the project, and her expiration is part of what
  # would be carried out: Bruno's rights do not cover it. A gate that judged
  # the first author alone would let the row through on Bruno's.
  expect_equal(
    as.character(solo_bruno[["esiti"]][["outcome_detail"]]),
    "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(scritte_solo_bruno, 0L)
  expect_equal(as.character(tutti[["esiti"]][["outcome"]]), "applied")
})


test_that("la prima esecuzione scrive il creatore in owned_by", {
  # eval
  giro(
    registro_doppio(record_json(list(record_id = "1"))),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
})


test_that("una riga di oggi riceve owned_by al primo giro, anche intatta", {
  # eval
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  giro(
    registro_doppio(record_json(list(
      record_id = "1", username = "mario.rossi@ubep.unipd.it",
      identity = "existing", outcome = "applied", applied_seal = fermo,
      seal_state = "intact"
    ))),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  # A row applied before the field existed has its owner written all the
  # same, and its seal is not touched to do it.
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
  expect_null(sigilli_scritti())
})


test_that("un owned_by che dice gia' il proprietario non si riscrive", {
  # eval
  giro(
    registro_doppio(record_json(list(record_id = "1", owned_by = anna))),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  expect_null(proprietari_scritti())
})


test_that("un owned_by falsificato si corregge dal log", {
  # eval
  giro(
    registro_doppio(record_json(list(record_id = "1", owned_by = bruno))),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
})


test_that("la modifica approvata ed eseguita passa la riga a chi l'ha scritta", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  giro_cambiata(
    list(approvazione(anna), cambio(bruno)), approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = bruno),
    mailer = posta[["mailer"]]
  )

  # test
  # The outcome goes to the new owner, and tells them the row is theirs.
  expect_equal(proprietari_scritti()[["owned_by"]], bruno)
  esito <- Filter(
    function(m) grepl("\n- Richiesta 1:", m[["body"]], fixed = TRUE),
    posta[["mandate"]]()
  )
  expect_equal(vapply(esito, `[[`, "", "to"), bruno)
  expect_match(
    esito[[1L]][["body"]], "Da ora la richiesta \u00e8 tua", fixed = TRUE
  )
})


# Mario is no longer on the instance, so the revocation settles as
# `already_gone` and the row is executed: the passage is really decided.
senza_mario <- function() {
  istanza_doppia(list(), list(username = bruno, user_rights = 1L))
}


test_that("una revoca libera eseguita non passa la riga", {
  # eval
  esito <- giro_cambiata(
    list(cambio(bruno, "request_status = 'revoked'")),
    riga = revocata(), istanza = senza_mario()
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
})


test_that("una revoca approvata dal proprietario non passa la riga", {
  # eval
  sigillo <- sigillo_cambiata(
    role_name = "data entry", request_status = "revoked"
  )
  esito <- giro_cambiata(
    list(
      approvazione(anna, sigillo),
      cambio(bruno, "request_status = 'revoked'")
    ),
    approvato = sigillo, riga = revocata(), istanza = senza_mario()
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
})


test_that("una modifica di IT approvata ed eseguita passa la riga a IT", {
  # eval
  it <- "it.redcap@ubep.unipd.it"
  giro_cambiata(
    list(approvazione(anna), cambio(it)), approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = it), approvers = it
  )

  # test
  expect_equal(proprietari_scritti()[["owned_by"]], it)
})


test_that("owned_by si scrive dopo l'esito e prima del sigillo", {
  # eval
  giro_cambiata(
    list(approvazione(anna), cambio(bruno)), approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = bruno)
  )
  porta <- function(campi) {
    which(vapply(inviate, function(req) {
      any(vapply(importazioni(campi), identical, logical(1), req))
    }, logical(1)))
  }

  # test
  # The owner of a stretch is read below the seal that opens it, so the
  # owner has to stand below the seal of the same round.
  expect_lt(porta(campi_esito), porta(c("record_id", "owned_by")))
  expect_lt(
    porta(c("record_id", "owned_by")),
    porta(c("record_id", "applied_seal", "seal_state"))
  )
})


test_that("un giro che simula non passa la riga", {
  # eval
  giro(
    registro_con_log(
      record_json(utils::modifyList(
        riga_cambiata(), list(approved_seal = sigillo_cambiata())
      )),
      storia = list(approvazione(anna), cambio(bruno), esecuzione())
    ),
    istanza_che_scrive(richiedenti = bruno), dry_run = TRUE
  )

  # test
  # The owner door writes on a simulated round as the identity door does,
  # but nothing was applied, so the owner stays the one of today.
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
})


test_that("senza l'account del canale il giro non scrive owned_by", {
  # eval
  giro_cambiata(
    list(approvazione(anna), cambio(bruno)), approvato = sigillo_cambiata(),
    istanza = istanza_che_scrive(richiedenti = bruno),
    channel_account = NULL
  )

  # test
  expect_null(proprietari_scritti())
})


# A register that refuses the owner door alone, as REDCap refuses an import
# it does not take, and answers everything else as `registro` does.
rifiuta_proprietari <- function(registro) {
  function(data) {
    if (identical(form_field_value(data[["action"]]), "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (length(sent) > 0L &&
            setequal(names(sent[[1L]]), c("record_id", "owned_by"))) {
        return('{"error":"The field owned_by could not be saved"}')
      }
    }
    registro(data)
  }
}


test_that("una porta del proprietario rifiutata arriva al record del giro, e il sigillo si scrive", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    rifiuta_proprietari(registro_con_log(
      record_json(utils::modifyList(
        riga_cambiata(), list(approved_seal = sigillo_cambiata())
      )),
      storia = list(approvazione(anna), cambio(bruno), esecuzione())
    )),
    istanza_che_scrive(richiedenti = bruno), dry_run = FALSE
  )

  # test
  # The passage is lost and the round says so, in its record and nowhere
  # else, with the register's refusal and the code of the lost passage; the
  # seal of what it carried out is written all the same.
  expect_length(importazioni(c("record_id", "owned_by")), 1L)
  expect_equal(
    esito[["errori"]],
    c("TRASPORTO_REGISTRO_RIFIUTATO", "TRASPORTO_PASSAGGIO_NON_REGISTRATO")
  )
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), sigillo_cambiata()
  )
})


# nolint start: object_usage_linter. The helper lives in helper-finti.R.
accessi <- function(posta) {
  Filter(
    function(m) e_di_accesso(m[["subject"]]),
    posta[["mandate"]]()
  )
}
# nolint end


test_that("la concessione confermata manda la mail di accesso", {
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list())), istanza_che_scrive(),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(
    vapply(accessi(posta), `[[`, "", "to"), "mario.rossi@example.org"
  )
  expect_identical(esito[["posta"]][["accessi_recapitati"]], 1L)
})


test_that("un banco riacceso o un accesso dato a mano non manda la mail", {
  for (prima in c("transport_error", "")) {
    posta <- posta_raccolta()
    esito <- giro(
      registro_doppio(record_json(list(outcome = prima))),
      istanza_doppia(list(), list(
        username = "mario.rossi@ubep.unipd.it", role_name = "data entry",
        user_rights = 0L
      )),
      dry_run = FALSE, mailer = posta[["mailer"]]
    )
    expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
    expect_length(accessi(posta), 0L)
  }
})


test_that("un ruolo cambiato non manda la mail", {
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list(), list(
      username = "mario.rossi@ubep.unipd.it", role_name = "read only",
      user_rights = 0L
    )),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )
  # The update did go through: the instance answered the write and the
  # read-back shows the pair. Only a creation sends the access message.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
  expect_length(accessi(posta), 0L)
})


test_that("la riattivazione dopo una revoca manda la mail", {
  posta <- posta_raccolta()
  giro_cambiata(
    list(cambio(anna, "request_status = 'active'")),
    riga = riga_cambiata(role_name = "data entry", applied_as = "absent"),
    mailer = posta[["mailer"]]
  )
  expect_length(accessi(posta), 1L)
})


# A write the read-back does not show is not a grant: the next round finds
# the right in place and is `noop`, so this one is the only chance to send,
# and it must not, because nothing says the person has access.
test_that("una concessione che la rilettura non conferma non manda la mail", {
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list())), istanza_doppia(list()),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_SCRITTURA_NON_CONFERMATA"
  )
  expect_length(accessi(posta), 0L)
})


test_that("una revoca o un giro che simula non mandano la mail", {
  posta <- posta_raccolta()
  # Mario is there until the revoke, and gone from the read-back after it,
  # so the revoke is confirmed and comes back `applied`.
  revocato <- FALSE
  istanza_che_revoca <- function(data) {
    if (identical(data[["operation"]], "revoke") &&
          isFALSE(data[["dry_run"]])) {
      revocato <<- TRUE # nolint: assignment_linter.
    }
    righe <- if (revocato) list(list()) else con_mario(list())
    do.call(istanza_doppia, righe)(data)
  }
  revoca <- giro_cambiata(
    list(cambio(anna, "request_status = 'revoked'")), riga = revocata(),
    istanza = istanza_che_revoca, mailer = posta[["mailer"]]
  )
  # Read before the next round, which starts a new list of requests.
  expect_length(revoche(), 1L)
  simulato <- giro(
    registro_doppio(record_json(list())), istanza_che_scrive(),
    dry_run = TRUE, mailer = posta[["mailer"]]
  )
  # Both did what they were asked: the revoke was carried out, the
  # simulation planned the grant. Neither is a grant created this round.
  expect_equal(as.character(revoca[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(simulato[["esiti"]][["outcome"]]), "simulated")
  expect_length(accessi(posta), 0L)
})


test_that("un referente che importa outcome e owned_by su una riga eseguita non la ferma", { # nolint: line_length_linter.
  # eval
  # Anna's row, applied and untouched since; Bruno imports a CSV that
  # carries the channel's columns, with values of his own. The seal does not
  # cover them, so nothing the row asks for has moved.
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  righe <- record_json(list(
    record_id = "1", username = "mario.rossi@ubep.unipd.it",
    identity = "existing", outcome = "held", applied_seal = fermo,
    seal_state = "intact", owned_by = bruno
  ))
  storia <- list(
    cambio(bruno, paste0("outcome = 'held', owned_by = '", bruno, "'")),
    esecuzione(fermo)
  )
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(righe, storia = storia), istanza_che_scrive(),
    dry_run = FALSE, mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # The row does not stop on our code, and it stays Anna's: the round
  # carries it out on her rights, rewrites its outcome, and writes her back
  # into the field.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_false(
    "TRASPORTO_AUTORE_NON_LEGGIBILE" %in% esito[["esiti"]][["outcome_detail"]]
  )
  expect_equal(proprietari_scritti()[["owned_by"]], anna)
  mandate <- posta[["mandate"]]()
  expect_false(bruno %in% vapply(mandate, `[[`, "", "to"))
})


test_that("dopo il cambio dell'account il passaggio scritto dal vecchio resta creduto", { # nolint: line_length_linter.
  # eval
  # The token's old account carried Bruno's change out and passed the row to
  # him; Bruno has changed the expiration since.
  vecchio <- "svc-canale-vecchio"
  dal_vecchio <- function(evento) {
    utils::modifyList(evento, list(username = vecchio))
  }
  storia <- list(
    cambio(bruno, paste0("expiration = '", scadenza_futura, "'")),
    dal_vecchio(esecuzione("111111111111")), dal_vecchio(passaggio(bruno)),
    approvazione(anna, "111111111111"), cambio(bruno),
    dal_vecchio(esecuzione())
  )
  con <- function(account) {
    giro(
      registro_con_log(
        record_json(riga_cambiata(
          expiration = scadenza_futura, applied_seal = "111111111111"
        )),
        storia = storia
      ),
      istanza_che_scrive(richiedenti = bruno), dry_run = FALSE,
      channel_account = account
    )
  }

  # test
  # Both accounts listed: the passage stands, the row is Bruno's, and his
  # own change is carried out on his rights.
  entrambi <- con(c("svc-canale-ubep", vecchio))
  expect_equal(as.character(entrambi[["esiti"]][["outcome"]]), "applied")
  # The new account alone, which has written nothing on this register yet:
  # every write of the channel would read as somebody else's, so the round
  # stops before judging anything.
  solo_nuovo <- con("svc-canale-ubep")
  expect_true(solo_nuovo[["fermato"]])
  expect_equal(solo_nuovo[["errori"]], "TRASPORTO_REGISTRO_CANALE_ASSENTE")
})


# A referent's CSV that writes the seal along with the row: the seal is a
# public hash, and the field is written by an import as any other.
sigillo_importato <- function(sigillo, details = "role_name = 'read only'") {
  cambio(bruno, paste0(details, ", applied_seal = '", sigillo, "'"))
}


test_that("chi cambia il ruolo e importa il sigillo della riga cambiata la ferma", { # nolint: line_length_linter.
  # eval
  # Anna's applied row. Bruno changes the role and imports, in the same CSV,
  # the seal of the row as he changed it: compared with the field, the row
  # would look untouched.
  cambiata <- riga_cambiata()
  falso <- request_seal(do.call(riga_come_registro, cambiata))
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(utils::modifyList(cambiata, list(applied_seal = falso))),
      storia = list(sigillo_importato(falso), esecuzione())
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)), dry_run = FALSE,
    mailer = posta[["mailer"]]
  )

  # test
  # The seal the round compares against is the channel's, from the log: the
  # row changed, Bruno changed it, and it waits for Anna.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
  mandate <- posta[["mandate"]]()
  expect_equal(vapply(mandate, `[[`, "", "to"), anna)
  expect_match(mandate[[1L]][["body"]], bruno, fixed = TRUE)
})


test_that("ruolo e sigillo nello stesso evento di un altro: dopo l'approvazione si guardano i suoi diritti", { # nolint: line_length_linter.
  # eval
  # Bruno writes the role and a seal of his own in one event; Anna approves
  # the row as it stands.
  storia <- list(
    approvazione(anna), sigillo_importato("ffffffffffff")
  )
  con <- function(richiedenti) {
    giro_cambiata(
      storia, approvato = sigillo_cambiata(),
      riga = riga_cambiata(applied_seal = "ffffffffffff"),
      istanza = istanza_che_scrive(richiedenti = richiedenti)
    )
  }
  senza_bruno <- con(anna)
  chiesti <- chiesti_allo_stato()
  con_bruno <- con(c(anna, bruno))

  # test
  # The change is Bruno's, and his rights are the ones asked.
  expect_equal(
    as.character(senza_bruno[["esiti"]][["outcome_detail"]]),
    "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_true(bruno %in% chiesti)
  expect_equal(as.character(con_bruno[["esiti"]][["outcome"]]), "applied")
})


test_that("un sigillo importato da solo lascia la riga intatta, e il canale lo riscrive", { # nolint: line_length_linter.
  # eval
  # Anna's applied row, untouched; Bruno imports a seal and nothing else.
  fermo <- request_seal(riga_come_registro(
    record_id = "1", username = "mario.rossi@ubep.unipd.it"
  ))
  righe <- record_json(list(
    record_id = "1", username = "mario.rossi@ubep.unipd.it",
    identity = "existing", outcome = "applied",
    applied_seal = "ffffffffffff", seal_state = "intact"
  ))
  esito <- giro(
    registro_con_log(
      righe,
      storia = list(
        cambio(bruno, "applied_seal = 'ffffffffffff'"), esecuzione(fermo)
      )
    ),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  # Nothing the row asks for moved: it is carried out on Anna's rights, and
  # the field gets back the channel's seal.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(sigilli_scritti()[["applied_seal"]]), fermo)
})


test_that("una riga mai sigillata dal canale e' mai eseguita, qualunque sigillo porti", { # nolint: line_length_linter.
  # eval
  # Anna's new row, never carried out. Bruno changes the role and imports the
  # seal of the row as he changed it.
  cambiata <- list(record_id = "1", role_name = "read only")
  falso <- request_seal(do.call(riga_come_registro, cambiata))
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(utils::modifyList(cambiata, list(applied_seal = falso))),
      storia = list(sigillo_importato(falso))
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)), dry_run = FALSE,
    mailer = posta[["mailer"]]
  )

  # test
  # Compared with the field, the row would read as applied and untouched,
  # and Bruno's role would be granted on Anna's rights. The channel never
  # sealed it, so it is a row waiting for its first execution, and Bruno's
  # hand in it waits for Anna.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
  expect_equal(vapply(posta[["mandate"]](), `[[`, "", "to"), anna)
})


test_that("senza il log dei proprietari il sigillo del campo non fa eseguire niente", { # nolint: line_length_linter.
  # eval
  # The same forged row, on a round whose owners' log cannot be read: the
  # seal is the field's, as before, and the row looks untouched.
  cambiata <- riga_cambiata()
  falso <- request_seal(do.call(riga_come_registro, cambiata))
  esito <- giro(
    registro_doppio(
      record_json(utils::modifyList(cambiata, list(applied_seal = falso))),
      proprietari = '{"error":"You do not have Logging privileges"}'
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)), dry_run = FALSE
  )

  # test
  # No owner this round, so nobody whose rights the gate could ask: the row
  # waits on our code.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_AUTORE_NON_LEGGIBILE"
  )
  expect_length(scritture(), 0L)
})


# Anna's applied row: Bruno changed the role, Anna approved, and Bruno also
# imported his own name into `owned_by`, so the field already says what the
# passage this round decides will say.
giro_passaggio_anticipato <- function(registro = identity, ...) {
  giro(
    registro(registro_con_log(
      record_json(utils::modifyList(
        riga_cambiata(owned_by = bruno),
        list(approved_seal = sigillo_cambiata())
      )),
      storia = list(approvazione(anna), cambio(bruno), esecuzione())
    )),
    istanza_che_scrive(richiedenti = bruno), dry_run = FALSE, ...
  )
}


test_that("un passaggio che il campo mostra gia' si registra con due scritture", { # nolint: line_length_linter.
  # eval
  esito <- giro_passaggio_anticipato()

  # test
  # REDCap logs no write that leaves a value as it was, so writing Bruno
  # over Bruno would leave the log without the passage. The door writes the
  # owner of today first, then Bruno: two writes of the channel, the newest
  # one the passage.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(proprietari_scritti()[["owned_by"]], c(anna, bruno))
  expect_false("TRASPORTO_PASSAGGIO_NON_REGISTRATO" %in% esito[["errori"]])
})


test_that("un passaggio che non si registra lo dice nel record del giro", {
  # eval
  # The register refuses the first of the two writes, the owner of today.
  rifiuta_anna <- function(registro) {
    function(data) {
      if (identical(form_field_value(data[["action"]]), "import")) {
        sent <- jsonlite::fromJSON(
          form_field_value(data[["data"]]), simplifyVector = FALSE
        )
        if (length(sent) > 0L && identical(sent[[1L]][["owned_by"]], anna)) {
          return('{"error":"The field owned_by could not be saved"}')
        }
      }
      registro(data)
    }
  }
  esito <- giro_passaggio_anticipato(rifiuta_anna)

  # test
  # The field already said Bruno, so the door has nothing left to write, and
  # the passage is not in the log: the round's record says so.
  expect_length(importazioni(c("record_id", "owned_by")), 1L)
  expect_true("TRASPORTO_PASSAGGIO_NON_REGISTRATO" %in% esito[["errori"]])
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
})


test_that("un sigillo che il log non puo' ricevere lo dice nel record del giro", { # nolint: line_length_linter.
  # eval
  # Bruno changed the role and imported the seal of the changed row; Anna
  # approved it, and the round carries it out on Bruno's rights. The seal it
  # would write is the one the field holds already, and REDCap logs no write
  # that leaves a value as it was: the log keeps the old seal of the channel.
  cambiata <- riga_cambiata()
  falso <- request_seal(do.call(riga_come_registro, cambiata))
  esito <- giro(
    registro_con_log(
      record_json(utils::modifyList(
        cambiata, list(applied_seal = falso, approved_seal = falso)
      )),
      storia = list(
        approvazione(anna, falso), sigillo_importato(falso), esecuzione()
      )
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)), dry_run = FALSE
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_true("TRASPORTO_SIGILLO_NON_REGISTRATO" %in% esito[["errori"]])
})


test_that("un'utenza del canale che il log non ha mai visto ferma il giro", {
  # eval
  # Anna's applied row, sealed by the channel; the machine names an account
  # that never wrote on this register, a typo or the old one dropped too
  # early.
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    list(cambio(anna)), istanza = istanza_che_scrive(),
    mailer = posta[["mailer"]], channel_account = "svc-canale-sbagliato"
  )

  # test
  # Read with that name, every seal and every passage of the channel would
  # be somebody else's: rows back to their creators, every change held. The
  # round stops before it judges or writes anything, and says why.
  expect_true(esito[["fermato"]])
  expect_equal(esito[["errori"]], "TRASPORTO_REGISTRO_CANALE_ASSENTE")
  expect_length(importazioni(), 0L)
  expect_length(scritture(), 0L)
  expect_length(posta[["mandate"]](), 0L)
})


test_that("su un registro nuovo un'utenza mai vista non ferma il giro", {
  # eval
  # Nothing has been sealed yet: there is no channel to have seen. The
  # double signs the round's own writes with the account configured.
  esito <- giro(
    registro_con_log(
      record_json(list(record_id = "1")), canale = "svc-canale-nuovo"
    ),
    istanza_che_scrive(), dry_run = FALSE,
    channel_account = "svc-canale-nuovo"
  )

  # test
  expect_false(esito[["fermato"]])
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
})


test_that("una scrittura scoperta che il proprietario riscrive non ferma la sua revoca", { # nolint: line_length_linter.
  # eval
  # Anna's row. A round sealed Anna's own change of the role; Cinzia, who
  # does not manage 9003, wrote the role while it ran, below its seal. Anna
  # changed the role and put it back, so no round sealed the row again, and
  # then revoked.
  eseguita <- sigillo_cambiata()
  esito <- giro_cambiata(
    list(
      cambio(anna, "request_status = 'revoked'"),
      cambio(anna, "role_name = 'read only'"),
      cambio(anna, "role_name = 'zz'"),
      esecuzione(eseguita),
      cambio(cinzia, "role_name = 'admin'"),
      cambio(anna, "role_name = 'read only'")
    ),
    riga = riga_cambiata(request_status = "revoked", applied_seal = eseguita),
    istanza = istanza_che_scrive(richiedenti = anna)
  )
  chiesti <- chiesti_allo_stato()

  # test
  # Cinzia's write is no longer in the row. Counted, it would hold the row,
  # and after Anna's approval the gate would ask Cinzia's rights and refuse
  # the revocation on every round.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_false(cinzia %in% chiesti)
})


test_that("chi riporta sopra il sigillo il valore di una scrittura scoperta ferma la riga", { # nolint: line_length_linter.
  # eval
  # The same stretch; above the seal Bruno moves the role and brings it to
  # Cinzia's value.
  eseguita <- sigillo_cambiata()
  posta <- posta_raccolta()
  esito <- giro_cambiata(
    list(
      cambio(bruno, "role_name = 'admin'"),
      cambio(bruno, "role_name = 'zz'"),
      esecuzione(eseguita),
      cambio(cinzia, "role_name = 'admin'"),
      cambio(anna, "role_name = 'read only'")
    ),
    riga = riga_cambiata(role_name = "admin", applied_seal = eseguita),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno)),
    mailer = posta[["mailer"]]
  )

  # test
  # Cinzia's value was never carried out, so it is not the value to compare
  # with: Bruno's write is a change, and the row waits for Anna.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
  mandate <- posta[["mandate"]]()
  expect_equal(vapply(mandate, `[[`, "", "to"), anna)
  expect_match(
    mandate[[1L]][["body"]], paste0(bruno, " ha modificato la richiesta"),
    fixed = TRUE
  )
})


# A row the round found in collision on an earlier pass: the name it
# composes, `mario.rossi`, is held by an account that does not answer to it,
# and the round wrote its proposal beside the verdict. The answer is in
# `distinct_username`.
in_collisione <- function(...) {
  utils::modifyList(
    list(
      record_id = "1", username = "mario.rossi.2@ubep.unipd.it",
      identity = "collision", outcome = "data_error",
      outcome_detail = paste0(
        "DATO_IDENTITA_IN_COLLISIONE:", "mario.rossi.2@ubep.unipd.it"
      ),
      distinct_username = "mario.rossi.2@ubep.unipd.it"
    ),
    list(...)
  )
}


# The round's write of the proposal, the question the answer replies to.
proposta_scritta <- function(record = "1",
                             proposta = "mario.rossi.2@ubep.unipd.it") {
  list(
    timestamp = "2026-08-14 01:30", username = "svc-canale-ubep",
    action = paste0("Update record (API) ", record),
    details = paste0("username = '", proposta, "', identity = 'collision'"),
    record = record
  )
}


risposta_data <- function(chi = anna, record = "1",
                          valore = "mario.rossi.2@ubep.unipd.it") {
  list(
    timestamp = "2026-08-14 02:00", username = chi,
    action = paste0("Update record ", record),
    details = paste0("distinct_username = '", valore, "'"), record = record
  )
}


# The tenant of the collision: `mario.rossi` is Anna Bianchi's UPN.
occupata <- function(...) {
  directory_doppia(
    graph_user(
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ),
    ...
  )
}


# The account an answer brought into being, as the next sweep finds it.
nata <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-00000000000a",
    userPrincipalName = "mario.rossi.2@ubep.unipd.it"
  )
}


# `storia` is the row's log above its creation, newest first: by default
# Anna's answer above the round's proposal.
giro_collisione <- function(righe = list(in_collisione()),
                            storia = list(risposta_data(), proposta_scritta()),
                            istanza = istanza_doppia(list()),
                            directory = occupata(),
                            ...) {
  giro(
    registro_con_log(do.call(record_json, righe), storia = storia),
    istanza, directory, ...
  )
}


# The `to` of every message whose subject carries `oggetto`.
destinatari <- function(mandate, oggetto) {
  vapply(
    Filter(function(m) grepl(oggetto, m[["subject"]], fixed = TRUE), mandate),
    function(m) m[["to"]], character(1)
  )
}


test_that("una collisione con la risposta crea l'account col nome proposto", {
  # eval
  esito <- giro_collisione(dry_run = FALSE, mailer = posta_accesa)
  nome <- if (length(creazioni()) > 0L) {
    creazioni()[[1]][["body"]][["data"]][["userPrincipalName"]]
  }

  # test
  # The proposal the round found free in this sweep, not the value of the
  # field, which only says yes to it. The row waits as a row `absent` does:
  # nothing written in the register but the outcome, and no grant to a
  # person who did not exist when the instance was asked.
  expect_length(creazioni(), 1L)
  expect_equal(nome, "mario.rossi.2@ubep.unipd.it")
  expect_length(scritture(), 0L)
  expect_equal(esito[["credenziali"]][["username"]], nome)
  expect_equal(esito[["esiti"]][["outcome"]], "pending")
  expect_equal(esito[["esiti"]][["outcome_detail"]], "")
  expect_null(identita_scritte())

  # eval
  # The next round, with the account in the tenant.
  seguente <- giro_collisione(
    righe = list(in_collisione(outcome = "pending", outcome_detail = "")),
    directory = occupata(nata())
  )

  # test
  # Found by name and contact address, as a row `absent` finds its account,
  # and named `created`: it came into being because of this request.
  expect_equal(identita_scritte()[["identity"]], "created")
  expect_equal(
    identita_scritte()[["username"]], "mario.rossi.2@ubep.unipd.it"
  )
  expect_equal(seguente[["esiti"]][["outcome"]], "simulated")
  expect_length(creazioni(), 0L)
})


test_that("la chiave va al proprietario e il benvenuto al recapito", {
  # eval
  posta <- posta_raccolta()
  esito <- giro_collisione(dry_run = FALSE, mailer = posta[["mailer"]])
  mandate <- posta[["mandate"]]()
  benvenuto <- Filter(function(m) {
    startsWith(m[["subject"]], "[REDCap] Il tuo account UBEP")
  }, mandate)

  # test
  # As for a person `absent`: the outcome and the key to whoever owns the
  # row, the welcome to the person, under the name created.
  expect_equal(destinatari(mandate, "Chiave d'ingresso da consegnare"), anna)
  expect_equal(destinatari(mandate, "[REDCap] In corso"), anna)
  expect_equal(
    destinatari(mandate, "Il tuo account UBEP"), "mario.rossi@example.org"
  )
  expect_match(
    benvenuto[[1]][["body"]], "mario.rossi.2@ubep.unipd.it", fixed = TRUE
  )
  expect_identical(esito[["posta"]][["credenziali_recapitate"]], 1L)
  expect_identical(esito[["posta"]][["benvenuti_recapitati"]], 1L)
})


test_that("una collisione con la risposta di un altro referente resta held", {
  # eval
  esito <- giro_collisione(
    storia = list(risposta_data(bruno), proposta_scritta()),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  # Bruno answered on Anna's row: an account would be made on the word of
  # somebody the row does not answer to. It waits for Anna, or IT, with the
  # seal to paste, and no instance is asked about its pair meanwhile.
  expect_length(creazioni(), 0L)
  expect_length(interrogazioni_sulle_coppie(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "held")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]],
    paste0(
      "SIGILLO_DIVERSO:",
      request_seal(do.call(riga_come_registro, in_collisione()))
    )
  )
})


test_that("approvata, la risposta di un altro passa il cancello coi diritti di chi l'ha scritta", { # nolint: line_length_linter.
  # eval
  approvato <- request_seal(do.call(riga_come_registro, in_collisione()))
  approvata <- function(istanza) {
    giro_collisione(
      righe = list(in_collisione(approved_seal = approvato)),
      storia = list(
        list(
          timestamp = "2026-08-14 02:30", username = anna,
          details = paste0("approved_seal = '", approvato, "'")
        ),
        risposta_data(bruno),
        proposta_scritta()
      ),
      istanza = istanza,
      dry_run = FALSE, mailer = posta_accesa
    )
  }
  con_diritti <- approvata(istanza_doppia(
    list(), list(username = bruno, user_rights = 1L)
  ))
  nati_con <- length(creazioni())
  senza_diritti <- approvata(istanza_doppia(
    list(), list(username = bruno, user_rights = 0L)
  ))
  nati_senza <- length(creazioni())

  # test
  # Anna's approval lets Bruno's answer through to the gate, which asks
  # Bruno's rights: nobody makes through the channel an account they could
  # not have asked for by hand.
  expect_equal(nati_con, 1L)
  expect_equal(con_diritti[["esiti"]][["outcome"]], "pending")
  expect_equal(nati_senza, 0L)
  expect_equal(senza_diritti[["esiti"]][["outcome"]], "data_error")
  expect_equal(
    senza_diritti[["esiti"]][["outcome_detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
})


test_that("una collisione con la risposta revocata non crea nessuno", {
  # eval
  esito <- giro_collisione(
    righe = list(in_collisione(request_status = "revoked")),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  # Settled as a revocation of a request never served: nothing to take away
  # and nobody to make.
  expect_length(creazioni(), 0L)
  expect_length(interrogazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "applied")
  expect_equal(esito[["esiti"]][["applied_as"]], "absent")
})


test_that("una collisione con la risposta passa dalla prova sull'istanza", {
  # eval
  esito <- giro_collisione(
    righe = list(in_collisione(role_name = "ruolo che non c'e'")),
    istanza = istanza_con_ruoli("data entry", list()),
    dry_run = FALSE, mailer = posta_accesa
  )
  prove <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # Rehearsed under the proposal, the name it is about to create, as a
  # person `absent` is rehearsed under the composed one.
  expect_length(creazioni(), 0L)
  expect_length(prove, 1L)
  expect_equal(
    prove[[1]][["body"]][["data"]][["requests"]][[1]][["username"]],
    "mario.rossi.2@ubep.unipd.it"
  )
  expect_equal(esito[["esiti"]][["outcome_detail"]], "DATO_RUOLO_INESISTENTE")
})


test_that("una collisione con la risposta su un'istanza muta aspetta col codice dell'istanza", { # nolint: line_length_linter.
  # eval
  # Benches, as above: a silent production stops the row on the names first.
  esito <- giro_collisione(
    istanza = istanza_muta(), dry_run = FALSE, mailer = posta_accesa,
    banchi = c("edc10", "edc12")
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(esito[["esiti"]][["outcome"]], "transport_error")
  expect_equal(
    esito[["esiti"]][["outcome_detail"]], "TRASPORTO_NON_RAGGIUNGIBILE"
  )
})


test_that("senza posta, o in simulazione, una collisione con la risposta non crea nessuno", { # nolint: line_length_linter.
  # eval
  senza_posta <- giro_collisione(dry_run = FALSE)
  nati_senza_posta <- length(creazioni())
  simulata <- giro_collisione(mailer = posta_accesa)
  nati_in_simulazione <- length(creazioni())

  # test
  # The same two lines a person `absent` stops at: the key has no road out
  # without the post, and a simulated round makes nobody exist.
  expect_equal(nati_senza_posta, 0L)
  expect_true("TRASPORTO_CREAZIONE_SENZA_POSTA" %in% senza_posta[["errori"]])
  expect_equal(senza_posta[["esiti"]][["outcome"]], "pending")
  expect_equal(nati_in_simulazione, 0L)
  expect_equal(simulata[["esiti"]][["outcome"]], "pending")
})


test_that("due righe della stessa persona con la risposta condividono una creazione", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_collisione(
    righe = list(
      in_collisione(),
      in_collisione(record_id = "2", project_id = "9004")
    ),
    storia = list(
      risposta_data(record = "2"), proposta_scritta(record = "2"),
      risposta_data(), proposta_scritta()
    ),
    istanza = istanza_doppia(list(), list(project_id = 9004L)),
    creazione = graph_che_ricorda(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )
  benvenuti <- destinatari(posta[["mandate"]](), "Il tuo account UBEP")

  # test
  # The same proposal, the same person: one account, one key, one welcome.
  expect_length(creazioni(), 1L)
  expect_equal(benvenuti, "mario.rossi@example.org")
  expect_equal(esito[["posta"]][["credenziali_recapitate"]], 1L)
  expect_equal(esito[["esiti"]][["outcome"]], c("pending", "pending"))
})


test_that("due omonimi in collisione con la risposta: il secondo aspetta e poi e' ambiguous", { # nolint: line_length_linter.
  # eval
  righe <- list(
    in_collisione(),
    in_collisione(
      record_id = "2", project_id = "9004",
      contact_email = "altro.rossi@example.org"
    )
  )
  storia <- list(
    risposta_data(record = "2"), proposta_scritta(record = "2"),
    risposta_data(), proposta_scritta()
  )
  esito <- giro_collisione(
    righe = righe, storia = storia,
    istanza = istanza_doppia(list(), list(project_id = 9004L)),
    creazione = graph_che_ricorda(),
    dry_run = FALSE, mailer = posta_accesa
  )
  esiti <- esito[["esiti"]]
  recapiti <- vapply(
    creazioni(),
    function(req) req[["body"]][["data"]][["otherMails"]][[1]],
    character(1)
  )

  # test
  # The same proposal for two people: the first makes it, the second waits.
  expect_equal(recapiti, "mario.rossi@example.org")
  expect_equal(esiti[["outcome"]], c("pending", "pending"))
  expect_equal(esiti[["outcome_detail"]], c("", ""))

  # eval
  # The next round, with the first person's account in the tenant.
  seguente <- giro_collisione(
    righe = righe, storia = storia,
    istanza = istanza_doppia(list(), list(project_id = 9004L)),
    directory = occupata(nata()),
    dry_run = FALSE, mailer = posta_accesa
  )
  esiti <- seguente[["esiti"]]
  scritte <- identita_scritte()

  # test
  # The second row meets the new account as a namesake with another
  # address. Its answer now names somebody else's account, and nobody reads
  # it: the verdict is not `collision`, and an ambiguity goes to IT.
  expect_length(creazioni(), 0L)
  expect_equal(
    scritte[["identity"]][scritte[["record_id"]] == "2"], "ambiguous"
  )
  expect_equal(
    esiti[["outcome_detail"]][esiti[["record_id"]] == "2"],
    "DATO_RECAPITO_NON_IDENTIFICA"
  )
})


test_that("una risposta scritta prima della proposta lascia la riga in collisione", { # nolint: line_length_linter.
  # eval
  prima <- function(chi) {
    giro_collisione(
      storia = list(proposta_scritta(), risposta_data(chi)),
      dry_run = FALSE, mailer = posta_accesa
    )
  }
  di_anna <- prima(anna)
  nati_anna <- length(creazioni())
  di_bruno <- prima(bruno)
  nati_bruno <- length(creazioni())

  # test
  # Written before anybody asked, the answer does not stand, whoever wrote
  # it: the row stays where it was, and the message is the one it had.
  expect_equal(nati_anna, 0L)
  expect_equal(nati_bruno, 0L)
  for (esito in list(di_anna, di_bruno)) {
    expect_equal(esito[["esiti"]][["outcome"]], "data_error")
    expect_equal(
      esito[["esiti"]][["outcome_detail"]],
      "DATO_IDENTITA_IN_COLLISIONE:mario.rossi.2@ubep.unipd.it"
    )
  }
})


test_that("il messaggio di una collisione dal giro nomina il nome occupato", {
  # eval
  posta <- posta_raccolta()
  giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    occupata(),
    dry_run = FALSE,
    mailer = posta[["mailer"]],
    copy_to = "it@example.org"
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]

  # test
  # The round tells the message the name it composed, which the register
  # does not hold: only the proposal is written there.
  expect_match(
    corpo,
    paste0(
      "il nome utente mario.rossi@ubep.unipd.it \u00e8 gi\u00e0 di un ",
      "account con un altro nome o cognome"
    ),
    fixed = TRUE
  )
  expect_match(corpo, "\n      mario.rossi.2@ubep.unipd.it\n", fixed = TRUE)
})


test_that("il messaggio di una collisione su una riga eseguita dal giro non invita a incollare", { # nolint: line_length_linter.
  # eval
  # A row the round carried out, and whose person now composes a name an
  # account that is somebody else holds: the seal comes from the log.
  eseguita <- in_collisione(
    username = "mario.rossi@ubep.unipd.it", identity = "existing",
    outcome = "applied", outcome_detail = "", distinct_username = ""
  )
  sigillo <- request_seal(do.call(riga_come_registro, eseguita))
  posta <- posta_raccolta()
  giro_collisione(
    righe = list(utils::modifyList(eseguita, list(applied_seal = sigillo))),
    storia = list(esecuzione(sigillo)),
    dry_run = FALSE, mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]

  # test
  expect_false(grepl("incolla", corpo, ignore.case = TRUE))
  expect_false(grepl("distinct_username", corpo, fixed = TRUE))
  expect_match(
    corpo, "e la richiesta \u00e8 gi\u00e0 stata eseguita", fixed = TRUE
  )
  expect_match(corpo, "IT verifica l'account", fixed = TRUE)
})


# ---- A row carried out does not change its pair (decided on 2026-11-09) ----

mario <- "mario.rossi@ubep.unipd.it"

# The creation of Anna's request for Mario on edc10, project 9003, carrying
# the fields as REDCap logs them, `campo = 'valore'`.
creata_da_anna <- function(id = "1", ...) {
  utils::modifyList(
    list(
      username = anna, action = paste0("Create record ", id), record = id,
      details = paste0(
        "record_id = '", id, "', server = 'edc10', project_id = '9003', ",
        "first_name = 'Mario', last_name = 'Rossi', ",
        "contact_email = 'mario.rossi@example.org', role_name = 'data entry', ",
        "request_status = 'active'"
      )
    ),
    list(...)
  )
}

# What the round wrote when it carried the row out, newest first: the seals
# door's event and, below it, the identity door's write of the username.
carried_out <- function(sigillo, id = "1", username = mario) {
  list(
    list(
      timestamp = "2026-08-12 05:00", username = "svc-canale-ubep",
      action = paste0("Update record (API) ", id), record = id,
      details = paste0(
        "applied_seal = '", sigillo, "', seal_state = 'intact'"
      )
    ),
    list(
      timestamp = "2026-08-12 05:00", username = "svc-canale-ubep",
      action = paste0("Update record (API) ", id), record = id,
      details = paste0("username = '", username, "', identity = 'existing'")
    )
  )
}

# The row as the round left it after carrying it out, before anybody touched
# it, and its seal.
eseguita_row <- function(id = "1", ...) {
  utils::modifyList(
    list(
      record_id = id, username = mario, identity = "existing",
      outcome = "applied", owned_by = anna,
      applied_as = "role_name=data entry; dag_name=; expiration=",
      seal_state = "intact"
    ),
    list(...)
  )
}
sigillo_eseguito <- function(id = "1") {
  request_seal(riga_come_registro(record_id = id, username = mario))
}

# One round over that row, changed by `cambi` as the register now holds it;
# `storia` is what people wrote after the execution, newest first.
giro_coppia <- function(cambi = list(),
                        storia = list(),
                        directory = directory_doppia(),
                        istanza = istanza_che_scrive(),
                        ...) {
  riga <- utils::modifyList(
    eseguita_row(applied_seal = sigillo_eseguito()), cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, carried_out(sigillo_eseguito())),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza,
    directory = directory,
    dry_run = FALSE,
    ...
  )
}

giulia <- graph_user(
  id = "00000000-0000-0000-0000-000000000002",
  userPrincipalName = "giulia.verdi@ubep.unipd.it", givenName = "Giulia",
  surname = "Verdi", officeLocation = "giulia.verdi@example.org"
)

# Nothing left for an instance or for Graph, and nothing sealed again.
nulla_scritto <- function() {
  testthat::expect_length(scritture(), 0L)
  testthat::expect_length(creazioni(), 0L)
  testthat::expect_null(sigilli_scritti())
  testthat::expect_null(proprietari_scritti())
}


test_that("il proprietario che sposta su un'altra istanza una riga eseguita la ferma", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    list(server = "edc12"), list(cambio(anna, "server = 'edc12'"))
  )

  # test
  # Carried out on edc12, the row would leave Mario on edc10 with no row to
  # govern him: the round revokes only what a row asks to revoke. So the row
  # stops, the referent hears it as a data error, and nothing moves.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "data_error")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
  expect_length(interrogazioni(), 0L)
})


test_that("il proprietario che cambia il progetto di una riga eseguita la ferma", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    list(project_id = "9004"), list(cambio(anna, "project_id = '9004'"))
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("il proprietario che cambia la persona di una riga eseguita la ferma", { # nolint: line_length_linter.
  # eval
  # Anna writes Giulia's name and address over Mario's.
  esito <- giro_coppia(
    list(
      first_name = "Giulia", last_name = "Verdi",
      contact_email = "giulia.verdi@example.org"
    ),
    list(cambio(
      anna, paste0(
        "first_name = 'Giulia', last_name = 'Verdi', ",
        "contact_email = 'giulia.verdi@example.org'"
      )
    )),
    directory = directory_doppia(graph_user(), giulia)
  )

  # test
  # The round resolves Giulia and would grant her, leaving Mario's access
  # behind.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("una persona da creare su una riga eseguita non nasce", {
  # eval
  # Anna writes somebody the tenant does not hold.
  esito <- giro_coppia(
    list(
      first_name = "Nadia", last_name = "Nuova",
      contact_email = "nadia@example.org"
    ),
    list(cambio(
      anna, paste0(
        "first_name = 'Nadia', last_name = 'Nuova', ",
        "contact_email = 'nadia@example.org'"
      )
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("il cambio di istanza di un altro referente non va in attesa: si ferma", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    list(server = "edc12"), list(cambio(bruno, "server = 'edc12'"))
  )

  # test
  # Held, the owner would be asked for an approval that cannot let the change
  # through. The data error names the two ways out at once.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "data_error")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("l'approvazione non fa passare un cambio di istanza", {
  # eval
  sigillo <- request_seal(riga_come_registro(
    record_id = "1", username = mario, server = "edc12"
  ))
  esito <- giro_coppia(
    list(server = "edc12", approved_seal = sigillo),
    list(approvazione(anna, sigillo), cambio(bruno, "server = 'edc12'")),
    istanza = istanza_che_scrive(richiedenti = c(anna, bruno))
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("una riga revocata spostata su un'altra coppia non revoca niente", {
  # eval
  esito <- giro_coppia(
    list(server = "edc12", request_status = "revoked"),
    list(cambio(anna, "server = 'edc12', request_status = 'revoked'"))
  )

  # test
  # The revocation would take away an access the row never governed, Mario's
  # on edc12, and leave the one it did govern.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("riportati i campi ai valori eseguiti la riga torna com'era", {
  # eval
  # The previous round stopped the row; Anna then put the server back.
  esito <- giro_coppia(
    list(outcome = "data_error", outcome_detail = "DATO_COPPIA_CAMBIATA"),
    list(
      cambio(anna, "server = 'edc10'"), cambio(anna, "server = 'edc12'")
    ),
    istanza = istanza_doppia(
      list(), list(username = mario, role_name = "data entry", user_rights = 0L)
    )
  )

  # test
  # A field brought back to the value carried out is no change: the row is
  # the one sealed, and the round finds the access in place.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_length(scritture(), 0L)
})


test_that("un indirizzo corretto della stessa persona passa come prima", {
  # eval
  # Mario's account carries the new address too.
  esito <- giro_coppia(
    list(contact_email = "mario.r@example.org"),
    list(cambio(anna, "contact_email = 'mario.r@example.org'")),
    directory = directory_doppia(
      graph_user(otherMails = I("mario.r@example.org"))
    ),
    istanza = istanza_doppia(
      list(), list(username = mario, role_name = "data entry", user_rights = 0L)
    )
  )

  # test
  # Still Mario: the owner's change is carried out and sealed again.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]),
    request_seal(riga_come_registro(
      record_id = "1", username = mario, contact_email = "mario.r@example.org"
    ))
  )
})


test_that("una riga mai eseguita cambia istanza come prima", {
  # eval
  # Filed on edc10, moved by Anna to edc12 before any round carried it out.
  esito <- giro(
    registro_con_log(
      record_json(list(record_id = "1", server = "edc12")),
      storia = list(cambio(anna, "server = 'edc12'")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(scritture(), 1L)
  expect_match(scritture()[[1]][["url"]], "edc12", fixed = TRUE)
})


test_that("un nome utente rinominato su Entra non si esegue: va a IT", {
  # eval
  # Nobody touched the row; Entra renamed Mario's account.
  esito <- giro_coppia(
    directory = directory_doppia(
      graph_user(userPrincipalName = "mario.rossi.nuovo@ubep.unipd.it")
    )
  )

  # test
  # Carried out under the new name, the old login would stay on the instance
  # with no row. Nothing in the row explains the change, so it is IT's.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("un account cancellato su Entra non si ricrea", {
  # eval
  esito <- giro_coppia(directory = directory_vuota(), mailer = posta_accesa)

  # test
  # Created again with the same name, the account would find on REDCap every
  # right it had before, those given by hand included.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("un nome corretto su Entra non fa nascere un secondo account", {
  # eval
  # IT corrected Mario's surname and renamed the account to match: the row's
  # name composes a username the tenant no longer holds.
  esito <- giro_coppia(
    directory = directory_doppia(graph_user(
      userPrincipalName = "mario.rossini@ubep.unipd.it", surname = "Rossini"
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("una revoca su un account cancellato si chiude come prima", {
  # eval
  esito <- giro_coppia(
    list(request_status = "revoked"),
    list(cambio(anna, "request_status = 'revoked'")),
    directory = directory_vuota(),
    mailer = posta_accesa
  )

  # test
  # Decided on 2026-11-10: the person is not in the tenant, so there is
  # nobody to take the access from and nobody to create. The row closes
  # before any instance is asked, as it did before 0.24.0, and stopped for
  # IT it would bring, on the first round, outcomes and copies for rows long
  # closed.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_length(interrogazioni(), 0L)
})


test_that("una revoca su un account rinominato non revoca il nome nuovo", {
  # eval
  esito <- giro_coppia(
    list(request_status = "revoked"),
    list(cambio(anna, "request_status = 'revoked'")),
    directory = directory_doppia(
      graph_user(userPrincipalName = "mario.rossi.nuovo@ubep.unipd.it")
    )
  )

  # test
  # Revoking the new name would take away an access the row never gave, and
  # leave the one it gave. Until 0.26.0 the row stopped for IT; since
  # 2026-11-12 it revokes the name carried out (item 12), here no longer on
  # the project, and the new name is never asked about.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_false(
    "mario.rossi.nuovo@ubep.unipd.it" %in% chiesti_allo_stato()
  )
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
})


test_that("una revoca spostata su una persona assente resta un cambio di coppia", { # nolint: line_length_linter.
  # eval
  # Anna revokes and writes somebody the tenant does not hold: the row would
  # close as revoked while Mario's access stays.
  esito <- giro_coppia(
    list(
      request_status = "revoked", first_name = "Nadia", last_name = "Nuova",
      contact_email = "nadia@example.org"
    ),
    list(cambio(
      anna, paste0(
        "request_status = 'revoked', first_name = 'Nadia', ",
        "last_name = 'Nuova', contact_email = 'nadia@example.org'"
      )
    )),
    directory = directory_doppia()
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  nulla_scritto()
})


test_that("una persona assente su una riga mai eseguita nasce come prima", {
  # eval
  esito <- giro(
    registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(list()),
    directory = directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 1L)
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "pending")
})


# ---- The oldest row of a pair keeps it, served or not ----

# Two rows for Mario on edc10, project 9003: 5 carried out, 12 filed after it
# and never carried out. `storia` is what happened to row 5 since.
due_righe <- function(cambi5 = list(),
                      storia = list(),
                      cambi12 = list(),
                      directory = directory_doppia(),
                      ...) {
  riga5 <- utils::modifyList(
    eseguita_row("5", applied_seal = sigillo_eseguito("5")), cambi5
  )
  riga12 <- utils::modifyList(list(record_id = "12"), cambi12)
  giro(
    registro_con_log(
      record_json(riga5, riga12),
      storia = c(storia, carried_out(sigillo_eseguito("5"), id = "5")),
      creazioni = creazioni_finte(creata_da_anna("12"), creata_da_anna("5"))
    ),
    istanza_che_scrive(),
    directory = directory,
    dry_run = FALSE,
    ...
  )
}

esito_di <- function(esito, id) {
  at <- as.character(esito[["esiti"]][["record_id"]]) == id
  list(
    outcome = as.character(esito[["esiti"]][["outcome"]][at]),
    detail = as.character(esito[["esiti"]][["outcome_detail"]][at])
  )
}


test_that("una riga piu' recente non prende la coppia di una riga eseguita in attesa", { # nolint: line_length_linter.
  # eval
  esito <- due_righe(
    list(role_name = "read only"),
    list(cambio(bruno, "role_name = 'read only'", record = "5"))
  )

  # test
  # Row 5 waits for Anna's approval and still governs Mario on that project.
  # Served in its place, row 12 would grant on its own authority for as long
  # as row 5 waits, and the two would take turns.
  expect_equal(esito_di(esito, "5")[["outcome"]], "held")
  expect_equal(esito_di(esito, "12")[["detail"]], "DATO_COPPIA_DUPLICATA")
  expect_length(scritture(), 0L)
})


test_that("una riga piu' recente non prende la coppia di una riga eseguita ora ambigua", { # nolint: line_length_linter.
  # eval
  # A second account with Mario's name and his contact address: row 5 is
  # ambiguous now. Row 12 gives an address only Mario's account carries.
  esito <- due_righe(
    cambi12 = list(contact_email = "mario.12@example.org"),
    directory = directory_doppia(
      graph_user(otherMails = I("mario.12@example.org")),
      graph_user(
        id = "00000000-0000-0000-0000-000000000003",
        userPrincipalName = "mario.rossi.2@ubep.unipd.it"
      )
    )
  )

  # test
  expect_equal(
    esito_di(esito, "5")[["detail"]], "DATO_RECAPITO_NON_IDENTIFICA"
  )
  expect_equal(esito_di(esito, "12")[["detail"]], "DATO_COPPIA_DUPLICATA")
  expect_length(scritture(), 0L)
})


test_that("la coppia di una riga ferma per cambio di coppia resta sua", {
  # eval
  # Anna moved row 5 to edc12: it stops, and the pair it governs is still
  # the one carried out, on edc10.
  esito <- due_righe(
    list(server = "edc12"),
    list(cambio(anna, "server = 'edc12'", record = "5"))
  )

  # test
  expect_equal(esito_di(esito, "5")[["detail"]], "DATO_COPPIA_CAMBIATA")
  expect_equal(esito_di(esito, "12")[["detail"]], "DATO_COPPIA_DUPLICATA")
  expect_length(scritture(), 0L)
})


test_that("la riga eseguita in ordine tiene la coppia e la piu' recente resta doppione", { # nolint: line_length_linter.
  # eval
  esito <- due_righe()

  # test
  # The baseline the three above are read against: with row 5 served, the
  # rule was already there.
  expect_equal(esito_di(esito, "5")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "12")[["detail"]], "DATO_COPPIA_DUPLICATA")
})


# What the round settled about each row and handed to `mail_round()`, as
# `identified` (the name carried out, `executed_*`, who changed the row,
# `edited_by`, the account found, `username`). Since the 0.32.0 the entry of
# the mail of the round names less of it than the outcome message did, so a
# test on what the round settles reads it here and not in a body. Returns a
# function that gives the last `identified` seen in the test.
identified_del_giro <- function(env = parent.frame()) {
  visto <- new.env()
  reale <- mail_round
  testthat::local_mocked_bindings(
    mail_round = function(...) {
      visto[["identified"]] <- list(...)[["identified"]]
      reale(...)
    },
    .env = env
  )
  function() visto[["identified"]]
}


# The field `campo` of `identified` for the row `id`.
stabilito <- function(identified, campo, id = "1") {
  as.character(identified[[campo]][identified[["record_id"]] == id])
}


test_that("una riga ferma per cambio di coppia scrive al proprietario che cosa era eseguito", { # nolint: line_length_linter.
  # eval
  identified <- identified_del_giro()
  posta <- posta_raccolta()
  giro_coppia(
    list(server = "edc12"), list(cambio(bruno, "server = 'edc12'")),
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  mandate <- posta[["mandate"]]()

  # test
  # To the owner, IT in copy, as every mail of the round; with the pair
  # carried out, which is what the fields go back to. Who wrote the change
  # the round still reads from the row's log; the entry of a pair no longer
  # names it (task 3 of the 0.32.0).
  expect_equal(stabilito(identified(), "edited_by"), bruno)
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  expect_match(
    mandate[[1L]][["body"]],
    "(edc10, progetto 9003, per mario.rossi@ubep.unipd.it)",
    fixed = TRUE
  )
  expect_match(
    mandate[[1L]][["body"]], "ora chiede un'altra istanza", fixed = TRUE
  )
})


test_that("un account rinominato su Entra si annuncia al proprietario con IT in copia", { # nolint: line_length_linter.
  # eval
  identified <- identified_del_giro()
  posta <- posta_raccolta()
  giro_coppia(
    directory = directory_doppia(
      graph_user(userPrincipalName = "mario.rossi.nuovo@ubep.unipd.it")
    ),
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  mandate <- posta[["mandate"]]()

  # test
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  # What the round settles for IT: the pair carried out and the account
  # found now, which the outcome message printed and the entry no longer
  # names (task 3 of the 0.32.0).
  visto <- identified()
  expect_equal(stabilito(visto, "executed_username"), mario)
  expect_equal(stabilito(visto, "executed_server"), "edc10")
  expect_equal(stabilito(visto, "executed_project_id"), "9003")
  expect_equal(
    stabilito(visto, "username"), "mario.rossi.nuovo@ubep.unipd.it"
  )
  # The entry of `TRASPORTO_IDENTITA_CAMBIATA`: IT checks the account.
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso"
    ),
    fixed = TRUE
  )
})


# ---- A row whose seal did not move holds the pair carried out ----

# A row whose last execution carried out a change of project written by
# somebody other than its owner, with no approval in the log: the history
# before 2026-10-14, or IT correcting a row by hand. Nobody touched the row
# since, and the channel's last seal is the row's.
sigillo_9004 <- function() {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, project_id = "9004"
  ))
}

giro_storico <- function(chi = bruno, approvers = character(), ...) {
  giro(
    registro_con_log(
      do.call(record_json, list(
        eseguita_row(project_id = "9004", applied_seal = sigillo_9004())
      )),
      storia = c(
        list(list(
          timestamp = "2026-10-01 05:00", username = "svc-canale-ubep",
          action = "Update record (API) 1", record = "1",
          details = paste0(
            "applied_seal = '", sigillo_9004(), "', seal_state = 'intact'"
          )
        )),
        list(cambio(
          chi, "project_id = '9004'", timestamp = "2026-09-30 10:00"
        )),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(project_id = 9004L),
      list(
        username = mario, project_id = 9004L, role_name = "data entry",
        user_rights = 0L
      )
    ),
    dry_run = FALSE,
    approvers = approvers,
    ...
  )
}


test_that("una modifica di un altro gia' eseguita senza approvazione non sposta la riga", { # nolint: line_length_linter.
  # eval
  esito <- giro_storico(bruno)

  # test
  # The seal matches the row as read, so the row as read is what was carried
  # out, project 9004 included. Read from the log, Bruno's write below the
  # seal has no approval above it and would be passed over, and the project
  # carried out would read 9003: the row would stop on a change nobody made.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_length(scritture(), 0L)
})


test_that("una correzione di IT gia' eseguita non sposta la riga", {
  # eval
  esito <- giro_storico(
    "it.admin@ubep.unipd.it", approvers = "it.admin@ubep.unipd.it"
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
})


test_that("una riga eseguita col sigillo fermo non scrive a nessuno", {
  # eval
  posta <- posta_raccolta()
  giro_storico(bruno, mailer = posta[["mailer"]], copy_to = "it@example.org")

  # test
  # Nothing changed, so nothing leaves: stopped, the row would have asked the
  # owner to set the project back to one never carried out.
  expect_length(posta[["mandate"]](), 0L)
})


test_that("una revoca chiusa su una persona assente resta chiusa quando la persona nasce", { # nolint: line_length_linter.
  # eval
  # Row 3 asked for Nadia, whom the tenant did not hold. Anna revoked it
  # before any round served it, and the round closed it `applied` with
  # `absent`, sealed with an empty username. Then Nadia was born for another
  # request.
  riga <- list(
    record_id = "3", first_name = "Nadia", last_name = "Nuova",
    contact_email = "nadia@example.org", request_status = "revoked",
    username = ""
  )
  sigillo <- request_seal(do.call(riga_come_registro, riga))
  del_canale <- function(details) {
    list(
      timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 3", record = "3", details = details
    )
  }
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(utils::modifyList(riga, list(
        identity = "absent", outcome = "applied", applied_as = "absent",
        applied_seal = sigillo, seal_state = "intact", owned_by = anna
      )))),
      storia = list(
        del_canale(paste0(
          "applied_seal = '", sigillo, "', seal_state = 'intact'"
        )),
        del_canale("owned_by = 'anna.bianchi@ubep.unipd.it'"),
        del_canale("outcome = 'applied', applied_as = 'absent'"),
        del_canale("identity = 'absent'"),
        cambio(
          anna, "request_status = 'revoked'", record = "3",
          timestamp = "2026-10-19 10:00"
        )
      ),
      creazioni = creazioni_finte(creata_da_anna(
        "3",
        details = paste0(
          "record_id = '3', server = 'edc10', project_id = '9003', ",
          "first_name = 'Nadia', last_name = 'Nuova', ",
          "contact_email = 'nadia@example.org', role_name = 'data entry', ",
          "request_status = 'active'"
        )
      ))
    ),
    istanza_doppia(list()),
    directory = directory_doppia(graph_user(
      id = "00000000-0000-0000-0000-000000000004",
      userPrincipalName = "nadia.nuova@ubep.unipd.it", givenName = "Nadia",
      surname = "Nuova", officeLocation = "nadia@example.org"
    )),
    dry_run = FALSE,
    mailer = posta[["mailer"]],
    copy_to = "it@example.org"
  )

  # test
  # The row was never carried out for anybody, so no account was: an empty
  # username carried out is not another person.
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_length(posta[["mandate"]](), 0L)
  expect_length(scritture(), 0L)
})



# Row 5, Mario's on edc10, project 9003: carried out, then revoked while his
# account was there, and the account deleted since. Row 12 is filed for him
# on the same pair when he comes back.
sigillo_revocata <- function() {
  request_seal(riga_come_registro(
    record_id = "5", username = mario, request_status = "revoked"
  ))
}
revocata_poi <- function() {
  c(
    list(list(
      timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 5", record = "5",
      details = paste0(
        "applied_seal = '", sigillo_revocata(), "', seal_state = 'intact'"
      )
    )),
    list(cambio(
      anna, "request_status = 'revoked'", record = "5",
      timestamp = "2026-10-19 10:00"
    )),
    carried_out(sigillo_eseguito("5"), id = "5")
  )
}


test_that("una persona che torna nasce con la riga nuova sulla coppia revocata", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      record_json(
        eseguita_row(
          "5", applied_seal = sigillo_revocata(), request_status = "revoked",
          applied_as = "absent"
        ),
        list(record_id = "12")
      ),
      storia = revocata_poi(),
      creazioni = creazioni_finte(creata_da_anna("12"), creata_da_anna("5"))
    ),
    istanza_doppia(list()),
    directory = directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # Row 5 closed as revoked on a person the tenant no longer holds, and it
  # governs nothing: row 12 is no duplicate of it, and Mario is created, as
  # before 0.24.0.
  expect_equal(esito_di(esito, "5")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "12")[["detail"]], "")
  expect_length(creazioni(), 1L)
})


test_that("riattivare una riga eseguita su un account cancellato non lo ricrea", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(
        "5", applied_seal = sigillo_revocata(), request_status = "active",
        applied_as = "absent"
      )),
      storia = c(
        list(cambio(anna, "request_status = 'active'", record = "5")),
        revocata_poi()
      ),
      creazioni = creazioni_finte(creata_da_anna("5"))
    ),
    istanza_doppia(list()),
    directory = directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  # A row carried out creates nobody: created again under the same name, the
  # account would find on REDCap every right it had. The way back is a new
  # request, the test above.
  expect_equal(
    esito_di(esito, "5")[["detail"]], "TRASPORTO_IDENTITA_CAMBIATA"
  )
  expect_length(creazioni(), 0L)
})


# ---- The natural expiration of a row carried out (0.25.0) ----

ieri <- as.character(redcap_today() - 1L)

# Mario's row, carried out with a last day that has passed since: REDCap
# holds the day after it, today, and no longer lets him in. Nobody touched
# the row; the instance holds what the execution wrote.
scaduta_row <- function(...) {
  eseguita_row(
    expiration = ieri,
    applied_as = paste0(
      "role_name=data entry; dag_name=; expiration=", redcap_today()
    ),
    ...
  )
}
sigillo_scaduta <- function() {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, expiration = ieri
  ))
}
istanza_scaduta <- function(expiration = as.character(redcap_today())) {
  istanza_doppia(
    list(),
    list(
      username = mario, role_name = "data entry", expiration = expiration,
      user_rights = 0L
    )
  )
}
giro_scaduta <- function(cambi = list(),
                         storia = list(),
                         istanza = istanza_scaduta(),
                         eseguita = carried_out(sigillo_scaduta()),
                         at = giro_di_oggi,
                         ...) {
  riga <- utils::modifyList(
    scaduta_row(applied_seal = sigillo_scaduta()), cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, eseguita),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza,
    dry_run = FALSE,
    at = at,
    ...
  )
}


test_that("una riga eseguita e intatta resta applied dopo il suo ultimo giorno", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_scaduta(mailer = posta[["mailer"]], copy_to = "it@example.org")

  # test
  # The last day passing is the expiration doing its job: REDCap applies it
  # on the access, and the round finds the instance as the row asks. Sent
  # back as an error, the row told the referent to write a date that has not
  # passed, or none, and either reopened the access.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_equal(
    as.character(esito[["esiti"]][["applied_as"]]),
    paste0("role_name=data entry; dag_name=; expiration=", redcap_today())
  )
  expect_length(scritture(), 0L)
  expect_length(posta[["mandate"]](), 0L)
  expect_null(sigilli_scritti())
})


test_that("una riga scaduta e cambiata dopo il sigillo va in errore sulla data", { # nolint: line_length_linter.
  # eval
  ruolo <- giro_scaduta(
    list(role_name = "read only"), list(cambio(anna, "role_name = 'read only'"))
  )
  scritte_ruolo <- scritture()
  data <- giro_scaduta(
    list(expiration = "2020-01-01"),
    list(cambio(anna, "expiration = '2020-01-01'"))
  )

  # test
  # A change after the seal is a request the round would carry out anew, and
  # a last day in the past is refused on it as on a new one.
  expect_equal(esito_di(ruolo, "1")[["outcome"]], "data_error")
  expect_equal(esito_di(ruolo, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_length(scritte_ruolo, 0L)
  expect_equal(esito_di(data, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_length(scritture(), 0L)
})


test_that("una riga mai eseguita con l'ultimo giorno passato va in errore", {
  # eval
  mai <- giro(
    registro_con_log(
      record_json(list(record_id = "1", expiration = ieri)),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_scaduta(),
    dry_run = FALSE,
    at = giro_di_oggi
  )
  # The same row with the seal of the execution imported by somebody else:
  # only the channel's seal says the row was carried out. The channel wrote
  # the username, so its account is one the log knows.
  importato <- giro_scaduta(
    eseguita = c(
      list(list(
        timestamp = "2026-08-12 05:00", username = bruno,
        action = "Update record (API) 1", record = "1",
        details = paste0("applied_seal = '", sigillo_scaduta(), "'")
      )),
      carried_out(sigillo_scaduta())[2]
    )
  )

  # test
  expect_equal(esito_di(mai, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_false(esito_di(importato, "1")[["outcome"]] == "applied")
  expect_length(scritture(), 0L)
})


test_that("una riga eseguita e intatta riporta la sua scadenza su un'istanza cambiata a mano", { # nolint: line_length_linter.
  # eval
  # Somebody extended Mario's access on the project by hand.
  esito <- giro_scaduta(
    istanza = istanza_scaduta(as.character(redcap_today() + 30L))
  )

  # test
  # An access of the channel changed by hand goes back to what the row says,
  # and the row says the access ended: the round writes the day REDCap
  # stores, today, and the access closes.
  expect_length(scritture(), 1L)
  richiesta <- scritture()[[1]][["body"]][["data"]][["requests"]][[1]]
  expect_equal(richiesta[["expiration"]], as.character(redcap_today()))
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
})


# The instance no longer holds Mario: somebody removed him from the project
# after his last day.
istanza_senza_mario <- function() istanza_doppia(list())

# Who the messages of a round went to.
a_chi_e_arrivata <- function(posta) {
  unlist(lapply(posta[["mandate"]](), function(m) m[["to"]]))
}


test_that("una riga eseguita e scaduta con la persona tolta a mano si chiude applied e absent", { # nolint: line_length_linter.
  # eval
  # Somebody removed Mario from the project after his last day.
  posta <- posta_raccolta()
  esito <- giro_scaduta(
    istanza = istanza_senza_mario(), mailer = posta[["mailer"]],
    copy_to = "it@example.org"
  )

  # test
  # Decided on 2026-11-10: the person is not on the project and the row says
  # the access ended, so the two agree and the row closes as a revocation
  # already done does. Nothing is written (written again it would be an access
  # created already ended), Mario is told nothing, and the row is no error:
  # it used to be `DATO_SCADENZA_NON_VALIDA`, which asked the referent for a
  # date not yet passed, or none, and either reopened the access.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_false(mario %in% a_chi_e_arrivata(posta))
  # The seal is the row's own and has not moved: nothing to write.
  expect_null(sigilli_scritti())
  # One message, to the owner, which says what happened and not that an
  # access has been granted.
  expect_equal(a_chi_e_arrivata(posta), anna)
  corpo <- posta[["mandate"]]()[[1]][["body"]]
  expect_match(
    corpo,
    paste0(
      "l'ultimo giorno di accesso \u00e8 passato e la persona non \u00e8 ",
      "pi\u00f9 sul progetto"
    ),
    fixed = TRUE
  )
  expect_no_match(corpo, "concesso", fixed = TRUE)
  expect_no_match(corpo, "granted", fixed = TRUE)
})


test_that("la riga scaduta chiusa sulla persona tolta resta cosi' ai giri dopo", { # nolint: line_length_linter.
  # eval
  # The register as the round above left it: applied, read back as absent.
  posta <- posta_raccolta()
  primo <- giro_scaduta(
    list(applied_as = "absent"),
    istanza = istanza_senza_mario(), mailer = posta[["mailer"]]
  )
  scritte_primo <- scritture()
  secondo <- giro_scaduta(
    list(applied_as = "absent"),
    istanza = istanza_senza_mario(), mailer = posta[["mailer"]]
  )

  # test
  # The same row, the same instance, twice: applied and absent each time,
  # and nothing written, sent or sealed.
  for (esito in list(primo, secondo)) {
    expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
    expect_equal(esito_di(esito, "1")[["detail"]], "")
    expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  }
  expect_length(scritte_primo, 0L)
  expect_length(scritture(), 0L)
  expect_length(posta[["mandate"]](), 0L)
  expect_null(sigilli_scritti())
})


test_that("la riga scaduta che era in errore sulla data si chiude alla prima occasione", { # nolint: line_length_linter.
  # eval
  # The row the 0.25.0 round before this one refused.
  posta <- posta_raccolta()
  esito <- giro_scaduta(
    list(
      outcome = "data_error", outcome_detail = "DATO_SCADENZA_NON_VALIDA",
      applied_as = ""
    ),
    istanza = istanza_senza_mario(), mailer = posta[["mailer"]]
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(scritture(), 0L)
  expect_equal(a_chi_e_arrivata(posta), anna)
})


test_that("la riga scaduta chiusa sulla persona tolta torna a lavorare se la persona e' rimessa", { # nolint: line_length_linter.
  # eval
  # Somebody put Mario back by hand, with the day the row says...
  stessa <- giro_scaduta(list(applied_as = "absent"))
  scritte_stessa <- scritture()
  # ...and with another one.
  altra <- giro_scaduta(
    list(applied_as = "absent"),
    istanza = istanza_scaduta(as.character(redcap_today() + 30L))
  )

  # test
  # The same day: the pair is `noop`, read back as it stands and nothing is
  # written. Another day: the round brings the access back to what the row
  # says, as it does on any instance changed by hand, and the access ends.
  expect_equal(esito_di(stessa, "1")[["outcome"]], "applied")
  expect_equal(
    as.character(stessa[["esiti"]][["applied_as"]]),
    paste0("role_name=data entry; dag_name=; expiration=", redcap_today())
  )
  expect_length(scritte_stessa, 0L)
  expect_equal(esito_di(altra, "1")[["outcome"]], "applied")
  expect_length(scritture(), 1L)
  richiesta <- scritture()[[1]][["body"]][["data"]][["requests"]][[1]]
  expect_equal(richiesta[["expiration"]], as.character(redcap_today()))
})


# What the owner reads when the person is back on the project and the last day
# of the row has passed: not that the access was granted.
dice_ultimo_giorno_passato <- function(posta) {
  testthat::expect_equal(a_chi_e_arrivata(posta), anna)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  testthat::expect_match(
    corpo,
    paste0(
      "la persona \u00e8 sul progetto, ma l'ultimo giorno di accesso \u00e8 ",
      "passato e REDCap non la fa entrare"
    ),
    fixed = TRUE
  )
  testthat::expect_match(
    corpo, "the last day of access has passed and REDCap doesn't let them in",
    fixed = TRUE
  )
  testthat::expect_no_match(corpo, "accesso concesso", fixed = TRUE)
  testthat::expect_no_match(corpo, "access granted", fixed = TRUE)
}


test_that("la riga scaduta chiusa sulla persona tolta e rimessa con la stessa scadenza avvisa che l'ultimo giorno e' passato", { # nolint: line_length_linter.
  # eval
  # Somebody put Mario back by hand with the day the row says: the pair is
  # `noop`, the read-back changes from `absent` to the access, and the
  # round tells the owner.
  posta <- posta_raccolta()
  giro_scaduta(
    list(applied_as = "absent"), mailer = posta[["mailer"]],
    at = paste(redcap_today(), "03:00")
  )

  # test
  expect_length(scritture(), 0L)
  dice_ultimo_giorno_passato(posta)
})


test_that("un giro simulato sulla persona tolta non scrive e non sigilla", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      record_json(scaduta_row(applied_seal = sigillo_scaduta())),
      storia = carried_out(sigillo_scaduta()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_senza_mario(),
    dry_run = TRUE,
    at = giro_di_oggi
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "simulated")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(scritture(), 0L)
  expect_null(sigilli_scritti())
})


test_that("una riga scaduta cambiata dopo il sigillo resta in errore sulla data anche se la persona non c'e'", { # nolint: line_length_linter.
  # eval
  # Changed after the seal, the row would write a last day anew, and the pair
  # is not there to be left alone: refused as before.
  ruolo <- giro_scaduta(
    list(role_name = "read only"),
    list(cambio(anna, "role_name = 'read only'")),
    istanza = istanza_senza_mario()
  )
  data <- giro_scaduta(
    list(expiration = "2020-01-01"),
    list(cambio(anna, "expiration = '2020-01-01'")),
    istanza = istanza_senza_mario()
  )
  # Never carried out.
  mai <- giro(
    registro_con_log(
      record_json(list(record_id = "1", expiration = ieri)),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_senza_mario(),
    dry_run = FALSE,
    at = giro_di_oggi
  )
  # The seal of the execution imported by somebody else.
  importato <- giro_scaduta(
    istanza = istanza_senza_mario(),
    eseguita = c(
      list(list(
        timestamp = "2026-08-12 05:00", username = bruno,
        action = "Update record (API) 1", record = "1",
        details = paste0("applied_seal = '", sigillo_scaduta(), "'")
      )),
      carried_out(sigillo_scaduta())[2]
    )
  )

  # test
  expect_equal(esito_di(ruolo, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_equal(esito_di(data, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_equal(esito_di(mai, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_false(esito_di(importato, "1")[["outcome"]] == "applied")
  expect_length(scritture(), 0L)
})


test_that("la riga scaduta con la persona ancora sul progetto sotto altre maiuscole resta applied senza scrivere", { # nolint: line_length_linter.
  # eval
  # The username changed on Entra in its capitals alone: the row is intact,
  # and Mario is still on the project, which REDCap matches without regard to
  # case. The round reads the pair under the name the instance holds.
  maiuscolo <- "Mario.Rossi@ubep.unipd.it"
  posta <- posta_raccolta()
  esito <- giro_scaduta(
    istanza = istanza_scaduta(),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo)),
    mailer = posta[["mailer"]]
  )

  # test
  # The instance holds what the row asks, as with the same capitals: the row
  # stays as it is, with nothing written and nobody told. Refused on its last
  # day, as it was before the grant took the name the instance holds, the row
  # sent the referent to write a date that has not passed, or none, and either
  # reopens the access.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  # Not closed as a person removed: the read-back is the access as it stands.
  expect_equal(
    as.character(esito[["esiti"]][["applied_as"]]),
    paste0("role_name=data entry; dag_name=; expiration=", redcap_today())
  )
  expect_length(scritture(), 0L)
  expect_length(posta[["mandate"]](), 0L)
})


test_that("una data che non e' una data e' rifiutata anche su una riga eseguita senza la persona", { # nolint: line_length_linter.
  # eval
  esito <- giro_scaduta(
    list(expiration = "domani"), list(), istanza = istanza_senza_mario(),
    eseguita = carried_out(
      request_seal(riga_come_registro(
        record_id = "1", username = mario, expiration = "domani"
      ))
    )
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "data_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
  expect_length(scritture(), 0L)
})


# ---- One reading of the clock per round (0.29.0) ----

# A round that starts at 23:59 in Rome on 30 June. Past midnight by the time
# it acts, its clock says 1 July (`oggi` of `giro()`), the day REDCap judges
# on by then.
partito_alle_2359 <- "2026-06-30 21:59"
dopo_mezzanotte <- as.Date("2026-07-01")


test_that("un giro che passa la mezzanotte di Roma prima di agire si ferma, anche su un permesso del referente chiuso alla mezzanotte", { # nolint: line_length_linter.
  # eval
  # Anna's permission to manage users expires on 1 July, so it holds through
  # 30 June; the row asks access through 30 June. A real round.
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list(expiration = "2026-07-01")),
    dry_run = FALSE,
    at = partito_alle_2359,
    oggi = dopo_mezzanotte
  )

  # test
  # On the day of `at` both dates are valid, and REDCap has closed both by
  # the time the round acts: judged on the day of `at`, the row passed on
  # the authority of a permission that no longer holds. Judged on the clock
  # read at each gate, it was refused on its last day in a round dated the
  # day before. The round does neither: it acts on no row, and the next
  # round judges them all on its own day.
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
  expect_true("TRASPORTO_GIORNO_CAMBIATO" %in% esito[["errori"]])
  expect_length(scritture(), 0L)
})


test_that("il permesso del referente che scade il giorno del giro non concede, senza mezzanotte", { # nolint: line_length_linter.
  # eval
  # Anna's permission to manage users expires on 30 June, the day of the
  # round, and REDCap has closed it; the clock does not move. The round
  # above stops on the day before it reaches the gate, so it does not say
  # which day the gate judges on: this one does. The day before, the same
  # permission still holds, and the round goes ahead.
  il_giorno_prima <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list(expiration = "2026-06-30")),
    at = "2026-06-29 03:00"
  )
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list(expiration = "2026-06-30")),
    dry_run = FALSE,
    at = "2026-06-30 03:00"
  )

  # test
  # Judged on the day before the round, the permission held and the row was
  # written to the instance.
  expect_equal(esito_di(il_giorno_prima, "1")[["outcome"]], "simulated")
  expect_equal(esito_di(esito, "1")[["outcome"]], "data_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO")
  expect_length(scritture(), 0L)
})


test_that("un giro che passa la mezzanotte di Roma non crea la persona di una richiesta il cui ultimo giorno e' passato", { # nolint: line_length_linter.
  # eval
  # Mario does not exist yet; his row asks access through 30 June. A real
  # round, with the post on.
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa,
    at = partito_alle_2359,
    oggi = dopo_mezzanotte
  )

  # test
  # Judged on the day of `at`, the account was born and its key and welcome
  # left, for a request REDCap could no longer serve.
  expect_length(creazioni(), 0L)
  expect_equal(nrow(esito[["credenziali"]]), 0L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
})


test_that("la mail di una riga ferma sul giorno cambiato dice che l'istanza ha risposto e il giro si e' fermato", { # nolint: line_length_linter.
  # eval
  # Two rounds that pass Rome's midnight: one stops before writing to the
  # instance, which answered; the other before creating the person, after
  # the instance had answered on 30 June.
  corpi <- character()
  tiene <- function(to, cc, subject, body, attachments = NULL) {
    corpi <<- c(corpi, body) # nolint: assignment_linter.
    list(ok = TRUE, errors = character())
  }
  all_istanza <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list(expiration = "2026-07-01")),
    dry_run = FALSE,
    mailer = tiene,
    at = partito_alle_2359,
    oggi = dopo_mezzanotte
  )
  dell_istanza <- corpi
  corpi <- character()
  alla_creazione <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = tiene,
    at = partito_alle_2359,
    oggi = as.Date(c("2026-06-30", "2026-07-01"))
  )
  della_creazione <- corpi

  # test
  expect_true(all(all_istanza[["istanze"]][["raggiunta"]]))
  expect_equal(
    esito_di(all_istanza, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO"
  )
  expect_equal(
    esito_di(alla_creazione, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO"
  )
  for (corpo in list(dell_istanza, della_creazione)) {
    # The mail of the round, with the entry of `TRASPORTO_GIORNO_CAMBIATO`:
    # the round stopped on the date, and not "technical problem", the entry
    # of an instance that did not answer.
    esito <- grep("\n- Richiesta 1:", corpo, value = TRUE, fixed = TRUE)
    expect_length(esito, 1L)
    expect_false(grepl("problema tecnico", esito, fixed = TRUE))
    expect_false(grepl("technical problem", esito, fixed = TRUE))
    expect_match(esito, "la data di Roma \u00e8 cambiata", fixed = TRUE)
    expect_match(esito, "the date in Rome changed", fixed = TRUE)
  }
})


test_that("un giro il cui giorno cambia fra l'istanza e la creazione non crea", { # nolint: line_length_linter.
  # eval
  # The instance is asked on 30 June, and its gate and its rehearsal let
  # Mario through; the clock says 1 July when the round comes to create him.
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list()),
    directory_vuota(),
    dry_run = FALSE,
    mailer = posta_accesa,
    at = partito_alle_2359,
    oggi = as.Date(c("2026-06-30", "2026-07-01"))
  )
  provate <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # The instance answered and was not stopped: the stop is the creation's.
  expect_true(all(is.na(esito[["istanze"]][["errori"]])))
  expect_length(provate, 1L)
  expect_length(creazioni(), 0L)
  expect_equal(nrow(esito[["credenziali"]]), 0L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
  expect_true("TRASPORTO_GIORNO_CAMBIATO" %in% esito[["errori"]])
})


test_that("un giro datato un altro giorno non agisce", {
  # eval
  # A round started with an `at` that is not now, one copied from a record:
  # 14 August, while the clock says today. The row, never carried out, has
  # its last day yesterday, still ahead on 14 August.
  esito <- giro(
    registro_doppio(record_json(list(
      expiration = as.character(redcap_today() - 1L)
    ))),
    istanza_doppia(list()),
    at = "2026-08-14 03:00",
    oggi = redcap_today()
  )

  # test
  # Judged on the day of `at`, the row passed with a last day REDCap has
  # closed.
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
})


test_that("un giro datato il giorno dopo non agisce", {
  # eval
  # The other way round: `at` says 15 August, the clock 14 August. Judged on
  # the day after, every gate is stricter and nothing more is granted, but
  # the outcomes and the messages carry a day that is not REDCap's.
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_doppia(list()),
    at = "2026-08-15 03:00",
    oggi = as.Date("2026-08-14")
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
})


test_that("un giro che passa la mezzanotte di Roma non riporta sul progetto la persona di una riga scaduta", { # nolint: line_length_linter.
  # eval
  # Mario's row, carried out with last day 30 June; somebody removed him
  # from the project by hand.
  sigillo <- request_seal(riga_come_registro(
    record_id = "1", username = mario, expiration = "2026-06-30"
  ))
  riga <- eseguita_row(
    expiration = "2026-06-30", applied_seal = sigillo,
    applied_as = "role_name=data entry; dag_name=; expiration=2026-07-01"
  )
  esito <- giro(
    registro_con_log(
      record_json(riga),
      storia = carried_out(sigillo),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_senza_mario(),
    dry_run = TRUE,
    at = partito_alle_2359,
    oggi = dopo_mezzanotte
  )
  simulate <- Filter(function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, inviate)

  # test
  # On 30 June the row is not lapsed, and judged on that day the round
  # brought Mario back to the project and told the owner the access was
  # granted, while REDCap already turns him away. Nothing is sent to the
  # instance, and the row is not closed either: the next round finds it
  # lapsed on its own day.
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "TRASPORTO_GIORNO_CAMBIATO")
  expect_length(simulate, 0L)
})


test_that("un giro che non passa la mezzanotte agisce sul suo giorno", {
  # eval
  # The same rows as above, in a round whose clock says 30 June throughout.
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list(expiration = "2026-07-01")),
    at = partito_alle_2359,
    oggi = as.Date("2026-06-30")
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "simulated")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_false("TRASPORTO_GIORNO_CAMBIATO" %in% esito[["errori"]])
})


test_that("il giorno del giro e' quello di Roma dell'istante at, letto in UTC", { # nolint: line_length_linter.
  # eval
  # 22:30 UTC on 30 June is 00:30 on 1 July in Rome, where REDCap has closed
  # a last day of 30 June. The other rounds of these tests run at 03:00 or
  # 21:59 UTC, hours at which the day in UTC and in Rome are the same, so
  # none of them sees `at` read in another zone, or as a date alone.
  esito <- giro(
    registro_doppio(record_json(list(expiration = "2026-06-30"))),
    istanza_doppia(list()),
    at = "2026-06-30 22:30"
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "data_error")
  expect_equal(esito_di(esito, "1")[["detail"]], "DATO_SCADENZA_NON_VALIDA")
})


test_that("un at che non si legge come istante ferma il giro e dice perche'", { # nolint: line_length_linter.
  # A date alone, which the round took before `at` gave it its day, a date
  # in another order, nothing. Without the stop the round went on and fell,
  # later and only with a row to judge, on a message that does not name `at`.
  for (at in c("2026-06-30", "30/06/2026 21:59", "")) {
    expect_error(
      giro(
        registro_doppio(record_json(list(expiration = "2027-01-31"))),
        istanza_doppia(list()),
        at = at
      ),
      "`at` is not an instant", fixed = TRUE, info = at
    )
  }
})


test_that("il giro passa il suo giorno a ogni cancello che giudica una data", { # nolint: line_length_linter.
  # The tests above reach the last day, the lapsed rows and the referent's
  # permission. The rows whose person is to be created and the revocations
  # made by somebody other than the owner reach the same gates on calls of
  # their own, and a call there without `today` reads the clock again. So
  # the body of the round is read: every call to a gate that judges a date
  # names `today`, the day is taken once from `at`, and the clock is read
  # otherwise only without an instant, to see whether the day has turned.
  chiamate <- list()
  cerca <- function(e) {
    if (is.name(e[[1L]])) {
      chiamate[[length(chiamate) + 1L]] <<- e # nolint: assignment_linter.
    }
    # By position: an empty argument, as in `x[, 1]`, cannot be held in a
    # variable.
    parti <- as.list(e)
    for (i in seq_along(parti)[-1L]) {
      if (is.call(parti[[i]])) cerca(parti[[i]])
    }
  }
  cerca(body(provisioning_reconcile))
  nomi <- vapply(chiamate, function(e) as.character(e[[1L]]), character(1))
  cancelli <- c(
    "register_to_desired", "intake_request", "validate_request",
    "scope_errors", "scope_withdrawal"
  )
  giudicano <- chiamate[nomi %in% cancelli]

  # test
  expect_gte(length(giudicano), 4L)
  for (e in giudicano) {
    expect_true("today" %in% names(e), info = deparse1(e))
  }
  orologio <- chiamate[nomi == "redcap_today"]
  istanti <- Filter(function(e) length(e) > 1L, orologio)
  expect_length(istanti, 1L)
  expect_identical(
    lapply(istanti, function(e) e[[2L]][[2L]]), list(as.name("at"))
  )
  expect_gte(length(orologio), 2L)
  expect_false(any(c("Sys.Date", "Sys.time") %in% nomi))
})


# ---- A revocation on a pair already gone, past the gate (0.25.0) ----

# Mario's row, carried out while active under `sigillo_eseguito()` and then
# revoked by Anna. On the instance Anna has lost User Rights; Mario is no
# longer on the project unless the test puts him there.
senza_anna <- function(...) {
  istanza_doppia(list(user_rights = 0L), ...)
}
giro_revoca <- function(cambi = list(),
                        storia = list(
                          cambio(anna, "request_status = 'revoked'")
                        ),
                        istanza = senza_anna(),
                        eseguita = carried_out(sigillo_eseguito()),
                        dry_run = FALSE,
                        directory = directory_doppia(),
                        ...) {
  riga <- utils::modifyList(
    eseguita_row(
      request_status = "revoked", applied_seal = sigillo_eseguito()
    ),
    cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, eseguita),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza,
    directory = directory,
    dry_run = dry_run,
    ...
  )
}
sigillo_revocata_1 <- function() {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, request_status = "revoked"
  ))
}


test_that("la revoca di una coppia che non c'e' piu' si chiude anche senza diritti", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca()

  # test
  # Decided on 2026-11-10: there is nothing to take away, so no right is
  # needed to settle it. The row is one the channel carried out and the
  # revocation is the only change since, so the pair the instance was asked
  # about is the one carried out. Before, it stayed `DATO_AMBITO_NON_
  # AUTORIZZATO` for good: nobody could close it.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(revoche(), 0L)
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), sigillo_revocata_1()
  )
  # Settled, not carried out on anybody's authority: the row stays Anna's.
  expect_null(proprietari_scritti())
})


test_that("la revoca chiusa senza diritti resta chiusa al giro dopo", {
  # eval
  # The round above left the row sealed as revoked, settled `absent`.
  posta <- posta_raccolta()
  esito <- giro_revoca(
    cambi = list(applied_seal = sigillo_revocata_1(), applied_as = "absent"),
    storia = list(
      list(
        timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0(
          "applied_seal = '", sigillo_revocata_1(), "', seal_state = 'intact'"
        )
      ),
      cambio(
        anna, "request_status = 'revoked'", timestamp = "2026-10-19 10:00"
      )
    ),
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # The seal has not moved since the revocation was settled. Read only as
  # "the seal with the revocation undone", the row would fall back to the
  # refusal one round after it closed, with a message each way.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_length(posta[["mandate"]](), 0L)
  expect_length(revoche(), 0L)
})


test_that("la revoca di una coppia ancora presente resta ferma sul cancello", {
  # eval
  esito <- giro_revoca(
    istanza = do.call(istanza_doppia, con_mario(list(user_rights = 0L)))
  )

  # test
  # Mario is still on the project: taking him away is a removal, and only
  # somebody who manages the project may ask for it. IT removes him by hand,
  # and the round after closes the row by itself.
  expect_equal(esito_di(esito, "1")[["outcome"]], "data_error")
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


test_that("la revoca di una riga mai sigillata resta ferma sul cancello", {
  # eval
  esito <- giro_revoca(
    cambi = list(applied_seal = "", outcome = "", applied_as = ""),
    eseguita = carried_out(sigillo_eseguito())[2]
  )

  # test
  # A row the channel never carried out: settled without the gate, it would
  # tell somebody without rights whether the person is on the project.
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


test_that("la revoca insieme a un cambio di ruolo resta ferma sul cancello", {
  # eval
  esito <- giro_revoca(
    cambi = list(role_name = "read only"),
    storia = list(cambio(
      anna, "request_status = 'revoked', role_name = 'read only'"
    ))
  )

  # test
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


test_that("la revoca senza diritti con i permessi illeggibili resta in coda", {
  # eval
  esito <- giro_revoca(istanza = istanza_doppia(list(user_rights = NULL)))

  # test
  # Nobody knows who has rights: ours to look at, as on any row.
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(
    esito_di(esito, "1")[["detail"]], "TRASPORTO_PERMESSO_NON_LEGGIBILE"
  )
})


test_that("la revoca senza diritti su una coppia assente in un giro simulato", {
  # eval
  esito <- giro_revoca(dry_run = TRUE)

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "simulated")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(revoche(), 0L)
  expect_null(sigilli_scritti())
})


test_that("la revoca di un altro referente senza diritti aspetta il proprietario anche su una coppia assente", { # nolint: line_length_linter.
  # eval
  istanza <- senza_anna(list(username = bruno, user_rights = 0L))
  trattenuta <- giro_revoca(
    storia = list(cambio(bruno, "request_status = 'revoked'")),
    istanza = istanza
  )
  scritte_trattenuta <- scritture()
  approvata <- giro_revoca(
    cambi = list(approved_seal = sigillo_revocata_1()),
    storia = list(
      approvazione(anna, sigillo_revocata_1()),
      cambio(bruno, "request_status = 'revoked'")
    ),
    istanza = istanza
  )

  # test
  # Bruno's revocation of Anna's row waits for Anna, whatever the instance
  # holds: the rule on a change by somebody else is not the gate's to lift.
  # Approved, it reaches the gate on Bruno's rights, and the pair being gone
  # settles it. Settled and not carried out, it does not pass the row to
  # Bruno, whom the gate refused.
  expect_equal(esito_di(trattenuta, "1")[["outcome"]], "held")
  expect_length(scritte_trattenuta, 0L)
  expect_equal(esito_di(approvata, "1")[["outcome"]], "applied")
  expect_equal(as.character(approvata[["esiti"]][["applied_as"]]), "absent")
  expect_length(revoche(), 0L)
  expect_false(isTRUE(bruno %in% proprietari_scritti()[["owned_by"]]))
})


test_that("la revoca senza diritti non si chiude su uno username che il registro non ha eseguito", { # nolint: line_length_linter.
  # eval
  # Mario's account was renamed on Entra, and the log does not say which
  # name was carried out: the round would ask the instance about the new
  # name, which is not there, while the old one still is.
  rinominato <- graph_user(userPrincipalName = "mario.rossi2@ubep.unipd.it")
  esito <- giro_revoca(
    istanza = do.call(istanza_doppia, con_mario(list(user_rights = 0L))),
    eseguita = carried_out(sigillo_eseguito())[1],
    directory = directory_doppia(rinominato)
  )

  # test
  expect_false(esito_di(esito, "1")[["outcome"]] == "applied")
  expect_length(revoche(), 0L)
})


test_that("una revoca chiusa senza cancello non passa la riga a chi il cancello ha rifiutato", { # nolint: line_length_linter.
  # eval
  # Bruno moved the role and put it back, then revoked; Anna approved. The
  # seal with the revocation undone is the one carried out, and Bruno, who
  # does not manage the project, wrote more than a revocation.
  esito <- giro_revoca(
    cambi = list(approved_seal = sigillo_revocata_1()),
    storia = list(
      approvazione(anna, sigillo_revocata_1()),
      cambio(bruno, "request_status = 'revoked', role_name = 'data entry'"),
      cambio(bruno, "role_name = 'read only'")
    ),
    istanza = senza_anna(list(username = bruno, user_rights = 0L))
  )

  # test
  # The gate let nobody's change through, so the row does not pass: carried
  # out, the version would make Bruno its owner.
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_false(isTRUE(bruno %in% proprietari_scritti()[["owned_by"]]))
})


# ---- Corrections after the review of 0.25.0 ----


test_that("senza l'utenza del canale un sigillo nel campo non chiude la revoca senza cancello", { # nolint: line_length_linter.
  # eval
  # Nobody but the field says the row was carried out: no write of the
  # channel in the log, and no channel account to tell one from an import.
  esito <- giro_revoca(
    cambi = list(outcome = "data_error", applied_as = ""),
    eseguita = list(),
    channel_account = NULL
  )

  # test
  # Without the channel's account the round believes the field, which an
  # import writes as any other. A row closed past the gate on it would tell
  # whoever imported the seal whether the person is on the project.
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


test_that("con l'utenza del canale un sigillo importato da un altro non chiude la revoca", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca(
    cambi = list(outcome = "data_error", applied_as = ""),
    eseguita = list(
      list(
        timestamp = "2026-08-12 05:00", username = bruno,
        action = "Update record (API) 1", record = "1",
        details = paste0("applied_seal = '", sigillo_eseguito(), "'")
      ),
      carried_out(sigillo_eseguito())[[2]]
    )
  )

  # test
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


# Anna asked for Mario Rossi, whose composed name was taken; she answered the
# collision with the proposal and revoked the row before the round created
# the account. The round closed it `applied`/`absent` without asking any
# instance, and sealed it under the proposal. The account was born later, for
# another request.
ritirata <- function(...) {
  in_collisione(
    request_status = "revoked", outcome = "applied", outcome_detail = "",
    applied_as = "absent", seal_state = "intact", ...
  )
}
sigillo_ritirata <- function() {
  request_seal(do.call(riga_come_registro, ritirata()))
}


test_that("la revoca di una riga che il canale non ha mai eseguito attiva resta ferma sul cancello", { # nolint: line_length_linter.
  # eval
  esito <- giro_collisione(
    righe = list(ritirata(applied_seal = sigillo_ritirata())),
    storia = list(
      list(
        timestamp = "2026-08-14 03:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0(
          "applied_seal = '", sigillo_ritirata(), "', seal_state = 'intact'"
        )
      ),
      cambio(
        anna, "request_status = 'revoked'", timestamp = "2026-08-14 02:30",
        record = "1"
      ),
      risposta_data(), proposta_scritta()
    ),
    istanza = senza_anna(),
    directory = occupata(nata()),
    dry_run = FALSE
  )

  # test
  # The seal has not moved, and the username is the one resolved; but the
  # channel only ever sealed the row revoked, and it never granted anything.
  # Whoever reads the outcome did not know already whether the person was on
  # the project, which is what lets a revocation close past the gate.
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


# Mario's username corrected on Entra in its capitals alone, after the row was
# carried out for `mario.rossi@`. REDCap compares usernames without regard to
# case (`*_ci` collation): asked about `Mario.Rossi@`, the module's state read
# answers with the row it holds, `mario.rossi@`. The double answers with the
# rows it has whatever pair it is asked about, which is what the real query
# does on a difference of capitals alone.
maiuscolo <- "Mario.Rossi@ubep.unipd.it"
sigillo_maiuscolo <- function() {
  request_seal(riga_come_registro(
    record_id = "1", username = maiuscolo, request_status = "revoked"
  ))
}


test_that("una revoca senza diritti non si chiude su un nome che l'istanza tiene con altre maiuscole", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca(
    istanza = do.call(istanza_doppia, con_mario(list(user_rights = 0L))),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  # Mario is still on the project, under the name REDCap stored: the
  # revocation is a removal, and stays at the gate.
  expect_equal(esito_di(esito, "1")[["outcome"]], "data_error")
  expect_equal(
    esito_di(esito, "1")[["detail"]], "DATO_AMBITO_NON_AUTORIZZATO"
  )
  expect_length(revoche(), 0L)
})


test_that("una revoca senza diritti risigillata con altre maiuscole non resta chiusa con la persona sul progetto", { # nolint: line_length_linter.
  # eval
  # The round after a closure under the new capitals: the register holds
  # `Mario.Rossi@` and the channel sealed the revoked row with it.
  esito <- giro_revoca(
    cambi = list(
      username = maiuscolo, applied_seal = sigillo_maiuscolo(),
      applied_as = "absent"
    ),
    storia = list(
      list(
        timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0(
          "applied_seal = '", sigillo_maiuscolo(), "', seal_state = 'intact'"
        )
      ),
      list(
        timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0("username = '", maiuscolo, "'")
      ),
      cambio(
        anna, "request_status = 'revoked'", timestamp = "2026-10-19 10:00"
      )
    ),
    istanza = do.call(istanza_doppia, con_mario(list(user_rights = 0L))),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  expect_false(esito_di(esito, "1")[["outcome"]] == "applied")
  expect_length(revoche(), 0L)
})


test_that("una revoca con i diritti su un nome che l'istanza tiene con altre maiuscole non si chiude senza toglierlo", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca(
    istanza = do.call(istanza_doppia, con_mario(list(user_rights = 1L))),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  # Mario is on the project under the name REDCap stored: the revoke is sent,
  # and a read-back that still shows him, in any capitals, is no removal.
  # Matched as written, the pair read as gone and the row closed `applied`
  # with Mario still there.
  expect_length(revoche(), 1L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "transport_error")
  expect_equal(
    esito_di(esito, "1")[["detail"]], "TRASPORTO_SCRITTURA_NON_CONFERMATA"
  )
})


test_that("una revoca su un nome con altre maiuscole si chiude quando la rilettura non lo mostra piu'", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca(
    istanza = istanza_che_revoca(),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  expect_length(revoche(), 1L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
})


# The usernames the round sent in its real revokes.
nomi_revocati <- function() {
  unlist(lapply(revoche(), function(req) {
    vapply(req[["body"]][["data"]][["requests"]], function(r) {
      as.character(r[["username"]])
    }, character(1))
  }))
}

# An instance that revokes as the module's `Planner::planRevoke()` does: the
# key is the username as written, so a revoke asked for `Mario.Rossi@` on a
# row stored as `mario.rossi@` is a `noop` and removes nothing. Its state
# read answers, as `StateReader::read()` under the `_ci` collation, with the
# stored row whatever name it is asked about.
istanza_esatta <- function() {
  tolto <- FALSE
  function(data) {
    if (identical(data[["operation"]], "revoke") &&
          isFALSE(data[["dry_run"]])) {
      chiesti <- vapply(data[["requests"]], function(r) {
        as.character(r[["username"]])
      }, character(1))
      if (mario %in% chiesti) {
        tolto <<- TRUE # nolint: assignment_linter.
      }
    }
    righe <- list(list(user_rights = 1L))
    if (!tolto) {
      righe <- c(righe, list(list(
        username = mario, role_name = "data entry", user_rights = 0L
      )))
    }
    do.call(istanza_doppia, righe)(data)
  }
}


test_that("una revoca su un nome con altre maiuscole parte col nome che l'istanza tiene, e toglie la persona", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca(
    istanza = istanza_esatta(),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  # Sent under the register's name, the module planned it `noop` and the row
  # stayed on `TRASPORTO_SCRITTURA_NON_CONFERMATA` for good, with a message
  # that said it would clear by itself.
  expect_equal(nomi_revocati(), mario)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
})


test_that("una revoca parte col nome scritto uguale, se l'istanza ne tiene due che differiscono nelle maiuscole", { # nolint: line_length_linter.
  # eval
  # A state REDCap's `_ci` keys should not allow, kept as a guard: the name
  # sent must not be another row's because it came first in the reply.
  # Since 2026-11-12 (item 12) the revocation of a row carried out goes to
  # the name carried out, the register's `mario`, not to the one the
  # resolution finds now: the other spelling comes first in the reply.
  esito <- giro_revoca(
    istanza = istanza_doppia(
      list(user_rights = 1L),
      list(username = maiuscolo, role_name = "data entry", user_rights = 0L),
      list(username = mario, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  expect_equal(nomi_revocati(), mario)
})


# ---- A grant under a name the instance holds in other capitals ----

# The usernames the round sent in its real applies.
nomi_concessi <- function() {
  unlist(lapply(
    Filter(function(req) {
      identical(req[["body"]][["data"]][["operation"]], "apply")
    }, scritture()),
    function(req) {
      vapply(req[["body"]][["data"]][["requests"]], function(r) {
        as.character(r[["username"]])
      }, character(1))
    }
  ))
}

# An instance that applies as the module's `Planner::planApply()` does: the
# key is the username as written. Asked for the name it holds, it updates the
# row; asked for the same name in other capitals, it creates one under that
# name, which its own state read, exact, then shows. Its state read answers
# with the stored row whatever name it is asked about, as the real query does
# under the `_ci` collation.
istanza_che_concede_esatta <- function(tenuto = mario,
                                       ruolo = "read only",
                                       scadenza = NULL) {
  righe <- list(
    list(user_rights = 1L),
    list(
      username = tenuto, role_name = ruolo, expiration = scadenza,
      user_rights = 0L
    )
  )
  function(data) {
    if (identical(data[["operation"]], "apply") && isFALSE(data[["dry_run"]])) {
      for (r in data[["requests"]]) {
        nome <- as.character(r[["username"]])
        trovata <- vapply(righe, function(x) {
          identical(x[["username"]], nome)
        }, NA)
        if (any(trovata)) {
          riga <- which(trovata)[[1L]]
          # nolint start: assignment_linter.
          righe[[riga]][["role_name"]] <<- r[["role_name"]]
          righe[[riga]][["expiration"]] <<- r[["expiration"]]
          # nolint end
        } else {
          righe[[length(righe) + 1L]] <<- list( # nolint: assignment_linter.
            username = nome, role_name = r[["role_name"]],
            expiration = r[["expiration"]], user_rights = 0L
          )
        }
      }
    }
    do.call(istanza_doppia, righe)(data)
  }
}

# nolint start: object_usage_linter. The helper lives in helper-finti.R.
accessi_mandati <- function(posta) {
  Filter(function(m) {
    e_di_accesso(m[["subject"]])
  }, posta[["mandate"]]())
}
# nolint end


test_that("una concessione su un nome che l'istanza tiene con altre maiuscole non parte come creazione", { # nolint: line_length_linter.
  # eval
  # The username changed on Entra in its capitals alone, after the row was
  # carried out: the instance holds `mario.rossi@` with what the row asks.
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(applied_seal = sigillo_eseguito())),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(),
      list(username = mario, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo)),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  # Written as `Mario.Rossi@` the module plans a creation on a key it does
  # not hold, and the row stayed on an error to the end.
  expect_length(nomi_concessi(), 0L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_length(accessi_mandati(posta), 0L)
})


test_that("una concessione su un nome con altre maiuscole e un ruolo diverso aggiorna la riga che l'istanza tiene", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(applied_seal = sigillo_eseguito())),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_concede_esatta(),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo)),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  # One write, under the name the instance holds, confirmed by the read-back;
  # the person had the access already, so nobody is told they have one.
  expect_equal(nomi_concessi(), mario)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(esito_di(esito, "1")[["detail"]], "")
  expect_length(accessi_mandati(posta), 0L)
})


test_that("una concessione su un nome assente in ogni grafia parte col nome del registro e manda l'accesso", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list())),
    istanza_che_concede_esatta(tenuto = "altra.persona@ubep.unipd.it"),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo)),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  expect_equal(nomi_concessi(), maiuscolo)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_length(accessi_mandati(posta), 1L)
})


test_that("una concessione su un nome scritto uguale all'istanza parte come prima", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(applied_seal = sigillo_eseguito())),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_concede_esatta(),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  expect_equal(nomi_concessi(), mario)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_length(accessi_mandati(posta), 0L)
})


test_that("una concessione con due righe d'istanza che differiscono nelle maiuscole tiene quella scritta come nel registro", { # nolint: line_length_linter.
  # eval
  # A state REDCap's `_ci` keys should not allow, kept as a guard: the name
  # sent must be the one written as in the register, not the first one found.
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(applied_seal = sigillo_eseguito())),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(user_rights = 1L),
      list(username = mario, role_name = "data entry", user_rights = 0L),
      list(username = maiuscolo, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo)),
    dry_run = FALSE
  )

  # test
  expect_length(nomi_concessi(), 0L)
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
})


test_that("una concessione su un nome che l'istanza tiene con uno spazio ai bordi ha comunque un esito", { # nolint: line_length_linter.
  # eval
  # The pair is found without the blanks at the edges (`round_actual()`), and
  # the diff and the lookup of its answer (`acted()`) have to read the name
  # the same way: left with the blank in the first, the row found no answer
  # and the round wrote no outcome on it.
  esito <- giro(
    registro_con_log(
      record_json(eseguita_row(applied_seal = sigillo_eseguito())),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(),
      list(
        username = paste0(mario, " "), role_name = "data entry",
        user_rights = 0L
      )
    ),
    dry_run = FALSE
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_length(scritture(), 0L)
})


test_that("la riga scaduta con la scadenza cambiata a mano sotto altre maiuscole riporta la sua data sul nome dell'istanza", { # nolint: line_length_linter.
  # eval
  # Somebody extended Mario's access by hand, and the instance holds him in
  # other capitals than the row.
  esito <- giro_scaduta(
    istanza = istanza_che_concede_esatta(
      ruolo = "data entry", scadenza = as.character(redcap_today() + 30L)
    ),
    directory = directory_doppia(graph_user(userPrincipalName = maiuscolo))
  )

  # test
  # As with the same capitals: the access of the channel goes back to what
  # the row says, written once under the name the instance holds.
  expect_equal(nomi_concessi(), mario)
  richiesta <- scritture()[[1L]][["body"]][["data"]][["requests"]][[1L]]
  expect_equal(richiesta[["expiration"]], as.character(redcap_today()))
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
})


test_that("la riga scaduta chiusa sulla persona tolta e rimessa con un'altra scadenza avvisa che l'ultimo giorno e' passato", { # nolint: line_length_linter.
  # eval
  # Somebody put Mario back by hand with another day: the round brings the
  # access back to what the row says, and the owner is told as in the case of
  # the same day.
  posta <- posta_raccolta()
  giro_scaduta(
    list(applied_as = "absent"),
    istanza = istanza_che_concede_esatta(
      ruolo = "data entry", scadenza = as.character(redcap_today() + 30L)
    ),
    mailer = posta[["mailer"]], at = paste(redcap_today(), "03:00")
  )

  # test
  expect_equal(nomi_concessi(), mario)
  dice_ultimo_giorno_passato(posta)
})


# A round on a row whose contact is the person's UBEP address, which decision
# 12 makes the UPN: the access message goes where the sweep says the account
# reads mail, and never to the UPN alone.
accesso_di_un_interno <- function(...) {
  posta <- posta_raccolta()
  esito <- giro(
    registro_doppio(record_json(list(
      contact_email = "mario.rossi@ubep.unipd.it"
    ))),
    istanza_che_scrive(),
    directory_doppia(graph_user(...)),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )
  mandate <- posta[["mandate"]]()
  # nolint start: object_usage_linter. The helper lives in helper-finti.R.
  di_accesso <- vapply(
    mandate, function(m) e_di_accesso(m[["subject"]]), NA
  )
  # nolint end
  list(esito = esito, accesso = mandate[di_accesso], tutte = mandate)
}


test_that("nel giro l'accesso di un recapito interno va alla casella e all'esterno dell'account", { # nolint: line_length_linter.
  # eval
  giro_fatto <- accesso_di_un_interno(
    mail = "mario.rossi@ubep.unipd.it",
    otherMails = I(c("mario.alias@ubep.unipd.it", "mario.privato@example.org"))
  )

  # test
  expect_length(scritture(), 1L)
  expect_length(giro_fatto[["accesso"]], 1L)
  expect_equal(
    giro_fatto[["accesso"]][[1L]][["to"]],
    c("mario.rossi@ubep.unipd.it", "mario.privato@example.org")
  )
  expect_identical(giro_fatto[["esito"]][["posta"]][["accessi_recapitati"]], 1L)
})


test_that("nel giro un account senza casella ne' esterno fa avvisare il referente", { # nolint: line_length_linter.
  # eval
  giro_fatto <- accesso_di_un_interno(officeLocation = "Stanza 3")

  # test
  # No access message: the access is an entry of the owner's mail of the
  # round, which asks the owner to tell the person.
  expect_length(scritture(), 1L)
  expect_length(giro_fatto[["accesso"]], 0L)
  al_referente <- Filter(
    function(m) identical(m[["to"]], "anna.bianchi@ubep.unipd.it"),
    giro_fatto[["tutte"]]
  )
  expect_length(al_referente, 1L)
  expect_match(
    al_referente[[1L]][["body"]], "  Avvisa tu la persona: ", fixed = TRUE
  )
  expect_identical(giro_fatto[["esito"]][["posta"]][["accessi_recapitati"]], 1L)
})


test_that("nel giro un officeLocation sporco arriva pulito accanto alla casella", { # nolint: line_length_linter.
  # eval
  giro_fatto <- accesso_di_un_interno(
    mail = "mario.rossi@ubep.unipd.it",
    officeLocation = "<Mario.Privato@example.org>;"
  )

  # test
  expect_length(giro_fatto[["accesso"]], 1L)
  expect_equal(
    giro_fatto[["accesso"]][[1L]][["to"]],
    c("mario.rossi@ubep.unipd.it", "mario.privato@example.org")
  )
})


test_that("nel giro un officeLocation che non e' un indirizzo lascia la sola casella", { # nolint: line_length_linter.
  # eval
  giro_fatto <- accesso_di_un_interno(
    mail = "mario.rossi@ubep.unipd.it",
    officeLocation = "mario.privato@example"
  )

  # test
  expect_length(giro_fatto[["accesso"]], 1L)
  expect_equal(
    giro_fatto[["accesso"]][[1L]][["to"]], "mario.rossi@ubep.unipd.it"
  )
})


test_that("nel giro un rifiuto dei due destinatari ritenta la casella", {
  # eval
  mandate <- list()
  esito <- giro(
    registro_doppio(record_json(list(
      contact_email = "mario.rossi@ubep.unipd.it"
    ))),
    istanza_che_scrive(),
    directory_doppia(graph_user(
      mail = "mario.rossi@ubep.unipd.it",
      otherMails = I("mario.privato@example.org")
    )),
    dry_run = FALSE,
    mailer = function(to, cc, subject, body, attachments = NULL) {
      mandate[[length(mandate) + 1L]] <<- list( # nolint: assignment_linter.
        to = to, subject = subject
      )
      if (length(to) > 1L) {
        list(ok = FALSE, errors = "TRASPORTO_POSTA_RIFIUTATA")
      } else {
        list(ok = TRUE, errors = character())
      }
    }
  )
  accesso <- Filter(
    function(m) e_di_accesso(m[["subject"]]), mandate
  )

  # test
  expect_length(accesso, 2L)
  expect_equal(accesso[[2L]][["to"]], "mario.rossi@ubep.unipd.it")
  expect_identical(esito[["posta"]][["accessi_recapitati"]], 1L)
  expect_identical(esito[["posta"]][["accessi_persi"]], 0L)
  expect_false("POSTA_ACCESSO_PERSA" %in% esito[["errori"]])
})


# ---- The pair carried out, from the version the seal verifies (0.26.0) ----

# The channel's seals door, as `carried_out()` writes it.
sigillo_scritto <- function(sigillo, timestamp = "2026-10-01 05:00") {
  list(
    timestamp = timestamp, username = "svc-canale-ubep",
    action = "Update record (API) 1", record = "1",
    details = paste0("applied_seal = '", sigillo, "', seal_state = 'intact'")
  )
}


test_that("un cambio di progetto eseguito senza approvazione resta il progetto eseguito anche dopo un altro cambio (A4)", { # nolint: line_length_linter.
  # eval
  # Bruno moved the row to project 9004 before 2026-10-14, with no approval,
  # and the round carried it out; today Anna, the owner, changes the role.
  riga <- eseguita_row(
    project_id = "9004", applied_seal = sigillo_9004(),
    role_name = "read only"
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        list(cambio(anna, "role_name = 'read only'")),
        list(sigillo_scritto(sigillo_9004())),
        list(cambio(
          bruno, "project_id = '9004'", timestamp = "2026-09-30 10:00"
        )),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(list(project_id = 9004L)),
    dry_run = FALSE
  )

  # test
  # The project carried out is 9004, the one the seal covers. Read as the
  # 0.25.0 read it, Bruno's write had no approval above it and was passed
  # over: the project carried out read 9003, and the owner's change of role
  # stopped on a change of pair nobody made.
  expect_false(identical(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  ))
})


# The owner moves the row to edc12 while the round that carries it out runs:
# her write stands below the seal, between the identity door and the seals
# door. The round carried out edc10.
giro_durante <- function(chi = anna, cambi = list(), prima = list(),
                         sigillo = sigillo_eseguito(), ...) {
  esecuzione <- carried_out(sigillo)
  riga <- utils::modifyList(
    eseguita_row(applied_seal = sigillo, server = "edc12"), cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        prima,
        list(esecuzione[[1L]], cambio(chi, "server = 'edc12'"),
             esecuzione[[2L]])
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    dry_run = FALSE,
    ...
  )
}


test_that("l'istanza spostata dal proprietario durante il giro e' un cambio di coppia (B)", { # nolint: line_length_linter.
  # eval
  di_anna <- giro_durante(anna)
  di_bruno <- giro_durante(bruno)

  # test
  # Read as the 0.25.0 read it, the owner's write was covered and edc12
  # passed for the instance carried out: the row was held for an approval
  # that would then move it to edc12.
  expect_equal(
    as.character(di_anna[["esiti"]][["outcome_detail"]]),
    "DATO_COPPIA_CAMBIATA"
  )
  expect_equal(
    as.character(di_bruno[["esiti"]][["outcome_detail"]]),
    "DATO_COPPIA_CAMBIATA"
  )
})


test_that("e con l'approvazione del proprietario non si scrive su edc12 (B)", { # nolint: line_length_linter.
  # eval
  sigillo <- request_seal(riga_come_registro(
    record_id = "1", username = mario, server = "edc12"
  ))
  esito <- giro_durante(
    anna, cambi = list(approved_seal = sigillo),
    prima = list(approvazione(anna, sigillo))
  )

  # test
  expect_length(scritture(), 0L)
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
})


test_that("una versione che il log non ricostruisce si legge come nella 0.25.0", { # nolint: line_length_linter.
  # eval
  # A seal no state of the log gives: here made up, in production a form of
  # the log the reading does not know.
  esito <- giro_durante(anna, sigillo = "000000000000")

  # test
  # Decided on 2026-11-12: the reading of the 0.25.0 for the rule of the
  # pair, where the owner's write while the round ran passes for carried
  # out. The row waits for its owner, as before.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(scritture(), 0L)
})


# The person written while the round that carries the row out runs: below
# the seal, above the identity door. The round carried out Mario; the row
# now names Giulia, who has an account.
giro_persona_durante <- function(chi) {
  esecuzione <- carried_out(sigillo_eseguito())
  riga <- eseguita_row(
    applied_seal = sigillo_eseguito(), first_name = "Giulia",
    last_name = "Verdi", contact_email = "giulia.verdi@example.org"
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = list(
        esecuzione[[1L]],
        cambio(chi, paste0(
          "first_name = 'Giulia', last_name = 'Verdi', ",
          "contact_email = 'giulia.verdi@example.org'"
        )),
        esecuzione[[2L]]
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(), giulia),
    dry_run = FALSE
  )
}


test_that("la persona riscritta durante il giro e' un cambio di coppia del referente (B2)", { # nolint: line_length_linter.
  # eval
  di_bruno <- giro_persona_durante(bruno)
  di_anna <- giro_persona_durante(anna)

  # test
  # Somebody wrote the person: the referent's code, not IT's. The writes
  # above the seal said nobody, since this one stands below it.
  for (esito in list(di_bruno, di_anna)) {
    expect_equal(
      as.character(esito[["esiti"]][["outcome_detail"]]),
      "DATO_COPPIA_CAMBIATA"
    )
  }
  expect_length(scritture(), 0L)
})


# ---- The identity door and a row stopped on its pair (L6, 0.26.0) ----

rinominato <- "mario.rossi.nuovo@ubep.unipd.it"

# A register whose owners' log cannot be read, and that answers everything
# else as `registro` does.
log_illeggibile <- function(registro) {
  function(data) {
    if (identical(form_field_value(data[["content"]]), "log") &&
          identical(form_field_value(data[["logtype"]] %||% ""), "record")) {
      return('{"error":"You do not have Logging rights"}')
    }
    registro(data)
  }
}


test_that("su un account rinominato la porta delle identita' non scrive il nome nuovo", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    directory = directory_doppia(graph_user(userPrincipalName = rinominato))
  )

  # test
  # The register keeps the name carried out, and the seal does not move by
  # the channel's hand: the next round reads the pair from the register, as
  # this one did, and stops the same way.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  expect_null(identita_scritte())
  expect_null(sigilli_scritti())
})


test_that("sulla persona riscritta dal proprietario la porta delle identita' non scrive", { # nolint: line_length_linter.
  # eval
  persona <- list(
    first_name = "Giulia", last_name = "Verdi",
    contact_email = "giulia.verdi@example.org"
  )
  esito <- giro_coppia(
    persona,
    list(cambio(anna, paste0(
      "first_name = 'Giulia', last_name = 'Verdi', ",
      "contact_email = 'giulia.verdi@example.org'"
    ))),
    directory = directory_doppia(graph_user(), giulia)
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  expect_null(identita_scritte())
})


test_that("su una riga mai eseguita la porta delle identita' scrive come prima", { # nolint: line_length_linter.
  # eval
  giro(
    registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    dry_run = FALSE
  )

  # test
  scritte <- identita_scritte()
  expect_equal(nrow(scritte), 1L)
  expect_equal(scritte[["username"]], mario)
  expect_equal(scritte[["identity"]], "existing")
})


test_that("su una riga sigillata con il log non letto la porta delle identita' non scrive", { # nolint: line_length_linter.
  # eval
  # The rule of the pair cannot be judged this round: the name the round
  # would write could be the one it would stop on.
  giro(
    log_illeggibile(registro_con_log(
      do.call(record_json, list(
        eseguita_row(applied_seal = sigillo_eseguito())
      )),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    )),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(userPrincipalName = rinominato)),
    dry_run = FALSE
  )

  # test
  expect_null(identita_scritte())
})


test_that("il giro fermo sul canale assente scrive le identita' delle sole righe mai sigillate", { # nolint: line_length_linter.
  # eval
  # Row 1 was carried out by an account the machine no longer lists; row 2
  # is new. The round stops before judging anything.
  vecchio <- "svc-canale-vecchio"
  storia <- lapply(carried_out(sigillo_eseguito()), function(evento) {
    utils::modifyList(evento, list(username = vecchio))
  })
  esito <- giro(
    registro_con_log(
      record_json(
        eseguita_row(applied_seal = sigillo_eseguito()),
        list(record_id = "2")
      ),
      storia = storia,
      creazioni = creazioni_finte(
        creata_da_anna(), creata_da_anna("2")
      )
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(userPrincipalName = rinominato)),
    dry_run = FALSE
  )

  # test
  expect_true(esito[["fermato"]])
  expect_equal(esito[["errori"]], "TRASPORTO_REGISTRO_CANALE_ASSENTE")
  scritte <- identita_scritte()
  expect_equal(scritte[["record_id"]], "2")
  expect_equal(scritte[["username"]], rinominato)
})


# ---- A revoked row revokes the username carried out (item 12, 0.26.0) ----

# The usernames the round asked an instance to revoke.
revocati <- function() {
  unlist(lapply(revoche(), function(req) {
    vapply(req[["body"]][["data"]][["requests"]], function(r) {
      as.character(r[["username"]])
    }, character(1))
  }))
}

# The seal of Mario's row revoked, under the name carried out.
sigillo_revocata_mario <- function(...) {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, request_status = "revoked", ...
  ))
}

# Mario's account renamed on Entra, his contact outside the domain.
rinominata <- function() {
  directory_doppia(graph_user(userPrincipalName = rinominato))
}

# Anna revokes the row; `cambi` and `storia` change it further.
giro_revoca_eseguita <- function(cambi = list(), storia = list(), ...) {
  giro_coppia(
    utils::modifyList(list(request_status = "revoked"), cambi),
    c(storia, list(cambio(anna, "request_status = 'revoked'"))),
    ...
  )
}


test_that("la revoca di una riga eseguita su un account rinominato revoca il nome eseguito", { # nolint: line_length_linter.
  # eval
  esito <- giro_revoca_eseguita(
    directory = rinominata(), istanza = istanza_che_revoca()
  )

  # test
  # The old login comes off the project; the new one is never asked about.
  # The 0.25.0 stopped the row on TRASPORTO_IDENTITA_CAMBIATA, and the old
  # login stayed with no row to govern it.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_equal(revocati(), mario)
  expect_false(rinominato %in% chiesti_allo_stato())
  # Sealed under the name carried out, so the next round finds the row
  # intact under that name; the register keeps it (L6).
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), sigillo_revocata_mario()
  )
  expect_null(identita_scritte())
})


# Mario's row whose contact is his UPN, as the work instruction asks for
# somebody who already has a UBEP account; carried out under that name.
creata_interna <- function() {
  creata_da_anna(details = paste0(
    "record_id = '1', server = 'edc10', project_id = '9003', ",
    "first_name = 'Mario', last_name = 'Rossi', ",
    "contact_email = 'mario.rossi@ubep.unipd.it', ",
    "role_name = 'data entry', request_status = 'active'"
  ))
}
sigillo_interna <- function(...) {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, contact_email = mario, ...
  ))
}
giro_interna <- function(stato = "revoked", storia = list(), ...) {
  riga <- eseguita_row(
    applied_seal = sigillo_interna(), contact_email = mario,
    request_status = stato
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, carried_out(sigillo_interna())),
      creazioni = creazioni_finte(creata_interna())
    ),
    istanza_che_revoca(),
    directory = rinominata(),
    dry_run = FALSE,
    ...
  )
}


test_that("una rinomina col recapito interno ferma la riga attiva sul recapito", { # nolint: line_length_linter.
  # eval
  esito <- giro_interna(stato = "active")

  # test
  # The contact is the old UPN, which the tenant no longer holds: the
  # resolution names nobody, and the rule of the pair says nothing.
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "DATO_RECAPITO_INTERNO_INESISTENTE"
  )
  expect_length(scritture(), 0L)
})


test_that("la revoca di una rinomina col recapito interno revoca il nome eseguito", { # nolint: line_length_linter.
  # eval
  esito <- giro_interna(
    storia = list(cambio(anna, "request_status = 'revoked'"))
  )

  # test
  # The 0.25.0 stopped the revocation on the code of the contact, and it
  # never passed the gate.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(revocati(), mario)
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]),
    sigillo_interna(request_status = "revoked")
  )
})


test_that("la revoca di un account rinominato con il vecchio nome gia' tolto si chiude absent", { # nolint: line_length_linter.
  # eval
  # IT took the old login off the project by hand.
  esito <- giro_revoca_eseguita(
    directory = rinominata(), istanza = istanza_doppia(list())
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["applied_as"]]), "absent")
  expect_length(revocati(), 0L)
})


test_that("al giro dopo la revoca sul nome eseguito non revoca il nome nuovo", {
  # eval
  # The round before revoked Mario and sealed the row revoked under his
  # name; the new login holds the project now, through a new request.
  sigillo <- sigillo_revocata_mario()
  riga <- eseguita_row(
    request_status = "revoked", applied_seal = sigillo, applied_as = "absent"
  )
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        list(list(
          timestamp = "2026-11-13 05:00", username = "svc-canale-ubep",
          action = "Update record (API) 1", record = "1",
          details = paste0(
            "applied_seal = '", sigillo, "', seal_state = 'intact'"
          )
        )),
        list(cambio(anna, "request_status = 'revoked'")),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(),
      list(username = rinominato, project_id = 9003L,
           role_name = "data entry", user_rights = 0L)
    ),
    directory = rinominata(),
    dry_run = FALSE,
    mailer = posta[["mailer"]]
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_length(revocati(), 0L)
  expect_false(rinominato %in% chiesti_allo_stato())
  expect_null(sigilli_scritti())
  expect_null(identita_scritte())
  expect_length(posta[["mandate"]](), 0L)
})


test_that("una riga col nome nuovo gia' scritto dalla 0.25.0 revoca il nome eseguito e lo riporta", { # nolint: line_length_linter.
  # eval
  # The door of the 0.25.0 wrote the new name above the seal, and moved it;
  # then Anna revoked.
  esito <- giro_revoca_eseguita(
    cambi = list(username = rinominato),
    storia = list(list(
      timestamp = "2026-11-05 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 1", record = "1",
      details = paste0("username = '", rinominato, "', identity = 'existing'")
    )),
    directory = rinominata(), istanza = istanza_che_revoca()
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(revocati(), mario)
  # The name carried out goes back in the register, under the verdict it
  # held: the seal of the version revoked covers it, and the next round
  # finds the row intact instead of reading the new name from the log.
  scritte <- identita_scritte()
  expect_equal(scritte[["username"]], mario)
  expect_equal(scritte[["identity"]], "existing")
  expect_equal(
    as.character(sigilli_scritti()[["applied_seal"]]), sigillo_revocata_mario()
  )
})


test_that("una revoca su una versione non verificata resta ferma come prima", {
  # eval
  # A seal no state of the log gives.
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        request_status = "revoked", applied_seal = "000000000000"
      ))),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'")),
        carried_out("000000000000")
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(),
    directory = rinominata(),
    dry_run = FALSE
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  expect_length(revocati(), 0L)
})


test_that("una revoca con il progetto spostato resta un cambio di coppia", {
  # eval
  esito <- giro_revoca_eseguita(
    cambi = list(project_id = "9004"),
    storia = list(cambio(anna, "project_id = '9004'")),
    directory = rinominata(), istanza = istanza_che_revoca()
  )

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]), "DATO_COPPIA_CAMBIATA"
  )
  expect_length(revocati(), 0L)
})


test_that("la revoca del proprietario senza diritti si chiude solo se la coppia non c'e'", { # nolint: line_length_linter.
  # eval
  senza <- list(user_rights = 0L)
  assente <- giro_revoca_eseguita(
    directory = rinominata(), istanza = istanza_doppia(senza)
  )
  presente <- giro_revoca_eseguita(
    directory = rinominata(),
    istanza = istanza_doppia(
      senza,
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L)
    )
  )

  # test
  # Only the revocation moved the seal, and the register holds the name
  # carried out: closed as item 7 of the 0.25.0 closes it.
  expect_equal(as.character(assente[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(assente[["esiti"]][["applied_as"]]), "absent")
  expect_equal(
    as.character(presente[["esiti"]][["outcome_detail"]]),
    "DATO_AMBITO_NON_AUTORIZZATO"
  )
})


# ---- Review of unit G (0.26.0): corrections ----

# The double register's log after one or more rounds, without the
# creations, which `creazioni_finte()` puts back at the bottom. The double
# logs the round's imports but does not carry them into the records it
# exports: the state of one round after another is rebuilt by hand.
log_dopo_il_giro <- function(registro) {
  log <- jsonlite::fromJSON(
    registro(list(content = "log", logtype = "record")),
    simplifyVector = FALSE
  )
  Filter(function(e) {
    !startsWith(as.character(e[["action"]]), "Create record")
  }, log)
}

# The seal a round wrote on a row.
sigillo_scritto_su <- function(sigilli, id) {
  as.character(sigilli[["applied_seal"]][sigilli[["record_id"]] == id])
}

ripetizione <- "mario.rossi.2@ubep.unipd.it"

# An account holding the row's composed name, somebody else's.
titolare_composto <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-0000000000a1",
    userPrincipalName = "mario.rossi@ubep.unipd.it",
    givenName = "Altra", surname = "Persona",
    officeLocation = "altra.persona@example.org"
  )
}

# A third person, who is given `mario.rossi.2` later.
titolare_ripetizione <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-0000000000a2",
    userPrincipalName = ripetizione,
    givenName = "Terza", surname = "Persona",
    officeLocation = "terza.persona@example.org"
  )
}

# A second row the gate admits: with it the round reads the owners' log, as
# in production, where admitted rows are always there.
carla_upn <- "carla.verdi@ubep.unipd.it"
carla_verdi <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-0000000000a3",
    userPrincipalName = carla_upn, givenName = "Carla", surname = "Verdi",
    officeLocation = "carla.verdi@example.org"
  )
}
riga_carla <- function(...) {
  utils::modifyList(
    list(
      record_id = "2", first_name = "Carla", last_name = "Verdi",
      contact_email = "carla.verdi@example.org"
    ),
    list(...)
  )
}
creazioni_due <- function() {
  creazioni_finte(
    creata_da_anna(),
    list(
      username = anna, action = "Create record 2", record = "2",
      details = paste0(
        "record_id = '2', server = 'edc10', project_id = '9003', ",
        "first_name = 'Carla', last_name = 'Verdi', ",
        "contact_email = 'carla.verdi@example.org', ",
        "role_name = 'data entry', request_status = 'active'"
      )
    )
  )
}


test_that("una richiesta ritirata prima della creazione non revoca il nome proposto, poi dato a un altro (RC1)", { # nolint: line_length_linter.
  # eval
  # A collision answered with the proposal, then revoked before the round
  # created the person: the round closes it `applied` without asking any
  # instance, and seals it with the proposal as its username. Nobody was
  # ever created under that name, and no access was ever given.
  registro <- registro_con_log(
    record_json(
      list(
        record_id = "1", username = ripetizione, identity = "collision",
        distinct_username = ripetizione, request_status = "revoked",
        owned_by = anna, outcome = "data_error",
        outcome_detail = paste0("DATO_IDENTITA_IN_COLLISIONE:", ripetizione)
      ),
      riga_carla()
    ),
    storia = list(
      cambio(anna, "request_status = 'revoked'", record = "1"),
      cambio(anna, paste0("distinct_username = '", ripetizione, "'"),
             record = "1"),
      list(
        timestamp = "2026-08-13 05:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0(
          "username = '", ripetizione, "', identity = 'collision'"
        )
      )
    ),
    creazioni = creazioni_due()
  )
  primo <- giro(
    registro, istanza_che_scrive(),
    directory = directory_doppia(titolare_composto(), carla_verdi()),
    dry_run = FALSE
  )
  esito_1 <- primo[["esiti"]][primo[["esiti"]][["record_id"]] == "1", ]
  sigilli <- sigilli_scritti()

  # Then `mario.rossi.2` is born for somebody else, whom IT puts on project
  # 9003. The register as the first round left it.
  dopo <- registro_con_log(
    record_json(
      list(
        record_id = "1", username = ripetizione, identity = "collision",
        distinct_username = ripetizione, request_status = "revoked",
        owned_by = anna, outcome = "applied", applied_as = "absent",
        applied_seal = sigillo_scritto_su(sigilli, "1"),
        seal_state = "intact"
      ),
      riga_carla(
        username = carla_upn, identity = "existing", owned_by = anna,
        outcome = "applied", applied_seal = sigillo_scritto_su(sigilli, "2"),
        seal_state = "intact"
      )
    ),
    storia = log_dopo_il_giro(registro),
    creazioni = creazioni_due()
  )
  giro(
    dopo,
    istanza_doppia(
      list(),
      list(username = carla_upn, project_id = 9003L,
           role_name = "data entry", user_rights = 0L),
      list(username = ripetizione, project_id = 9003L,
           role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(
      titolare_composto(), titolare_ripetizione(), carla_verdi()
    ),
    dry_run = FALSE
  )

  # test
  # The seal covers the proposal, but the channel never sealed the row
  # active under it: it gave nobody an access, and has nothing to take away.
  expect_equal(as.character(esito_1[["outcome"]]), "applied")
  expect_length(sigillo_scritto_su(sigilli, "1"), 1L)
  expect_false(ripetizione %in% revocati())
  expect_false(ripetizione %in% chiesti_allo_stato())
})


test_that("una revoca eseguita insieme a un cambio di ruolo esce anche nei giri dopo", { # nolint: line_length_linter.
  # eval
  # Anna revoked and changed the role in the same edit; the round revoked
  # Mario and sealed the revoked version with the new role. The channel
  # never sealed that version active, but it sealed Mario active before.
  sigillo <- request_seal(riga_come_registro(
    record_id = "1", username = mario, request_status = "revoked",
    role_name = "read only"
  ))
  riga <- eseguita_row(
    request_status = "revoked", role_name = "read only",
    applied_seal = sigillo, applied_as = "absent"
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        list(list(
          timestamp = "2026-11-13 05:00", username = "svc-canale-ubep",
          action = "Update record (API) 1", record = "1",
          details = paste0(
            "applied_seal = '", sigillo, "', seal_state = 'intact'"
          )
        )),
        list(cambio(
          anna, "role_name = 'read only', request_status = 'revoked'"
        )),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(list()),
    directory = rinominata(),
    dry_run = FALSE
  )

  # test
  # Mario's access was given by the first execution: the revocation of the
  # name carried out stands, and the row stays closed.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(as.character(esito[["esiti"]][["outcome_detail"]]), "")
  expect_false(rinominato %in% chiesti_allo_stato())
})


# A register that refuses the identity door alone.
porta_rifiutata <- function(registro) {
  function(data) {
    if (identical(form_field_value(data[["action"]] %||% ""), "import") &&
          grepl("\"identity\"", form_field_value(data[["data"]] %||% ""),
                fixed = TRUE)) {
      return('{"error":"The data you supplied could not be imported"}')
    }
    registro(data)
  }
}


test_that("una porta delle identita' rifiutata nel giro della 12 non sigilla e non porta a revocare il nome nuovo (RC2)", { # nolint: line_length_linter.
  # eval
  # The door of the 0.25.0 had written the new name on the row stopped on
  # TRASPORTO_IDENTITA_CAMBIATA; then Anna revoked.
  registro <- registro_con_log(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_eseguito(), request_status = "revoked",
      username = rinominato
    ))),
    storia = c(
      list(cambio(anna, "request_status = 'revoked'")),
      list(list(
        timestamp = "2026-11-05 05:00", username = "svc-canale-ubep",
        action = "Update record (API) 1", record = "1",
        details = paste0(
          "username = '", rinominato, "', identity = 'existing'"
        )
      )),
      carried_out(sigillo_eseguito())
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
  dove <- istanza_doppia(
    list(),
    list(username = rinominato, project_id = 9003L,
         role_name = "data entry", user_rights = 0L)
  )

  # The round of item 12, with the identity door refused.
  primo <- giro(
    porta_rifiutata(registro), istanza_che_revoca(),
    directory = rinominata(), dry_run = FALSE
  )
  revocati_1 <- revocati()
  sigilli_1 <- sigilli_scritti()

  # The next round, on the register as the first left it, the door working.
  dopo <- registro_con_log(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_eseguito(), request_status = "revoked",
      username = rinominato,
      outcome = as.character(primo[["esiti"]][["outcome"]]),
      outcome_detail = as.character(primo[["esiti"]][["outcome_detail"]])
    ))),
    storia = log_dopo_il_giro(registro),
    creazioni = creazioni_finte(creata_da_anna())
  )
  secondo <- giro(dopo, dove, directory = rinominata(), dry_run = FALSE)

  # test
  # The register could not be brought back to the name carried out, so the
  # row is not sealed under it: register and seal would disagree, and the
  # next round, unable to rebuild the version, would read the new name as
  # carried out. Nothing goes to the instance; the round says why, and the
  # next one does it again.
  expect_equal(
    as.character(primo[["esiti"]][["outcome"]]), "transport_error"
  )
  expect_length(revocati_1, 0L)
  expect_null(sigilli_1)
  expect_equal(identita_scritte()[["username"]], mario)
  expect_false(rinominato %in% c(revocati_1, revocati()))
  expect_equal(as.character(secondo[["esiti"]][["outcome"]]), "applied")
})


test_that("un sigillo importato su un registro dove il canale non ha mai scritto non ferma ogni giro (RC3)", { # nolint: line_length_linter.
  # eval
  # Anna's new row, never carried out, on a register the channel has never
  # written on. Bruno changes the role and imports, in the same CSV, the
  # seal of the row as he changed it.
  cambiata <- list(record_id = "1", role_name = "read only")
  falso <- request_seal(do.call(riga_come_registro, cambiata))
  registro <- registro_con_log(
    record_json(utils::modifyList(cambiata, list(applied_seal = falso))),
    storia = list(sigillo_importato(falso))
  )
  primo <- giro(
    registro, istanza_che_scrive(richiedenti = c(anna, bruno)),
    dry_run = FALSE
  )
  # The register as the first round left it: the record as it was, the log
  # with what the round wrote.
  dopo <- registro_con_log(
    record_json(utils::modifyList(cambiata, list(applied_seal = falso))),
    storia = log_dopo_il_giro(registro)
  )
  secondo <- giro(
    dopo, istanza_che_scrive(richiedenti = c(anna, bruno)),
    dry_run = FALSE
  )

  # test
  # Bruno's import is not the seals door's: it does not say the channel has
  # run on this register, and the round does not stop for a channel it
  # cannot find. The row waits for Anna, as on the 0.25.0.
  for (esito in list(primo, secondo)) {
    expect_false(
      "TRASPORTO_REGISTRO_CANALE_ASSENTE" %in% esito[["errori"]]
    )
    expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  }
})


test_that("una riga importata senza stato, servita come attiva, revoca il nome concesso dopo una rinomina (U8e)", { # nolint: line_length_linter.
  # eval
  # The form requires `request_status`, the API does not: a row imported
  # without it is served as active, since every state but `revoked` is, and
  # sealed with the state empty.
  senza_stato <- creata_da_anna(details = paste0(
    "record_id = '1', server = 'edc10', project_id = '9003', ",
    "first_name = 'Mario', last_name = 'Rossi', ",
    "contact_email = 'mario.rossi@example.org', role_name = 'data entry'"
  ))
  registro <- registro_con_log(
    record_json(list(record_id = "1", request_status = "")),
    creazioni = creazioni_finte(senza_stato)
  )
  primo <- giro(registro, istanza_che_scrive(), dry_run = FALSE)
  sigillo <- as.character(sigilli_scritti()[["applied_seal"]])
  # Then Anna revokes, and Mario's account is renamed on Entra.
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo, request_status = "revoked",
        applied_as = "role_name=data entry; dag_name=; expiration="
      ))),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'")),
        log_dopo_il_giro(registro)
      ),
      creazioni = creazioni_finte(senza_stato)
    ),
    istanza_che_revoca(), directory = rinominata(), dry_run = FALSE
  )

  # test
  # The name was given an access at the first round: the revocation takes
  # it away, as for a row sealed `active`.
  expect_equal(as.character(primo[["esiti"]][["outcome"]]), "applied")
  expect_length(sigillo, 1L)
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(revocati(), mario)
})


# ---- A name REDCap still knows counts as taken (0.26.0, item 4 (b')) --------

suffisso <- function(n) paste0("mario.rossi.", n, "@ubep.unipd.it")

host_di <- function(req) sub("^https://([^/]+)/.*$", "\\1", req[["url"]])

# What the round asked the instances with `accounts`, one entry per call:
# the host and the names.
chiamate_accounts <- function() {
  lapply(
    Filter(function(req) {
      identical(req[["body"]][["data"]][["operation"]], "accounts")
    }, interrogazioni()),
    function(req) {
      list(
        host = host_di(req),
        nomi = vapply(
          req[["body"]][["data"]][["requests"]],
          function(r) as.character(r[["username"]]), character(1)
        )
      )
    }
  )
}

# The whole-instance reads of `state`, which carry the rights.
letture_intere <- function() {
  Filter(function(req) {
    data <- req[["body"]][["data"]]
    identical(data[["operation"]], "state") &&
      length(data[["requests"]] %||% list()) == 0L
  }, interrogazioni())
}

# One double per host: `edc10` and `edc12` answer apart.
istanze_per_host <- function(edc10, edc12) {
  function(data, url) {
    if (grepl("edc12.example.org", url, fixed = TRUE)) {
      edc12(data)
    } else {
      edc10(data)
    }
  }
}

# An instance that answers everything but `accounts`, which it cannot be
# reached for: the production instance that does not answer the question.
senza_accounts <- function(istanza = istanza_doppia(list())) {
  function(data) {
    if (identical(data[["operation"]], "accounts")) {
      stop("Could not resolve host")
    }
    istanza(data)
  }
}

# A fresh request, or several, for people the tenant does not hold.
# `copy_to` is set so that the messages of the round have a copy for IT.
giro_nuovo <- function(istanza, directory = directory_vuota(), righe = NULL,
                       copy_to = "it@example.org", ...) {
  registro <- if (is.null(righe)) {
    registro_doppio(record_json(list()))
  } else {
    registro_doppio(do.call(record_json, righe))
  }
  giro(registro, istanza, directory, copy_to = copy_to, ...)
}

dettaglio <- function(esito) {
  as.character(esito[["esiti"]][["outcome_detail"]])
}

in_collisione_su <- function(n) {
  paste0("DATO_IDENTITA_IN_COLLISIONE:", suffisso(n))
}


test_that("un nome composto che REDCap conosce non si crea: collisione col .2", { # nolint: line_length_linter.
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list(), noti = mario),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  # Free on Entra, known to REDCap on a production instance: whoever were
  # created under it would find the old login's projects. So no creation,
  # and a collision whose proposal skips the name.
  expect_length(creazioni(), 0L)
  expect_equal(identita_scritte()[["identity"]], "collision")
  expect_equal(identita_scritte()[["username"]], suffisso(2))
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "data_error")
  expect_equal(dettaglio(esito), in_collisione_su(2))
})


test_that("un nome con diritti e senza account su REDCap vale come preso", {
  # eval
  # Measured on 2026-11-12 on most productions: people added
  # to a project before their first sign-in have rights and no account row.
  esito <- giro_nuovo(
    istanza_doppia(
      list(), list(username = mario, project_id = 9077L, user_rights = 0L)
    ),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(identita_scritte()[["username"]], suffisso(2))
  expect_equal(dettaglio(esito), in_collisione_su(2))
})


test_that("un nome libero e sconosciuto a REDCap si crea, chiesto una volta per istanza", { # nolint: line_length_linter.
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list()), dry_run = FALSE, mailer = posta_accesa
  )
  chiamate <- chiamate_accounts()

  # test
  expect_length(creazioni(), 1L)
  expect_equal(
    creazioni()[[1]][["body"]][["data"]][["userPrincipalName"]], mario
  )
  # The two production instances, once each, with the whole window: the
  # composed name and the first five suffixes.
  expect_setequal(
    vapply(chiamate, `[[`, "", "host"),
    c("edc10.example.org", "edc12.example.org")
  )
  expect_equal(chiamate[[1]][["nomi"]], c(mario, suffisso(2:6)))
  expect_length(letture_intere(), 2L)
  expect_equal(esito[["errori"]], character())
})


test_that("composto e .2 noti a REDCap: la proposta e' il .3", {
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list(), noti = c(mario, suffisso(2))),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(identita_scritte()[["username"]], suffisso(3))
  expect_equal(dettaglio(esito), in_collisione_su(3))
})


test_that("un composto preso su Entra salta anche il .2 noto a REDCap", {
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list(), noti = suffisso(2)), directory = occupata(),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  # The collision of Entra of always, and the proposal is the .3: the .2
  # would hand the old login's projects to whoever pasted it.
  expect_equal(identita_scritte()[["identity"]], "collision")
  expect_equal(identita_scritte()[["username"]], suffisso(3))
  expect_equal(dettaglio(esito), in_collisione_su(3))
  # Only the suffixes: the composed name is Entra's.
  expect_equal(chiamate_accounts()[[1]][["nomi"]], suffisso(2:6))
})


test_that("un nome noto con altre maiuscole e' preso", {
  # eval
  giro_nuovo(
    istanza_doppia(list(), noti = "Mario.Rossi@UBEP.unipd.it"),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(identita_scritte()[["username"]], suffisso(2))
})


test_that("una risposta al .2 non vale piu' quando il .2 diventa noto", {
  # eval
  posta <- posta_raccolta()
  esito <- giro_collisione(
    istanza = istanza_doppia(list(), noti = suffisso(2)),
    dry_run = FALSE, mailer = posta[["mailer"]], copy_to = "it@example.org"
  )

  # test
  # The answer holds for its proposal, and the proposal moved: the rule of
  # the 0.22.0. Nobody is created, the new proposal is written and the
  # message with it leaves.
  expect_length(creazioni(), 0L)
  expect_equal(identita_scritte()[["username"]], suffisso(3))
  expect_equal(dettaglio(esito), in_collisione_su(3))
  expect_length(posta[["mandate"]](), 1L)
  expect_match(posta[["mandate"]]()[[1]][["body"]], suffisso(3), fixed = TRUE)
})


test_that("una produzione che non risponde ferma la creazione e non scrive l'identita'", { # nolint: line_length_linter.
  # eval
  esito <- giro_nuovo(
    senza_accounts(), dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(
    as.character(esito[["esiti"]][["outcome"]]), "transport_error"
  )
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  # The register keeps what it holds: nothing to write for the row.
  expect_null(identita_scritte())
  # Why, in the round's record, once per code.
  expect_equal(esito[["errori"]], "TRASPORTO_NON_RAGGIUNGIBILE")
})


test_that("una produzione al contratto 3 ferma la creazione come una muta", {
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list(), contract = 3L), dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  expect_equal(esito[["errori"]], "TRASPORTO_CONTRATTO_DISALLINEATO")
})


test_that("una produzione senza nessun diritto letto vale come non letta", {
  # eval
  # `StateReader::read()` answers an empty list when its query fails: a
  # production instance with no pair at all is a reading that did not
  # happen, not an instance where nobody has rights.
  esito <- giro_nuovo(
    istanze_per_host(istanza_doppia(list()), istanza_doppia()),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  expect_equal(esito[["errori"]], "TRASPORTO_STATO_VUOTO")
})


test_that("un banco non si interroga, e un banco muto non ferma la creazione", {
  # eval
  giro_nuovo(
    istanze_per_host(istanza_doppia(list()), istanza_muta()),
    banchi = "edc12", dry_run = FALSE, mailer = posta_accesa
  )
  chiesti <- vapply(interrogazioni(), host_di, character(1))

  # test
  expect_length(creazioni(), 1L)
  expect_false("edc12.example.org" %in% chiesti)
  expect_equal(
    vapply(chiamate_accounts(), `[[`, "", "host"), "edc10.example.org"
  )
})


test_that("una produzione muta ferma la creazione anche su un'altra istanza", {
  # eval
  # The row is on edc10, which answers; edc12 is a production and does not.
  esito <- giro_nuovo(
    istanze_per_host(istanza_doppia(list()), istanza_muta()),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  expect_equal(esito[["errori"]], "TRASPORTO_NON_RAGGIUNGIBILE")
})


# A production that answers `accounts` and lets the whole-instance read of
# `state` run out of time: libcurl gives up after `module_timeouts()` and
# httr2 raises this. Without a time limit the same instance held the round
# for good, which no double can show; what the test can show is that every
# request carried the limit.
scade_sulla_lettura_intera <- function(istanza = istanza_doppia(list())) {
  function(data) {
    if (identical(data[["operation"]], "state") &&
          length(data[["requests"]] %||% list()) == 0L) {
      stop(structure(
        class = c("httr2_failure", "httr2_error", "rlang_error", "error",
                  "condition"),
        list(message = "Timeout was reached", call = NULL)
      ))
    }
    istanza(data)
  }
}


test_that("una produzione che scade nel passo 3b ferma la creazione come una muta", { # nolint: line_length_linter.
  # eval
  # RN3 of the review of item 4 (b'): step 3b reads every production whole,
  # those with no row in the register too.
  esito <- giro_nuovo(
    istanze_per_host(istanza_doppia(list()), scade_sulla_lettura_intera()),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_null(identita_scritte())
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  expect_equal(esito[["errori"]], "TRASPORTO_NON_RAGGIUNGIBILE")
  # The read that ran out of time had a limit, and so had every other.
  expect_true(length(letture_intere()) >= 1L)
  for (req in interrogazioni()) {
    expect_false(is.null(req[["options"]][["timeout_ms"]]))
    expect_false(is.null(req[["options"]][["connecttimeout"]]))
  }
})


test_that("una risposta data resta valida dopo un giro con la produzione muta", { # nolint: line_length_linter.
  # eval
  primo <- giro_collisione(
    istanza = senza_accounts(), dry_run = FALSE, mailer = posta_accesa
  )
  identita_del_primo <- identita_scritte()
  nati_nel_primo <- length(creazioni())

  # test
  # The proposal is not rewritten: a write of the channel above the answer
  # would make `log_answer_stands()` drop it.
  expect_equal(nati_nel_primo, 0L)
  expect_null(identita_del_primo)
  expect_equal(dettaglio(primo), "TRASPORTO_NOME_NON_VERIFICATO")

  # eval
  # The next round, the instance back, the row as the first one left it.
  secondo <- giro_collisione(
    righe = list(in_collisione(
      outcome = "transport_error",
      outcome_detail = "TRASPORTO_NOME_NON_VERIFICATO"
    )),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 1L)
  expect_equal(
    creazioni()[[1]][["body"]][["data"]][["userPrincipalName"]], suffisso(2)
  )
  expect_equal(as.character(secondo[["esiti"]][["outcome"]]), "pending")
})


test_that("senza righe che creano non si chiede niente a REDCap", {
  # eval
  giro(registro_doppio(record_json(list())), istanza_doppia(list()))

  # test
  # Mario is in the tenant: the ordinary night asks no `accounts` and reads
  # no instance whole.
  expect_length(chiamate_accounts(), 0L)
  expect_length(letture_intere(), 0L)
})


test_that("una sola chiamata accounts per produzione anche con piu' righe", {
  # eval
  giro_nuovo(
    istanza_doppia(list()),
    righe = list(
      list(record_id = "1"),
      list(
        record_id = "2", first_name = "Lucia", last_name = "Neri",
        contact_email = "lucia.neri@example.org"
      )
    ),
    dry_run = FALSE, mailer = posta_accesa
  )
  chiamate <- chiamate_accounts()

  # test
  expect_length(chiamate, 2L)
  expect_setequal(
    chiamate[[1]][["nomi"]],
    c(
      mario, suffisso(2:6), "lucia.neri@ubep.unipd.it",
      paste0("lucia.neri.", 2:6, "@ubep.unipd.it")
    )
  )
  expect_length(creazioni(), 2L)
})


test_that("una riga revocata assente non si chiede e si chiude come prima", {
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list()),
    righe = list(list(request_status = "revoked")),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(chiamate_accounts(), 0L)
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(
    as.character(esito[["esiti"]][["applied_as"]]), round_applied_as(NULL)
  )
})


test_that("una riga sigillata assente resta sull'identita' cambiata, senza domanda", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(directory = directory_vuota(), mailer = posta_accesa)

  # test
  expect_length(chiamate_accounts(), 0L)
  expect_equal(dettaglio(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  nulla_scritto()
  expect_null(identita_scritte())
})


test_that("una riga col sigillo importato e mai sigillata dal canale non crea", { # nolint: line_length_linter.
  # eval
  # Anna, the owner, imports her own new row with a seal: the field is full,
  # the channel never sealed it. It is not among the rows the round asks
  # about, and it creates nothing.
  sigillo <- request_seal(riga_come_registro())
  esito <- giro(
    registro_con_log(
      record_json(list(applied_seal = sigillo)),
      storia = list(cambio(
        anna, paste0("first_name = 'Mario', applied_seal = '", sigillo, "'")
      ))
    ),
    istanza_doppia(list()), directory_vuota(),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(chiamate_accounts(), 0L)
  expect_length(creazioni(), 0L)
  expect_equal(
    as.character(esito[["esiti"]][["outcome"]]), "transport_error"
  )
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
})


test_that("il giro simulato chiede a REDCap e propone la collisione", {
  # eval
  esito <- giro_nuovo(istanza_doppia(list(), noti = mario))

  # test
  expect_length(chiamate_accounts(), 2L)
  expect_equal(identita_scritte()[["username"]], suffisso(2))
  expect_equal(dettaglio(esito), in_collisione_su(2))
})


test_that("il giro con la posta spenta chiede a REDCap e propone", {
  # eval
  esito <- giro_nuovo(istanza_doppia(list(), noti = mario), dry_run = FALSE)

  # test
  expect_length(chiamate_accounts(), 2L)
  expect_equal(dettaglio(esito), in_collisione_su(2))
})


test_that("una finestra tutta nota a REDCap ferma la riga senza proposta", {
  # eval
  esito <- giro_nuovo(
    istanza_doppia(list(), noti = c(mario, suffisso(2:6))),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(dettaglio(esito), "TRASPORTO_NOME_NON_VERIFICATO")
  expect_null(identita_scritte())
  expect_equal(esito[["errori"]], character())
})


test_that("la mail di una collisione su un nome noto a REDCap lo dice", {
  # eval
  posta <- posta_raccolta()
  giro_nuovo(
    istanza_doppia(list(), noti = mario),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )
  corpo <- posta[["mandate"]]()[[1]][["body"]]

  # test
  expect_match(corpo, "e REDCap lo ricorda", fixed = TRUE)
  expect_no_match(corpo, "con un altro nome o cognome", fixed = TRUE)
  expect_match(corpo, paste0("    ", suffisso(2)), fixed = TRUE)
})


# Every address a message of the round went to.
destinatari_di_tutti <- function(posta) {
  unlist(lapply(posta[["mandate"]](), function(m) as.character(m[["to"]])))
}

# A second person the tenant holds and the register has never carried out:
# her row is admitted, so the round reads the owners' log as it does in
# production, where an admitted row is never missing.
carla_ammessa <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-0000000000c3",
    userPrincipalName = "carla.verdi@ubep.unipd.it",
    givenName = "Carla", surname = "Verdi",
    officeLocation = "carla.verdi@example.org"
  )
}


test_that("la collisione su un nome noto a REDCap arriva al referente anche da sola", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  giro_nuovo(
    istanza_doppia(list(), noti = mario),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  # The only row of the round is a collision that no one admitted and that
  # waits for nothing, and its owner is still read from the creations' log:
  # the message that asks for an answer goes to who can give it.
  expect_true(anna %in% destinatari_di_tutti(posta))
})


test_that("la creazione ferma da una produzione muta arriva al referente anche da sola", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  giro_nuovo(
    senza_accounts(),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  # The row has no verdict and creates nobody, and still its owner is read.
  expect_true(anna %in% destinatari_di_tutti(posta))
})


test_that("la collisione su Entra arriva al referente anche da sola", {
  # eval
  posta <- posta_raccolta()
  giro_nuovo(
    istanza_doppia(list()), directory = occupata(),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )

  # test
  expect_true(anna %in% destinatari_di_tutti(posta))
})


test_that("con un'altra riga ammessa la collisione su un nome noto arriva al referente", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  giro_nuovo(
    istanza_doppia(list(), noti = mario),
    directory = directory_doppia(carla_ammessa()),
    righe = list(
      list(),
      list(
        record_id = "2", first_name = "Carla", last_name = "Verdi",
        contact_email = "carla.verdi@example.org"
      )
    ),
    dry_run = FALSE, mailer = posta[["mailer"]]
  )
  per_mario <- Filter(function(m) {
    grepl("\n- Richiesta 1:", m[["body"]], fixed = TRUE)
  }, posta[["mandate"]]())

  # test
  expect_true(length(per_mario) > 0L)
  expect_true(anna %in% unlist(lapply(per_mario, `[[`, "to")))
})


# ---- Tempo massimo di registro e Graph nel giro (0.27.0, RT1) --------------

# Un tempo scaduto come lo solleva httr2 quando libcurl si arrende.
scade_ora <- function() {
  stop(structure(
    class = c("httr2_failure", "httr2_error", "rlang_error", "error",
              "condition"),
    list(message = "Timeout was reached", call = NULL)
  ))
}

# I limiti che ogni richiesta del giro deve portare: le istanze cinque
# minuti, il registro e Graph uno; dieci secondi per connettersi a tutti.
limiti_attesi <- function(req) {
  if (grepl("prefix=ubep_provisioning", req[["url"]], fixed = TRUE)) {
    return(list(total = 300, connect = 10))
  }
  list(total = 60, connect = 10)
}


test_that("ogni richiesta di un giro ha un tempo massimo", {
  # eval
  # Due giri: uno che crea un account e uno che concede un diritto, cosi'
  # passano dal filo lettura e scrittura del registro, spazzata e creazione
  # su Graph, lettura e scrittura sull'istanza. La posta passa dal `mailer`,
  # e il suo limite lo prova `mail_send()` nei test del client.
  giro(
    registro_doppio(record_json(list())), istanza_doppia(list()),
    directory_vuota(), dry_run = FALSE, mailer = posta_accesa
  )
  del_primo <- inviate
  expect_length(creazioni(), 1L)
  giro(
    registro_doppio(record_json(list())), istanza_che_scrive(),
    dry_run = FALSE, mailer = posta_accesa
  )
  expect_length(scritture(), 1L)
  expect_true(length(importazioni()) >= 1L)
  tutte <- c(del_primo, inviate)

  # test
  dove <- unique(vapply(tutte, host_di, ""))
  expect_setequal(
    dove, c("registro.example.org", "graph.example.org", "edc10.example.org",
            "edc12.example.org")
  )
  for (req in tutte) {
    atteso <- limiti_attesi(req)
    expect_equal(
      req[["options"]][["timeout_ms"]], atteso[["total"]] * 1000,
      info = req[["url"]]
    )
    expect_equal(
      req[["options"]][["connecttimeout"]], atteso[["connect"]],
      info = req[["url"]]
    )
  }
})


# Una scrittura sul registro che il registro applica e la cui risposta si
# perde (il rischio principale di RT1 nella bozza della 0.27.0). Il giro
# scrive sul registro dopo aver mandato la posta, e ogni importazione
# sovrascrive campi che il giro dopo ricalcola dallo stato dell'istanza: il
# giro dopo deve convergere senza una seconda scrittura sull'istanza e senza
# una seconda mail di accesso.

# Un registro che ricorda: le importazioni del giro cambiano le righe che il
# giro dopo esporta. Lo stesso registro passa da un giro all'altro; `...`
# va a `registro_con_log()`.
registro_vivo <- function(records, ...) {
  dentro <- registro_con_log(records, ...)
  righe <- jsonlite::fromJSON(records, simplifyVector = FALSE)
  names(righe) <- vapply(
    righe, function(r) as.character(r[["record_id"]]), character(1)
  )
  function(data) {
    azione <- form_field_value(data[["action"]] %||% "")
    contenuto <- form_field_value(data[["content"]] %||% "")
    if (identical(azione, "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      for (r in sent) {
        id <- as.character(r[["record_id"]])
        campi <- setdiff(names(r), "record_id")
        righe[[id]][campi] <<- r[campi] # nolint: assignment_linter.
      }
    }
    if (identical(contenuto, "record") && identical(azione, "export")) {
      return(as.character(jsonlite::toJSON(
        unname(righe), auto_unbox = TRUE
      )))
    }
    dentro(data)
  }
}

# Davanti a `dentro`: la prima importazione che porta `campo` scade. Con
# `applica` il registro l'ha applicata prima che la risposta si perdesse,
# senza non l'ha ricevuta.
registro_che_scade <- function(dentro, campo, applica) {
  restano <- 1L
  function(data) {
    azione <- form_field_value(data[["action"]] %||% "")
    if (identical(azione, "import") && restano > 0L) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (any(vapply(sent, function(r) campo %in% names(r), NA))) {
        restano <<- 0L # nolint: assignment_linter.
        if (applica) {
          dentro(data)
        }
        scade_ora()
      }
    }
    dentro(data)
  }
}

# Un'istanza che concede quello che le si chiede, ne' piu' ne' meno: il
# giro dopo trova il diritto com'e' stato chiesto e non ha niente da
# scrivere. Anna gestisce il progetto 9003.
istanza_che_concede <- function() {
  concesso <- FALSE
  function(data) {
    if (identical(data[["operation"]], "apply") && isFALSE(data[["dry_run"]])) {
      concesso <<- TRUE # nolint: assignment_linter.
    }
    righe <- list(list(user_rights = 1L))
    if (concesso) {
      righe <- c(righe, list(list(
        username = "mario.rossi@ubep.unipd.it", role_name = "data entry",
        user_rights = 0L
      )))
    }
    do.call(istanza_doppia, righe)(data)
  }
}

# La riga come il registro la tiene, dopo i giri.
riga_nel_registro <- function(vivo) {
  righe <- jsonlite::fromJSON(
    vivo(list(content = "record", action = "export")),
    simplifyVector = FALSE
  )
  Find(function(r) identical(as.character(r[["record_id"]]), "1"), righe)
}

# Il giro senza guasti: la riga come il registro la tiene alla fine.
riga_di_riferimento <- function() {
  vivo <- registro_vivo(record_json(list()))
  giro(
    vivo, istanza_che_concede(), dry_run = FALSE, mailer = posta_accesa,
    at = "2026-08-14 03:00"
  )
  riga_nel_registro(vivo)
}

# Due giri sullo stesso registro e sulla stessa istanza: nel primo
# l'importazione che porta `campo` scade, il secondo e' sano.
due_giri_sul_registro <- function(campo, applica) {
  vivo <- registro_vivo(record_json(list()))
  istanza <- istanza_che_concede()
  posta1 <- posta_raccolta()
  primo <- giro(
    registro_che_scade(vivo, campo, applica), istanza,
    dry_run = FALSE, mailer = posta1[["mailer"]], at = "2026-08-14 03:00"
  )
  scritte1 <- length(scritture())
  posta2 <- posta_raccolta()
  secondo <- giro(
    vivo, istanza, dry_run = FALSE, mailer = posta2[["mailer"]],
    at = "2026-08-14 07:00"
  )
  list(
    primo = primo, secondo = secondo, scritte1 = scritte1,
    scritte2 = length(scritture()), posta1 = posta1, posta2 = posta2,
    riga = riga_nel_registro(vivo)
  )
}


test_that("un esito arrivato al registro senza risposta non si rimanda", {
  # eval
  rif <- riga_di_riferimento()
  g <- due_giri_sul_registro("outcome", applica = TRUE)

  # test
  # Giro 1: la scrittura sull'istanza e la mail di accesso partono, poi la
  # risposta del registro si perde. Il codice va in `errori`, e l'allarme
  # `ubep-canale-esiti-non-scritti` suona anche se l'esito c'e': e' il costo
  # accettato.
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$primo[["errori"]])
  expect_equal(g$scritte1, 1L)
  expect_length(accessi(g$posta1), 1L)
  # Giro 2: trova l'esito che avrebbe scritto, non scrive sull'istanza e non
  # manda niente; il registro tiene la riga del giro senza guasti.
  expect_equal(esito_di(g$secondo, "1")[["outcome"]], "applied")
  expect_equal(g$scritte2, 0L)
  expect_length(g$posta2[["mandate"]](), 0L)
  expect_length(g$secondo[["errori"]], 0L)
  expect_equal(g$riga[["applied_seal"]], rif[["applied_seal"]])
  expect_equal(g$riga[["outcome"]], rif[["outcome"]])
})


test_that("un esito che il registro non ha ricevuto si rimanda una volta", {
  # eval
  rif <- riga_di_riferimento()
  g <- due_giri_sul_registro("outcome", applica = FALSE)

  # test
  # Il doppione che il disegno accetta, «a duplicate, never a loss»: la mail
  # d'esito riparte, la mail di accesso no, e l'istanza non si riscrive.
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$primo[["errori"]])
  expect_equal(g$scritte1, 1L)
  expect_length(accessi(g$posta1), 1L)
  expect_equal(g$scritte2, 0L)
  expect_length(accessi(g$posta2), 0L)
  expect_gte(length(g$posta2[["mandate"]]()), 1L)
  expect_equal(esito_di(g$secondo, "1")[["outcome"]], "applied")
  expect_length(g$secondo[["errori"]], 0L)
  expect_equal(g$riga[["applied_seal"]], rif[["applied_seal"]])
})


test_that("un sigillo arrivato al registro senza risposta resta quello vero", {
  # eval
  rif <- riga_di_riferimento()
  g <- due_giri_sul_registro("applied_seal", applica = TRUE)

  # test
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$primo[["errori"]])
  expect_equal(g$scritte1, 1L)
  expect_equal(g$scritte2, 0L)
  expect_length(g$posta2[["mandate"]](), 0L)
  expect_length(g$secondo[["errori"]], 0L)
  expect_equal(g$riga[["applied_seal"]], rif[["applied_seal"]])
})


test_that("un sigillo che il registro non ha ricevuto si scrive al giro dopo", {
  # eval
  rif <- riga_di_riferimento()
  g <- due_giri_sul_registro("applied_seal", applica = FALSE)

  # test
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$primo[["errori"]])
  expect_equal(g$scritte1, 1L)
  expect_equal(g$scritte2, 0L)
  expect_length(accessi(g$posta2), 0L)
  expect_equal(esito_di(g$secondo, "1")[["outcome"]], "applied")
  expect_length(g$secondo[["errori"]], 0L)
  expect_true(nzchar(rif[["applied_seal"]]))
  expect_equal(g$riga[["applied_seal"]], rif[["applied_seal"]])
})


# Un registro che risponde a metadati e righe e poi non risponde piu': il
# caso tipico di un aggiornamento del parco che trattiene le letture.
registro_appeso_dopo_le_righe <- function(dentro) {
  function(data) {
    contenuto <- form_field_value(data[["content"]] %||% "")
    azione <- form_field_value(data[["action"]] %||% "")
    if (identical(contenuto, "metadata") ||
          (identical(contenuto, "record") && identical(azione, "export"))) {
      return(dentro(data))
    }
    scade_ora()
  }
}


test_that("il registro appeso a meta' giro non trattiene il giro", {
  # eval
  vivo <- registro_vivo(record_json(list()))
  istanza <- istanza_che_concede()
  posta1 <- posta_raccolta()
  primo <- giro(
    registro_appeso_dopo_le_righe(vivo), istanza,
    dry_run = FALSE, mailer = posta1[["mailer"]], at = "2026-08-14 03:00"
  )
  scritte1 <- length(scritture())
  posta2 <- posta_raccolta()
  secondo <- giro(
    vivo, istanza, dry_run = FALSE, mailer = posta2[["mailer"]],
    at = "2026-08-14 07:00"
  )

  # test
  # Il giro ritorna, col codice del registro, e nel verso che non concede:
  # senza il log non sa chi ha creato la riga, e non scrive sull'istanza. Il
  # giro dopo, col registro sano, concede una volta sola.
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% primo[["errori"]])
  expect_equal(scritte1, 0L)
  expect_length(accessi(posta1), 0L)
  expect_equal(esito_di(secondo, "1")[["outcome"]], "applied")
  expect_length(scritture(), 1L)
  expect_length(accessi(posta2), 1L)
})



# Il passaggio di proprietario che il campo mostra gia' si registra con due
# scritture (vedi «un passaggio che il campo mostra gia' si registra con due
# scritture»). Qui la prima, il proprietario di oggi, arriva al registro e la
# risposta si perde, oppure il registro la rifiuta come nel test di prima;
# poi un giro sano. `gestori` sono chi gestisce il progetto sull'istanza.
passaggio_in_due_giri <- function(guasto, gestori) {
  vivo <- registro_vivo(
    record_json(utils::modifyList(
      riga_cambiata(owned_by = bruno), list(approved_seal = sigillo_cambiata())
    )),
    storia = list(approvazione(anna), cambio(bruno), esecuzione())
  )
  istanza <- istanza_che_scrive(richiedenti = gestori)
  restano <- 1L
  primo <- giro(function(data) {
    if (identical(form_field_value(data[["action"]]), "import") &&
          restano > 0L) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (length(sent) > 0L && identical(sent[[1L]][["owned_by"]], anna)) {
        restano <<- 0L # nolint: assignment_linter.
        if (identical(guasto, "rifiuta")) {
          return('{"error":"The field owned_by could not be saved"}')
        }
        vivo(data)
        scade_ora()
      }
    }
    vivo(data)
  }, istanza, dry_run = FALSE)
  secondo <- giro(vivo, istanza, dry_run = FALSE, at = "2026-08-14 07:00")
  list(
    primo = primo, esito2 = esito_di(secondo, "1"),
    proprietario = riga_nel_registro(vivo)[["owned_by"]]
  )
}


test_that("un passaggio arrivato a meta' senza risposta si perde come uno rifiutato", { # nolint: line_length_linter.
  for (gestori in list(bruno, c(anna, bruno))) {
    # eval
    scaduto <- passaggio_in_due_giri("scade", gestori)
    rifiutato <- passaggio_in_due_giri("rifiuta", gestori)

    # test
    # Il giro non scrive la seconda scrittura e lo dice nel record, con il
    # codice della porta accanto. Il giro dopo trova nel registro il
    # proprietario di oggi, come dopo un rifiuto, e decide come dopo un
    # rifiuto: il passaggio e' perso, nel verso che non concede.
    expect_true(all(
      c("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE",
        "TRASPORTO_PASSAGGIO_NON_REGISTRATO") %in% scaduto$primo[["errori"]]
    ))
    expect_equal(scaduto$proprietario, anna)
    expect_equal(rifiutato$proprietario, anna)
    expect_equal(scaduto$esito2, rifiutato$esito2)
  }
})


# Il passaggio a una scrittura sola (il campo dice ancora Anna): Bruno ha
# cambiato la riga di Anna, Anna ha approvato, il giro esegue e passa la riga
# a Bruno con l'unica scrittura di `owned_by`. Quella scrittura scade senza
# arrivare, oppure il registro la rifiuta. L'esito e' partito e dice a Bruno
# che la riga e' sua; il passaggio non e' nel log, e il giro dopo non lo
# rifa'. Il record deve dirlo con il codice su cui IT avvisa Bruno.
passaggio_a_una_scrittura <- function(guasto) {
  # La prima importazione che porta `owned_by = bruno` scade senza che il
  # registro la riceva: non e' la scrittura del sigillo ne' dell'esito.
  scade_su_bruno <- function(dentro) {
    restano <- 1L
    function(data) {
      if (identical(form_field_value(data[["action"]]), "import") &&
            restano > 0L) {
        sent <- jsonlite::fromJSON(
          form_field_value(data[["data"]]), simplifyVector = FALSE
        )
        if (length(sent) > 0L && identical(sent[[1L]][["owned_by"]], bruno)) {
          restano <<- 0L # nolint: assignment_linter.
          scade_ora()
        }
      }
      dentro(data)
    }
  }
  vivo <- registro_vivo(
    record_json(utils::modifyList(
      riga_cambiata(), list(approved_seal = sigillo_cambiata())
    )),
    storia = list(approvazione(anna), cambio(bruno), esecuzione())
  )
  registro <- switch(guasto,
    scade = scade_su_bruno(vivo),
    rifiuta = rifiuta_proprietari(vivo)
  )
  esito <- giro(
    registro, istanza_che_scrive(richiedenti = bruno), dry_run = FALSE
  )
  list(esito = esito, proprietario = riga_nel_registro(vivo)[["owned_by"]])
}


test_that("un passaggio a una scrittura sola che scade si dice perso nel record", { # nolint: line_length_linter.
  # eval
  g <- passaggio_a_una_scrittura("scade")

  # test
  expect_equal(as.character(esito_di(g$esito, "1")[["outcome"]]), "applied")
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$esito[["errori"]])
  expect_false(identical(g$proprietario, bruno))
  expect_true("TRASPORTO_PASSAGGIO_NON_REGISTRATO" %in% g$esito[["errori"]])
})


test_that("un passaggio a una scrittura sola rifiutato si dice perso nel record", { # nolint: line_length_linter.
  # eval
  g <- passaggio_a_una_scrittura("rifiuta")

  # test
  expect_equal(as.character(esito_di(g$esito, "1")[["outcome"]]), "applied")
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% g$esito[["errori"]])
  expect_false(identical(g$proprietario, bruno))
  expect_true("TRASPORTO_PASSAGGIO_NON_REGISTRATO" %in% g$esito[["errori"]])
})


test_that("una scrittura dei proprietari senza passaggi che fallisce non dice un passaggio perso", { # nolint: line_length_linter.
  # eval
  # La prima esecuzione scrive il creatore in `owned_by`: nessuno e' passato
  # a nessuno, e il registro rifiuta la scrittura.
  esito <- giro(
    rifiuta_proprietari(registro_doppio(record_json(list(record_id = "1")))),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
  expect_false("TRASPORTO_PASSAGGIO_NON_REGISTRATO" %in% esito[["errori"]])
})


# ---- The identity door and a sealed row that names nobody (RR1, 0.27.0) ----

# Mario's row 1, carried out and sealed by the channel, with a second row
# beside it, as in production, where rows the gate admits make the round
# read the owners' log on every round. Ported from the review of the 0.26.0
# (`revisione-nome/test-zz-revisione-rn1.R`, RN1-q1).
luca_rr1 <- "luca.neri@ubep.unipd.it"

riga_luca_rr1 <- function() {
  list(
    record_id = "2", first_name = "Luca", last_name = "Neri",
    contact_email = "luca.neri@example.org"
  )
}

creata_luca_rr1 <- function() {
  list(
    username = anna, action = "Create record 2", record = "2",
    details = "record_id = '2'"
  )
}

carla_rr1 <- function() {
  graph_user(
    id = "00000000-0000-0000-0000-0000000000c3",
    userPrincipalName = "carla.verdi@ubep.unipd.it",
    givenName = "Carla", surname = "Verdi",
    officeLocation = "carla.verdi@example.org"
  )
}

riga_carla_rr1 <- function() {
  list(
    record_id = "2", first_name = "Carla", last_name = "Verdi",
    contact_email = "carla.verdi@example.org"
  )
}

# Two accounts for Mario's contact: the resolution is `ambiguous`.
ambigua_rr1 <- function(...) {
  directory_doppia(
    graph_user(),
    graph_user(
      id = "00000000-0000-0000-0000-000000000009",
      userPrincipalName = "mario.rossi.2@ubep.unipd.it"
    ),
    ...
  )
}

giro_eseguita_rr1 <- function(seconda, directory,
                              riga = eseguita_row(
                                applied_seal = sigillo_eseguito()
                              ),
                              storia = carried_out(sigillo_eseguito()),
                              creata = creata_da_anna(), ...) {
  giro(
    registro_con_log(
      do.call(record_json, list(riga, seconda)),
      storia = storia,
      creazioni = creazioni_finte(creata, creata_luca_rr1())
    ),
    istanza_doppia(
      list(),
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L),
      noti = luca_rr1
    ),
    directory = directory, dry_run = FALSE, copy_to = "it@example.org", ...
  )
}

identita_della_riga <- function(id) {
  scritte <- identita_scritte()
  if (is.null(scritte)) {
    return(data.frame())
  }
  scritte[as.character(scritte[["record_id"]]) == id, , drop = FALSE]
}


test_that("RN1-q1: accanto a una collisione nuova la porta non scrive la proposta su una riga eseguita", { # nolint: line_length_linter.
  # eval
  # `mario.rossi` on Entra is somebody else's now, and the resolution is a
  # collision with the .2. `pair_change()` does not stop the row, and on
  # the 0.26.0 the door wrote the proposal over the name carried out.
  giro_eseguita_rr1(riga_luca_rr1(), occupata(), mailer = posta_accesa)

  # test
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_null(sigilli_scritti())
  expect_equal(nrow(identita_della_riga("1")), 0L)
})


test_that("RN1-q1-ambigua: accanto a una collisione nuova la porta non svuota il nome di una riga eseguita", { # nolint: line_length_linter.
  # eval
  giro_eseguita_rr1(riga_luca_rr1(), ambigua_rr1(), mailer = posta_accesa)

  # test
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_equal(nrow(identita_della_riga("1")), 0L)
})


test_that("RN1-q1-controllo: accanto a una riga ammessa la porta non scrive la proposta su una riga eseguita", { # nolint: line_length_linter.
  # eval
  giro_eseguita_rr1(
    riga_carla_rr1(), occupata(carla_rr1()), mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 0L)
  expect_equal(nrow(identita_della_riga("1")), 0L)
  # The row beside it is never sealed, and the door writes it as before.
  expect_equal(identita_della_riga("2")[["identity"]], "existing")
})


test_that("su una riga eseguita col nome divergente la porta non svuota il nome (V11-2)", { # nolint: line_length_linter.
  # eval
  # The internal contact is Mario's UPN, and the account that holds it now
  # carries another surname: no verdict, `DATO_NOME_DIVERGENTE`.
  esito <- giro_eseguita_rr1(
    riga_carla_rr1(),
    directory_doppia(
      graph_user(id = "00000000-0000-0000-0000-00000000000b", surname = "Neri"),
      carla_rr1()
    ),
    riga = eseguita_row(
      applied_seal = sigillo_interna(), contact_email = mario
    ),
    storia = carried_out(sigillo_interna()),
    creata = creata_interna(),
    mailer = posta_accesa
  )

  # test
  expect_equal(nrow(identita_della_riga("1")), 0L)
  expect_false(
    "applied" %in% as.character(esito_di(esito, "1")[["outcome"]])
  )
})


test_that("su una rinomina col recapito interno la porta non svuota il nome (V11-3)", { # nolint: line_length_linter.
  # eval
  esito <- giro_eseguita_rr1(
    riga_carla_rr1(),
    directory_doppia(graph_user(userPrincipalName = rinominato), carla_rr1()),
    riga = eseguita_row(
      applied_seal = sigillo_interna(), contact_email = mario
    ),
    storia = carried_out(sigillo_interna()),
    creata = creata_interna(),
    mailer = posta_accesa
  )

  # test
  # On the 0.26.0 the door wrote an empty name and an empty verdict on the
  # row carried out, and the channel moved its seal.
  expect_equal(nrow(identita_della_riga("1")), 0L)
  expect_length(
    Filter(function(req) {
      any(vapply(req[["body"]][["data"]][["requests"]], function(r) {
        identical(as.character(r[["username"]]), mario)
      }, logical(1)))
    }, scritture()),
    0L
  )
})


test_that("la revoca chiusa su una persona assente si scrive ancora, col nome vuoto", { # nolint: line_length_linter.
  # eval
  # A revoked row whose person the tenant no longer holds is closed before
  # any instance is asked, and the door writes the empty name, as before.
  esito <- giro_eseguita_rr1(
    riga_carla_rr1(),
    directory_doppia(carla_rr1()),
    riga = eseguita_row(
      applied_seal = sigillo_eseguito(), request_status = "revoked"
    ),
    storia = c(
      list(cambio(anna, "request_status = 'revoked'")),
      carried_out(sigillo_eseguito())
    ),
    mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito_di(esito, "1")[["outcome"]]), "applied")
  expect_equal(identita_della_riga("1")[["username"]], "")
  expect_equal(identita_della_riga("1")[["identity"]], "absent")
})


# ---- A sealed row whose seal field was emptied (RN2, 0.27.0) ----

# Ported from the review of the 0.26.0 (`revisione-nome/
# test-zz-revisione-nome.R`, RN2). A row the channel carried out and sealed
# (the seal in the log), whose `applied_seal` field an import emptied, with
# the person gone from Entra and the old login still known to REDCap. Step
# 3b picks its candidates by the field, so the row is asked, becomes a
# collision with the .2 and creates nobody: on the 0.26.0 `pair_change()`
# no longer stopped it on the identity changed, and the door wrote the
# proposal on a row carried out.
test_that("RN2: una riga sigillata dal canale col campo svuotato resta sull'identita' cambiata", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    list(applied_seal = ""),
    directory = directory_vuota(),
    istanza = istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, user_rights = 0L),
      noti = mario
    ),
    mailer = posta_accesa, copy_to = "it@example.org"
  )
  scritte <- identita_scritte()

  # test
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    "TRASPORTO_IDENTITA_CAMBIATA"
  )
  expect_false(
    !is.null(scritte) &&
      any(scritte[["username"]] == "mario.rossi.2@ubep.unipd.it")
  )
  expect_length(creazioni(), 0L)
  expect_length(scritture(), 0L)
})



# ---- The row tied to the id of its account on Entra (item 11, 0.27.0) ----

id_a <- "00000000-0000-0000-0000-00000000000a"
id_b <- "00000000-0000-0000-0000-00000000000b"

# The channel's write of the Entra account, as its door makes it.
id_del_canale <- function(id = id_a, record = "1", chi = "svc-canale-ubep",
                          timestamp = "2026-08-12 05:00") {
  list(
    timestamp = timestamp, username = chi,
    action = paste0("Update record (API) ", record), record = record,
    details = paste0("applied_entra_id = '", id, "'")
  )
}

# What the round wrote when it carried the row out with the 0.27.0, newest
# first: the seal, the Entra account, the username.
eseguita_con_id <- function(sigillo, id = id_a, record = "1",
                            username = mario) {
  fatto <- carried_out(sigillo, id = record, username = username)
  c(fatto[1L], list(id_del_canale(id, record)), fatto[2L])
}

# What the register was told about the Entra accounts, as a frame, in the
# order of the writes.
entra_scritti <- function() {
  corpi <- lapply(
    importazioni(c("record_id", "applied_entra_id")), function(req) {
      jsonlite::fromJSON(
        form_field_value(req[["body"]][["data"]][["data"]]),
        simplifyVector = TRUE
      )
    }
  )
  if (length(corpi) == 0L) NULL else do.call(rbind, corpi)
}

# Mario's account, the one carried out, born before the seal.
mario_a <- function(...) graph_user(id = id_a, ...)

# Another account under Mario's name, born after the seal.
mario_b <- function(...) {
  graph_user(id = id_b, createdDateTime = "2026-09-01T08:00:00Z", ...)
}

# Mario's row carried out with its Entra account, changed by `cambi`;
# `storia` is what people wrote after the execution, newest first.
giro_entra <- function(directory, cambi = list(), storia = list(),
                       eseguito = eseguita_con_id(sigillo_eseguito()),
                       istanza = istanza_che_scrive(), ...) {
  riga <- utils::modifyList(
    eseguita_row(applied_seal = sigillo_eseguito(), applied_entra_id = id_a),
    cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, eseguito),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza, directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", ...
  )
}

# The same row with the internal contact, Mario's UPN.
giro_entra_interna <- function(directory, ...) {
  riga <- eseguita_row(
    applied_seal = sigillo_interna(), contact_email = mario,
    applied_entra_id = id_a
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = eseguita_con_id(sigillo_interna()),
      creazioni = creazioni_finte(creata_interna())
    ),
    istanza_che_scrive(), directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", ...
  )
}

dettaglio_uno <- function(esito) {
  as.character(esito[["esiti"]][["outcome_detail"]])
}

# Every write the round asked of an instance for this username.
scritture_per <- function(nome) {
  Filter(function(req) {
    any(vapply(req[["body"]][["data"]][["requests"]], function(r) {
      identical(as.character(r[["username"]]), nome)
    }, logical(1)))
  }, scritture())
}


test_that("un nome ridato a un account con gli stessi nome e cognome ferma la riga (V11-1)", { # nolint: line_length_linter.
  # eval
  # The internal contact is the name carried out, and the new holder of the
  # name has Mario's first and last name: the resolution sees nothing.
  posta <- posta_raccolta()
  esito <- giro_entra_interna(
    directory_doppia(mario_b()), mailer = posta[["mailer"]]
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_length(scritture(), 0L)
  expect_null(identita_scritte())
  expect_null(sigilli_scritti())
  expect_null(entra_scritti())
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
})


test_that("un nome ridato a un account con un altro cognome ferma la riga per IT (V11-2)", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra_interna(
    directory_doppia(mario_b(surname = "Neri")), mailer = posta_accesa
  )

  # test
  # The 0.26.0 stopped it on DATO_NOME_DIVERGENTE, a code for the referent
  # that the referent cannot correct.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(identita_scritte())
})


test_that("un nome ridato col recapito esterno ferma la riga e non scrive la proposta (V11-4)", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(
    directory_doppia(mario_b(
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(identita_scritte())
  expect_length(creazioni(), 0L)
})


test_that("un account rinominato col recapito esterno ferma la riga sulla rinomina", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_entra(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    mailer = posta[["mailer"]]
  )

  # test
  # The 0.26.0 said TRASPORTO_IDENTITA_CAMBIATA; the identifier says what
  # happened, and the message names the new username.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
  expect_length(scritture(), 0L)
  expect_null(identita_scritte())
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(
    corpo, paste0("ora ha un altro nome utente su Entra, ", rinominato, "."),
    fixed = TRUE
  )
  expect_match(
    corpo, paste0("now has another username on Entra, ", rinominato, "."),
    fixed = TRUE
  )
})


test_that("un account rinominato col recapito interno ferma la riga sulla rinomina (V11-3)", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra_interna(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    mailer = posta_accesa
  )

  # test
  # The 0.26.0 said DATO_RECAPITO_INTERNO_INESISTENTE, and the door emptied
  # the name and the verdict of the row carried out.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
  expect_null(identita_scritte())
})


test_that("un account ripristinato con lo stesso id e lo stesso nome resta eseguito", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(directory_doppia(mario_a()), mailer = posta_accesa)

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_null(entra_scritti())
})


test_that("un account cancellato e non ridato resta sull'identita' cambiata", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(directory_vuota(), mailer = posta_accesa)

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(creazioni(), 0L)
})


test_that("la revoca di una riga col nome ridato revoca il nome eseguito (V11-5)", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(
    directory_doppia(mario_b()),
    cambi = list(request_status = "revoked"),
    storia = list(cambio(anna, "request_status = 'revoked'")),
    istanza = istanza_che_revoca(), mailer = posta_accesa
  )

  # test
  # Decided on 2026-11-12: the revocation of a name given again is carried
  # out, on the name carried out, by the item 12.
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(revocati(), mario)
})


test_that("la revoca di un account rinominato con l'id creduto revoca il nome eseguito (V11-6)", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    cambi = list(request_status = "revoked"),
    storia = list(cambio(anna, "request_status = 'revoked'")),
    istanza = istanza_che_revoca(), mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_equal(revocati(), mario)
  expect_false(rinominato %in% chiesti_allo_stato())
})


test_that("un'istanza cambiata dal referente prevale sul nome ridato", {
  # eval
  esito <- giro_entra(
    directory_doppia(mario_b()),
    cambi = list(server = "edc12"),
    storia = list(cambio(anna, "server = 'edc12'")),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "DATO_COPPIA_CAMBIATA")
})


# A row carried out with its Entra account, then revoked while its person was
# gone from Entra: the round closed it `applied`/`absent` without asking the
# instance, wrote the name empty and sealed the revoked version under the
# empty name. Then Anna set it back to `active` (item 14 of the review of the
# limits, 0.28.0).
sigillo_chiusa_assente <- request_seal(riga_come_registro(
  record_id = "1", username = "", identity = "absent",
  request_status = "revoked"
))

# What that round wrote, above Anna's revocation and the execution.
storia_chiusa_assente <- function() {
  c(
    list(
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = paste0(
             "applied_seal = '", sigillo_chiusa_assente,
             "', seal_state = 'intact'"
           )),
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = "applied_as = 'absent'"),
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = "username = '', identity = 'absent'"),
      cambio(anna, "request_status = 'revoked'", timestamp = "2026-08-14 02:45")
    ),
    eseguita_con_id(sigillo_eseguito())
  )
}

giro_chiusa_assente <- function(directory, istanza, stato = "active", ...) {
  riga <- eseguita_row(
    applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
    username = "", identity = "absent", applied_as = "absent",
    request_status = stato
  )
  storia <- storia_chiusa_assente()
  if (identical(stato, "active")) {
    storia <- c(
      list(cambio(anna, "request_status = 'active'",
                  timestamp = "2026-08-15 10:00")),
      storia
    )
  }
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza, directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", ...
  )
}


test_that("una riga chiusa su una persona assente e riattivata non concede al nome ridato", { # nolint: line_length_linter.
  # eval
  esito <- giro_chiusa_assente(
    directory_doppia(mario_b()), istanza_che_scrive(), mailer = posta_accesa
  )

  # test
  # The last seal names nobody, and the 0.27.0 skipped the check of the id
  # and granted the name now held by id_b. The name to check is the last one
  # the channel granted on the row.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_length(scritture_per(mario), 0L)
  expect_null(identita_scritte())
  expect_null(entra_scritti())
})


test_that("una riga chiusa su una persona assente e riattivata con la persona ancora assente non crea", { # nolint: line_length_linter.
  # eval
  esito <- giro_chiusa_assente(
    directory_vuota(),
    istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L),
      noti = mario
    ),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(creazioni(), 0L)
  expect_length(scritture(), 0L)
})


test_that("una riga chiusa su una persona assente e riattivata con l'account ripristinato concede", { # nolint: line_length_linter.
  # eval
  esito <- giro_chiusa_assente(
    directory_doppia(mario_a()), istanza_che_scrive(), mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_length(scritture_per(mario), 1L)
})


test_that("una riga chiusa su una persona assente e rimasta revocata non si ferma sul nome ridato", { # nolint: line_length_linter.
  # eval
  esito <- giro_chiusa_assente(
    directory_doppia(mario_b()), istanza_che_revoca(), stato = "revoked",
    mailer = posta_accesa
  )

  # test
  # The check of the name granted is for a row that would grant: on a row
  # closed long ago a stop would bring an outcome and a copy to IT on every
  # row closed that way. What the round does with it is the 0.27.0's.
  expect_equal(dettaglio_uno(esito), "")
})


test_that("una riga chiusa su una persona assente e rimasta revocata non si ferma sull'account dell'id rinominato", { # nolint: line_length_linter.
  # eval
  # V1 of the review: the account of the identifier back on Entra under
  # another name. Read as reopened, the row would stop on
  # TRASPORTO_ACCOUNT_RINOMINATO, with an outcome and a copy to IT for every
  # row closed that way.
  esito <- giro_chiusa_assente(
    directory_doppia(mario_a(
      userPrincipalName = "mario.neri@ubep.unipd.it", surname = "Neri"
    )),
    istanza_che_revoca(), stato = "revoked", mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "")
})


test_that("una riga eseguita e sigillata che nessuno ha cambiato resta applied, con l'id e senza", { # nolint: line_length_linter.
  # eval
  con_id <- giro_entra(directory_doppia(mario_a()), mailer = posta_accesa)
  senza_id <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(), applied_entra_id = ""
      ))),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_a()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa
  )

  # test
  # The rows the check of item 14 must not touch: a last seal that names
  # the person.
  expect_equal(as.character(con_id[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(con_id), "")
  expect_equal(as.character(senza_id[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(senza_id), "")
  expect_equal(entra_scritti()[["applied_entra_id"]], id_a)
})


# ---- The closed row: judged on the last name granted (item 14, 0.29.0) ----

# A closed row is one whose last seal by the channel is the closure's, under
# the empty name: revoked while its person was gone from Entra. Set back to
# active, it is judged on the last name the channel granted on it,
# `log_granted_names()`; without `applied_entra_id` the guard of
# `entra_fill()` dates the account from the first execution of that name,
# across the closure. Where the guard or the log cannot say, the row stops
# on TRASPORTO_IDENTITA_CAMBIATA with a paragraph of its own.

# The same closure on a row carried out before `applied_entra_id` existed:
# no identifier, in the field or in the log. `cambi` changes the row as the
# register holds it, and `riattivazione` is what Anna's reopening wrote.
giro_chiusa_senza_id <- function(directory, cambi = list(),
                                 riattivazione = "request_status = 'active'",
                                 istanza = istanza_che_scrive(), ...) {
  riga <- utils::modifyList(
    eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = "",
      username = "", identity = "absent", applied_as = "absent",
      request_status = "active"
    ),
    cambi
  )
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        list(cambio(anna, riattivazione, timestamp = "2026-08-15 10:00")),
        storia_chiusa_assente()[1:4],
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza, directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", ...
  )
}

# The closed row rewritten by Anna on another person, Giulia, who exists on
# Entra; `stato` is what she left the row asking for. With the identifier
# of Mario's account or without it.
giulia_scritta <- paste0(
  "first_name = 'Giulia', last_name = 'Verdi', ",
  "contact_email = 'giulia.verdi@example.org'"
)
giulia_upn <- "giulia.verdi@ubep.unipd.it"
storia_chiusa_su_giulia <- function(con_id = TRUE, stato = "active") {
  chiusura <- if (con_id) {
    storia_chiusa_assente()
  } else {
    c(storia_chiusa_assente()[1:4], carried_out(sigillo_eseguito()))
  }
  scritta <- list(cambio(anna, giulia_scritta, timestamp = "2026-08-15 10:00"))
  if (identical(stato, "active")) {
    scritta <- c(
      list(cambio(anna, "request_status = 'active'",
                  timestamp = "2026-08-15 10:01")),
      scritta
    )
  }
  c(scritta, chiusura)
}
riga_chiusa_su_giulia <- function(con_id = TRUE, stato = "active") {
  eseguita_row(
    applied_seal = sigillo_chiusa_assente,
    applied_entra_id = if (con_id) id_a else "",
    username = "", identity = "absent", applied_as = "absent",
    request_status = stato,
    first_name = "Giulia", last_name = "Verdi",
    contact_email = "giulia.verdi@example.org"
  )
}
giro_chiusa_su_giulia <- function(directory, con_id = TRUE, stato = "active",
                                  storia = list(),
                                  istanza = istanza_che_scrive(), ...) {
  giro(
    registro_con_log(
      do.call(record_json, list(riga_chiusa_su_giulia(con_id, stato))),
      storia = c(storia, storia_chiusa_su_giulia(con_id)),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza, directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", ...
  )
}

# An instance where Mario and Giulia both have an access to project 9003,
# Giulia's from a request of her own.
istanza_con_giulia <- function() {
  istanza_doppia(
    list(username = anna, user_rights = 1L),
    list(username = mario, role_name = "data entry", user_rights = 0L),
    list(username = giulia_upn, role_name = "data entry", user_rights = 0L)
  )
}

# The words of the paragraph of the reopened row the guard could not judge.
paragrafo_riattivata <- paste0(
  "chiusa quando la persona non era pi\u00f9 su Entra, \u00e8 stata riattivata"
)
paragraph_reopened <- paste0(
  "closed when the person was no longer on Entra, was set back to active"
)
# The sentence of an entry on a reassigned name that the round marks as a
# closed row set back to active (`closed_reopened`), in each language.
revoca_riattivata_it <- paste0(
  "Su questa richiesta, riattivata dopo la chiusura, la revoca ",
  "pu\u00f2 non togliere l'accesso: lo toglie IT."
)
revoca_riattivata_en <- paste0(
  "On this request, set back to active after its closure, the ",
  "revocation may not remove the access: IT removes it."
)


test_that("una riga senza id chiusa su una persona assente e riattivata non concede al nome ridato (T1)", { # nolint: line_length_linter.
  # eval
  # R1 of the review of the limits. The last seal names nobody, and the
  # 0.28.0 skipped the check and granted the name now held by an account
  # born after its first execution. The name granted goes to the guard of
  # the fill, which dates the account from that execution.
  posta <- posta_raccolta()
  esito <- giro_chiusa_senza_id(
    directory_doppia(mario_b()), mailer = posta[["mailer"]]
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_null(identita_scritte())
  expect_null(entra_scritti())
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  # The name carried out is in the register, not in the entry (task 3 of
  # the 0.32.0); the entry is the one of a reassigned name on a closed row
  # set back to active, which the round tells the mail.
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "il nome utente a cui il canale aveva dato l'accesso ora \u00e8 di un ",
      "altro account su Entra"
    ),
    fixed = TRUE
  )
  expect_match(mandate[[1L]][["body"]], revoca_riattivata_it, fixed = TRUE)
})


test_that("una riga senza id chiusa su una persona assente e riattivata con l'account di prima concede e scrive l'id (T2)", { # nolint: line_length_linter.
  # eval
  # The cost of R1, V3 of the verification of the limits: the account of
  # then, born before the first execution, passes the guard, with a change
  # of role written together with the reopening. The identifier is written
  # in the same round, not at the next one with a guard dated from the
  # reopening.
  esito <- giro_chiusa_senza_id(
    directory_doppia(mario_a()),
    cambi = list(role_name = "read only"),
    riattivazione = "request_status = 'active', role_name = 'read only'",
    mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_length(scritture_per(mario), 1L)
  expect_equal(entra_scritti()[["applied_entra_id"]], id_a)
})


test_that("una riga senza id concessa di nuovo dopo una chiusura su una persona assente non prende l'id del nuovo titolare (T3)", { # nolint: line_length_linter.
  # eval
  # R1b of the review: the row granted again to the name by a version
  # before this one, and sealed under it. The guard of the fill dated the
  # account from the reopening, since the closure ended the run of
  # executions of the name, and wrote id_b as the account of the row.
  canale <- function(ts, details) {
    list(timestamp = ts, username = "svc-canale-ubep",
         action = "Update record (API) 1", record = "1", details = details)
  }
  storia <- c(
    list(
      canale("2026-09-10 05:00", paste0(
        "applied_seal = '", sigillo_eseguito(), "', seal_state = 'intact'"
      )),
      canale("2026-09-10 05:00", paste0(
        "username = '", mario, "', identity = 'existing'"
      )),
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-09-09 10:00")
    ),
    storia_chiusa_assente()[1:4],
    carried_out(sigillo_eseguito())
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(), applied_entra_id = ""
      ))),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-09-10 09:00"
  )

  # test
  expect_null(entra_scritti())
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
})


test_that("una riga chiusa su una persona assente, riscritta su un'altra persona e riattivata non concede, con l'id e senza (T4)", { # nolint: line_length_linter.
  # eval
  # R2 of the review: a row carried out does not change its person (decided
  # on 2026-11-09), also when its last seal is the closure's.
  con_id <- giro_chiusa_su_giulia(
    directory_doppia(giulia), mailer = posta_accesa
  )
  scritte_con_id <- scritture()
  senza_id <- giro_chiusa_su_giulia(
    directory_doppia(giulia), con_id = FALSE, mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(con_id), "DATO_COPPIA_CAMBIATA")
  expect_length(scritte_con_id, 0L)
  expect_equal(dettaglio_uno(senza_id), "DATO_COPPIA_CAMBIATA")
  expect_length(scritture(), 0L)
})


test_that("una riga chiusa, riscritta su un'altra persona e col nome ridato dice il cambio della coppia, con l'id e senza (T5)", { # nolint: line_length_linter.
  # eval
  # R2b of the review: the person written is the referent's to undo, and
  # the pair comes before the account.
  con_id <- giro_chiusa_su_giulia(
    directory_doppia(giulia, mario_b()), mailer = posta_accesa
  )
  scritte_con_id <- scritture()
  senza_id <- giro_chiusa_su_giulia(
    directory_doppia(giulia, mario_b()), con_id = FALSE, mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(con_id), "DATO_COPPIA_CAMBIATA")
  expect_length(scritte_con_id, 0L)
  expect_equal(dettaglio_uno(senza_id), "DATO_COPPIA_CAMBIATA")
  expect_length(scritture(), 0L)
})


test_that("sulla riga riattivata sul nome ridato il giro stabilisce come eseguito il nome concesso (T6)", { # nolint: line_length_linter.
  # eval
  # M1 of the review: the name carried out came from the last seal, the
  # closure's, empty, and the message said "non noto" to IT, who has to look
  # the name up on Entra. The round now takes the last name granted; since
  # the 0.32.0 the entry does not print it, so the test reads what the round
  # settles, `executed_username`.
  identified <- identified_del_giro()
  posta <- posta_raccolta()
  esito <- giro_chiusa_assente(
    directory_doppia(mario_b()), istanza_che_scrive(),
    mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_equal(stabilito(identified(), "executed_username"), mario)
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  # The entry names the case, and says nothing is unknown.
  corpo <- mandate[[1L]][["body"]]
  expect_match(
    corpo, "ora \u00e8 di un altro account su Entra", fixed = TRUE
  )
  expect_match(corpo, "now belongs to another account on Entra", fixed = TRUE)
  expect_false(grepl("non noto", corpo, fixed = TRUE))
})


test_that("la mail della riga riattivata sul nome ridato dice che la revoca puo' non togliere l'accesso, con l'id e senza (decisione 23)", { # nolint: line_length_linter.
  # eval
  # Revoked, the reactivated row goes back to the empty name of the closure
  # and may not take the access off (SOP 00.07, section 4.5): the round says
  # to the message that the row is the closed one set back to active.
  corpi <- lapply(
    list(
      function(mailer) {
        giro_chiusa_assente(
          directory_doppia(mario_b()), istanza_che_scrive(), mailer = mailer
        )
      },
      function(mailer) {
        giro_chiusa_senza_id(directory_doppia(mario_b()), mailer = mailer)
      }
    ),
    function(un_giro) {
      posta <- posta_raccolta()
      esito <- un_giro(posta[["mailer"]])
      expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
      posta[["mandate"]]()[[1L]][["body"]]
    }
  )

  # test
  for (corpo in corpi) {
    expect_match(corpo, revoca_riattivata_it, fixed = TRUE)
    expect_match(corpo, revoca_riattivata_en, fixed = TRUE)
  }
})


test_that("la mail del nome ridato su una riga mai chiusa dice che la revoca toglie l'accesso (decisione 23)", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_entra_interna(
    directory_doppia(mario_b()), mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(
    corpo,
    paste0(
      "porta solo Requested state a revoked, perch\u00e9 con quel nome ",
      "l'accesso ora \u00e8 di un altro account"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    "only set Requested state to revoked, since with that name the access now belongs", # nolint: line_length_linter.
    fixed = TRUE
  )
  expect_false(grepl(revoca_riattivata_it, corpo, fixed = TRUE))
  expect_false(grepl(revoca_riattivata_en, corpo, fixed = TRUE))
})


test_that("la riga chiusa, riscritta su un'altra persona e riattivata resta ferma anche revocata senza riportare i campi (T7)", { # nolint: line_length_linter.
  # eval
  # V2 of the verification of the limits. First round: the stop on the
  # pair, whose message has to say that a revocation with the fields not
  # set back stays stopped. Second round, revoked that way: the name carried
  # out was empty again, the rule of the pair saw no person, and the round
  # revoked Giulia, whom the row never served.
  posta <- posta_raccolta()
  primo <- giro_chiusa_su_giulia(
    directory_doppia(giulia), mailer = posta[["mailer"]]
  )
  scritte_primo <- scritture()
  corpo_primo <- posta[["mandate"]]()[[1L]][["body"]]
  posta2 <- posta_raccolta()
  secondo <- giro_chiusa_su_giulia(
    directory_doppia(giulia), stato = "revoked",
    storia = list(
      cambio(anna, "request_status = 'revoked'",
             timestamp = "2026-08-16 09:00"),
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-08-15 10:01")
    ),
    istanza = istanza_con_giulia(), mailer = posta2[["mailer"]],
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(primo), "DATO_COPPIA_CAMBIATA")
  expect_length(scritte_primo, 0L)
  expect_match(
    corpo_primo,
    "Revocata senza riportare i campi, la richiesta resta ferma.",
    fixed = TRUE
  )
  expect_match(
    corpo_primo,
    "Revoked without setting the fields back, the request stays stopped.",
    fixed = TRUE
  )
  expect_match(corpo_primo, paste0("per ", mario, ")"), fixed = TRUE)
  expect_equal(dettaglio_uno(secondo), "DATO_COPPIA_CAMBIATA")
  expect_false(giulia_upn %in% revocati())
  expect_length(scritture_per(giulia_upn), 0L)
  expect_length(scritture(), 0L)
  corpo_secondo <- posta2[["mandate"]]()[[1L]][["body"]]
  expect_match(corpo_secondo, paste0("per ", mario, ")"), fixed = TRUE)
  expect_match(corpo_secondo, "la richiesta resta ferma.", fixed = TRUE)
})


test_that("la riga chiusa e riscritta su un'altra persona mentre e' revocata non revoca la persona scritta (T8)", { # nolint: line_length_linter.
  # eval
  # V2 without the reopening, a defect of the 0.27.0 already: the person
  # rewritten on the closed row while it stays revoked. The round revoked
  # Giulia, whom the row never served.
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga_chiusa_su_giulia(stato = "revoked"))),
      storia = storia_chiusa_su_giulia(stato = "revoked"),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_con_giulia(), directory = directory_doppia(giulia),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta[["mailer"]],
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(esito), "DATO_COPPIA_CAMBIATA")
  expect_false(giulia_upn %in% revocati())
  expect_length(scritture(), 0L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(corpo, paste0("per ", mario, ")"), fixed = TRUE)
  expect_match(corpo, "la richiesta resta ferma.", fixed = TRUE)
})


# V4 of the verification: a version the log does not verify. `&amp;` for `&`
# is a form `log_value_as_register()` does not read back, so a version that
# goes through such a value is not rebuilt and its seal does not verify.
sigillo_chiusa_qc <- request_seal(riga_come_registro(
  record_id = "1", username = "", identity = "absent",
  request_status = "revoked", role_name = "data entry & qc"
))
storia_chiusa_qc <- function(sotto) {
  canale <- function(details) {
    list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
         action = "Update record (API) 1", record = "1", details = details)
  }
  c(
    list(
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-08-15 10:00"),
      canale(paste0(
        "applied_seal = '", sigillo_chiusa_qc, "', seal_state = 'intact'"
      )),
      canale("applied_as = 'absent'"),
      canale("username = '', identity = 'absent'"),
      cambio(anna, "request_status = 'revoked', role_name = 'data entry &amp; qc'", # nolint: line_length_linter.
             timestamp = "2026-08-14 02:45")
    ),
    sotto
  )
}


# The closed row of V4a: the version granted verifies, the closure does not
# (Anna changed the role as well when she revoked).
giro_chiusa_qc <- function(id, sotto) {
  giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_qc, applied_entra_id = id,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "active", role_name = "data entry & qc"
      ))),
      storia = storia_chiusa_qc(sotto),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa
  )
}


test_that("una riga chiusa con la chiusura non verificata e riattivata non concede al nome ridato, con l'id (T9)", { # nolint: line_length_linter.
  # eval
  # V4a: the name granted is verified by its own seal, and is the name
  # carried out even though the version of the closure is not certain.
  esito <- giro_chiusa_qc(id_a, eseguita_con_id(sigillo_eseguito()))

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_length(scritture(), 0L)
})


test_that("una riga chiusa con la chiusura non verificata e riattivata non concede al nome ridato, senza id (T9)", { # nolint: line_length_linter.
  # eval
  # V4a without the identifier: the name granted goes to the guard of the
  # fill, as on a closure verified.
  esito <- giro_chiusa_qc("", carried_out(sigillo_eseguito()))

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_length(scritture(), 0L)
  expect_null(entra_scritti())
})


test_that("una riga chiusa e riattivata con la concessione non verificata si ferma per IT (T10)", { # nolint: line_length_linter.
  # eval
  # V4b: the closure verifies, the version granted does not (the role of the
  # creation is in the log as "data entry &amp; qc"). No name granted, two
  # executions in the row's life: the row granted somebody, and the log does
  # not say whom.
  sigillo_qc <- request_seal(riga_come_registro(
    record_id = "1", username = mario, role_name = "data entry & qc"
  ))
  sigillo_chiusa_ro <- request_seal(riga_come_registro(
    record_id = "1", username = "", identity = "absent",
    request_status = "revoked", role_name = "read only"
  ))
  canale <- function(details) {
    list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
         action = "Update record (API) 1", record = "1", details = details)
  }
  storia <- c(
    list(
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-08-15 10:00"),
      canale(paste0(
        "applied_seal = '", sigillo_chiusa_ro, "', seal_state = 'intact'"
      )),
      canale("applied_as = 'absent'"),
      canale("username = '', identity = 'absent'"),
      cambio(anna, "request_status = 'revoked', role_name = 'read only'",
             timestamp = "2026-08-14 02:45")
    ),
    eseguita_con_id(sigillo_qc)
  )
  creazione <- creata_da_anna(details = paste0(
    "record_id = '1', server = 'edc10', project_id = '9003', ",
    "first_name = 'Mario', last_name = 'Rossi', ",
    "contact_email = 'mario.rossi@example.org', ",
    "role_name = 'data entry &amp; qc', request_status = 'active'"
  ))
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_ro, applied_entra_id = id_a,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "active", role_name = "read only"
      ))),
      storia = storia,
      creazioni = creazioni_finte(creazione)
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_null(identita_scritte())
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  expect_match(mandate[[1L]][["body"]], paragrafo_riattivata, fixed = TRUE)
  expect_match(mandate[[1L]][["body"]], paragraph_reopened, fixed = TRUE)
})


test_that("una riga chiusa e riattivata con l'id scritto senza autore si ferma per IT (T11)", { # nolint: line_length_linter.
  # eval
  # V4c: the log does not say who wrote `applied_entra_id`
  # (`log_channel_entra_id()` gives NA), and the round left the check
  # before the stop.
  storia <- c(
    list(cambio(anna, "request_status = 'active'",
                timestamp = "2026-08-15 10:00")),
    storia_chiusa_assente()[1:4],
    list(id_del_canale(id_a, chi = "", timestamp = "2026-08-13 05:00")),
    carried_out(sigillo_eseguito())
  )
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "active"
      ))),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(scritture(), 0L)
  expect_null(entra_scritti())
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  # The name carried out stays in the register (task 3 of the 0.32.0); the
  # entry sends the referent to revoke and file anew.
  expect_match(corpo, paragrafo_riattivata, fixed = TRUE)
  expect_match(
    corpo,
    "Non cambiare gli altri campi: porta solo Requested state a revoked. Poi compila una richiesta", # nolint: line_length_linter.
    fixed = TRUE
  )
})


test_that("una riga senza id riattivata col titolare del nome nato in una data illeggibile si ferma per IT (T12)", { # nolint: line_length_linter.
  # eval
  # The guard cannot decide: one account holds the name, and its
  # `createdDateTime` does not read. The 0.28.0 granted it.
  posta <- posta_raccolta()
  esito <- giro_chiusa_senza_id(
    directory_doppia(graph_user(id = id_b, createdDateTime = "ieri")),
    mailer = posta[["mailer"]]
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(scritture(), 0L)
  expect_null(entra_scritti())
  expect_null(identita_scritte())
  mandate <- posta[["mandate"]]()
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  expect_match(mandate[[1L]][["body"]], paragrafo_riattivata, fixed = TRUE)
  expect_false(grepl("non serve modificare", mandate[[1L]][["body"]]))
  # One way out (RV11): revoke and file anew, not "it starts again".
  expect_false(grepl("riparte da sola", mandate[[1L]][["body"]], fixed = TRUE))
  expect_match(
    mandate[[1L]][["body"]],
    paste0(
      "Non cambiare gli altri campi: porta solo Requested state a revoked. ",
      "Poi compila una richiesta nuova."
    ),
    fixed = TRUE
  )
})


test_that("la riga chiusa riattivata con due concessioni nel log concede al nome concesso piu' recente (G1)", { # nolint: line_length_linter.
  # eval
  # V1 of the verification: the row carried out first for mario.vecchio
  # (the name of then of the same account), then for Mario with id_a;
  # closed on the absent person; set back to active with A restored. The
  # old name was given again to another account, C.
  vecchio <- "mario.vecchio@ubep.unipd.it"
  sigillo_vecchio <- request_seal(riga_come_registro(
    record_id = "1", username = vecchio
  ))
  canale <- function(details) {
    list(timestamp = "2026-08-01 05:00", username = "svc-canale-ubep",
         action = "Update record (API) 1", record = "1", details = details)
  }
  storia <- c(
    list(cambio(anna, "request_status = 'active'",
                timestamp = "2026-08-15 10:00")),
    storia_chiusa_assente()[1:4],
    eseguita_con_id(sigillo_eseguito()),
    list(
      canale(paste0(
        "applied_seal = '", sigillo_vecchio, "', seal_state = 'intact'"
      )),
      canale(paste0("username = '", vecchio, "', identity = 'existing'"))
    )
  )
  marco <- graph_user(
    id = "00000000-0000-0000-0000-00000000000c",
    userPrincipalName = vecchio, givenName = "Marco", surname = "Vecchio",
    officeLocation = "marco.vecchio@example.org"
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "active"
      ))),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_a(), marco),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "")
  expect_length(scritture_per(mario), 1L)
  expect_length(scritture_per(vecchio), 0L)
})


test_that("una riga chiusa su una persona assente e rimasta revocata col nome ridato revoca il nome risolto e non si ferma (G3)", { # nolint: line_length_linter.
  # eval
  # Already so on the 0.27.0, in the direction that takes away: the round
  # revokes the name resolved, the login the new holder inherited.
  esito <- giro_chiusa_assente(
    directory_doppia(mario_b()), istanza_che_revoca(), stato = "revoked",
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "")
  expect_equal(revocati(), mario)
})


test_that("una riga chiusa e riattivata con la persona ancora assente si ferma col testo di sempre (G4)", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_chiusa_assente(
    directory_vuota(),
    istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L),
      noti = mario
    ),
    mailer = posta[["mailer"]]
  )

  # test
  # Nobody holds the name: the guard has nothing to say, and the rule of the
  # pair sees a person to create on a row carried out.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(creazioni(), 0L)
  expect_length(scritture(), 0L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_false(grepl(paragrafo_riattivata, corpo, fixed = TRUE))
  expect_match(
    corpo,
    paste0(
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso (rinominato, cancellato, o con un altro ",
      "nome o cognome): IT verifica l'account"
    ),
    fixed = TRUE
  )
})


test_that("una riga chiusa e riattivata con l'id scritto senza autore e la persona assente si ferma, e la mail non dice che la riga tiene la coppia (RV1)", { # nolint: line_length_linter.
  # eval
  # V4c with nobody on Entra: the round stops the row before it looks at the
  # directory. Revoked, the row closes again and holds no pair (the next
  # test), so the message gives IT no old row to delete.
  storia <- c(
    list(cambio(anna, "request_status = 'active'",
                timestamp = "2026-08-15 10:00")),
    storia_chiusa_assente()[1:4],
    list(id_del_canale(id_a, chi = "", timestamp = "2026-08-13 05:00")),
    carried_out(sigillo_eseguito())
  )
  riga <- eseguita_row(
    applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
    username = "", identity = "absent", applied_as = "absent",
    request_status = "active"
  )
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L),
      noti = mario
    ),
    directory = directory_vuota(), dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta[["mailer"]]
  )
  # The round after: Anna revoked row 1 and filed the new request 2.
  secondo <- giro(
    registro_con_log(
      record_json(
        utils::modifyList(riga, list(request_status = "revoked")),
        list(record_id = "2", owned_by = "")
      ),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'",
                    timestamp = "2026-08-16 09:00")),
        storia
      ),
      creazioni = creazioni_finte(
        creata_da_anna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_che_scrive(), directory = directory_vuota(), dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(creazioni(), 1L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(corpo, paragrafo_riattivata, fixed = TRUE)
  expect_false(grepl("removes the old login", corpo, fixed = TRUE))
  # With no account found the entry asks for a revocation and a new
  # request, and does not say IT removes an old login or an old request.
  expect_match(
    corpo,
    "Poi compila una richiesta nuova. IT verifica l'account.\n",
    fixed = TRUE
  )
  expect_false(grepl("toglie il vecchio login", corpo, fixed = TRUE))
  # What the message says: the old row holds no pair, and the new request
  # creates the person.
  expect_equal(esito_di(secondo, "1")[["detail"]], "")
  expect_equal(esito_di(secondo, "2")[["outcome"]], "pending")
  expect_false(identical(
    esito_di(secondo, "2")[["detail"]], "DATO_COPPIA_DUPLICATA"
  ))
})


test_that("la mail della riga chiusa e rimasta revocata, ferma sull'istanza cambiata, nomina il nome concesso (RV2)", { # nolint: line_length_linter.
  # eval
  # M1 of the design: the message of every stop of the closed row names the
  # name the channel granted on it, not "unknown". The rule of the pair is
  # as before: the row stops on its pair and revokes nobody.
  posta <- posta_raccolta()
  riga <- eseguita_row(
    applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
    username = "", identity = "absent", applied_as = "absent",
    request_status = "revoked", server = "edc12"
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(
        list(cambio(anna, "server = 'edc12'", timestamp = "2026-08-16 09:00")),
        storia_chiusa_assente()
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(), directory = directory_vuota(), dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta[["mailer"]],
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(esito), "DATO_COPPIA_CAMBIATA")
  expect_length(revocati(), 0L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(corpo, paste0("per ", mario, ")"), fixed = TRUE)
  expect_match(corpo, paste0("for ", mario, ")"), fixed = TRUE)
  expect_false(grepl("per non noto", corpo, fixed = TRUE))
})


test_that("una riga senza id chiusa su una persona assente e riattivata con la persona ancora assente si ferma col testo di sempre", { # nolint: line_length_linter.
  # eval
  # G4 without the identifier: nobody holds the name, and the guard of the
  # fill has nothing to say, so the row is not one the round could not judge.
  posta <- posta_raccolta()
  esito <- giro_chiusa_senza_id(
    directory_vuota(),
    istanza = istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, role_name = "data entry",
           user_rights = 0L),
      noti = mario
    ),
    mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(creazioni(), 0L)
  expect_length(scritture(), 0L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_false(grepl(paragrafo_riattivata, corpo, fixed = TRUE))
  expect_match(
    corpo,
    paste0(
      "su Entra il suo account non corrisponde pi\u00f9 a quello a cui il ",
      "canale aveva dato l'accesso (rinominato, cancellato, o con un altro ",
      "nome o cognome): IT verifica l'account"
    ),
    fixed = TRUE
  )
})


test_that("la riga chiusa e riattivata con l'id, ferma su un altro account trovato, dice che il vecchio login lo toglie IT (RV9)", { # nolint: line_length_linter.
  # eval
  # Nobody holds mario.rossi@ any more and the identifier of A is not in the
  # sweep; the resolution finds Mario Rossi under another name.
  posta <- posta_raccolta()
  altro <- graph_user(
    id = "00000000-0000-0000-0000-00000000000d",
    userPrincipalName = "mario.rossi2@ubep.unipd.it",
    createdDateTime = "2026-09-01T08:00:00Z"
  )
  esito <- giro_chiusa_assente(
    directory_doppia(altro), istanza_che_scrive(), mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA")
  expect_length(scritture(), 0L)
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_match(
    corpo, "il vecchio login e la richiesta vecchia li toglie IT", fixed = TRUE
  )
  expect_match(
    corpo, "IT removes the old login and the old request", fixed = TRUE
  )
})


test_that("la mail dell'account rinominato su una riga mai chiusa non dice la frase della riga chiusa (RV10)", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_entra(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    mailer = posta[["mailer"]]
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_false(grepl("li toglie IT", corpo, fixed = TRUE))
  expect_match(corpo, "che toglie l'accesso al nome di prima", fixed = TRUE)
})


test_that("la riga chiusa revocata con la chiusura non verificata e la persona riscritta da un autore che il log non nomina non revoca la persona scritta (RV12)", { # nolint: line_length_linter.
  # eval
  # V2 with `rewritten` NA: the log does not say who wrote the person. The
  # row stops on its pair as when the author is known.
  storia <- c(
    list(cambio("", giulia_scritta, timestamp = "2026-08-15 10:00")),
    storia_chiusa_qc(carried_out(sigillo_eseguito()))[-1L]
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_qc, applied_entra_id = "",
        username = "", identity = "absent", applied_as = "absent",
        request_status = "revoked", role_name = "data entry & qc",
        first_name = "Giulia", last_name = "Verdi",
        contact_email = "giulia.verdi@example.org"
      ))),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_doppia(
      list(username = anna, user_rights = 1L),
      list(username = giulia_upn, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(giulia), dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(esito), "DATO_COPPIA_CAMBIATA")
  expect_false(giulia_upn %in% revocati())
})


test_that("un giro con una riga chiusa mai concessa, riscritta su un'altra persona mentre e' revocata, non si rompe, non concede e revoca la persona scritta (O1)", { # nolint: line_length_linter.
  # eval
  # Born and closed on Nadia, revoked before any round served it: no name
  # granted. Rewritten by Anna on Giulia and left revoked. Decided by [cl] on
  # 2026-11-25 (O1 of the review of the 0.29.0), as in the 0.28.0: the row
  # counts as a request of the referent to revoke, so the round revokes the
  # person written, and the door looks at the referent's rights on the project.
  # It grants nothing, and it does not stop on the pair as a row that granted
  # a name does.
  riga <- list(
    record_id = "3", first_name = "Nadia", last_name = "Nuova",
    contact_email = "nadia@example.org", request_status = "revoked",
    username = ""
  )
  sigillo <- request_seal(do.call(riga_come_registro, riga))
  del_canale <- function(details) {
    list(
      timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 3", record = "3", details = details
    )
  }
  registro <- registro_con_log(
    do.call(record_json, list(utils::modifyList(riga, list(
      identity = "absent", outcome = "applied", applied_as = "absent",
      applied_seal = sigillo, seal_state = "intact", owned_by = anna,
      first_name = "Giulia", last_name = "Verdi",
      contact_email = "giulia.verdi@example.org"
    )))),
    storia = list(
      cambio(anna, giulia_scritta, record = "3",
             timestamp = "2026-10-21 10:00"),
      del_canale(paste0(
        "applied_seal = '", sigillo, "', seal_state = 'intact'"
      )),
      del_canale("owned_by = 'anna.bianchi@ubep.unipd.it'"),
      del_canale("outcome = 'applied', applied_as = 'absent'"),
      del_canale("identity = 'absent'"),
      cambio(anna, "request_status = 'revoked'", record = "3",
             timestamp = "2026-10-19 10:00")
    ),
    creazioni = creazioni_finte(creata_da_anna(
      "3",
      details = paste0(
        "record_id = '3', server = 'edc10', project_id = '9003', ",
        "first_name = 'Nadia', last_name = 'Nuova', ",
        "contact_email = 'nadia@example.org', role_name = 'data entry', ",
        "request_status = 'active'"
      )
    ))
  )

  # test
  expect_no_error(esito <- giro(
    registro,
    istanza_doppia(
      list(username = anna, user_rights = 1L),
      list(username = giulia_upn, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(giulia), dry_run = FALSE,
    mailer = posta_accesa, copy_to = "it@example.org",
    at = "2026-10-22 05:00"
  ))
  expect_equal(as.character(esito[["esiti"]][["record_id"]]), "3")
  expect_false(any(vapply(scritture(), function(req) {
    identical(req[["body"]][["data"]][["operation"]], "apply")
  }, logical(1))))
  expect_equal(revocati(), giulia_upn)
})


test_that("una riga nata revocata, chiusa su una persona assente e riattivata quando la persona esiste concede come prima (G6)", { # nolint: line_length_linter.
  # eval
  # Row 3 asked for Nadia, whom the tenant did not hold, and Anna revoked it
  # before any round served it: one execution, the closure, which granted
  # nothing. Set back to active, it is a request like the others, and the
  # stop of V4b, for a row whose name granted the log cannot say, is not
  # for it.
  riga <- list(
    record_id = "3", first_name = "Nadia", last_name = "Nuova",
    contact_email = "nadia@example.org", request_status = "revoked",
    username = ""
  )
  sigillo <- request_seal(do.call(riga_come_registro, riga))
  del_canale <- function(details) {
    list(
      timestamp = "2026-10-20 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 3", record = "3", details = details
    )
  }
  nadia_upn <- "nadia.nuova@ubep.unipd.it"
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(utils::modifyList(riga, list(
        identity = "absent", outcome = "applied", applied_as = "absent",
        applied_seal = sigillo, seal_state = "intact", owned_by = anna,
        request_status = "active"
      )))),
      storia = list(
        cambio(
          anna, "request_status = 'active'", record = "3",
          timestamp = "2026-10-21 10:00"
        ),
        del_canale(paste0(
          "applied_seal = '", sigillo, "', seal_state = 'intact'"
        )),
        del_canale("owned_by = 'anna.bianchi@ubep.unipd.it'"),
        del_canale("outcome = 'applied', applied_as = 'absent'"),
        del_canale("identity = 'absent'"),
        cambio(
          anna, "request_status = 'revoked'", record = "3",
          timestamp = "2026-10-19 10:00"
        )
      ),
      creazioni = creazioni_finte(creata_da_anna(
        "3",
        details = paste0(
          "record_id = '3', server = 'edc10', project_id = '9003', ",
          "first_name = 'Nadia', last_name = 'Nuova', ",
          "contact_email = 'nadia@example.org', role_name = 'data entry', ",
          "request_status = 'active'"
        )
      ))
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(
      id = "00000000-0000-0000-0000-000000000004",
      userPrincipalName = nadia_upn, givenName = "Nadia",
      surname = "Nuova", officeLocation = "nadia@example.org"
    )),
    dry_run = FALSE, mailer = posta_accesa, copy_to = "it@example.org",
    at = "2026-10-22 05:00"
  )

  # test
  expect_false(identical(dettaglio_uno(esito), "TRASPORTO_IDENTITA_CAMBIATA"))
  expect_length(scritture_per(nadia_upn), 1L)
})


test_that("una riga chiusa riattivata da un altro referente e approvata dal proprietario concede (G7)", { # nolint: line_length_linter.
  # eval
  # R4 of the review of the limits, with the seal the round asks for: Bruno
  # set the row back to active, the round held it and wrote the name it
  # resolved, and Anna approved the row as it reads after that round.
  dopo <- request_seal(riga_come_registro(
    record_id = "1", username = mario, identity = "existing",
    request_status = "active"
  ))
  storia <- c(
    list(
      approvazione(anna, sigillo = dopo, timestamp = "2026-08-16 11:00"),
      list(timestamp = "2026-08-16 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = paste0("username = '", mario, "', identity = 'existing'")),
      cambio(bruno, "request_status = 'active'",
             timestamp = "2026-08-15 10:00")
    ),
    storia_chiusa_assente()
  )
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
        username = mario, identity = "existing", applied_as = "absent",
        request_status = "active", approved_seal = dopo
      ))),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(richiedenti = c(anna, bruno)),
    directory = directory_doppia(mario_a()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-17 05:00"
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_length(scritture_per(mario), 1L)
})


test_that("la riga chiusa con l'account rinominato, revocata, lascia il vecchio login e la coppia a IT (E1)", { # nolint: line_length_linter.
  # eval
  # D4 of the design of the 0.29.0. The closed row with the identifier, set
  # back to active with the account of the identifier renamed, stops on the
  # renaming. Revoked, it is closed again: the name carried out is empty,
  # the revocation goes to the name resolved, the new one, which is not on
  # the project, and the row is sealed under it. The new request for the new
  # name is its duplicate, and the old login stays on the project. Left to
  # IT's procedure for the 0.29.0, and the message of the first round says
  # so.
  posta <- posta_raccolta()
  primo <- giro_chiusa_assente(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    istanza_che_scrive(), mailer = posta[["mailer"]]
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  riga1 <- eseguita_row(
    applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
    username = "", identity = "absent", applied_as = "absent",
    request_status = "revoked"
  )
  storia <- c(
    list(
      cambio(anna, "request_status = 'revoked'",
             timestamp = "2026-08-16 09:00"),
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-08-15 10:00")
    ),
    storia_chiusa_assente()
  )
  secondo <- giro(
    registro_con_log(
      record_json(riga1, list(record_id = "2", owned_by = "")),
      storia = storia,
      creazioni = creazioni_finte(
        creata_da_anna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_doppia(
      list(username = anna, user_rights = 1L),
      list(username = mario, role_name = "data entry", user_rights = 0L)
    ),
    directory = directory_doppia(mario_a(userPrincipalName = rinominato)),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(dettaglio_uno(primo), "TRASPORTO_ACCOUNT_RINOMINATO")
  expect_match(
    corpo, "il vecchio login e la richiesta vecchia li toglie IT", fixed = TRUE
  )
  expect_match(
    corpo, "IT removes the old login and the old request", fixed = TRUE
  )
  # The limit, as the 0.29.0 leaves it.
  expect_equal(esito_di(secondo, "2")[["detail"]], "DATO_COPPIA_DUPLICATA")
  expect_false(mario %in% revocati())
})


# Mario's closed row set back to active, stopped on the name given again,
# then revoked by Anna, beside row 2, her new request for Mario filed after
# the revocation (0.29.1). `directory` holds the account under Mario's name
# now.
storia_chiusa_revocata <- function() {
  c(
    list(
      cambio(anna, "request_status = 'revoked'",
             timestamp = "2026-08-16 09:00"),
      cambio(anna, "request_status = 'active'",
             timestamp = "2026-08-15 10:00")
    ),
    storia_chiusa_assente()
  )
}
giro_chiusa_revocata <- function(directory, mailer = posta_accesa, ...) {
  giro(
    registro_con_log(
      record_json(
        eseguita_row(
          applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
          username = "", identity = "absent", applied_as = "absent",
          request_status = "revoked"
        ),
        list(record_id = "2", owned_by = "")
      ),
      storia = storia_chiusa_revocata(),
      creazioni = creazioni_finte(
        creata_da_anna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_che_revoca(), directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", mailer = mailer,
    at = "2026-08-16 11:00", ...
  )
}


test_that("la riga riattivata sul nome ridato alla persona di prima, revocata, toglie l'accesso al nome e tiene la coppia contro la richiesta nuova (0.29.1)", { # nolint: line_length_linter.
  # eval
  # Point 3 of the report on the texts of the 0.29.1. The account made
  # again by hand for Mario: the new request resolves the same name, and the
  # revoked row holds the pair against it until IT deletes it, the round of
  # the revocation and the one after.
  primo <- giro_chiusa_assente(
    directory_doppia(mario_b()), istanza_che_scrive(), mailer = posta_accesa
  )
  secondo <- giro_chiusa_revocata(directory_doppia(mario_b()))
  revocati_secondo <- revocati()
  sigillo <- as.character(sigilli_scritti()[["applied_seal"]])
  svc <- function(details, record) {
    list(timestamp = "2026-08-16 11:00", username = "svc-canale-ubep",
         action = paste("Update record (API)", record), record = record,
         details = details)
  }
  terzo <- giro(
    registro_con_log(
      record_json(
        eseguita_row(
          applied_seal = sigillo, seal_state = "intact",
          applied_entra_id = id_a, username = mario, identity = "created",
          applied_as = "absent", request_status = "revoked"
        ),
        list(record_id = "2", owned_by = anna, username = mario,
             identity = "existing", outcome = "data_error",
             outcome_detail = "DATO_COPPIA_DUPLICATA")
      ),
      storia = c(
        list(
          svc(paste0("applied_seal = '", sigillo, "', seal_state = 'intact'"),
              "1"),
          svc(paste0("owned_by = '", anna, "'"), "2"),
          svc(paste0("username = '", mario, "', identity = 'created'"), "1"),
          svc(paste0("username = '", mario, "', identity = 'existing'"), "2")
        ),
        storia_chiusa_revocata()
      ),
      creazioni = creazioni_finte(
        creata_da_anna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_doppia(list(username = anna, user_rights = 1L)),
    directory = directory_doppia(mario_b()), dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-17 05:00"
  )

  # test
  expect_equal(dettaglio_uno(primo), "TRASPORTO_NOME_RIASSEGNATO")
  expect_equal(esito_di(secondo, "1")[["outcome"]], "applied")
  expect_equal(revocati_secondo, mario)
  expect_length(sigillo, 1L)
  expect_equal(esito_di(secondo, "2")[["detail"]], "DATO_COPPIA_DUPLICATA")
  expect_equal(esito_di(terzo, "1")[["outcome"]], "applied")
  expect_equal(esito_di(terzo, "2")[["detail"]], "DATO_COPPIA_DUPLICATA")
})


test_that("la riga riattivata sul nome dato a un'altra persona, revocata, non toglie l'accesso al nome e non tiene la coppia (0.29.1)", { # nolint: line_length_linter.
  # eval
  # The name given to Luca Neri: Mario's person resolves to no account
  # holding the name, the revocation asks the instance nothing, and the new
  # request takes a collision under another name, which no pair stops. The
  # access left on the old login IT removes, as the message says.
  luca <- mario_b(
    givenName = "Luca", surname = "Neri",
    officeLocation = "luca.neri@example.org"
  )
  primo <- giro_chiusa_assente(
    directory_doppia(luca), istanza_che_scrive(), mailer = posta_accesa
  )
  secondo <- giro_chiusa_revocata(directory_doppia(luca))

  # test
  # Measured on the 0.29.1: the revoked row stops on the collision of the
  # name composed for Mario, as the new request does, and neither touches
  # the instance. Pinned, so that a change in how the revoked row is judged
  # shows up here.
  collisione <- "DATO_IDENTITA_IN_COLLISIONE:mario.rossi.2@ubep.unipd.it"
  expect_equal(dettaglio_uno(primo), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(revocati())
  expect_equal(
    esito_di(secondo, "1"), list(outcome = "data_error", detail = collisione)
  )
  expect_equal(
    esito_di(secondo, "2"), list(outcome = "data_error", detail = collisione)
  )
})


test_that("la riga riattivata sul nome dato a un omonimo, revocata, si ferma sul recapito e non tiene la coppia (misura, 0.30.2)", { # nolint: line_length_linter.
  # eval
  # The name given to another Mario Rossi, with a contact of his own: the
  # case between the two above, the person of before and Luca Neri.
  omonimo <- mario_b(officeLocation = "mario.rossi@ospedale.example.org")
  primo <- giro_chiusa_assente(
    directory_doppia(omonimo), istanza_che_scrive(), mailer = posta_accesa
  )
  posta <- posta_raccolta()
  secondo <- giro_chiusa_revocata(
    directory_doppia(omonimo), mailer = posta[["mailer"]]
  )
  revocati_secondo <- revocati()
  mandate <- posta[["mandate"]]()

  # test
  # A measure, taken on the 0.30.2 and pinned as observed, not a decision:
  # Mario's contact matches nobody while a namesake holds the name, so both
  # rows stop on DATO_RECAPITO_NON_IDENTIFICA. The revoked row does not
  # reach `applied`, asks the instance nothing, so the access left on the
  # old login stays, as with Luca Neri; it does not hold the pair either,
  # since the new request stops on the same code and not on
  # DATO_COPPIA_DUPLICATA. Pinned, so that a change in how the revoked row
  # is judged shows up here. The message on the revoked row sends the
  # referent to IT instead of asking to correct the contact (decision of
  # 2026-12-03, 0.30.2): the test below fixes what a correction with the
  # namesake's contact does since the 0.31.0.
  recapito <- list(outcome = "data_error",
                   detail = "DATO_RECAPITO_NON_IDENTIFICA")
  expect_equal(dettaglio_uno(primo), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(revocati_secondo)
  expect_length(scritture_per(mario), 0L)
  expect_length(creazioni(), 0L)
  expect_equal(esito_di(secondo, "1"), recapito)
  expect_equal(esito_di(secondo, "2"), recapito)
  # One mail of the round to Anna, IT in copy, with the two rows.
  expect_length(mandate, 1L)
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  corpo <- mandate[[1L]][["body"]]
  voci <- strsplit(corpo, "\n- (Richiesta|Request) ")[[1L]]
  revocata <- grep("^1:", voci, value = TRUE)
  nuova <- grep("^2:", voci, value = TRUE)
  expect_length(revocata, 2L)
  expect_length(nuova, 2L)
  expect_match(
    revocata[[1L]],
    paste0(
      "la richiesta era stata chiusa quando la persona non era pi\u00f9 su ",
      "Entra, e il recapito non dice quale account revocare"
    ),
    fixed = TRUE
  )
  expect_match(
    revocata[[1L]], "Non cambiare il campo Contact e-mail", fixed = TRUE
  )
  expect_match(
    revocata[[2L]], "Don't change the Contact e-mail field", fixed = TRUE
  )
  # The new request is no closed row: its entry stays the plain one.
  expect_no_match(nuova[[1L]], "Non cambiare il campo", fixed = TRUE)
  expect_no_match(nuova[[2L]], "Don't change the Contact", fixed = TRUE)
})


# The closed row revoked of the test above, stopped on
# DATO_RECAPITO_NON_IDENTIFICA, with `contatto` written by Anna afterwards,
# judged again on `directory`. Row 2 is left as it was.
giro_recapito_scritto <- function(directory, contatto, mailer) {
  riga1 <- eseguita_row(
    applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
    username = "", identity = "absent", applied_as = "absent",
    request_status = "revoked", contact_email = contatto,
    outcome = "data_error", outcome_detail = "DATO_RECAPITO_NON_IDENTIFICA"
  )
  giro(
    registro_con_log(
      record_json(
        riga1,
        list(record_id = "2", owned_by = "", outcome = "data_error",
             outcome_detail = "DATO_RECAPITO_NON_IDENTIFICA")
      ),
      storia = c(
        list(cambio(
          anna, paste0("contact_email = '", contatto, "'"),
          timestamp = "2026-08-16 12:00"
        )),
        storia_chiusa_revocata()
      ),
      creazioni = creazioni_finte(
        creata_da_anna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_che_revoca(), directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", mailer = mailer, at = "2026-08-17 05:00"
  )
}


test_that("la riga revocata ferma sul recapito, col recapito dell'omonimo scritto dal referente, si ferma per IT e non revoca il nome (C2, 0.31.0)", { # nolint: line_length_linter.
  # eval
  # The row of the test above after the referent did what the plain message
  # of DATO_RECAPITO_NON_IDENTIFICA says: correct the contact, with the
  # namesake's. Measured on the 0.30.2: the person resolved to the namesake,
  # who holds the name granted, and the revocation took that name off the
  # project, also an access the namesake held there by a request of his own
  # (C2 of the review of the 0.30.2). Decided by [cl] for the 0.31.0, as
  # the reviewer proposed: the person written resolves to an account other
  # than the one the channel acted on, and the row stops for IT.
  omonimo <- mario_b(officeLocation = "mario.rossi@ospedale.example.org")
  giro_chiusa_revocata(directory_doppia(omonimo))
  revocati()
  posta <- posta_raccolta()
  terzo <- giro_recapito_scritto(
    directory_doppia(omonimo), "mario.rossi@ospedale.example.org",
    posta[["mailer"]]
  )
  mandate <- posta[["mandate"]]()

  # test
  expect_equal(
    esito_di(terzo, "1"),
    list(outcome = "transport_error", detail = "TRASPORTO_ACCOUNT_DIVERSO")
  )
  expect_null(revocati())
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  # The door writes no name over the closure's: the register keeps the
  # version the seal covers.
  expect_false("1" %in% identita_scritte()[["record_id"]])
  expect_equal(
    esito_di(terzo, "2"),
    list(outcome = "data_error", detail = "DATO_RECAPITO_NON_IDENTIFICA")
  )
  expect_length(mandate, 1L)
  corpo <- mandate[[1L]][["body"]]
  expect_equal(mandate[[1L]][["to"]], anna)
  expect_equal(mandate[[1L]][["cc"]], "it@example.org")
  # The entry of `TRASPORTO_ACCOUNT_DIVERSO`: the channel does not revoke,
  # IT takes the old login off by hand, and the contact is not to be
  # changed again.
  expect_match(
    corpo,
    paste0(
      "la persona scritta ora corrisponde a un altro account con lo stesso ",
      "nome utente, di solito un omonimo"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    paste0(
      "the person written now matches another account with the same ",
      "username, usually a namesake"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo,
    paste0(
      "IT verifica l'account, toglie a mano il vecchio login dal progetto e ",
      "cancella la richiesta"
    ),
    fixed = TRUE
  )
  expect_match(
    corpo, "il campo Contact e-mail non va cambiato", fixed = TRUE
  )
  expect_no_match(corpo, "torna in coda", fixed = TRUE)
})


test_that("la riga revocata ferma sul recapito, col recapito corretto dello stesso account, revoca il nome come prima (C2, 0.31.0)", { # nolint: line_length_linter.
  # eval
  # The neighbour of the test above: the contact written is a new one of the
  # account the channel acted on, which holds the name granted. A correction
  # of the same person passes, and the revocation takes the name off the
  # project, as before the 0.31.0.
  stesso <- mario_a(officeLocation = "mario.rossi@nuovo.example.org")
  terzo <- giro_recapito_scritto(
    directory_doppia(stesso), "mario.rossi@nuovo.example.org", posta_accesa
  )

  # test
  expect_equal(esito_di(terzo, "1")[["outcome"]], "applied")
  expect_equal(revocati(), mario)
  expect_length(creazioni(), 0L)
})


test_that("la riga mai chiusa sul nome ridato alla persona di prima, revocata, toglie l'accesso e tiene la coppia contro la richiesta nuova (0.29.1)", { # nolint: line_length_linter.
  # eval
  # The same pair on a row never closed: the message says it on both.
  esito <- giro(
    registro_con_log(
      record_json(
        eseguita_row(
          applied_seal = sigillo_interna(), contact_email = mario,
          applied_entra_id = id_a, request_status = "revoked"
        ),
        list(record_id = "2", owned_by = "")
      ),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'",
                    timestamp = "2026-08-16 09:00")),
        eseguita_con_id(sigillo_interna())
      ),
      creazioni = creazioni_finte(
        creata_interna(),
        creata_da_anna(id = "2", timestamp = "2026-08-16 09:05")
      )
    ),
    istanza_che_revoca(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-16 11:00"
  )

  # test
  expect_equal(esito_di(esito, "1")[["outcome"]], "applied")
  expect_equal(revocati(), mario)
  expect_equal(esito_di(esito, "2")[["detail"]], "DATO_COPPIA_DUPLICATA")
})


test_that("la mail del nome ridato chiede la revoca e poi una richiesta nuova, riattivata o no (0.29.1)", { # nolint: line_length_linter.
  # eval
  corpi <- lapply(
    list(
      function(mailer) {
        giro_chiusa_assente(
          directory_doppia(mario_b()), istanza_che_scrive(), mailer = mailer
        )
      },
      function(mailer) {
        giro_entra_interna(directory_doppia(mario_b()), mailer = mailer)
      }
    ),
    function(un_giro) {
      posta <- posta_raccolta()
      esito <- un_giro(posta[["mailer"]])
      expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
      gsub("\\s+", " ", posta[["mandate"]]()[[1L]][["body"]])
    }
  )

  # test
  # The sentence on the pair the revoked row holds against the new request
  # left the mail with the 0.32.0 (it was text, not something the round
  # computes); the pair itself is pinned by the two tests of the 0.29.1 on
  # the revoked row below. The entry asks, reactivated or not, for the
  # revocation and then a new request.
  for (corpo in corpi) {
    expect_match(
      corpo,
      paste0(
        "Non cambiare gli altri campi: porta solo Requested state a ",
        "revoked, perch\u00e9 con quel nome l'accesso ora \u00e8 di un altro ",
        "account. IT verifica chi porta il nome."
      ),
      fixed = TRUE
    )
    expect_match(
      corpo,
      paste0(
        "Se alla persona l'accesso serve ancora, compila poi una richiesta ",
        "nuova."
      ),
      fixed = TRUE
    )
    expect_match(
      corpo, "If the person still needs the access, then file a new request.",
      fixed = TRUE
    )
  }
})



# Mario's row carried out, rewritten by Anna on a person Entra does not
# hold, to create (C1 of the review of the limits).
nadia <- list(
  first_name = "Nadia", last_name = "Nuova", contact_email = "nadia@example.org"
)
nadia_scritta <- paste0(
  "first_name = 'Nadia', last_name = 'Nuova', ",
  "contact_email = 'nadia@example.org'"
)


test_that("una riga riscritta su una persona da creare dice che la revoca senza i campi resta ferma, e resta ferma", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  primo <- giro_entra(
    directory_doppia(mario_a()), cambi = nadia,
    storia = list(cambio(anna, nadia_scritta)),
    mailer = posta[["mailer"]]
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  secondo <- giro_entra(
    directory_doppia(mario_a()),
    cambi = c(nadia, list(request_status = "revoked")),
    storia = list(
      cambio(anna, "request_status = 'revoked'",
             timestamp = "2026-08-14 02:50"),
      cambio(anna, nadia_scritta, timestamp = "2026-08-14 02:40")
    ),
    istanza = istanza_che_revoca(), mailer = posta_accesa
  )

  # test
  # The revocation does not leave on the name carried out, since the row
  # would create: the sentence the item 39 took away is true here.
  expect_equal(dettaglio_uno(primo), "DATO_COPPIA_CAMBIATA")
  expect_match(
    corpo, "Revocata senza riportare i campi, la richiesta resta ferma.",
    fixed = TRUE
  )
  expect_match(
    corpo,
    "Revoked without setting the fields back, the request stays stopped.",
    fixed = TRUE
  )
  expect_equal(dettaglio_uno(secondo), "DATO_COPPIA_CAMBIATA")
  expect_length(revocati(), 0L)
})


test_that("una riga riscritta su una persona che esiste non dice che la revoca resta ferma, e la revoca esce", { # nolint: line_length_linter.
  # eval
  giulia_scritta <- paste0(
    "first_name = 'Giulia', last_name = 'Verdi', ",
    "contact_email = 'giulia.verdi@example.org'"
  )
  posta <- posta_raccolta()
  giro_entra(
    directory_doppia(mario_a(), giulia),
    cambi = list(
      first_name = "Giulia", last_name = "Verdi",
      contact_email = "giulia.verdi@example.org"
    ),
    storia = list(cambio(anna, giulia_scritta)),
    mailer = posta[["mailer"]]
  )
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  secondo <- giro_entra(
    directory_doppia(mario_a(), giulia),
    cambi = list(
      first_name = "Giulia", last_name = "Verdi",
      contact_email = "giulia.verdi@example.org", request_status = "revoked"
    ),
    storia = list(
      cambio(anna, "request_status = 'revoked'",
             timestamp = "2026-08-14 02:50"),
      cambio(anna, giulia_scritta, timestamp = "2026-08-14 02:40")
    ),
    istanza = istanza_che_revoca(), mailer = posta_accesa
  )

  # test
  # C2 of the review: the case where the sentence is false.
  expect_false(grepl("la riga resta ferma qui", corpo, fixed = TRUE))
  expect_false(grepl("the row stays stopped here", corpo, fixed = TRUE))
  expect_equal(as.character(secondo[["esiti"]][["outcome"]]), "applied")
  expect_equal(revocati(), mario)
})


# The account carried out renamed on Entra because its person changed
# surname, and the referent writes the new surname in the row (item 10 of the
# review of the limits, 0.28.0).
neri <- "mario.neri@ubep.unipd.it"
rinominato_neri <- function(...) {
  directory_doppia(mario_a(userPrincipalName = neri, surname = "Neri"), ...)
}


test_that("un cognome riscritto sul nome nuovo dell'account eseguito ferma la riga sulla rinomina", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  esito <- giro_entra(
    rinominato_neri(),
    cambi = list(last_name = "Neri"),
    storia = list(cambio(anna, "last_name = 'Neri'")),
    mailer = posta[["mailer"]]
  )

  # test
  # The resolution names the account of the identifier believed: the same
  # person. The 0.27.0 said DATO_COPPIA_CAMBIATA and asked to set the surname
  # back to a value Entra no longer holds.
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
  expect_null(identita_scritte())
  corpo <- posta[["mandate"]]()[[1L]][["body"]]
  expect_false(grepl("un'altra persona", corpo, fixed = TRUE))
  expect_match(
    corpo, paste0("ora ha un altro nome utente su Entra, ", neri, "."),
    fixed = TRUE
  )
})


test_that("senza scritture della persona l'account rinominato ferma la riga sulla rinomina", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(rinominato_neri(), mailer = posta_accesa)

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
  expect_length(scritture(), 0L)
})


test_that("una persona riscritta su un altro account resta un cambio della coppia anche con l'account eseguito rinominato", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(
    rinominato_neri(giulia),
    cambi = list(
      first_name = "Giulia", last_name = "Verdi",
      contact_email = "giulia.verdi@example.org"
    ),
    storia = list(cambio(anna, paste0(
      "first_name = 'Giulia', last_name = 'Verdi', ",
      "contact_email = 'giulia.verdi@example.org'"
    ))),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "DATO_COPPIA_CAMBIATA")
  expect_length(scritture(), 0L)
  expect_length(creazioni(), 0L)
})


test_that("alla prima esecuzione il giro scrive l'id dell'account servito, prima del sigillo", { # nolint: line_length_linter.
  # eval
  giro(
    registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), dry_run = FALSE
  )
  campi <- vapply(importazioni(), function(req) {
    sent <- jsonlite::fromJSON(
      form_field_value(req[["body"]][["data"]][["data"]]),
      simplifyVector = FALSE
    )
    paste(sort(names(sent[[1L]])), collapse = ",")
  }, character(1))
  dove <- function(colonne) match(paste(sort(colonne), collapse = ","), campi)

  # test
  scritti <- entra_scritti()
  expect_equal(nrow(scritti), 1L)
  expect_equal(names(scritti), c("record_id", "applied_entra_id"))
  expect_equal(scritti[["applied_entra_id"]], graph_user()[["id"]])
  esito_at <- dove(c("record_id", "outcome", "outcome_detail", "outcome_at",
                     "applied_as"))
  expect_true(dove(c("record_id", "owned_by")) > esito_at)
  expect_true(
    dove(c("record_id", "applied_entra_id")) > dove(c("record_id", "owned_by"))
  )
  expect_true(
    dove(c("record_id", "applied_entra_id")) <
      dove(c("record_id", "applied_seal", "seal_state"))
  )
})


test_that("una riga che crea la persona non prende l'id nel giro della creazione", { # nolint: line_length_linter.
  # eval
  giro(
    registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_vuota(), dry_run = FALSE,
    mailer = posta_accesa
  )

  # test
  expect_length(creazioni(), 1L)
  expect_null(entra_scritti())
})


test_that("una riga creata prende l'id al giro dopo, quando la si esegue", {
  # eval
  giro(
    registro_con_log(
      record_json(list(record_id = "1", identity = "absent")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(id = id_b)),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_equal(entra_scritti()[["applied_entra_id"]], id_b)
})


test_that("una riga sigillata senza id rieseguita su un nome ridato non prende l'id del nuovo titolare", { # nolint: line_length_linter.
  # eval
  # Anna changes the role of the row carried out, which the round carries
  # out again; in between, Mario's name was given to somebody else.
  esito <- giro_coppia(
    list(role_name = "read only"),
    list(cambio(anna)),
    directory = directory_doppia(mario_b()),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(entra_scritti())
  expect_length(scritture(), 0L)
})


test_that("un id importato da un referente non e' creduto, e il giro riscrive quello del canale", { # nolint: line_length_linter.
  # eval
  esito <- giro_entra(
    directory_doppia(mario_a()),
    cambi = list(applied_entra_id = id_b),
    storia = list(list(
      username = anna, record = "1",
      details = paste0("applied_entra_id = '", id_b, "'")
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_equal(entra_scritti()[["applied_entra_id"]], id_a)
})


test_that("un id gia' nel campo ma non nel log del canale si scrive due volte", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    list(applied_entra_id = graph_user()[["id"]]),
    directory = directory_doppia(graph_user()),
    mailer = posta_accesa
  )

  # test
  expect_equal(
    entra_scritti()[["applied_entra_id"]], c("", graph_user()[["id"]])
  )
  expect_false("TRASPORTO_ENTRA_ID_NON_REGISTRATO" %in% esito[["errori"]])
})


# A register that refuses the second write of the Entra account door, and
# answers everything else as `registro` does.
rifiuta_seconda_entra <- function(registro) {
  volte <- 0L
  function(data) {
    if (identical(form_field_value(data[["action"]]), "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (length(sent) > 0L &&
            setequal(names(sent[[1L]]), c("record_id", "applied_entra_id"))) {
        volte <<- volte + 1L # nolint: assignment_linter.
        if (volte == 2L) {
          return('{"error":"The field applied_entra_id could not be saved"}')
        }
      }
    }
    registro(data)
  }
}


test_that("la seconda scrittura dell'id rifiutata arriva al record del giro", {
  # eval
  riga <- eseguita_row(
    applied_seal = sigillo_eseguito(), applied_entra_id = graph_user()[["id"]]
  )
  esito <- giro(
    rifiuta_seconda_entra(registro_con_log(
      do.call(record_json, list(riga)),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    )),
    istanza_che_scrive(), dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_true("TRASPORTO_ENTRA_ID_NON_REGISTRATO" %in% esito[["errori"]])
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
})


# A register that refuses every write of the Entra account door, and answers
# everything else as `registro` does.
rifiuta_ogni_entra <- function(registro) {
  function(data) {
    if (identical(form_field_value(data[["action"]]), "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (length(sent) > 0L &&
            setequal(names(sent[[1L]]), c("record_id", "applied_entra_id"))) {
        return('{"error":"The field applied_entra_id could not be saved"}')
      }
    }
    registro(data)
  }
}


test_that("la scrittura semplice dell'id rifiutata da' il codice dell'id non registrato", { # nolint: line_length_linter.
  # eval
  # First execution: the field is empty and the identifier goes in one write,
  # as in the fill. Lost, it is the same loss as the one of the two writes.
  esito <- giro(
    rifiuta_ogni_entra(registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    )),
    istanza_che_scrive(), dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_true("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
  expect_true("TRASPORTO_ENTRA_ID_NON_REGISTRATO" %in% esito[["errori"]])
})


test_that("la scrittura semplice dell'id scaduta e non arrivata da' il codice dell'id non registrato", { # nolint: line_length_linter.
  # eval
  g <- due_giri_sul_registro("applied_entra_id", applica = FALSE)

  # test
  expect_true("TRASPORTO_REGISTRO_NON_RAGGIUNGIBILE" %in% g$primo[["errori"]])
  expect_true("TRASPORTO_ENTRA_ID_NON_REGISTRATO" %in% g$primo[["errori"]])
})


test_that("una porta dell'id che non ha nessun id da scrivere non dice un id perso", { # nolint: line_length_linter.
  # eval
  # The identifier is believed already: the door has nothing to write, so a
  # register that would refuse it is never asked, and no loss is claimed.
  esito <- giro(
    rifiuta_ogni_entra(registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(),
        applied_entra_id = id_a
      ))),
      storia = eseguita_con_id(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    )),
    istanza_che_scrive(), directory = directory_doppia(mario_a()),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_false("TRASPORTO_ENTRA_ID_NON_REGISTRATO" %in% esito[["errori"]])
  expect_false("TRASPORTO_REGISTRO_RIFIUTATO" %in% esito[["errori"]])
})


test_that("il riempimento scrive l'id dell'account nato prima del sigillo, senza posta in piu'", { # nolint: line_length_linter.
  # eval
  # The same round on a row whose identifier is believed already sends the
  # messages the fill must not add to.
  gia <- posta_raccolta()
  giro_entra(directory_doppia(mario_a()), mailer = gia[["mailer"]])
  posta <- posta_raccolta()
  esito <- giro_coppia(
    directory = directory_doppia(graph_user()), mailer = posta[["mailer"]]
  )
  corpi <- vapply(posta[["mandate"]](), function(m) m[["body"]], "")

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(entra_scritti()[["applied_entra_id"]], graph_user()[["id"]])
  expect_length(posta[["mandate"]](), length(gia[["mandate"]]()))
  expect_false(any(grepl("TRASPORTO_NOME_RIASSEGNATO", corpi, fixed = TRUE)))
  expect_null(identita_scritte())
  expect_null(sigilli_scritti())
})


test_that("il riempimento su un account nato dopo il sigillo ferma la riga, senza id", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    directory = directory_doppia(mario_b()), mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(entra_scritti())
})


test_that("un account nato nello stesso minuto del primo sigillo passa", {
  # eval
  # The seal is stamped 2026-08-12 05:00 in Rome, 03:00 in UTC.
  esito <- giro_coppia(
    directory = directory_doppia(graph_user(
      createdDateTime = "2026-08-12T03:00:59Z"
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "")
  expect_equal(entra_scritti()[["applied_entra_id"]], graph_user()[["id"]])
})


test_that("un account nato il minuto dopo il primo sigillo ferma la riga", {
  # eval
  esito <- giro_coppia(
    directory = directory_doppia(graph_user(
      createdDateTime = "2026-08-12T03:01:00Z"
    )),
    mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
})


# Mario's row carried out a second time for a change of role: two seals on
# the same name, the newest the one in force.
sigillo_ruolo <- function() {
  request_seal(riga_come_registro(
    record_id = "1", username = mario, role_name = "read only"
  ))
}
storia_due_sigilli <- function() {
  list(
    list(
      timestamp = "2026-08-20 05:00", username = "svc-canale-ubep",
      action = "Update record (API) 1", record = "1",
      details = paste0(
        "applied_seal = '", sigillo_ruolo(), "', seal_state = 'intact'"
      )
    ),
    cambio(anna, timestamp = "2026-08-19 10:00"),
    carried_out(sigillo_eseguito())[[1L]],
    carried_out(sigillo_eseguito())[[2L]]
  )
}


test_that("il riempimento si misura sul primo sigillo del tratto, non sull'ultimo", { # nolint: line_length_linter.
  # eval
  # The name was given again between the two executions: born after the
  # first seal and before the second.
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_ruolo(), role_name = "read only"
      ))),
      storia = storia_due_sigilli(),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(
      id = id_b, createdDateTime = "2026-08-15T08:00:00Z"
    )),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(entra_scritti())
})


test_that("una riga passata da una persona a un'altra prima della 0.24.0 non da' un falso allarme", { # nolint: line_length_linter.
  # eval
  # Carried out for Giulia in July, then for Mario: the run of Mario's
  # name starts at the August seal, and his account is from July.
  giulia_upn <- "giulia.verdi@ubep.unipd.it"
  storia <- c(
    carried_out(sigillo_eseguito()),
    carried_out("aaaaaaaaaaaa", username = giulia_upn)
  )
  storia[[3L]][["timestamp"]] <- "2026-07-01 05:00"
  storia[[4L]][["timestamp"]] <- "2026-07-01 05:00"
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(
        eseguita_row(applied_seal = sigillo_eseguito())
      )),
      storia = storia,
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(
      createdDateTime = "2026-07-15T08:00:00Z"
    )),
    dry_run = FALSE, mailer = posta_accesa
  )

  # test
  expect_equal(dettaglio_uno(esito), "")
  expect_equal(entra_scritti()[["applied_entra_id"]], graph_user()[["id"]])
})


test_that("una data di creazione illeggibile non scrive l'id e non ferma la riga", { # nolint: line_length_linter.
  # eval
  esito <- giro_coppia(
    directory = directory_doppia(graph_user(createdDateTime = "ieri")),
    mailer = posta_accesa
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_equal(dettaglio_uno(esito), "")
  expect_null(entra_scritti())
})


test_that("con la versione non certa il giro non controlla l'id e non lo scrive", { # nolint: line_length_linter.
  # eval
  # A seal no state of the log gives: the version carried out is read as the
  # 0.25.0 read it, and the name it gives may be wrong.
  esito <- giro_entra(
    directory_doppia(mario_b()),
    cambi = list(applied_seal = "000000000000", role_name = "read only"),
    storia = list(cambio(anna)),
    eseguito = eseguita_con_id("000000000000"),
    mailer = posta_accesa
  )

  # test
  expect_false(grepl("TRASPORTO_NOME_RIASSEGNATO", dettaglio_uno(esito)))
  expect_null(entra_scritti())
})


test_that("col log dei proprietari non letto il giro non scrive nessun id", {
  # eval
  giro(
    log_illeggibile(registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    )),
    istanza_che_scrive(), dry_run = FALSE
  )

  # test
  expect_null(entra_scritti())
})


test_that("senza l'account del canale il giro non scrive nessun id", {
  # eval
  giro(
    registro_con_log(
      record_json(list(record_id = "1")),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), dry_run = FALSE, channel_account = NULL
  )

  # test
  expect_null(entra_scritti())
})


test_that("il giro simulato non scrive nessun id, e il nome ridato esce come errore di trasporto", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(), applied_entra_id = id_a
      ))),
      storia = eseguita_con_id(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(mario_b()),
    dry_run = TRUE
  )
  primo <- entra_scritti()
  giro(
    registro_con_log(
      record_json(list(record_id = "2")),
      creazioni = creazioni_finte(creata_da_anna("2"))
    ),
    istanza_che_scrive(), dry_run = TRUE
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "transport_error")
  expect_equal(dettaglio_uno(esito), "TRASPORTO_NOME_RIASSEGNATO")
  expect_null(primo)
  expect_null(entra_scritti())
})


# The calls the round made for the owners' log, `logtype = "record"`.
letture_proprietari <- function() {
  Filter(function(req) {
    data <- req[["body"]][["data"]]
    identical(form_field_value(data[["content"]] %||% ""), "log") &&
      identical(form_field_value(data[["logtype"]] %||% ""), "record")
  }, inviate)
}


test_that("un registro con la sola riga sigillata ferma sulla sua identita' legge il log dei proprietari", { # nolint: line_length_linter.
  # eval
  # The rename with the internal contact, alone: no row admitted, none
  # waiting, none changed, none asked in step 3b.
  esito <- giro_entra_interna(
    directory_doppia(mario_a(userPrincipalName = rinominato)),
    mailer = posta_accesa
  )

  # test
  expect_length(letture_proprietari(), 1L)
  expect_equal(dettaglio_uno(esito), "TRASPORTO_ACCOUNT_RINOMINATO")
})

# ---- The message of a row stopped on its pair that names nobody (0.27.0) ----


test_that("la mail di una riga ferma che non nomina nessuno non dice la proposta come account trovato (RN2)", { # nolint: line_length_linter.
  # eval
  posta <- posta_raccolta()
  giro_coppia(
    list(applied_seal = ""),
    directory = directory_vuota(),
    istanza = istanza_doppia(
      list(username = anna, project_id = 9003L, user_rights = 1L),
      list(username = mario, project_id = 9003L, user_rights = 0L),
      noti = mario
    ),
    mailer = posta[["mailer"]], copy_to = "it@example.org"
  )
  corpi <- vapply(posta[["mandate"]](), function(m) m[["body"]], "")

  # test
  # A row stopped on its pair whose resolution names nobody has no account
  # found: the proposal is a name for somebody to create, and the entry of
  # `TRASPORTO_IDENTITA_CAMBIATA` does not name it.
  expect_true(any(grepl(
    "su Entra il suo account non corrisponde pi\u00f9", corpi, fixed = TRUE
  )))
  expect_false(any(grepl("mario.rossi.2@", corpi, fixed = TRUE)))
})


# ---- A held row that names nobody asks for the seal left (RE1) ----

# From the review of the unit E of the 0.27.0 (`revisione-entra/
# test-zz-revisione-entra.R`, REx1). Mario's row 1 with the internal
# contact, carried out and sealed; Bruno, who does not own it, changes the
# role, so the row waits for Anna's approval. On Entra Mario's account
# carries now another surname: the resolution gives no verdict. The door
# does not write the name of such a row (RR1), so the seal the message asks
# for has to be the one of the row with the name carried out, or the
# approval never matches.
riga_re1 <- function(...) {
  eseguita_row(
    applied_seal = sigillo_interna(), contact_email = mario,
    role_name = "read only", ...
  )
}

giro_re1 <- function(riga, storia) {
  giro(
    registro_con_log(
      do.call(record_json, list(riga)),
      storia = c(storia, carried_out(sigillo_interna())),
      creazioni = creazioni_finte(creata_interna())
    ),
    istanza_che_scrive(),
    directory = directory_doppia(graph_user(surname = "Neri")),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa
  )
}


test_that("una riga trattenuta che non nomina nessuno chiede il sigillo col nome eseguito (REx1)", { # nolint: line_length_linter.
  # eval
  esito <- giro_re1(riga_re1(), list(cambio(bruno)))
  atteso <- request_seal(riga_come_registro(
    record_id = "1", username = mario, contact_email = mario,
    role_name = "read only"
  ))

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_equal(
    as.character(esito[["esiti"]][["outcome_detail"]]),
    paste0("SIGILLO_DIVERSO:", atteso)
  )
  expect_null(identita_scritte())
})


test_that("l'approvazione del proprietario col sigillo chiesto passa al giro dopo (REx1-seguito)", { # nolint: line_length_linter.
  # eval
  primo <- giro_re1(riga_re1(), list(cambio(bruno)))
  chiesto <- sub(
    "^SIGILLO_DIVERSO:", "", as.character(primo[["esiti"]][["outcome_detail"]])
  )
  secondo <- giro_re1(
    riga_re1(approved_seal = chiesto),
    list(approvazione(anna, chiesto), cambio(bruno))
  )

  # test
  # Approved, the row goes on to the code of its identity, which names what
  # the referent can correct.
  expect_false(identical(
    as.character(secondo[["esiti"]][["outcome"]]), "held"
  ))
  expect_match(
    as.character(secondo[["esiti"]][["outcome_detail"]]), "^DATO_"
  )
})


# ---- A simulated round and the fill (RE2) ----

# From the review of the unit E of the 0.27.0 (REx3): a sealed row, intact,
# with no identifier, whose account was born before the seal. A real round
# writes the identifier the fill finds; a simulated one writes nothing.
giro_re2 <- function(dry_run) {
  giro(
    registro_con_log(
      do.call(record_json, list(
        eseguita_row(applied_seal = sigillo_eseguito())
      )),
      storia = carried_out(sigillo_eseguito()),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory = directory_doppia(graph_user(id = id_a)),
    dry_run = dry_run, mailer = posta_accesa
  )
}


test_that("il giro simulato non scrive l'id che il riempimento troverebbe (REx3)", { # nolint: line_length_linter.
  # eval
  giro_re2(dry_run = TRUE)

  # test
  expect_null(entra_scritti())
})


test_that("lo stesso giro vero scrive l'id che il riempimento trova (REx3-controllo)", { # nolint: line_length_linter.
  # eval
  giro_re2(dry_run = FALSE)

  # test
  expect_equal(entra_scritti()[["applied_entra_id"]], id_a)
})


# ---- A revoked row that leaves by the item 12 and names nobody (RE3) ----

# From the review of the unit E of the 0.27.0 (REx4b, on G4 of the review of
# the pair of the 0.26.0). The register holds the new name, written by the
# door of the 0.25.0 above the seal, and the row is revoked; two accounts
# carry Mario's contact and none his name, so the resolution is
# `ambiguous`, which names nobody. The row leaves by the item 12 and revokes
# the name carried out, and the door writes that name back: `nobody` must
# not take the write away from it.
test_that("una revoca che esce dalla 12 con la risoluzione ambigua riporta il nome eseguito (REx4b)", { # nolint: line_length_linter.
  # eval
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(), username = rinominato,
        request_status = "revoked"
      ))),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'")),
        list(list(
          username = "svc-canale-ubep", action = "Update record (API) 1",
          record = "1",
          details = paste0(
            "username = '", rinominato, "', identity = 'existing'"
          )
        )),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(),
    directory = directory_doppia(
      graph_user(
        id = "00000000-0000-0000-0000-0000000000c1",
        userPrincipalName = rinominato
      ),
      graph_user(
        id = "00000000-0000-0000-0000-0000000000c2",
        userPrincipalName = "mario.rossi.altro@ubep.unipd.it"
      )
    ),
    dry_run = FALSE
  )
  scritte <- identita_scritte()

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "applied")
  expect_true(mario %in% revocati())
  expect_false(is.null(scritte))
  expect_true(mario %in% as.character(scritte[["username"]]))
})


# Un registro di quattro righe che passano per rami diversi della
# risoluzione: una persona che c'e', una da creare, un omonimo senza il
# recapito, un recapito interno. Fatto di nuovo a ogni chiamata, perche' i
# doppi tengono lo stato delle scritture. La creazione risponde con la sua
# data di nascita, cosi' la posta del benvenuto non dipende dall'orologio.
giro_misto <- function() {
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(record_json(
      list(record_id = "1"),
      list(
        record_id = "2", first_name = "Luigi", last_name = "Neri",
        contact_email = "luigi.neri@example.org"
      ),
      list(
        record_id = "3", first_name = "Giulia", last_name = "Verdi",
        contact_email = "giulia.altra@example.org"
      ),
      list(
        record_id = "4", first_name = "Paolo", last_name = "Bianchi",
        contact_email = "Paolo.Bianchi@ubep.unipd.it"
      )
    )),
    istanza_che_scrive(),
    directory = directory_doppia(
      graph_user(),
      graph_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "giulia.verdi@ubep.unipd.it",
        givenName = "Giulia", surname = "Verdi",
        officeLocation = "giulia.verdi@example.org"
      ),
      graph_user(
        id = "00000000-0000-0000-0000-000000000003",
        userPrincipalName = "giulia.verdi.2@ubep.unipd.it",
        givenName = "Giulia", surname = "Verdi", officeLocation = NULL
      ),
      graph_user(
        id = "00000000-0000-0000-0000-000000000004",
        userPrincipalName = "paolo.bianchi@ubep.unipd.it",
        givenName = "Paolo", surname = "Bianchi", officeLocation = NULL
      )
    ),
    creazione = function(req) {
      httr2::response(
        status_code = 201L,
        headers = list(`Content-Type` = "application/json"),
        body = charToRaw(paste0(
          '{"id":"00000000-0000-0000-0000-00000000000a",',
          '"createdDateTime":"2026-08-14T03:00:30Z"}'
        ))
      )
    },
    mailer = posta[["mailer"]],
    dry_run = FALSE
  )
  list(
    esito = esito,
    filo = lapply(inviate, function(req) {
      list(req[["url"]], req[["method"]], req[["body"]][["data"]])
    }),
    posta = posta[["mandate"]](),
    # Read here, right after this round: `inviate` is the last round's.
    creazioni = length(creazioni())
  )
}


test_that("il giro piega la directory una volta, non una per riga", {
  # eval
  # Fissato da quante volte si chiama, non da quanto dura: un conteggio non
  # dipende dalla macchina. Prima della 0.28.0 i recapiti della directory
  # si normalizzavano per ogni riga del registro, e per ogni riga di nuovo
  # al secondo passo dei nomi.
  chiamate <- 0L
  originale <- directory_contacts
  local_mocked_bindings(
    directory_contacts = function(directory) {
      chiamate <<- chiamate + 1L # nolint: assignment_linter.
      originale(directory)
    },
    directory_credential = function(length = 24L) "Fissa-0000-aA1!"
  )

  esito <- giro_misto()[["esito"]]

  # test
  expect_setequal(
    as.character(esito[["esiti"]][["record_id"]]), c("1", "2", "3", "4")
  )
  expect_identical(chiamate, 1L)
})


test_that("il giro con la directory piegata una volta fa quel che faceva main piegandola per riga", { # nolint: line_length_linter.
  # eval
  # `giro-misto-main.json` is what `giro_misto()` gave on the code just
  # before the folds, with the same key: the whole return of the round,
  # every request that left (register, instances, Graph) with its body,
  # every message, and the creations of the round. Written with
  # `jsonlite::serializeJSON()`, which brings the same object back,
  # attributes included. First made on `main` at `3ec6ae5`; made again when
  # the folds joined the 0.29.0, on the 0.29.0 without them, because the
  # 0.28.0 and the 0.29.0 had changed the messages (the outcome, the
  # requests and the creations were the same). Made again for the 0.32.0,
  # whose mails are one per owner and round (the return of the round, the
  # requests and the creations the same). To be made again only by a change
  # that means to change what the round does.
  local_mocked_bindings(
    directory_credential = function(length = 24L) "Fissa-0000-aA1!"
  )
  main <- jsonlite::unserializeJSON(paste(
    readLines(test_path("fixtures", "giro-misto-main.json"), warn = FALSE),
    collapse = "\n"
  ))

  ramo <- giro_misto()

  # test
  # The world goes through the branches the test is about: an ambiguous
  # row, one account created by this round, mail.
  esiti <- ramo[["esito"]][["esiti"]]
  expect_true(
    any(grepl("DATO_RECAPITO_NON_IDENTIFICA", esiti[["outcome_detail"]]))
  )
  expect_identical(ramo[["creazioni"]], 1L)
  expect_gt(length(ramo[["posta"]]), 0L)

  expect_identical(ramo[["esito"]], main[["esito"]])
  expect_identical(ramo[["filo"]], main[["filo"]])
  expect_identical(ramo[["posta"]], main[["posta"]])
  expect_identical(ramo[["creazioni"]], main[["creazioni"]])
})


# ---- The identity door across a round that does not act ----

# The rows the identity door writes before the loop of the instances: a row
# to grant, a closed row set back to active, a revocation that leaves by the
# item 12. A round that does not act on the instance (Rome's day changed, an
# instance that does not answer) leaves the name written, and the next round
# converges on it. And a held row gets the name its message asks the seal of.

# A register that remembers from one round to the next: the imports change
# the rows the next round exports, and every import is an event signed by the
# channel with the fields it moved, stamped `ora` (Rome's hour of the round,
# set on the attribute `stato`).
registro_che_ricorda <- function(records, storia = list(), creazioni = NULL,
                                 canale = "svc-canale-ubep") {
  base <- registro_doppio(records, creazioni = creazioni)
  stato <- new.env()
  stato$scritti <- list()
  stato$ora <- "2026-08-14 05:00"
  righe <- jsonlite::fromJSON(records, simplifyVector = FALSE)
  names(righe) <- vapply(
    righe, function(r) as.character(r[["record_id"]]), character(1)
  )
  stato$righe <- righe
  completa <- function(e) {
    utils::modifyList(
      list(timestamp = "2026-08-14 02:45", username = "",
           action = "Update record", details = "", record = "1"),
      e
    )
  }
  f <- function(data) {
    azione <- form_field_value(data[["action"]] %||% "")
    contenuto <- form_field_value(data[["content"]] %||% "")
    if (identical(azione, "import")) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      for (r in sent) {
        id <- as.character(r[["record_id"]])
        campi <- Filter(function(campo) {
          !identical(
            as.character(stato$righe[[id]][[campo]] %||% ""),
            as.character(r[[campo]])
          )
        }, setdiff(names(r), "record_id"))
        if (length(campi) == 0L) {
          next
        }
        stato$righe[[id]][campi] <- r[campi]
        stato$scritti <- c(list(list(
          timestamp = stato$ora, username = canale,
          action = paste0("Update record (API) ", id),
          details = paste0(
            campi, " = '", vapply(r[campi], as.character, ""), "'",
            collapse = ", "
          ),
          record = id
        )), stato$scritti)
      }
    }
    if (identical(contenuto, "record") && identical(azione, "export")) {
      return(as.character(jsonlite::toJSON(
        unname(stato$righe), auto_unbox = TRUE
      )))
    }
    if (identical(contenuto, "log") &&
          identical(form_field_value(data[["logtype"]] %||% ""), "record")) {
      nati <- jsonlite::fromJSON(
        base(list(content = "log", logtype = "record_add")),
        simplifyVector = FALSE
      )
      if (!is.null(names(nati))) {
        nati <- list()
      }
      return(as.character(jsonlite::toJSON(
        c(lapply(c(stato$scritti, storia), completa), nati), auto_unbox = TRUE
      )))
    }
    if (identical(contenuto, "log") && is.null(data[["logtype"]])) {
      inizio <- form_field_value(data[["beginTime"]] %||% "")
      riga <- form_field_value(data[["record"]] %||% "")
      eventi <- Filter(
        function(e) {
          (!nzchar(inizio) || e[["timestamp"]] >= inizio) &&
            (!nzchar(riga) || identical(e[["record"]], riga))
        },
        lapply(c(stato$scritti, storia), completa)
      )
      return(as.character(jsonlite::toJSON(eventi, auto_unbox = TRUE)))
    }
    base(data)
  }
  attr(f, "stato") <- stato
  f
}

# An instance the first round cannot reach and the next ones can.
istanza_muta_poi <- function(istanza) {
  stato <- new.env()
  stato$accesa <- FALSE
  f <- function(data) {
    if (!stato$accesa) {
      stop("Could not resolve host")
    }
    istanza(data)
  }
  attr(f, "stato") <- stato
  f
}

# Three rounds on the same register. The first runs at 23:59 of Rome on the
# 16th of August and does not act on the instance: Rome's day has changed
# before it writes (`fermo = "giorno"`, TRASPORTO_GIORNO_CAMBIATO), or the
# instance does not answer (`fermo = "muta"`, TRASPORTO_NON_RAGGIUNGIBILE).
# The second runs on the 17th, the third four hours later. What each round
# asked of the instance and told the register is read right after it.
tre_giri <- function(reg, istanza, directory, fermo) {
  ist <- if (identical(fermo, "muta")) istanza_muta_poi(istanza) else istanza
  giro_ora <- function(ora, at, ...) {
    attr(reg, "stato")$ora <- ora
    posta <- posta_raccolta()
    esito <- giro(
      reg, ist, directory = directory, dry_run = FALSE,
      copy_to = "it@example.org", mailer = posta[["mailer"]], at = at, ...
    )
    list(
      esito = esito, posta = posta[["mandate"]](), revocati = revocati(),
      scritture = length(scritture()), identita = identita_scritte()
    )
  }
  primo <- giro_ora(
    "2026-08-16 23:59", "2026-08-16 21:59",
    oggi = if (identical(fermo, "giorno")) as.Date("2026-08-17")
  )
  if (identical(fermo, "muta")) {
    attr(ist, "stato")$accesa <- TRUE
  }
  secondo <- giro_ora("2026-08-17 05:00", "2026-08-17 03:00")
  terzo <- giro_ora("2026-08-17 09:00", "2026-08-17 07:00")
  list(primo = primo, secondo = secondo, terzo = terzo, reg = reg)
}

codice_fermo <- c(
  giorno = "TRASPORTO_GIORNO_CAMBIATO", muta = "TRASPORTO_NON_RAGGIUNGIBILE"
)

# The outcomes of one of the rounds of `tre_giri()`.
esiti_del_giro <- function(giro_letto) {
  as.character(giro_letto[["esito"]][["esiti"]][["outcome"]])
}

# What the three rounds of a row that grants must show: the first writes on
# the instance nothing and the name `nome` on the register; the second
# grants once, with one access message; the third sends no other.
attesa_concessione <- function(giri, fermo, nome) {
  primo <- giri[["primo"]]
  secondo <- giri[["secondo"]]
  terzo <- giri[["terzo"]]
  # nolint start: object_usage_linter. The helper lives in helper-finti.R.
  accessi <- function(posta) {
    Filter(function(m) e_di_accesso(m[["subject"]]), posta)
  }
  # nolint end
  testthat::expect_equal(
    dettaglio_uno(primo[["esito"]]), codice_fermo[[fermo]]
  )
  testthat::expect_identical(primo[["scritture"]], 0L)
  testthat::expect_equal(
    as.character(primo[["identita"]][["username"]]), nome
  )
  testthat::expect_length(accessi(primo[["posta"]]), 0L)

  testthat::expect_equal(esiti_del_giro(secondo), "applied")
  testthat::expect_equal(dettaglio_uno(secondo[["esito"]]), "")
  testthat::expect_identical(secondo[["scritture"]], 1L)
  testthat::expect_length(accessi(secondo[["posta"]]), 1L)

  testthat::expect_length(accessi(terzo[["posta"]]), 0L)
  testthat::expect_false(any(esiti_del_giro(terzo) %in% "held"))
}

# The closed row without `applied_entra_id` set back to active by Anna, the
# account of before still holding the name (T2 of the reopened row, I1 of
# the final review of the interactions), with the role changed or not.
chiusa_riattivata_senza_id <- function(riattivazione) {
  cambi <- list()
  if (grepl("role_name", riattivazione, fixed = TRUE)) {
    cambi <- list(role_name = "read only")
  }
  registro_che_ricorda(
    do.call(record_json, list(utils::modifyList(eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = "",
      username = "", identity = "absent", applied_as = "absent",
      request_status = "active"
    ), cambi))),
    storia = c(
      list(cambio(anna, riattivazione, timestamp = "2026-08-15 10:00")),
      storia_chiusa_assente()[1:4],
      carried_out(sigillo_eseguito())
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
}

# REx4b of the review of the unit E of the 0.27.0: the register holds the
# new name, written by the door of the 0.25.0 above the seal, and the row is
# revoked; the resolution is `ambiguous`. The row leaves by the item 12, and
# the door writes the name carried out back before the instance is asked.
giri_voce_12 <- function(fermo) {
  tre_giri(
    registro_che_ricorda(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_eseguito(), username = rinominato,
        request_status = "revoked"
      ))),
      storia = c(
        list(cambio(anna, "request_status = 'revoked'")),
        list(list(
          username = "svc-canale-ubep", action = "Update record (API) 1",
          record = "1",
          details = paste0(
            "username = '", rinominato, "', identity = 'existing'"
          )
        )),
        carried_out(sigillo_eseguito())
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(),
    directory_doppia(
      graph_user(
        id = "00000000-0000-0000-0000-0000000000c1",
        userPrincipalName = rinominato
      ),
      graph_user(
        id = "00000000-0000-0000-0000-0000000000c2",
        userPrincipalName = "mario.rossi.altro@ubep.unipd.it"
      )
    ),
    fermo
  )
}

attesa_voce_12 <- function(giri, fermo) {
  primo <- giri[["primo"]]
  testthat::expect_equal(
    dettaglio_uno(primo[["esito"]]), codice_fermo[[fermo]]
  )
  testthat::expect_length(primo[["revocati"]], 0L)
  testthat::expect_equal(
    as.character(primo[["identita"]][["username"]]), mario
  )
  testthat::expect_equal(esiti_del_giro(giri[["secondo"]]), "applied")
  testthat::expect_equal(giri[["secondo"]][["revocati"]], mario)
  testthat::expect_false(any(esiti_del_giro(giri[["terzo"]]) %in% "held"))
}


test_that("la porta scrive il nome della riga nuova nel giro fermo sul giorno, e il giro dopo concede", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    registro_che_ricorda(
      record_json(list()), creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory_doppia(), "giorno"
  )

  # test
  attesa_concessione(giri, "giorno", mario)
})


test_that("la porta scrive il nome della riga nuova col giro sull'istanza muta, e il giro dopo concede", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    registro_che_ricorda(
      record_json(list()), creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_scrive(), directory_doppia(), "muta"
  )

  # test
  attesa_concessione(giri, "muta", mario)
})


test_that("la porta scrive il nome della riga chiusa riattivata nel giro fermo, e il giro dopo concede una volta (I1)", { # nolint: line_length_linter.
  # Both stops, with the role changed by the reopening and without.
  for (fermo in names(codice_fermo)) {
    for (riattivazione in c(
      "request_status = 'active'",
      "request_status = 'active', role_name = 'read only'"
    )) {
      # eval
      giri <- tre_giri(
        chiusa_riattivata_senza_id(riattivazione), istanza_che_scrive(),
        directory_doppia(mario_a()), fermo
      )

      # test
      attesa_concessione(giri, fermo, mario)
      expect_equal(
        attr(giri[["reg"]], "stato")$righe[["1"]][["applied_entra_id"]], id_a
      )
    }
  }
})


test_that("la porta riporta il nome eseguito della revoca che esce dalla 12 nel giro fermo sul giorno, e il giro dopo lo revoca", { # nolint: line_length_linter.
  # eval
  giri <- giri_voce_12("giorno")

  # test
  attesa_voce_12(giri, "giorno")
})


test_that("la porta riporta il nome eseguito della revoca che esce dalla 12 col giro sull'istanza muta, e il giro dopo lo revoca", { # nolint: line_length_linter.
  # eval
  giri <- giri_voce_12("muta")

  # test
  attesa_voce_12(giri, "muta")
})


test_that("la riga chiusa e revocata trattenuta per la mano di un altro prende il nome come prima, e la mail chiede il sigillo di quel nome", { # nolint: line_length_linter.
  # eval
  # Bruno changed the role of Anna's closed row, revoked: held. The message
  # asks Anna for the seal computed on the name resolved, so the register
  # has to hold that name, as on any other held row.
  posta <- posta_raccolta()
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "revoked", role_name = "read only"
      ))),
      storia = c(
        list(cambio(bruno, "role_name = 'read only'",
                    timestamp = "2026-08-16 09:00")),
        storia_chiusa_assente()
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(), directory = directory_doppia(mario_b()),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta[["mailer"]],
    at = "2026-08-17 03:00"
  )
  sigillo <- sub("^SIGILLO_DIVERSO:", "", dettaglio_uno(esito))

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(revocati(), 0L)
  expect_equal(as.character(identita_scritte()[["username"]]), mario)
  expect_equal(sigillo, request_seal(riga_come_registro(
    record_id = "1", username = mario, request_status = "revoked",
    role_name = "read only"
  )))
})


test_that("la riga chiusa e revocata trattenuta la cui risoluzione non nomina nessuno non riceve username ne' identity, nemmeno dopo l'istanza", { # nolint: line_length_linter.
  # eval
  # The same held row, with a namesake under another contact in the
  # directory: `ambiguous`. The door stays shut on a sealed row that names
  # nobody (RR1), the second write too: `username` and `identity` go
  # together or not at all (L6), so no `identity = 'ambiguous'` beside the
  # name carried out. RF7 of the review of the correction of F1.
  esito <- giro(
    registro_con_log(
      do.call(record_json, list(eseguita_row(
        applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
        username = "", identity = "absent", applied_as = "absent",
        request_status = "revoked", role_name = "read only"
      ))),
      storia = c(
        list(cambio(bruno, "role_name = 'read only'",
                    timestamp = "2026-08-16 09:00")),
        storia_chiusa_assente()
      ),
      creazioni = creazioni_finte(creata_da_anna())
    ),
    istanza_che_revoca(),
    directory = directory_doppia(graph_user(
      id = id_b, officeLocation = "altro.rossi@example.org"
    )),
    dry_run = FALSE, copy_to = "it@example.org", mailer = posta_accesa,
    at = "2026-08-17 03:00"
  )

  # test
  expect_equal(as.character(esito[["esiti"]][["outcome"]]), "held")
  expect_length(revocati(), 0L)
  expect_null(identita_scritte())
})


# ---- The closed and revoked row across a round that does not act (F1) ----

# F1 of the final review of the interactions of the 0.29.0, way (a): a
# closed row (the channel's last seal is the closure's, under the empty
# name) revoked by its owner. The identity door used to write the resolved
# name on it before the loop of the instances; a round that then did not act
# there (Rome's day changed, an instance that does not answer) left the row
# differing from its seal by the channel's hand alone, and the next round
# held it on SIGILLO_DIVERSO with no author. The name enters with the seal of
# the revocation, once the instance has acted.

# What the three rounds of a closed and revoked row must show: the first
# revokes nothing and writes no name; the second revokes `nome`, `applied`,
# with no held outcome and no message asking for an approval; the third
# finds the row intact and does nothing more.
attesa_revoca_chiusa <- function(giri, fermo, nome) {
  primo <- giri[["primo"]]
  secondo <- giri[["secondo"]]
  terzo <- giri[["terzo"]]
  testthat::expect_equal(
    dettaglio_uno(primo[["esito"]]), codice_fermo[[fermo]]
  )
  testthat::expect_length(primo[["revocati"]], 0L)
  testthat::expect_null(primo[["identita"]])

  testthat::expect_equal(esiti_del_giro(secondo), "applied")
  testthat::expect_equal(dettaglio_uno(secondo[["esito"]]), "")
  testthat::expect_equal(secondo[["revocati"]], nome)
  testthat::expect_false(
    any(grepl("^TRASPORTO_", secondo[["esito"]][["errori"]]))
  )
  corpi <- vapply(secondo[["posta"]], function(m) m[["body"]], character(1))
  testthat::expect_false(any(grepl("Approve this change", corpi, fixed = TRUE)))

  testthat::expect_false(any(esiti_del_giro(terzo) %in% "held"))
  testthat::expect_length(terzo[["revocati"]], 0L)
}

# The closed row without `applied_entra_id`, set back to active, stopped for
# IT and revoked by Anna as the message asks (X1 of the adversarial tests of
# the reopened row): I5 of the final review of the interactions.
chiusa_revocata_senza_id <- function() {
  registro_che_ricorda(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = "",
      username = "", identity = "absent", applied_as = "absent",
      request_status = "revoked"
    ))),
    storia = c(
      list(
        cambio(anna, "request_status = 'revoked'",
               timestamp = "2026-08-16 09:00"),
        cambio(anna, "request_status = 'active'",
               timestamp = "2026-08-15 10:00")
      ),
      storia_chiusa_assente()[1:4],
      carried_out(sigillo_eseguito())
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
}

# The closed row with the identifier, left revoked or set back to active and
# revoked again (`riattivata`).
chiusa_revocata_con_id <- function(riattivata = FALSE) {
  storia <- storia_chiusa_assente()
  if (riattivata) {
    storia <- c(
      list(
        cambio(anna, "request_status = 'revoked'",
               timestamp = "2026-08-16 09:00"),
        cambio(anna, "request_status = 'active'",
               timestamp = "2026-08-15 10:00")
      ),
      storia
    )
  }
  registro_che_ricorda(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
      username = "", identity = "absent", applied_as = "absent",
      request_status = "revoked"
    ))),
    storia = storia,
    creazioni = creazioni_finte(creata_da_anna())
  )
}

# E1 of the design of the 0.29.0: the closed row with the identifier, set
# back to active with the account renamed and revoked again. Its revocation
# goes to the name resolved, the new one, not on the project: the old login
# stays, as D4 (a) leaves it. Across a round that does not act it must do
# what it does in one round. `solo` is that round.
giri_e1 <- function(fermo) {
  istanza <- function() {
    istanza_doppia(
      list(username = anna, user_rights = 1L),
      list(username = mario, role_name = "data entry", user_rights = 0L)
    )
  }
  directory <- directory_doppia(mario_a(userPrincipalName = rinominato))
  solo <- giro(
    chiusa_revocata_con_id(riattivata = TRUE), istanza(),
    directory = directory, dry_run = FALSE, copy_to = "it@example.org",
    mailer = posta_accesa, at = "2026-08-17 03:00"
  )
  revocati_solo <- revocati()
  c(
    tre_giri(
      chiusa_revocata_con_id(riattivata = TRUE), istanza(), directory, fermo
    ),
    list(solo = solo, revocati_solo = revocati_solo)
  )
}


test_that("la revoca della riga chiusa e riattivata senza id passa il giro fermo sul giorno e revoca il nome eseguito al giro dopo (I5)", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    chiusa_revocata_senza_id(), istanza_che_revoca(),
    directory_doppia(graph_user(id = id_b, createdDateTime = "ieri")),
    "giorno"
  )

  # test
  attesa_revoca_chiusa(giri, "giorno", mario)
})


test_that("la revoca della riga chiusa e riattivata senza id passa l'istanza muta e revoca il nome eseguito al giro dopo (I5)", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    chiusa_revocata_senza_id(), istanza_che_revoca(),
    directory_doppia(graph_user(id = id_b, createdDateTime = "ieri")),
    "muta"
  )

  # test
  attesa_revoca_chiusa(giri, "muta", mario)
})


test_that("la riga chiusa e rimasta revocata col nome ridato passa il giro fermo sul giorno e revoca il nome risolto al giro dopo (G3)", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    chiusa_revocata_con_id(), istanza_che_revoca(),
    directory_doppia(mario_b()), "giorno"
  )

  # test
  attesa_revoca_chiusa(giri, "giorno", mario)
})


test_that("la riga chiusa e rimasta revocata col nome ridato passa l'istanza muta e revoca il nome risolto al giro dopo (G3)", { # nolint: line_length_linter.
  # eval
  giri <- tre_giri(
    chiusa_revocata_con_id(), istanza_che_revoca(),
    directory_doppia(mario_b()), "muta"
  )

  # test
  attesa_revoca_chiusa(giri, "muta", mario)
})


test_that("la riga chiusa con l'account rinominato, revocata, passa il giro fermo sul giorno e al giro dopo fa quel che fa in un giro (E1)", { # nolint: line_length_linter.
  # eval
  giri <- giri_e1("giorno")

  # test
  expect_equal(as.character(giri[["solo"]][["esiti"]][["outcome"]]), "applied")
  expect_false(mario %in% giri[["revocati_solo"]])
  attesa_revoca_chiusa(giri, "giorno", giri[["revocati_solo"]])
})


test_that("la riga chiusa con l'account rinominato, revocata, passa l'istanza muta e al giro dopo fa quel che fa in un giro (E1)", { # nolint: line_length_linter.
  # eval
  giri <- giri_e1("muta")

  # test
  expect_equal(as.character(giri[["solo"]][["esiti"]][["outcome"]]), "applied")
  expect_false(mario %in% giri[["revocati_solo"]])
  attesa_revoca_chiusa(giri, "muta", giri[["revocati_solo"]])
})


test_that("la riga chiusa e revocata il cui nome non arriva al registro non si sigilla, e il giro dopo la chiude", { # nolint: line_length_linter.
  # eval
  # The name left for later is written after the instance has acted; if
  # that write does not arrive, a seal covering the name would leave the
  # register on another version than the seal, and the next round would
  # hold the row.
  dentro <- chiusa_revocata_con_id()
  reg <- registro_che_scade(dentro, "username", applica = FALSE)
  ist <- istanza_che_revoca()
  directory <- directory_doppia(mario_b())
  giro_ora <- function(ora, at) {
    attr(dentro, "stato")$ora <- ora
    esito <- giro(
      reg, ist, directory = directory, dry_run = FALSE,
      copy_to = "it@example.org", mailer = posta_accesa, at = at
    )
    list(
      esito = esito, revocati = revocati(),
      riga = attr(dentro, "stato")$righe[["1"]]
    )
  }
  primo <- giro_ora("2026-08-17 05:00", "2026-08-17 03:00")
  secondo <- giro_ora("2026-08-17 09:00", "2026-08-17 07:00")
  terzo <- giro_ora("2026-08-17 13:00", "2026-08-17 11:00")

  # test
  expect_equal(primo[["revocati"]], mario)
  expect_true(any(grepl("^TRASPORTO_", primo[["esito"]][["errori"]])))
  expect_equal(primo[["riga"]][["username"]], "")
  expect_equal(primo[["riga"]][["applied_seal"]], sigillo_chiusa_assente)
  expect_equal(as.character(secondo[["esito"]][["esiti"]][["outcome"]]),
               "applied")
  expect_equal(secondo[["riga"]][["username"]], mario)
  expect_false(identical(
    secondo[["riga"]][["applied_seal"]], sigillo_chiusa_assente
  ))
  expect_false(any(
    as.character(terzo[["esito"]][["esiti"]][["outcome"]]) %in% "held"
  ))
  expect_length(terzo[["revocati"]], 0L)
})


test_that("la riga chiusa e revocata il cui nome arriva al registro senza risposta si sigilla, e il giro dopo non la trattiene", { # nolint: line_length_linter.
  # eval
  # The other half of the write that does not answer: REDCap applied the
  # name and the answer was lost. Left unsealed, the register would hold
  # the channel's name over the closure's seal, and the next round would
  # hold the row with no author (RF3 of the review of the correction of
  # F1). The round reads the name back and seals the row that holds it.
  dentro <- chiusa_revocata_con_id()
  reg <- registro_che_scade(dentro, "username", applica = TRUE)
  ist <- istanza_che_revoca()
  directory <- directory_doppia(mario_b())
  giro_ora <- function(ora, at) {
    attr(dentro, "stato")$ora <- ora
    posta <- posta_raccolta()
    esito <- giro(
      reg, ist, directory = directory, dry_run = FALSE,
      copy_to = "it@example.org", mailer = posta[["mailer"]], at = at
    )
    list(
      esito = esito, revocati = revocati(), posta = posta[["mandate"]](),
      riga = attr(dentro, "stato")$righe[["1"]]
    )
  }
  primo <- giro_ora("2026-08-17 05:00", "2026-08-17 03:00")
  secondo <- giro_ora("2026-08-17 09:00", "2026-08-17 07:00")

  # test
  expect_equal(primo[["revocati"]], mario)
  expect_true(any(grepl("^TRASPORTO_", primo[["esito"]][["errori"]])))
  expect_equal(primo[["riga"]][["username"]], mario)
  expect_false(identical(
    primo[["riga"]][["applied_seal"]], sigillo_chiusa_assente
  ))
  expect_false(any(
    as.character(secondo[["esito"]][["esiti"]][["outcome"]]) %in% "held"
  ))
  expect_length(secondo[["revocati"]], 0L)
  corpi <- vapply(secondo[["posta"]], function(m) m[["body"]], character(1))
  expect_false(any(grepl("Approve this change", corpi, fixed = TRUE)))
})


# ---- A closed row with the name of the channel and something more ----

# The closed row (the channel's last seal is the closure's, under the empty
# name) whose name the channel wrote over the closure in a round that did
# not seal it (RF1 and RF4 of the review of the correction of F1). Guards
# of what a round does with it when something else differs from the
# closure too: another field, a human author, a name written by an account
# that is not the channel, a row that asks for an access. Each stops as it
# did when the review was made.

# One round on a register that remembers, at Rome's hour `ora`.
giro_che_ricorda <- function(reg, ist, directory, ora, at, ...) {
  attr(reg, "stato")$ora <- ora
  posta <- posta_raccolta()
  esito <- giro(
    reg, ist, directory = directory, dry_run = FALSE,
    copy_to = "it@example.org", mailer = posta[["mailer"]], at = at, ...
  )
  list(
    esito = esito, posta = posta[["mandate"]](), revocati = revocati(),
    identita = identita_scritte(), riga = attr(reg, "stato")$righe[["1"]]
  )
}

# A write by `chi` on that register, above every other event.
scrive_nel_registro <- function(reg, chi, campi, ora) {
  stato <- attr(reg, "stato")
  stato$righe[["1"]][names(campi)] <- campi
  stato$scritti <- c(list(list(
    timestamp = ora, username = chi, action = "Update record 1",
    details = paste0(
      names(campi), " = '", unlist(campi), "'", collapse = ", "
    ),
    record = "1"
  )), stato$scritti)
  invisible(reg)
}

# Whether any message of a round asks for an approval.
chiede_approvazione <- function(giro_letto) {
  corpi <- vapply(giro_letto[["posta"]], function(m) m[["body"]], character(1))
  any(grepl("Approve this change", corpi, fixed = TRUE))
}

# The closed row with the identifier, left revoked, whose name the channel
# wrote over the closure's seal at 23:59 of the 16th in a round that did not
# act (the state a round of the 0.28.0 left, RF4). `cambi` are fields the
# register holds beyond that; `chi` is who wrote the name; `sopra` are
# events above it, newest first; `sigillo` and `chiusura` the seal and the
# events of the closure.
chiusa_col_nome_del_canale <- function(cambi = list(),
                                       chi = "svc-canale-ubep",
                                       sopra = list(),
                                       sigillo = sigillo_chiusa_assente,
                                       chiusura = storia_chiusa_assente()) {
  riga <- utils::modifyList(eseguita_row(
    applied_seal = sigillo, applied_entra_id = id_a, username = mario,
    identity = "existing", applied_as = "absent", request_status = "revoked",
    outcome = "transport_error", outcome_detail = "TRASPORTO_NON_RAGGIUNGIBILE"
  ), cambi)
  nome <- if (identical(chi, "svc-canale-ubep")) {
    paste0("username = '", mario, "', identity = 'existing'")
  } else {
    paste0("username = '", mario, "'")
  }
  registro_che_ricorda(
    do.call(record_json, list(riga)),
    storia = c(
      sopra,
      list(
        list(
          timestamp = "2026-08-16 23:59", username = "svc-canale-ubep",
          action = "Update record (API) 1", record = "1",
          details = paste0(
            "outcome = 'transport_error', ",
            "outcome_detail = 'TRASPORTO_NON_RAGGIUNGIBILE'"
          )
        ),
        list(
          timestamp = "2026-08-16 23:59", username = chi,
          action = "Update record (API) 1", record = "1", details = nome
        )
      ),
      chiusura
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
}

# One round on the row of RF4 with something more than the name: what it
# answers, for the guards.
un_giro_sul_nome <- function(reg, istanza = istanza_che_revoca()) {
  giro_che_ricorda(
    reg, istanza, directory_doppia(mario_b()),
    "2026-08-17 05:00", "2026-08-17 03:00"
  )
}

esito_e_dettaglio <- function(giro_letto) {
  paste(
    esiti_del_giro(giro_letto),
    sub(":.*$", "", dettaglio_uno(giro_letto[["esito"]]))
  )
}


test_that("la riga chiusa e revocata col nome del canale e un'altra differenza dal sigillo resta ferma come prima", { # nolint: line_length_linter.
  # Written in the register with no event in the log: no author, as the
  # name. The seal of the closure with the name emptied does not give it.
  casi <- list(
    list(list(role_name = "read only"), "held SIGILLO_DIVERSO"),
    list(list(dag_name = "gruppo_a"), "held SIGILLO_DIVERSO"),
    list(list(expiration = "2026-12-31"), "held SIGILLO_DIVERSO"),
    list(list(first_name = "Marco"), "data_error DATO_COPPIA_CAMBIATA"),
    list(list(server = "edc12"), "data_error DATO_COPPIA_CAMBIATA"),
    list(list(project_id = "9004"), "data_error DATO_COPPIA_CAMBIATA")
  )
  for (caso in casi) {
    # eval
    g <- un_giro_sul_nome(chiusa_col_nome_del_canale(caso[[1L]]))

    # test
    expect_equal(esito_e_dettaglio(g), caso[[2L]], label = names(caso[[1L]]))
    expect_length(g[["revocati"]], 0L)
  }
})


test_that("la riga chiusa e revocata col nome del canale e un cambio di un altro referente resta trattenuta", { # nolint: line_length_linter.
  # eval
  g <- un_giro_sul_nome(chiusa_col_nome_del_canale(
    list(role_name = "read only"),
    sopra = list(cambio(bruno, "role_name = 'read only'",
                        timestamp = "2026-08-17 01:00"))
  ))

  # test
  expect_equal(esito_e_dettaglio(g), "held SIGILLO_DIVERSO")
  expect_length(g[["revocati"]], 0L)
  expect_true(chiede_approvazione(g))
})


test_that("la riga chiusa e revocata il cui nome ha scritto un'utenza che non e' il canale resta trattenuta", { # nolint: line_length_linter.
  for (chi in c(bruno, "svc-vecchio-canale")) {
    # eval
    g <- un_giro_sul_nome(chiusa_col_nome_del_canale(chi = chi))

    # test
    expect_equal(dettaglio_uno(g[["esito"]]), "SIGILLO_DIVERSO:62562ba2c044")
    expect_equal(esiti_del_giro(g), "held")
    expect_length(g[["revocati"]], 0L)
  }
})


# A closure sealed on the active row under the empty name, to keep the
# requested state out of what the seal alone would answer.
sigillo_chiusa_attiva <- request_seal(riga_come_registro(
  record_id = "1", username = "", identity = "absent"
))
storia_chiusa_attiva <- function() {
  c(
    list(
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = paste0(
             "applied_seal = '", sigillo_chiusa_attiva,
             "', seal_state = 'intact'"
           )),
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = "applied_as = 'absent'"),
      list(timestamp = "2026-08-14 05:00", username = "svc-canale-ubep",
           action = "Update record (API) 1", record = "1",
           details = "username = '', identity = 'absent'")
    ),
    eseguita_con_id(sigillo_eseguito())
  )
}


test_that("la riga chiusa col nome del canale che chiede un accesso resta trattenuta e non concede", { # nolint: line_length_linter.
  # The account of before holds the name: a row let through would grant.
  casi <- list(
    chiusa_col_nome_del_canale(list(request_status = "active")),
    chiusa_col_nome_del_canale(
      list(request_status = "active"),
      sigillo = sigillo_chiusa_attiva, chiusura = storia_chiusa_attiva()
    )
  )
  for (reg in casi) {
    # eval
    g <- giro_che_ricorda(
      reg, istanza_che_scrive(), directory_doppia(mario_a()),
      "2026-08-17 05:00", "2026-08-17 03:00"
    )

    # test
    expect_equal(dettaglio_uno(g[["esito"]]), "SIGILLO_DIVERSO:ae079ddd2c78")
    expect_equal(esiti_del_giro(g), "held")
    expect_length(scritture(), 0L)
  }
})


test_that("la riga chiusa col nome del canale e un cambio di un altro referente rimesso com'era resta trattenuta", { # nolint: line_length_linter.
  # eval
  # Bruno changed the role and put it back: the fields are the closure's
  # but for the channel's name, and the log does not hold the role the
  # closure carried out, so his write is a change all the same. It guards
  # a field whose carried out value the log does not hold: with the
  # creation in the log, as in the register, the role put back is no
  # change, and the row goes on as the closure would (the test below).
  g <- un_giro_sul_nome(chiusa_col_nome_del_canale(sopra = list(
    cambio(bruno, "role_name = 'data entry'", timestamp = "2026-08-17 01:10"),
    cambio(bruno, "role_name = 'read only'", timestamp = "2026-08-17 01:00")
  )))

  # test
  expect_equal(dettaglio_uno(g[["esito"]]), "SIGILLO_DIVERSO:62562ba2c044")
  expect_equal(esiti_del_giro(g), "held")
  expect_length(g[["revocati"]], 0L)
})


test_that("la riga chiusa col nome del canale e un cambio di un altro referente rimesso com'era, col log che tiene la creazione, revoca come la chiusura", { # nolint: line_length_linter.
  # eval
  # The same two writes of Bruno, with the creation in the row's log: the
  # role carried out is in the log, the role put back is no change (option
  # (a) of 2026-10-17), and the row is the closure but for the name.
  con_creazione <- c(
    storia_chiusa_assente(),
    list(creata_da_anna(timestamp = "2026-08-10 09:00"))
  )
  g <- un_giro_sul_nome(chiusa_col_nome_del_canale(
    sopra = list(
      cambio(bruno, "role_name = 'data entry'",
             timestamp = "2026-08-17 01:10"),
      cambio(bruno, "role_name = 'read only'", timestamp = "2026-08-17 01:00")
    ),
    chiusura = con_creazione
  ))

  # test
  expect_equal(esito_e_dettaglio(g), "applied ")
  expect_equal(g[["revocati"]], mario)
  expect_false(chiede_approvazione(g))
  expect_equal(g[["riga"]][["applied_entra_id"]], id_a)
})


test_that("la riga chiusa e revocata il cui nome non e' quello che il canale ha scritto resta trattenuta", { # nolint: line_length_linter.
  # eval
  # The log says the channel wrote Mario's name; the register holds another
  # one, written by no event the log holds.
  g <- un_giro_sul_nome(chiusa_col_nome_del_canale(
    list(username = "mario.rossi.2@ubep.unipd.it")
  ))

  # test
  expect_equal(esiti_del_giro(g), "held")
  expect_match(dettaglio_uno(g[["esito"]]), "^SIGILLO_DIVERSO:")
  expect_length(g[["revocati"]], 0L)
})


# ---- The closed row revoked whose name alone the channel wrote (RF1) ----

# RF1 and RF4 of the review of the correction of F1, way (b) restricted,
# beside the way (a) (decided on 2026-11-25). A closed row (the channel's
# last seal is the closure's, under the empty name) whose owner asks for its
# revocation, where the name is the only intent field away from the
# closure's version, and the log says the channel wrote it: a round on the
# reopened row that wrote the name and did not seal it, then the owner set
# the row back to revoked (P1, P8 of the review); a round of the 0.28.0 that
# wrote the name and did not act (RF4, P2); a name that arrived with its
# answer lost, and could not be read back (RF3 without the reading). The
# change is the channel's own: the row is not held, and its revocation goes
# on. Any other difference from the closure, a human author, a name written
# by somebody else, a row that asks for an access: as before.

# What the round after the stop must show: `nome` revoked, `applied`, no
# held outcome, no message asking for an approval; and the round after it
# finds the row intact.
attesa_revoca_del_nome <- function(secondo, terzo, nome) {
  testthat::expect_equal(esiti_del_giro(secondo), "applied")
  testthat::expect_equal(dettaglio_uno(secondo[["esito"]]), "")
  testthat::expect_equal(secondo[["revocati"]], nome)
  testthat::expect_false(chiede_approvazione(secondo))
  testthat::expect_false(any(esiti_del_giro(terzo) %in% "held"))
  testthat::expect_length(terzo[["revocati"]], 0L)
}

# A round on that row on the 17th, the name given to B (G3), and the round
# after it.
due_giri_sul_nome <- function(reg, istanza = istanza_che_revoca()) {
  directory <- directory_doppia(mario_b())
  list(
    secondo = giro_che_ricorda(
      reg, istanza, directory, "2026-08-17 05:00", "2026-08-17 03:00"
    ),
    terzo = giro_che_ricorda(
      reg, istanza, directory, "2026-08-17 09:00", "2026-08-17 07:00"
    )
  )
}

# An instance that revokes, where Bruno manages the project 9003 too.
istanza_che_revoca_con_bruno <- function() {
  revocato <- FALSE
  function(data) {
    if (identical(data[["operation"]], "revoke") &&
          isFALSE(data[["dry_run"]])) {
      revocato <<- TRUE # nolint: assignment_linter.
    }
    rows <- list(list(), list(username = bruno, user_rights = 1L))
    if (!revocato) {
      rows <- c(rows, list(list(
        username = mario, project_id = 9003L, role_name = "data entry"
      )))
    }
    do.call(istanza_doppia, rows)(data)
  }
}


test_that("la riga chiusa riattivata il cui nome scrive un giro fermo, poi rimessa revocata dalla proprietaria, revoca il nome al giro dopo (RF1, P1)", { # nolint: line_length_linter.
  for (fermo in names(codice_fermo)) {
    # eval
    reg <- chiusa_riattivata_senza_id("request_status = 'active'")
    revoca <- istanza_che_revoca()
    ist <- if (identical(fermo, "muta")) istanza_muta_poi(revoca) else revoca
    directory <- directory_doppia(mario_a())
    primo <- giro_che_ricorda(
      reg, ist, directory, "2026-08-16 23:59", "2026-08-16 21:59",
      oggi = if (identical(fermo, "giorno")) as.Date("2026-08-17")
    )
    if (identical(fermo, "muta")) {
      attr(ist, "stato")$accesa <- TRUE
    }
    scrive_nel_registro(
      reg, anna, list(request_status = "revoked"), "2026-08-17 01:00"
    )
    secondo <- giro_che_ricorda(
      reg, ist, directory, "2026-08-17 05:00", "2026-08-17 03:00"
    )
    terzo <- giro_che_ricorda(
      reg, ist, directory, "2026-08-17 09:00", "2026-08-17 07:00"
    )

    # test
    # The first round wrote the name on the reopened row, and did not act.
    expect_equal(dettaglio_uno(primo[["esito"]]), codice_fermo[[fermo]])
    expect_equal(primo[["riga"]][["username"]], mario)
    attesa_revoca_del_nome(secondo, terzo, mario)
    # Nothing the revocation would not write: no identifier, no pair.
    expect_equal(
      secondo[["riga"]][["applied_entra_id"]],
      primo[["riga"]][["applied_entra_id"]]
    )
    expect_equal(secondo[["riga"]][["server"]], "edc10")
    expect_equal(secondo[["riga"]][["project_id"]], "9003")
  }
})


test_that("la riga chiusa riattivata da un altro, trattenuta, poi rimessa revocata dalla proprietaria, revoca il nome al giro dopo (RF1, P8)", { # nolint: line_length_linter.
  # eval
  # Bruno set Anna's closed row back to active: held, and the door wrote
  # the name on the active row. Anna does what the message says, puts the
  # fields back as they were: the row is revoked again.
  reg <- registro_che_ricorda(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
      username = "", identity = "absent", applied_as = "absent",
      request_status = "active"
    ))),
    storia = c(
      list(cambio(bruno, "request_status = 'active'",
                  timestamp = "2026-08-15 10:00")),
      storia_chiusa_assente()
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
  ist <- istanza_che_revoca_con_bruno()
  directory <- directory_doppia(mario_a())
  primo <- giro_che_ricorda(
    reg, ist, directory, "2026-08-16 05:00", "2026-08-16 03:00"
  )
  scrive_nel_registro(
    reg, anna, list(request_status = "revoked"), "2026-08-16 08:00"
  )
  secondo <- giro_che_ricorda(
    reg, ist, directory, "2026-08-16 09:00", "2026-08-16 07:00"
  )
  terzo <- giro_che_ricorda(
    reg, ist, directory, "2026-08-16 13:00", "2026-08-16 11:00"
  )

  # test
  expect_equal(esiti_del_giro(primo), "held")
  expect_equal(primo[["riga"]][["username"]], mario)
  attesa_revoca_del_nome(secondo, terzo, mario)
})


test_that("la riga chiusa e revocata col nome scritto dal canale prima dell'aggiornamento revoca il nome (RF4, P2)", { # nolint: line_length_linter.
  # eval
  giri <- due_giri_sul_nome(chiusa_col_nome_del_canale())

  # test
  attesa_revoca_del_nome(giri[["secondo"]], giri[["terzo"]], mario)
  expect_equal(giri[["secondo"]][["riga"]][["applied_entra_id"]], id_a)
})


# In front of `dentro`: the first import that carries `username` arrives
# and its answer is lost, and in the same round, at Rome's hour `quando`,
# the reading after it fails too, so the round cannot read the name back.
registro_che_non_rilegge <- function(dentro, quando) {
  scaduta <- FALSE
  riletto <- FALSE
  function(data) {
    azione <- form_field_value(data[["action"]] %||% "")
    contenuto <- form_field_value(data[["content"]] %||% "")
    if (identical(azione, "import") && !scaduta) {
      sent <- jsonlite::fromJSON(
        form_field_value(data[["data"]]), simplifyVector = FALSE
      )
      if (any(vapply(sent, function(r) "username" %in% names(r), NA))) {
        scaduta <<- TRUE # nolint: assignment_linter.
        dentro(data)
        scade_ora()
      }
    }
    if (scaduta && !riletto && identical(attr(dentro, "stato")$ora, quando) &&
          identical(contenuto, "record") && identical(azione, "export")) {
      riletto <<- TRUE # nolint: assignment_linter.
      scade_ora()
    }
    dentro(data)
  }
}


test_that("la riga chiusa e revocata il cui nome arriva senza risposta e non si rilegge non e' trattenuta al giro dopo (RF3 senza la rilettura)", { # nolint: line_length_linter.
  # eval
  dentro <- chiusa_revocata_con_id()
  reg <- registro_che_non_rilegge(dentro, "2026-08-17 05:00")
  ist <- istanza_che_revoca()
  directory <- directory_doppia(mario_b())
  giro_ora <- function(ora, at) {
    attr(dentro, "stato")$ora <- ora
    posta <- posta_raccolta()
    esito <- giro(
      reg, ist, directory = directory, dry_run = FALSE,
      copy_to = "it@example.org", mailer = posta[["mailer"]], at = at
    )
    list(
      esito = esito, revocati = revocati(), posta = posta[["mandate"]](),
      riga = attr(dentro, "stato")$righe[["1"]]
    )
  }
  primo <- giro_ora("2026-08-17 05:00", "2026-08-17 03:00")
  secondo <- giro_ora("2026-08-17 09:00", "2026-08-17 07:00")
  terzo <- giro_ora("2026-08-17 13:00", "2026-08-17 11:00")

  # test
  # The first round revoked, the name arrived, the seal did not.
  expect_equal(primo[["revocati"]], mario)
  expect_true(any(grepl("^TRASPORTO_", primo[["esito"]][["errori"]])))
  expect_equal(primo[["riga"]][["username"]], mario)
  expect_equal(primo[["riga"]][["applied_seal"]], sigillo_chiusa_assente)
  # The next one seals the revocation carried out.
  expect_equal(as.character(secondo[["esito"]][["esiti"]][["outcome"]]),
               "applied")
  expect_false(chiede_approvazione(secondo))
  expect_false(identical(
    secondo[["riga"]][["applied_seal"]], sigillo_chiusa_assente
  ))
  expect_false(any(
    as.character(terzo[["esito"]][["esiti"]][["outcome"]]) %in% "held"
  ))
  expect_length(terzo[["revocati"]], 0L)
})


# ---- Which writes of the name the channel's must be (RF1) ----

# The window and the writes `log_closure_named_by_channel()` reads: the
# writes of `username` above the newest execution, all the channel's, the
# newest one with the name the row holds. Each case below holds or lets go
# on only through one of those conditions.

# The name event the channel's identity door writes, at `ora`.
nome_del_canale <- function(nome = mario, ora = "2026-08-16 23:59") {
  list(
    timestamp = ora, username = "svc-canale-ubep",
    action = "Update record (API) 1", record = "1",
    details = paste0("username = '", nome, "', identity = 'existing'")
  )
}


test_that("la riga chiusa e revocata col nome scritto due volte dal canale legge la scrittura piu' recente", { # nolint: line_length_linter.
  # eval
  # Two rounds that stopped wrote the name, the account renamed between
  # them: the register holds the newer one.
  reg <- registro_che_ricorda(
    do.call(record_json, list(eseguita_row(
      applied_seal = sigillo_chiusa_assente, applied_entra_id = id_a,
      username = mario, identity = "existing", applied_as = "absent",
      request_status = "revoked", outcome = "transport_error",
      outcome_detail = "TRASPORTO_NON_RAGGIUNGIBILE"
    ))),
    storia = c(
      list(
        nome_del_canale(ora = "2026-08-17 00:30"),
        nome_del_canale("mario.rossi.vecchio@ubep.unipd.it")
      ),
      storia_chiusa_assente()
    ),
    creazioni = creazioni_finte(creata_da_anna())
  )
  g <- un_giro_sul_nome(reg)

  # test
  expect_equal(esito_e_dettaglio(g), "applied ")
  expect_equal(g[["revocati"]], mario)
})


test_that("la riga chiusa e revocata col nome del canale e un nome digitato sotto la chiusura revoca il nome", { # nolint: line_length_linter.
  casi <- list(
    # The referent typed the name in the creation, which the WI asks to
    # leave empty and the form takes.
    creazione = c(
      storia_chiusa_assente(),
      list(creata_da_anna(
        timestamp = "2026-08-10 09:00",
        details = paste0(
          creata_da_anna()[["details"]], ", username = '", mario, "'"
        )
      ))
    ),
    # The referent wrote a name between the execution before and the
    # closure: below the newest execution, out of the window.
    fra_due_esecuzioni = c(
      storia_chiusa_assente()[1:4],
      list(cambio(anna, "username = 'm.rossi@ubep.unipd.it'",
                  timestamp = "2026-08-13 10:00")),
      storia_chiusa_assente()[-(1:4)]
    )
  )
  for (caso in names(casi)) {
    # eval
    g <- un_giro_sul_nome(chiusa_col_nome_del_canale(chiusura = casi[[caso]]))

    # test
    expect_equal(esito_e_dettaglio(g), "applied ", label = caso)
    expect_equal(g[["revocati"]], mario, label = caso)
  }
})


test_that("la riga chiusa e revocata col nome del canale sopra un nome scritto da un altro, la persona assente, resta trattenuta", { # nolint: line_length_linter.
  # eval
  # Today's resolution names nobody, so the name is no change for the
  # authors: only "every write of the name is the channel's" holds it.
  reg <- chiusa_col_nome_del_canale(chiusura = c(
    list(cambio(bruno, "username = 'luigi.verdi@ubep.unipd.it'",
                timestamp = "2026-08-16 20:00")),
    storia_chiusa_assente(),
    list(creata_da_anna(timestamp = "2026-08-10 09:00"))
  ))
  g <- giro_che_ricorda(
    reg, istanza_che_revoca(), directory_vuota(),
    "2026-08-17 05:00", "2026-08-17 03:00"
  )

  # test
  expect_equal(esito_e_dettaglio(g), "held SIGILLO_DIVERSO")
  expect_length(g[["revocati"]], 0L)
})
