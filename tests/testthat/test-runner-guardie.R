test_that("the runner names neither the diff nor the writes", {
  # `dev/` is excluded from the built package, so under `R CMD check` the file
  # is not there and this skips. That is a real limit and worth naming: the
  # guard bites in the source tree, which is where the edit that would break it
  # happens, and not in CI. Whoever adds the write path runs `devtools::test()`
  # before committing; that is the gate this relies on.
  runners <- list.files(
    testthat::test_path("..", "..", "dev"),
    pattern = "^runner-.*[.]R$", full.names = TRUE
  )
  skip_if(length(runners) == 0L, "dev/ is not in the built package")
  lines <- unlist(lapply(runners, readLines, warn = FALSE))

  forbidden <- c(
    "provisioning_diff", "module_apply", "module_revoke", "credenziali"
  )
  found <- forbidden[vapply(
    forbidden,
    function(symbol) any(grepl(symbol, lines, fixed = TRUE)),
    logical(1)
  )]

  expect_equal(
    found, character(),
    info = paste(
      "The observer reads an instance's state whole, with no pairs named, so",
      "a comparison here would classify every real pair as revoked no matter",
      "how populated the register is -- the danger is not the write call but",
      "the comparison that feeds it. And a runner that names `credenziali`",
      "has a credential in a file whose whole job is to print things: what",
      "this one prints is collected by the timer and kept. Sub-project 5 will",
      "deliver them, and this is where that decision gets made again. If you",
      "are deliberately adding either, change this test in the same commit —",
      "not afterwards."
    )
  )
})


test_that("the measurement script only reads", {
  # Same limit as the runner guard above: `dev/` is not in the built package,
  # so this bites in the source tree rather than in CI.
  #
  # It is a guard of its own rather than a widening of the runner one, because
  # the runner pattern cannot simply be loosened to every dev script:
  # `riqualifica-superficie.R` calls run_conformance_check(), which writes on
  # an instance deliberately. The rule is per-script, so the exemption is too.
  script <- testthat::test_path("..", "..", "dev", "misura-canale.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  lines <- readLines(script, warn = FALSE)

  forbidden <- c(
    "provisioning_diff", "module_apply", "module_revoke",
    "run_conformance_check", "register_import"
  )
  found <- forbidden[vapply(
    forbidden,
    function(symbol) any(grepl(symbol, lines, fixed = TRUE)),
    logical(1)
  )]

  expect_equal(
    found, character(),
    info = paste(
      "This script exists to say what the served instances currently look",
      "like, and it is run precisely when somebody is unsure of that -- after",
      "an upgrade, after a module release, while diagnosing an alert. A",
      "measurement that could also change what it measures would make its own",
      "output unreadable: nobody could tell a value that was already there",
      "from one this run produced. If you are deliberately adding a write,",
      "it belongs in another script, not in this one."
    )
  )
})


test_that("no dev script carries a resource name as a fallback value", {
  # Same limit as the guard above, and for the same reason: `dev/` is not in
  # the built package, so this skips under `R CMD check` and bites in the
  # source tree, which is where the edit that would break it happens.
  dev <- testthat::test_path("..", "..", "dev")
  skip_if_not(dir.exists(dev), "dev/ is not in the built package")

  # The rule is on the *shape* of the fallback, not on a list of forbidden
  # strings, and it has to be: a guard that named the values it forbids would
  # have to write them into this file, which sits in the same public
  # repository. So it asks the one question no value can answer wrongly — is
  # this fallback a path on the machine, or a name that identifies something
  # inside the subscription?
  #
  # It is also the lesson that cost the most on 2026-08-10, in the form that
  # survives: checking for classes rather than for examples. A hand-written
  # search for "the Key Vault, the workspace, the stream" enumerates the
  # values somebody already thought of, and the one nobody thought of is
  # exactly the one that gets through.
  offending <- as.character(unlist(lapply(
    list.files(dev, pattern = "[.]R$", full.names = TRUE),
    function(file) {
      # Lines are joined before matching, because a Sys.getenv() call may be
      # split across lines: a per-line search reads the split ones as having
      # no fallback at all, which is a false green on the only shape that
      # matters here.
      text <- paste(readLines(file, warn = FALSE), collapse = " ")
      calls <- regmatches(
        text, gregexpr("Sys[.]getenv\\([^)]*,[^)]*\\)", text)
      )[[1]]
      fallbacks <- sub('^.*,\\s*"([^"]*)".*$', "\\1", calls)
      bad <- calls[nzchar(fallbacks) & !startsWith(fallbacks, "/")]
      if (length(bad)) paste0(basename(file), ": ", bad) else NULL
    }
  )))

  expect_equal(
    offending, character(),
    info = paste(
      "A fallback that is not a path on the machine is a resource name, and a",
      "resource name written as a default is a resource name published: this",
      "repository is public, and a default is not less present in the file for",
      "being less visible. Read it from the environment of the unit instead,",
      "the way UBEP_DCE and UBEP_DCR already are. A fallback that really is a",
      "path starts with a slash, and this guard stays quiet."
    )
  )
})


test_that("the guard is coarse on purpose and catches a mention in a comment", {
  # A false red here costs nothing; a false green costs a mass revocation. The
  # asymmetry is the reason the check is a plain text search rather than a
  # parse of the call graph.
  lines <- c("# nothing here", "x <- 1")
  expect_false(any(grepl("provisioning_diff", lines, fixed = TRUE)))

  lines <- c("# we must never call provisioning_diff() here", "x <- 1")
  expect_true(any(grepl("provisioning_diff", lines, fixed = TRUE)))
})


test_that("le lavorazioni pretendono l'utenza del canale e la passano", {
  # Same limit as the guards above: `dev/` is not in the built package. The
  # package believes no write of `owned_by` without the account, so a runner
  # that forgot it would keep every row with its creator and say nothing.
  # The variable is a list separated by commas, for the day the token's
  # account changes: the reading and the stop are taken out of each script
  # and run, so what is checked is what they do and not how they are spelled.
  # Only those two expressions are evaluated, from the repository's own
  # scripts, in an environment of their own.
  dev <- testthat::test_path("..", "..", "dev")
  skip_if_not(dir.exists(dev), "dev/ is not in the built package")
  for (nome in c("runner-canale.R", "runner-rapporto.R")) {
    codice <- as.list(parse(file.path(dev, nome), keep.source = FALSE))
    lettura <- Filter(function(e) {
      is.call(e) && identical(e[[1L]], as.name("<-")) &&
        identical(e[[2L]], as.name("CANALE_UTENTE"))
    }, codice)
    guardia <- Filter(function(e) {
      is.call(e) && identical(e[[1L]], as.name("if")) &&
        "CANALE_UTENTE" %in% all.names(e[[2L]])
    }, codice)
    legge <- function(valore) {
      withr::local_envvar(UBEP_CANALE_UTENTE = valore)
      ambiente <- new.env(parent = baseenv())
      for (e in c(lettura, guardia)) {
        eval(e, ambiente)
      }
      ambiente[["CANALE_UTENTE"]]
    }
    expect_length(guardia, 1L)
    expect_equal(legge("svc-nuovo"), "svc-nuovo", info = nome)
    expect_equal(
      legge(" svc-nuovo , ,SVC-Vecchio,"), c("svc-nuovo", "SVC-Vecchio"),
      info = nome
    )
    for (vuota in c("", "  ", " , ,")) {
      expect_error(legge(vuota), "UBEP_CANALE_UTENTE", info = nome)
    }
    testo <- paste(
      readLines(file.path(dev, nome), warn = FALSE), collapse = "\n"
    )
    expect_match(
      testo, "channel_account = CANALE_UTENTE", fixed = TRUE, info = nome
    )
  }
})


test_that("il rapporto legge gli approvatori di IT come il giro e li passa", {
  # Same limit as the guards above. The report of the 0.25.0 read the name
  # a stopped row was executed with from the log with the IT approvers; since
  # the 0.26.0 it reads the version the seal verifies, `log_executed_row()`,
  # and needs them no more, but the runner still passes them. The reading is
  # taken out of both scripts and run, so the two read the variable of the
  # shared environment file the same way.
  dev <- testthat::test_path("..", "..", "dev")
  skip_if_not(dir.exists(dev), "dev/ is not in the built package")
  legge <- function(nome, valore) {
    codice <- as.list(parse(file.path(dev, nome), keep.source = FALSE))
    lettura <- Filter(function(e) {
      is.call(e) && identical(e[[1L]], as.name("<-")) &&
        identical(e[[2L]], as.name("APPROVATORI_IT"))
    }, codice)
    withr::local_envvar(UBEP_APPROVATORI_IT = valore)
    ambiente <- new.env(parent = baseenv())
    for (e in lettura) {
      eval(e, ambiente)
    }
    ambiente[["APPROVATORI_IT"]]
  }
  for (valore in c("", " it-uno , ,IT-Due,", "it-uno")) {
    expect_identical(
      legge("runner-rapporto.R", valore), legge("runner-canale.R", valore),
      info = valore
    )
  }
  expect_identical(legge("runner-rapporto.R", ""), character())
  testo <- paste(
    readLines(file.path(dev, "runner-rapporto.R"), warn = FALSE),
    collapse = "\n"
  )
  expect_match(testo, "approvers = APPROVATORI_IT", fixed = TRUE)
})


test_that("la lavorazione del canale legge i banchi come l'osservatore e li passa", { # nolint: line_length_linter.
  # Same limit as the guards above. Since the 0.26.0 the round asks the
  # production instances which names REDCap knows before it creates one
  # (item 4 (b')), and never the benches: a bench switched off would stop
  # every creation. The runner reads them from the inventory as the observer
  # does, `"banco": true` and nothing else; the reading is taken out of both
  # scripts and run on the same inventory.
  dev <- testthat::test_path("..", "..", "dev")
  skip_if_not(dir.exists(dev), "dev/ is not in the built package")
  con_modulo <- list(
    list(nome = "edc01", host = "edc01.example.org"),
    list(nome = "edc02", host = "edc02.example.org", banco = TRUE),
    list(nome = "edc04", host = "edc04.example.org", banco = "true"),
    list(nome = "edc06", host = "edc06.example.org", banco = FALSE),
    list(nome = "edc08", host = "edc08.example.org", banco = TRUE)
  )
  legge <- function(nome) {
    codice <- as.list(parse(file.path(dev, nome), keep.source = FALSE))
    lettura <- Filter(function(e) {
      is.call(e) && identical(e[[1L]], as.name("<-")) &&
        identical(e[[2L]], as.name("banchi"))
    }, codice)
    ambiente <- new.env(parent = baseenv())
    ambiente[["con_modulo"]] <- con_modulo
    for (e in lettura) {
      eval(e, ambiente)
    }
    ambiente[["banchi"]]
  }
  expect_identical(legge("runner-canale.R"), c("edc02", "edc08"))
  expect_identical(legge("runner-canale.R"), legge("runner-osservatore.R"))
  testo <- paste(
    readLines(file.path(dev, "runner-canale.R"), warn = FALSE),
    collapse = "\n"
  )
  expect_match(testo, "banchi = banchi", fixed = TRUE)
})


test_that("l'osservatore conta le scadute sul giorno di REDCap, quello di Roma", { # nolint: line_length_linter.
  # Same limit as the guards above. At 22:30 UTC on 30 June Rome is on
  # 1 July, and REDCap already refuses a pair expiring on 1 July; the round
  # treats it as expired. The reading of `oggi` is taken out of the observer
  # and run with the clock at that instant, the machine's date in UTC, and
  # what it gives goes to `observe_instance()` as the runner passes it.
  dev <- testthat::test_path("..", "..", "dev")
  skip_if_not(dir.exists(dev), "dev/ is not in the built package")
  istante <- as.POSIXct("2026-06-30 22:30", tz = "UTC")
  vero <- redcap_today
  local_mocked_bindings(redcap_today = function(now = istante) vero(now))
  codice <- as.list(parse(
    file.path(dev, "runner-osservatore.R"), keep.source = FALSE
  ))
  lettura <- Filter(function(e) {
    is.call(e) && identical(e[[1L]], as.name("<-")) &&
      identical(e[[2L]], as.name("oggi"))
  }, codice)
  ambiente <- new.env(parent = baseenv())
  ambiente[["Sys.time"]] <- function() istante
  ambiente[["Sys.Date"]] <- function() {
    as.Date(format(istante, "%Y-%m-%d", tz = "UTC"))
  }
  for (e in lettura) {
    eval(e, ambiente)
  }
  stato <- list(
    ok = TRUE, errors = character(), gate = "collaudata",
    payload = list(
      redcap_version = "17.3.3", redcap_major = 17L,
      version_gate = "collaudata", surface_fingerprint = "16faf46d5ab1",
      allowlist_fingerprint = "aabbccddeeff",
      results = list(
        list(username = "a", project_id = 9001L, expiration = "2026-07-01")
      )
    )
  )

  riga <- observe_instance("edcNN", stato, today = ambiente[["oggi"]])

  expect_length(lettura, 1L)
  expect_equal(ambiente[["oggi"]], as.Date("2026-07-01"))
  expect_equal(riga[["scadute"]], 1L)
})


test_that("con la posta accesa il giro pretende la copia a IT", {
  # Same limit as the guards above. The outcome of a row whose owner is not
  # established goes to IT alone: without the copy it would leave for nobody,
  # and a row whose message did not leave is not written.
  script <- testthat::test_path("..", "..", "dev", "runner-canale.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  testo <- paste(readLines(script, warn = FALSE), collapse = "\n")
  expect_match(
    testo, "if (POSTA && !nzchar(POSTA_COPIA)) {", fixed = TRUE
  )
})


test_that("con la posta accesa il giro verifica gli allegati prima di creare", {
  # Same limit as the guards above. An account born without the instructions
  # the welcome carries costs more than a round that did not run, and a
  # welcome lost is not sent again: the files are checked before anything
  # can create an account, and before the record of the round is written.
  script <- testthat::test_path("..", "..", "dev", "runner-canale.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  righe <- readLines(script, warn = FALSE)

  verifica <- grep("mail_welcome_attachments_check()", righe, fixed = TRUE)
  creazione <- grep("provisioning_reconcile(", righe, fixed = TRUE)
  record <- grep("round_record(", righe, fixed = TRUE)

  # test
  expect_length(verifica, 1L)
  expect_gte(length(creazione), 1L)
  expect_gte(length(record), 1L)
  expect_lt(verifica, min(creazione))
  expect_lt(verifica, min(record))
  # Before any secret is read, as the comment, the NEWS and the vignette say:
  # a check that ran after the token or the first secret would have read
  # them for a round that is not going to run.
  chiamate <- grep(
    "token_imds\\(|segreto_da_keyvault\\(", righe
  )
  chiamate <- chiamate[!grepl("^\\s*#", righe[chiamate])]
  expect_gte(length(chiamate), 1L)
  prima_del_segreto <- min(chiamate)
  expect_lt(verifica, prima_del_segreto)
  # Asked only when the post is on: without it nobody is welcomed.
  expect_match(righe[[verifica - 2L]], "if (POSTA) {", fixed = TRUE)
  # It stops the runner: the error is not caught and let go on.
  intorno <- paste(righe[(verifica - 2L):(verifica + 4L)], collapse = "\n")
  expect_match(
    intorno, "stop(conditionMessage(e), call. = FALSE)", fixed = TRUE
  )
})


test_that("la chiusura del mailer del giro inoltra gli allegati a mail_send", {
  # Same limit as the guards above. The welcome hands its attachments to the
  # closure the runner passes as `mailer`; a closure that takes them and does
  # not forward them sends the welcome without the instructions, and nothing
  # else in the suite would notice: the package tests use their own doubles.
  script <- testthat::test_path("..", "..", "dev", "runner-canale.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  espressioni <- parse(script, keep.source = FALSE)

  assegnazioni <- Filter(function(e) {
    is.call(e) && identical(e[[1L]], as.name("<-")) &&
      identical(e[[2L]], as.name("mailer"))
  }, as.list(espressioni))
  expect_length(assegnazioni, 1L)

  # `mailer <- if (POSTA) { ...; function(...) ... } else NULL`: the closure
  # is the `function` expression inside the branch of the post on.
  trova_chiusure <- function(e) {
    if (!is.call(e)) {
      return(list())
    }
    if (identical(e[[1L]], as.name("function"))) {
      return(list(e))
    }
    unlist(lapply(as.list(e), trova_chiusure), recursive = FALSE)
  }
  chiusure <- trova_chiusure(assegnazioni[[1L]][[3L]])
  expect_length(chiusure, 1L)

  # test
  formali <- chiusure[[1L]][[2L]]
  expect_true("attachments" %in% names(formali))
  expect_null(formali[["attachments"]])

  trova_chiamate <- function(e) {
    if (!is.call(e)) {
      return(list())
    }
    qui <- if (identical(
      e[[1L]], quote(ubep.azure:::mail_send)
    )) {
      list(e)
    } else {
      list()
    }
    c(qui, unlist(lapply(as.list(e), trova_chiamate), recursive = FALSE))
  }
  invii <- trova_chiamate(chiusure[[1L]][[3L]])
  expect_length(invii, 1L)
  expect_identical(invii[[1L]][["attachments"]], as.name("attachments"))
})


# The write primitives, plus the one deliberate second write path. Read by both
# guards below rather than written out twice, because what must not drift is
# the list of what counts as a write: a fourth primitive added to one copy and
# not to the other would leave one of the two rules quietly scanning less than
# it claims to.
#
# run_conformance_check is itself a write path -- it calls both module_apply()
# and module_revoke() with dry_run = FALSE -- so it belongs here and not only
# among the exemptions: a new function whose body calls run_conformance_check()
# writes on an instance too, and without its name here nothing would stop a
# caller from routing around the two primitives through this one, with no
# allowlist edit and nothing for a reviewer to catch in a diff.
percorsi_di_scrittura <- function() {
  c("module_apply", "module_revoke", "run_conformance_check")
}


# Every function of the namespace that can write on an instance and does not
# name `cancello`. Coarse on purpose -- a plain text search over the deparsed
# body instead of a parse of the call graph -- because a false red costs a
# minute and a false green costs a grant applied while nobody was looking.
#
# The three write paths are never scanned against themselves.
# run_conformance_check predates both gates and is the deliberate exception: a
# calibration tool an operator runs by hand against a dedicated conformance
# project and a dedicated test account, to certify a module version before its
# ceiling can advance -- never against register-derived data, never unattended.
# It carries no requester and no register row, so neither rule has anything to
# ask of it.
chiama_senza_nominare <- function(chiamate, cancello) {
  namespace <- asNamespace("ubep.azure")
  functions <- Filter(
    function(name) is.function(get(name, envir = namespace)),
    ls(namespace, all.names = TRUE)
  )

  Filter(function(name) {
    body <- paste(deparse(body(get(name, envir = namespace))), collapse = " ")
    reaches <- any(vapply(
      chiamate, function(symbol) grepl(symbol, body, fixed = TRUE), logical(1)
    ))
    reaches && !grepl(cancello, body, fixed = TRUE)
  }, setdiff(functions, chiamate))
}


scrive_senza_nominare <- function(cancello) {
  chiama_senza_nominare(percorsi_di_scrittura(), cancello)
}


test_that("nothing in the package writes on an instance without naming the gate", { # nolint: line_length_linter.
  # eval
  # This one bites under `R CMD check` too, unlike the two guards above: it
  # reads the installed function bodies instead of the source tree, so `dev/`
  # not shipping cannot make it skip.
  offending <- scrive_senza_nominare("scope_errors")

  # test
  expect_equal(
    offending, character(),
    info = paste(
      "A function that can write on an instance must name the scope gate,",
      "and that includes a function that writes only by calling",
      "run_conformance_check() -- exempt from being scanned itself (see the",
      "docblock above), but not from requiring the gate in whoever calls it.",
      "The rule the gate enforces is that the channel must not let anyone do",
      "something they could not already do by hand, and a write path that",
      "never asks is a channel that grants what nobody could have granted.",
      "The check is a coarse text search on purpose: a false red costs a",
      "minute, a false green costs an out-of-scope grant applied while nobody",
      "was looking. If you are deliberately adding a second write path, change",
      "this test in the same commit — not afterwards."
    )
  )
  # The exemption list and the write list are the same list by construction, so
  # the base primitives are the only fixed point to measure it against. If this
  # ever reports more than run_conformance_check, either a second gate-free
  # tool was exempted deliberately (name it above, in the same commit) or the
  # exemption drifted.
  expect_equal(
    setdiff(percorsi_di_scrittura(), c("module_apply", "module_revoke")),
    "run_conformance_check"
  )
})


test_that("nothing writes on an instance without naming the gate on the identity", { # nolint: line_length_linter.
  # eval
  # Guard A of the design, twin of the one above and in the same family. The
  # rule the scope gate enforces is "could the requester have granted this by
  # hand"; this one is "is this the person they meant", and until this
  # sub-project nothing asked it at all -- the channel decided by looking at
  # whether somebody had typed a name into the form.
  offending <- scrive_senza_nominare("identity_actionable")

  # test
  expect_equal(
    offending, character(),
    info = paste(
      "A function that can write on an instance must name the gate on the",
      "identity. Rights are granted to a username, and a username nobody",
      "confirmed is a username that may belong to somebody else -- or to",
      "nobody, in which case the grant sits in REDCap waiting for whoever one",
      "day logs in under that name. The failure is silent in the direction",
      "that matters: the row reports `applied` and the mail goes out saying",
      "so. Coarse on purpose, like its twin: a false red costs a minute, a",
      "false green costs a grant on an identity nobody checked. If you are",
      "deliberately adding a second write path, change this test in the same",
      "commit — not afterwards."
    )
  )
})


test_that("the guards on the package are coarse enough to catch a rename", {
  # eval
  # Same shape as the two guards above, run against hand-written bodies so the
  # test that guards the guards cannot pass by finding nothing.
  named <- function() module_apply(server, secret, requests)
  gated <- function() {
    errors <- scope_errors(register, rights)
    module_apply(server, secret, requests)
  }
  # Passes the scope guard and fails the identity one, which is the state this
  # sub-project found the channel in: a write bounded by what the requester
  # could do by hand, on a username nobody had checked.
  mezzo <- function() {
    errors <- scope_errors(register, rights)
    admitted <- identity_confirmed(verdicts)
    module_apply(server, secret, requests)
  }
  scan <- function(f, cancello) {
    body <- paste(deparse(body(f)), collapse = " ")
    grepl("module_apply", body, fixed = TRUE) &&
      !grepl(cancello, body, fixed = TRUE)
  }

  # test
  expect_true(scan(named, "scope_errors"))
  expect_false(scan(gated, "scope_errors"))
  expect_true(scan(named, "identity_actionable"))
  # The rename is what the coarseness is for: a gate called something else is
  # a gate this search cannot see, and the body reads as if it had none.
  expect_true(scan(mezzo, "identity_actionable"))
  expect_false(scan(mezzo, "scope_errors"))
})


test_that("the gate on the identity cannot exist without the writer", {
  # eval
  # Guard B of the design. The two have to ship together: a package that gates
  # on `identity` without being able to write it is the state in which the
  # channel refuses every row and says nothing about why -- `identity` is empty
  # on every row of the live register, so every row would be refused, quietly
  # and for ever.
  namespace <- asNamespace("ubep.azure")
  present <- function(name) {
    exists(name, envir = namespace, inherits = FALSE)
  }

  # test
  expect_equal(
    present("identity_actionable"), present("register_identity_import"),
    info = paste(
      "The gate and the writer of `identity` must exist together. If you are",
      "removing one, remove the other in the same commit; if you are renaming",
      "one, this test is where the pair is declared."
    )
  )
  expect_true(present("identity_actionable"))
})


test_that("nothing creates an account without naming the gate on scope", {
  # eval
  # Guard D. Making an identity exist is a bigger act than granting a right on
  # one, so it cannot be bounded by less: whoever could not have granted that
  # project by hand must not be able to make the person to grant it to. The
  # gate answers about the requester and not about the person being created,
  # which is why an `absent` row has to reach it at all -- and reaching it is
  # what the round had to be rearranged for.
  offending <- chiama_senza_nominare("directory_create_user", "scope_errors")

  # test
  expect_equal(
    offending, character(),
    info = paste(
      "A function that can create an account on Entra must name the scope",
      "gate. `User.Create` cannot touch an account that already exists, so",
      "the blast radius of a wrong creation is small and reversible -- but it",
      "is an identity in the tenant, made by somebody filling in a form, and",
      "the only thing standing between the two is this rule. If you are",
      "deliberately adding a second creation path, change this test in the",
      "same commit — not afterwards."
    )
  )
})


test_that("the creation path does not take over the carriers it replaces", {
  # eval
  # Guard C. The failure to fear is not "we forgot to delete compose_jobtitle",
  # which is harmless, but "the new path has started writing jobTitle again",
  # which puts two transports back on the same thing. And it is not a
  # hypothetical: the serialized form sits on accounts created this year,
  # because it is still the only channel of the three machines
  # on major 11. What is being prevented is a live mechanism entering the new
  # path, not a fossil being tidied away.
  namespace <- asNamespace("ubep.azure")
  body_of <- function(name) {
    paste(deparse(body(get(name, envir = namespace))), collapse = " ")
  }
  creators <- c("directory_create_user", Filter(function(name) {
    is.function(get(name, envir = namespace)) &&
      grepl("directory_create_user", body_of(name), fixed = TRUE)
  }, ls(namespace, all.names = TRUE)))

  forbidden <- c("compose_jobtitle", "jobTitle", "officeLocation")
  offending <- Filter(function(name) {
    any(vapply(
      forbidden, function(field) grepl(field, body_of(name), fixed = TRUE),
      logical(1)
    ))
  }, unique(creators))

  # test
  # An assertion that read nothing is not a passing assertion: the way this
  # guard goes quiet is a rename of the creator, not a codebase that got
  # cleaner.
  expect_true("directory_create_user" %in% creators)
  expect_gt(length(creators), 1L)
  expect_equal(
    offending, character(),
    info = paste(
      "The creation path may write neither `jobTitle` nor `officeLocation`.",
      "The authorization has one channel and it is the channel; the contact",
      "address goes in the field that means contact address. The old carrier",
      "is read for as long as accounts carry it -- the sweep counts them, and",
      "the day the count is zero the fallback is dead -- and written never",
      "again. `build_ps1_from_xlsx()` is defunct, every instance being linked",
      "to the channel; `compose_jobtitle()` is left in the package, reached",
      "only by the internal `.ps1` helpers, and the creation path must not",
      "reach it."
    )
  )
})


# Everything the package writes with: on an instance, in the register, in
# the tenant. The monthly report reaches none of them.
scritture <- function() {
  c(
    percorsi_di_scrittura(), "register_import", "register_identity_import",
    "register_seal_import", "register_owner_import", "register_field_import",
    "directory_create_user"
  )
}


# The functions of `env` that `start` reaches, itself included, following
# every name of a function of `env` that a body mentions. Coarse on purpose,
# like the guards above: a name mentioned and never called is followed all
# the same, and a false red costs a minute. A name in `fino_a` is reached and
# not followed.
raggiunte <- function(start, env = asNamespace("ubep.azure"),
                      fino_a = character()) {
  functions <- Filter(
    function(name) is.function(get(name, envir = env)),
    ls(env, all.names = TRUE)
  )
  seen <- character()
  queue <- start
  while (length(queue) > 0L) {
    name <- queue[[1L]]
    queue <- queue[-1L]
    if (name %in% seen) {
      next
    }
    seen <- c(seen, name)
    if (name %in% fino_a) {
      next
    }
    text <- paste(deparse(body(get(name, envir = env))), collapse = " ")
    called <- functions[vapply(
      functions, function(f) grepl(f, text, fixed = TRUE), logical(1)
    )]
    queue <- c(queue, setdiff(called, seen))
  }
  seen
}


# The six doors through which the monthly report reaches the outside. The
# guard does not follow them: it checks them on their own, and forbids every
# other way out. The fourth, `module_accounts()`, is the only way the report
# speaks to an instance's module, and only to read. The fifth,
# `suppression_read()`, reads the suppression lists of the mail service
# (0.26.0); the report does not reach it by name, the runner hands it over
# inside a closure as it hands over the `mailer`, and it is checked all the
# same. The sixth, `rule_log_read()`, reads the lines of the rule on
# accounts never used from the log (0.30.0), handed over the same way.
lettori_del_rapporto <- function() {
  c(
    "register_records", "register_log", "directory_users", "module_accounts",
    "suppression_read", "rule_log_read"
  )
}


# The one reader that sends a body: the KQL query of the rule's log, a POST
# because the Log Analytics API takes the query there. It may do so with one
# request, to the query endpoint of that API, and nowhere else.
lettore_con_query <- function(name, body) {
  identical(name, "rule_log_read") &&
    grepl('"https://api.loganalytics.io/v1"', body, fixed = TRUE) &&
    grepl('"/query"', body, fixed = TRUE) &&
    lengths(regmatches(
      body, gregexpr("httr2::request(", body, fixed = TRUE)
    )) == 1L
}


# What breaks the rule that the report reads and sends mail. A list of write
# functions alone is not enough: `register_call()` is the door every reading
# of the register goes through, and with `action = "import"` it writes; and
# `module_call()` is the door every request to an instance goes through, and
# with `dry_run = FALSE` it writes. So the report may reach the outside only
# through its four readers, and is refused `register_call()`, `module_call()`,
# `module_state()` and any request of its own; the readers are checked to ask
# for nothing that writes.
violazioni_rapporto <- function(env = asNamespace("ubep.azure")) {
  lettori <- lettori_del_rapporto()
  reached <- raggiunte("provisioning_report", env, fino_a = lettori)
  body_of <- function(name) {
    paste(deparse(body(get(name, envir = env))), collapse = " ")
  }

  own <- setdiff(reached, lettori)
  requests <- own[vapply(
    own, function(name) grepl("httr2::", body_of(name), fixed = TRUE),
    logical(1)
  )]
  writing_readers <- lettori[vapply(
    lettori,
    function(name) {
      body <- body_of(name)
      grepl('"(import|delete|rename|apply|revoke)"', body) ||
        grepl("dry_run = FALSE", body, fixed = TRUE) ||
        # A method that is not a reading, written as a string (a deparsed
        # body has no pipes left to search for), and the door that sends
        # mail: the post goes through the `mailer` the runner builds, never
        # through a reader.
        grepl('"(PUT|PATCH|DELETE)"', body, ignore.case = TRUE) ||
        grepl("mail/send", body, fixed = TRUE) ||
        # A POST, written or implied by a body, is a write except for the
        # query of the rule's log (0.30.0).
        ((grepl('"POST"', body, ignore.case = TRUE) ||
            grepl("req_body_", body, fixed = TRUE)) &&
           !lettore_con_query(name, body))
    },
    logical(1)
  )]

  unique(c(
    intersect(
      reached,
      c(scritture(), "register_call", "module_call", "module_state")
    ),
    requests, writing_readers
  ))
}


# A copy of the namespace with one function's body led by `prima`.
namespace_con <- function(nome, prima) {
  ns <- asNamespace("ubep.azure")
  copia <- new.env()
  for (n in ls(ns, all.names = TRUE)) {
    assign(n, get(n, envir = ns), envir = copia)
  }
  mutata <- get(nome, envir = ns)
  body(mutata) <- call("{", prima, body(mutata))
  assign(nome, mutata, envir = copia)
  copia
}


test_that("the monthly report reads and sends mail, and nothing else", {
  # eval
  # Decided with the design on 2026-10-15: the report does not write in the
  # register and does not touch Entra, and that is what lets it run outside
  # the channel's path. Read on the installed bodies, so this bites under
  # `R CMD check` too.
  reached <- raggiunte("provisioning_report")

  # test
  # An assertion that walked nothing is not a passing one: the readings and
  # the post have to be in what it reached.
  expect_true(all(
    c("register_records", "register_log", "directory_users",
      "report_deliver", "report_ledger_add", "module_accounts",
      "rule_round") %in% reached
  ))
  expect_equal(
    violazioni_rapporto(), character(),
    info = paste(
      "The monthly report reads the register, its log and the tenant, and",
      "sends mail. A write reached from it, however indirectly, makes it a",
      "second channel that nobody gates and nobody watches as one. If you are",
      "deliberately adding a write, it belongs in the round, not here."
    )
  )
})


test_that("the report guard sees a write through the door of the readings", {
  # eval
  # Found by an adversarial review on 2026-10-15: one line writing a field
  # through `register_call()`, which every reading uses, passed a guard that
  # looked for write functions by name.
  per_la_porta <- namespace_con(
    "provisioning_report",
    quote(register_call(register_url, register_token, list(
      content = "record", action = "import", data = "[]"
    )))
  )
  per_nome <- namespace_con(
    "provisioning_report",
    quote(register_import(register_url, register_token, data.frame()))
  )
  # A request of its own, three helpers down.
  per_conto_suo <- namespace_con(
    "report_join", quote(httr2::req_perform(httr2::request("https://x")))
  )
  # A reader that started writing.
  lettore <- namespace_con(
    "register_log",
    quote(register_call(
      url, token, list(content = "record", action = "delete")
    ))
  )

  # test
  # The mutation is in the body, not in a comment.
  expect_match(
    paste(deparse(body(get("provisioning_report", envir = per_la_porta))),
          collapse = " "),
    'action = "import"', fixed = TRUE
  )
  expect_true("register_call" %in% violazioni_rapporto(per_la_porta))
  expect_true("register_import" %in% violazioni_rapporto(per_nome))
  expect_true("report_join" %in% violazioni_rapporto(per_conto_suo))
  expect_true("register_log" %in% violazioni_rapporto(lettore))
})


test_that("the reach of the report guard follows calls through helpers", {
  # eval
  finto <- new.env()
  finto[["module_apply"]] <- function() NULL
  finto[["aiuto"]] <- function() module_apply()
  finto[["rapporto"]] <- function() lapply(1:2, aiuto)
  finto[["innocuo"]] <- function() NULL

  # test
  # Passed by name to lapply(), with no parenthesis after it: the shape a
  # search for calls alone would miss.
  expect_setequal(
    raggiunte("rapporto", finto), c("rapporto", "aiuto", "module_apply")
  )
})


test_that("il rapporto parla al modulo solo con accounts, in lettura", {
  # eval
  corpo <- paste(deparse(body(module_accounts)), collapse = " ")

  # test
  expect_match(corpo, '"accounts"', fixed = TRUE)
  expect_match(corpo, "dry_run = TRUE", fixed = TRUE)
  expect_true("module_accounts" %in% lettori_del_rapporto())
})


test_that("la guardia vede una scrittura dalla porta di accounts", {
  # eval
  per_la_porta <- namespace_con(
    "provisioning_report", quote(module_call("h", "s", "state"))
  )
  per_lo_stato <- namespace_con(
    "provisioning_report", quote(module_state("h", "s"))
  )
  lettore <- namespace_con(
    "module_accounts",
    quote(module_call(server, secret, "apply", dry_run = FALSE))
  )

  # test
  expect_true("module_call" %in% violazioni_rapporto(per_la_porta))
  expect_true("module_state" %in% violazioni_rapporto(per_lo_stato))
  expect_true("module_accounts" %in% violazioni_rapporto(lettore))
})


test_that("the report's runner names no write and not the round", {
  # Same limit as the runner guards above: `dev/` is not in the built
  # package, so this bites in the source tree rather than in CI.
  script <- testthat::test_path("..", "..", "dev", "runner-rapporto.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  lines <- readLines(script, warn = FALSE)

  forbidden <- c(scritture(), "provisioning_reconcile")
  found <- forbidden[vapply(
    forbidden,
    function(symbol) any(grepl(symbol, lines, fixed = TRUE)),
    logical(1)
  )]

  expect_equal(
    found, character(),
    info = paste(
      "The report's job reads and sends mail. A write, or a round started",
      "from it, would run on the report's timer with none of the round's",
      "gates in front of it."
    )
  )
})


test_that("il rapporto legge le istanze col modulo e i segreti", {
  # Same limit as the guards above.
  script <- testthat::test_path("..", "..", "dev", "runner-rapporto.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  testo <- paste(readLines(script, warn = FALSE), collapse = "
")

  expect_match(testo, 'inventario[["con_modulo"]]', fixed = TRUE)
  expect_match(testo, "error = function(e) NA_character_", fixed = TRUE)
  expect_match(testo, "hosts = host", fixed = TRUE)
  expect_match(testo, "secrets = segreti", fixed = TRUE)
})


test_that("la lettura delle soppressioni e' una porta, e solo in lettura", {
  # eval
  # Decided on 2026-11-12: the key reads the lists and nothing else, and
  # taking an address off a list is a gesture IT makes in the console.
  corpo <- paste(deparse(body(suppression_read)), collapse = " ")

  # test
  expect_true("suppression_read" %in% lettori_del_rapporto())
  expect_match(corpo, '"GET"', fixed = TRUE)
  expect_match(corpo, "/v3/suppression/", fixed = TRUE)
  expect_false("suppression_read" %in% violazioni_rapporto())
})


test_that("la guardia vede una scrittura dalla porta delle soppressioni", {
  # eval
  cancella <- namespace_con(
    "suppression_read",
    quote(httr2::req_perform(httr2::req_method(
      httr2::request("https://api.sendgrid.com/v3/suppression/bounces"),
      "DELETE"
    )))
  )
  manda <- namespace_con(
    "suppression_read",
    quote(httr2::request("https://api.sendgrid.com/v3/mail/send"))
  )

  # test
  expect_match(
    paste(deparse(body(get("suppression_read", envir = cancella))),
          collapse = " "),
    '"DELETE"', fixed = TRUE
  )
  expect_true("suppression_read" %in% violazioni_rapporto(cancella))
  expect_true("suppression_read" %in% violazioni_rapporto(manda))
})


test_that("il rapporto legge le soppressioni con la chiave dell'inventario", {
  # Same limit as the guards above: `dev/` is not in the built package. The
  # name of the secret is in the inventory, as the sending key's, and the key
  # stays inside the closure; the closure calls the reader and nothing else.
  script <- testthat::test_path("..", "..", "dev", "runner-rapporto.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  testo <- paste(readLines(script, warn = FALSE), collapse = "\n")

  expect_match(
    testo, 'registro[["segreto_soppressioni"]]', fixed = TRUE
  )
  expect_match(
    testo, "function() ubep.azure:::suppression_read(api_key = chiave)",
    fixed = TRUE
  )
  expect_match(testo, "suppressions = soppressioni", fixed = TRUE)
  expect_match(testo, 'esito[["soppressioni"]]', fixed = TRUE)
  # The reading does not stop the job: no stop() on the missing secret.
  codice <- as.list(parse(script, keep.source = FALSE))
  lettura <- Filter(function(e) {
    is.call(e) && identical(e[[1L]], as.name("<-")) &&
      identical(e[[2L]], as.name("soppressioni"))
  }, codice)
  expect_length(lettura, 1L)
  expect_false("stop" %in% all.names(lettura[[1L]]))
})


test_that("la lettura della regola e' una porta, e solo in lettura", {
  # eval
  # Decided with the design on 2026-11-30: the report reads the actions of
  # the rule from the log, with a KQL query in the context of the resource,
  # and writes nothing there.
  corpo <- paste(deparse(body(rule_log_read)), collapse = " ")

  # test
  expect_true("rule_log_read" %in% lettori_del_rapporto())
  expect_match(corpo, '"https://api.loganalytics.io/v1"', fixed = TRUE)
  expect_match(corpo, '"/query"', fixed = TRUE)
  expect_match(corpo, "req_body_json", fixed = TRUE)
  expect_true(lettore_con_query("rule_log_read", corpo))
  expect_false("rule_log_read" %in% violazioni_rapporto())
  # The query reads: no KQL command, which would start with a dot.
  expect_false(grepl("^[.]", rule_query("runbook-finto")))
})


test_that("la guardia vede una scrittura dalla porta della regola", {
  # eval
  altrove <- namespace_con(
    "rule_log_read",
    quote(httr2::req_perform(httr2::req_body_json(
      httr2::request("https://altrove.example.org/v1/scrivi"), list()
    )))
  )
  metodo <- namespace_con(
    "rule_log_read",
    quote(httr2::req_method(
      httr2::request("https://api.loganalytics.io/v1"), "PUT"
    ))
  )
  posta <- namespace_con(
    "rule_log_read",
    quote(httr2::request("https://api.sendgrid.com/v3/mail/send"))
  )
  # A body sent by another reader is a write, and was not seen before the
  # 0.30.0: a POST through `req_body_json()` never writes the method.
  corpo_altrui <- namespace_con(
    "suppression_read",
    quote(httr2::req_body_json(
      httr2::request("https://api.sendgrid.com/v3/suppression/bounces"),
      list(emails = list())
    ))
  )

  # test
  expect_true("rule_log_read" %in% violazioni_rapporto(altrove))
  expect_true("rule_log_read" %in% violazioni_rapporto(metodo))
  expect_true("rule_log_read" %in% violazioni_rapporto(posta))
  expect_true("suppression_read" %in% violazioni_rapporto(corpo_altrui))
})


test_that("il rapporto legge la regola dal file d'ambiente, senza fermarsi", {
  # Same limit as the guards above: `dev/` is not in the built package. The
  # resource and the runbook stay on the machine; the token is asked inside
  # the closure, so an identity that does not answer is a reading missed.
  script <- testthat::test_path("..", "..", "dev", "runner-rapporto.R")
  skip_if_not(file.exists(script), "dev/ is not in the built package")
  testo <- paste(readLines(script, warn = FALSE), collapse = "\n")

  expect_match(testo, 'Sys.getenv("UBEP_REGOLA_RISORSA")', fixed = TRUE)
  expect_match(testo, 'Sys.getenv("UBEP_REGOLA_RUNBOOK")', fixed = TRUE)
  expect_match(testo, "ubep.azure:::rule_log_read(", fixed = TRUE)
  expect_match(
    testo, 'token_imds("https://api.loganalytics.io")', fixed = TRUE
  )
  expect_match(testo, "rule = regola", fixed = TRUE)
  expect_match(testo, 'esito[["avvisi"]]', fixed = TRUE)
  codice <- as.list(parse(script, keep.source = FALSE))
  lettura <- Filter(function(e) {
    is.call(e) && identical(e[[1L]], as.name("<-")) &&
      identical(e[[2L]], as.name("regola"))
  }, codice)
  expect_length(lettura, 1L)
  expect_false("stop" %in% all.names(lettura[[1L]]))
})
