#' How many days back the notices of the rule look
#'
#' Seven, every day (decided with the design on 2026-11-30): the window
#' overlaps on purpose, so a day lost (the machine off, a permission granted
#' late, a release late) is made up by the next run, and the ledger of the
#' notices (`rule_ledger_read()`) stops the second mail.
#'
#' @return Days.
#'
#' @keywords internal
rule_window_days <- function() {
  7L
}


#' How old, in days of the calendar of Rome, an account is warned at
#'
#' From 45 days after its creation, included, to 59, excluded: day 59 is the
#' last day `mail_first_signin_deadline()` promises, and from then on what
#' reaches the referent is the notice of the reset.
#'
#' @return A named integer vector, `da` and `a`.
#'
#' @keywords internal
rule_warning_days <- function() {
  c(da = 45L, a = 59L)
}


#' How long a key stays in the ledger of the notices
#'
#' 180 days, the retention of the log the notices are read from: a key older
#' than that names a line no reading can return any more.
#'
#' @return Days.
#'
#' @keywords internal
rule_ledger_days <- function() {
  180L
}


#' The query that reads the lines of the rule's runbook
#'
#' The runbook writes one line per fact on its output stream, each starting
#' with `D31-`: `D31-PIANO`, `D31-DUBBIO`, `D31-ESITO` and, in the mode that
#' writes, `D31-AZIONE`. They reach the table `AzureDiagnostics` of the
#' workspace as `JobStreams` of type `Output`. The name of the runbook comes
#' from the machine's configuration, and is put in the query only when it is
#' a name Azure accepts for a runbook: anything else could leave the string.
#'
#' @param runbook The runbook's name.
#'
#' @return The query, or `NULL` when the name is not one.
#'
#' @keywords internal
rule_query <- function(runbook) {
  if (!is.character(runbook) || length(runbook) != 1L || is.na(runbook) ||
        !grepl("^[A-Za-z][A-Za-z0-9_-]{0,62}$", runbook)) {
    return(NULL)
  }
  paste0(
    "AzureDiagnostics",
    " | where Category == \"JobStreams\" and StreamType_s == \"Output\"",
    " and RunbookName_s == \"", runbook, "\"",
    " | where ResultDescription startswith \"D31-\"",
    " | project TimeGenerated, JobId_g, ResultDescription"
  )
}


#' The span of time the report asks the rule's log for
#'
#' One reading serves both readers: the notices, which look back
#' `rule_window_days()`, and the line of the mail to IT, which counts the
#' month the report covers, from its first day at midnight in Rome. The span
#' starts at the earlier of the two and ends now.
#'
#' @param now When the run reads.
#' @param month The month the report covers, `"AAAA-MM"`.
#'
#' @return An ISO 8601 interval in UTC, `start/end`.
#'
#' @keywords internal
rule_timespan <- function(now, month) {
  stopifnot(inherits(now, "POSIXct"), length(now) == 1L)

  month_start <- as.POSIXct(
    paste0(month, "-01 00:00:00"), tz = "Europe/Rome"
  )
  start <- min(as.numeric(month_start),
               as.numeric(now) - rule_window_days() * 86400)
  utc <- function(x) {
    format(as.POSIXct(x, origin = "1970-01-01", tz = "UTC"),
           "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  }
  paste0(utc(start), "/", utc(as.numeric(now)))
}


#' Read the lines of the rule's runbook from the log
#'
#' A query in the context of the resource, the Automation account the
#' runbook lives in: `https://api.loganalytics.io/v1<resource>/query`, with
#' a token of the machine's identity for `https://api.loganalytics.io`. The
#' query is a KQL reading, sent in the body of a POST as the API wants it;
#' nothing it can say writes. The resource and the runbook come from the
#' machine's configuration, never from this repository, which is public.
#'
#' Whatever goes wrong is one code, `REGOLA_NON_LEGGIBILE`: a refusal (403
#' before the permission is granted), a network that does not answer, an
#' answer that is not the table asked for, or one that says it is partial. A
#' partial answer is not a reading: the notices it misses would wait for
#' tomorrow's anyway, and the month's counts would be wrong.
#'
#' @param token A token of the machine's identity for the Log Analytics API.
#' @param resource The resource id, `/subscriptions/.../automationAccounts/...`.
#' @param runbook The runbook's name.
#' @param timespan The span asked for, an ISO 8601 duration or interval.
#'
#' @return A list with `ok`, `errors` and `righe`, a data frame of
#'   `TimeGenerated` (`POSIXct` in UTC), `JobId` and `testo`; `NULL` when the
#'   reading failed.
#'
#' @keywords internal
rule_log_read <- function(token, resource, runbook, timespan = "P7D") {
  stopifnot(
    is.character(token), length(token) == 1L, nzchar(token),
    is.character(timespan), length(timespan) == 1L, nzchar(timespan)
  )

  failure <- list(ok = FALSE, errors = "REGOLA_NON_LEGGIBILE", righe = NULL)
  query <- rule_query(runbook)
  if (is.null(query) || !is.character(resource) || length(resource) != 1L ||
        is.na(resource) ||
        !grepl("^/subscriptions/[^?#[:space:]]+$", resource)) {
    return(failure)
  }

  response <- tryCatch(
    httr2::request(
      paste0("https://api.loganalytics.io/v1", resource, "/query")
    ) |>
      httr2::req_headers(Authorization = paste("Bearer", token)) |>
      httr2::req_body_json(
        list(query = query, timespan = timespan), auto_unbox = TRUE
      ) |>
      httr2::req_timeout(60) |>
      httr2::req_error(is_error = function(resp) FALSE) |>
      httr2::req_perform(),
    error = function(e) {
      message("Il log della regola non risponde: ", conditionMessage(e))
      NULL
    }
  )
  if (is.null(response)) {
    return(failure)
  }

  if (!identical(httr2::resp_status(response), 200L)) {
    said <- tryCatch(httr2::resp_body_string(response), error = function(e) "")
    message(
      "Il log della regola rifiuta la lettura (HTTP ",
      httr2::resp_status(response), "): ",
      substr(gsub("[[:space:]]+", " ", said), 1L, 500L)
    )
    return(failure)
  }

  parsed <- tryCatch(
    httr2::resp_body_json(response, simplifyVector = FALSE),
    error = function(e) NULL
  )
  righe <- rule_log_frame(parsed)
  if (is.null(righe)) {
    message("Il log della regola risponde in una forma che non si legge.")
    return(failure)
  }

  list(ok = TRUE, errors = character(), righe = righe)
}


#' Turn the answer of the Log Analytics API into lines of the rule
#'
#' @param parsed The answer's body, as `jsonlite` reads it without
#'   simplifying.
#'
#' @return A data frame of `TimeGenerated`, `JobId` and `testo`, or `NULL`
#'   when the answer is not the table asked for, or says it is partial.
#'
#' @keywords internal
rule_log_frame <- function(parsed) {
  if (!is.list(parsed) || !is.null(parsed[["error"]]) ||
        !is.list(parsed[["tables"]]) || length(parsed[["tables"]]) < 1L) {
    return(NULL)
  }
  table <- parsed[["tables"]][[1L]]
  if (!is.list(table) || !is.list(table[["columns"]]) ||
        !is.list(table[["rows"]])) {
    return(NULL)
  }

  names_of <- vapply(table[["columns"]], function(column) {
    name <- column[["name"]]
    if (is.character(name) && length(name) == 1L) name else ""
  }, character(1))
  wanted <- c("TimeGenerated", "JobId_g", "ResultDescription")
  at <- match(wanted, names_of)
  rows <- table[["rows"]]

  if (length(rows) == 0L) {
    return(data.frame(
      TimeGenerated = as.POSIXct(character(), tz = "UTC"),
      JobId = character(), testo = character(), stringsAsFactors = FALSE
    ))
  }
  if (anyNA(at)) {
    return(NULL)
  }

  cell <- function(row, k) {
    value <- if (is.list(row) && length(row) >= k) row[[k]] else NULL
    if (is.null(value)) "" else as.character(value)[[1L]]
  }
  column <- function(k) vapply(rows, cell, character(1), k = k)

  stamps <- column(at[[1L]])
  when <- as.POSIXct(stamps, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")
  if (anyNA(when)) {
    return(NULL)
  }

  data.frame(
    TimeGenerated = when, JobId = column(at[[2L]]),
    testo = column(at[[3L]]), stringsAsFactors = FALSE
  )
}


#' Read the JSON that follows a prefix of the rule's lines
#'
#' @param text The lines.
#' @param prefix The prefix, with the space that follows it.
#'
#' @return A list as long as `text`: the object read, or `NULL` where the
#'   line does not start with the prefix or what follows is not an object.
#'
#' @keywords internal
rule_json <- function(text, prefix) {
  lapply(as.character(text), function(line) {
    if (is.na(line) || !startsWith(line, prefix)) {
      return(NULL)
    }
    value <- tryCatch(
      jsonlite::fromJSON(substring(line, nchar(prefix) + 1L),
                         simplifyVector = FALSE),
      error = function(e) NULL,
      warning = function(w) NULL
    )
    if (is.list(value) && !is.null(names(value))) value else NULL
  })
}


#' The actions the rule carried out, from the lines of its runbook
#'
#' What counts as done, decided with the design on 2026-11-30:
#'
#' 1. a line that starts with `D31-AZIONE ` and whose rest is valid JSON;
#' 2. `tipo` `fatto` and `esito` `fatto`;
#' 3. a job that has no `D31-ESITO` with `modo` `piano`. A job with no
#'    `D31-ESITO` counts: a run cut short after the action carried it out.
#'    A job with a `D31-ESITO` that does not read does not count: nobody can
#'    say it did not run in plan mode, and a notice saying a key no longer
#'    works when it still does is the error to avoid.
#'
#' Everything else is set aside: `D31-PIANO`, `D31-DUBBIO`, an `intenzione`,
#' an `esito` other than `fatto`, a JSON that does not read, a line without a
#' job. The same action read twice, in one answer or in two readings, is one.
#'
#' @param lines A data frame of `TimeGenerated` (`POSIXct`), `JobId` and
#'   `testo`, as `rule_log_read()` answers.
#'
#' @return A data frame of `tempo`, `job`, `id` and `azione`, one row per
#'   action, the earliest time of each, oldest first.
#'
#' @keywords internal
rule_done <- function(lines) {
  found <- rule_actions(lines)
  found <- found[found[["tipo"]] == "fatto" & found[["esito"]] == "fatto", ,
                 drop = FALSE]
  found <- found[!duplicated(found[c("job", "id", "azione")]),
                 c("tempo", "job", "id", "azione"), drop = FALSE]
  rownames(found) <- NULL
  found
}


#' The actions of the runbook outside plan mode, whatever their outcome
#'
#' The `D31-AZIONE` lines with an `id`, an `azione` and a job, in a job that
#' `rule_done()` does not set aside as a plan, with `tipo`, `esito` and
#' `passo` (this one without the spaces at its ends); a field missing, or not
#' a single string, is `""`.
#'
#' @inheritParams rule_done
#'
#' @return A data frame of `tempo`, `job`, `id`, `azione`, `tipo`, `esito`
#'   and `passo`, oldest first.
#'
#' @keywords internal
rule_actions <- function(lines) {
  stopifnot(
    is.data.frame(lines), inherits(lines[["TimeGenerated"]], "POSIXct")
  )

  none <- data.frame(
    tempo = as.POSIXct(character(), tz = "UTC"), job = character(),
    id = character(), azione = character(), tipo = character(),
    esito = character(), passo = character(), stringsAsFactors = FALSE
  )
  if (nrow(lines) == 0L) {
    return(none)
  }

  text <- as.character(lines[["testo"]])
  job <- trimws(as.character(lines[["JobId"]]))
  job[is.na(job)] <- ""

  scalar <- function(value) {
    if (is.character(value) && length(value) == 1L && !is.na(value)) {
      value
    } else {
      ""
    }
  }

  outcomes <- rule_json(text, "D31-ESITO ")
  said_outcome <- startsWith(text, "D31-ESITO ")
  in_plan <- vapply(seq_along(text), function(i) {
    said_outcome[[i]] && (is.null(outcomes[[i]]) ||
                            identical(scalar(outcomes[[i]][["modo"]]), "piano"))
  }, logical(1))
  plan_jobs <- unique(job[in_plan])

  actions <- rule_json(text, "D31-AZIONE ")
  field <- function(name) {
    vapply(actions, function(a) if (is.null(a)) "" else scalar(a[[name]]), "")
  }
  id <- trimws(field("id"))
  azione <- trimws(field("azione"))
  kept <- !vapply(actions, is.null, logical(1)) &
    nzchar(id) & nzchar(azione) & nzchar(job) & !(job %in% plan_jobs)

  found <- data.frame(
    tempo = lines[["TimeGenerated"]][kept], job = job[kept], id = id[kept],
    azione = azione[kept], tipo = field("tipo")[kept],
    esito = field("esito")[kept], passo = trimws(field("passo"))[kept],
    stringsAsFactors = FALSE
  )
  found <- found[order(found[["tempo"]]), , drop = FALSE]
  rownames(found) <- NULL
  attr(found[["tempo"]], "tzone") <- "UTC"
  found
}


#' The keys the rule replaced, in every form the runbook writes them
#'
#' The runbook replaces the password of whom it deactivates before it
#' deactivates, and writes one `D31-AZIONE` for both, with `azione`
#' `disabilita` (answer of update-redcap of 2026-12-03, from
#' `d31-regola.ps1`). A key was replaced, then, by:
#'
#' 1. `password` done (`rule_done()`);
#' 2. `disabilita` done, the account deactivated too;
#' 3. `disabilita` with `tipo` `fatto`, an `esito` other than `fatto` and
#'    `passo` `disabilita, password gia' cambiata`: the password changed and
#'    the deactivation failed, so the account is still on.
#'
#' One key per job and account, whatever the lines that say it; the account
#' counts as deactivated when a `disabilita` on it is done in the same job.
#'
#' @inheritParams rule_done
#'
#' @return A data frame of `tempo`, `job`, `id` and `disattivato`, one row
#'   per job and account, the earliest time of each, oldest first.
#'
#' @keywords internal
rule_keys_replaced <- function(lines) {
  all <- rule_actions(lines)
  done <- all[["tipo"]] == "fatto" & all[["esito"]] == "fatto"
  off <- done & all[["azione"]] == "disabilita"
  key <- (done & all[["azione"]] %in% c("password", "disabilita")) |
    (all[["tipo"]] == "fatto" & all[["azione"]] == "disabilita" &
       all[["esito"]] != "fatto" &
       all[["passo"]] == "disabilita, password gia' cambiata")

  # The id of Entra is a GUID: the same account in two cases is one.
  pair <- paste(all[["job"]], tolower(all[["id"]]))
  keys <- data.frame(
    tempo = all[["tempo"]][key], job = all[["job"]][key],
    id = all[["id"]][key], disattivato = pair[key] %in% pair[off],
    stringsAsFactors = FALSE
  )
  keys <- keys[!duplicated(pair[key]), , drop = FALSE]
  rownames(keys) <- NULL
  attr(keys[["tempo"]], "tzone") <- "UTC"
  keys
}


#' The keys the rule replaced, from the lines of its runbook
#'
#' The keys of `rule_keys_replaced()`, each saying whether the same run also
#' deactivated the account. In 0.30.0 only `password` counted, and an
#' account the rule deactivated, which the runbook writes as `disabilita`
#' alone, was never a reset.
#'
#' @inheritParams rule_done
#' @param since Only the resets from this moment on, or `NULL` for all.
#'
#' @return A data frame of `tempo`, `job`, `id` and `disattivato`.
#'
#' @keywords internal
rule_resets <- function(lines, since = NULL) {
  resets <- rule_keys_replaced(lines)
  if (!is.null(since)) {
    resets <- resets[as.numeric(resets[["tempo"]]) >= as.numeric(since), ,
                     drop = FALSE]
  }
  rownames(resets) <- NULL
  resets
}


#' The rows of the register tied to an account of the directory
#'
#' A row is tied to an account when its `applied_entra_id` is the account's
#' `id`. A row without `applied_entra_id`, executed before the field existed,
#' is tied by its `username`, compared without regard to case with the UPN
#' the directory gives for that `id`; a row whose `applied_entra_id` names
#' another account is not tied, whatever its name says.
#'
#' @param register The register, with `username` and, when there is one,
#'   `applied_entra_id`.
#' @param directory A directory frame, as `directory_users()` returns it, or
#'   `NULL`.
#' @param id The account's `id`.
#'
#' @return The indexes of the rows.
#'
#' @keywords internal
rule_rows_of <- function(register, directory, id) {
  text <- function(x) {
    x <- trimws(as.character(x %||% rep("", nrow(register))))
    x[is.na(x)] <- ""
    x
  }
  entra <- text(register[["applied_entra_id"]])
  key <- tolower(trimws(id))
  tied <- nzchar(entra) & tolower(entra) == key

  upn <- rule_upn_of(directory, id)
  if (!is.na(upn)) {
    tied <- tied | (!nzchar(entra) &
                      tolower(text(register[["username"]])) == tolower(upn))
  }
  which(tied)
}


#' The UPN the directory gives for an account's id
#'
#' @param directory A directory frame, or `NULL`.
#' @param id The account's `id`.
#'
#' @return The UPN, or `NA` when the directory has none, or more than one.
#'
#' @keywords internal
rule_upn_of <- function(directory, id) {
  if (is.null(directory) || nrow(directory) == 0L) {
    return(NA_character_)
  }
  hit <- which(
    tolower(trimws(as.character(directory[["id"]]))) == tolower(trimws(id))
  )
  if (length(hit) != 1L) {
    return(NA_character_)
  }
  upn <- trimws(as.character(directory[["userPrincipalName"]][[hit]]))
  if (is.na(upn) || !nzchar(upn)) NA_character_ else upn
}


#' Whether a person has entered any server that was read
#'
#' @param servers What `report_server_reads()` answered.
#' @param upn The person's user principal name.
#'
#' @return One logical.
#'
#' @keywords internal
rule_entered <- function(servers, upn) {
  any(vapply(servers, function(server) {
    isTRUE(server[["letto"]]) && is.data.frame(server[["conti"]]) &&
      identical(report_server_access(server[["conti"]], upn)[["stato"]],
                "entrata")
  }, logical(1)))
}


#' The notices of the rule due to the referents today
#'
#' Two kinds, one mail per referent and per kind, with the list of the
#' people:
#'
#' - `reset`, the key the rule replaced, from `resets`: to the owner of every
#'   row tied to the account (`rule_rows_of()`). An account with no row has
#'   no referent to tell, and nobody is told; a key reset by IT leaves no
#'   line, and no notice;
#' - `preavviso`, the first sign-in due soon, for every account tied to a row
#'   with an owner that is enabled, between `rule_warning_days()` days old on
#'   the calendar of Rome, with its key still the one of the creation (the
#'   two dates within `report_tolerance()`: a key reset by IT has its own
#'   date, which IT writes to the referent) and no first visit on any server
#'   that was read. The date said is `mail_first_signin_deadline()`, the one
#'   of the mail with the key. An account the rule has just reset is not
#'   warned.
#'
#' A notice goes only to a referent the directory says is active (enabled),
#' as the monthly report does: a referent disabled, or not in the directory,
#' is not written to, and an account with no other referent is told to
#' nobody. The mail to IT still counts it among the channel's accounts: its
#' line tells the accounts tied to a row from the others, and not who their
#' referent is.
#'
#' The ledger keeps a key for each referent: a notice is not due to a referent
#' whose key for that person is in the ledger, and is still due to another
#' whose mail did not leave. Rows of different owners give one notice each;
#' rows of the same owner, compared without regard to case, one.
#'
#' @param resets What `rule_resets()` answered.
#' @param register The register, with `owner`, the owner the log names
#'   today, `""` where none is established.
#' @param directory A directory frame, as `directory_users()` returns it; it
#'   also says which referents are active.
#' @param servers What `report_server_reads()` answered.
#' @param sent The keys of the ledger, `reset/<id>/<JobId>/<referent>` and
#'   `preavviso/<id>/<createdDateTime>/<referent>`, the referent in lower
#'   case.
#' @param now When the run reads.
#'
#' @return A list of notices, each a list of `tipo`, `referente`, `persone`
#'   (a data frame of `username`, `data_limite` and `disattivato`) and
#'   `chiavi`; resets first, then by referent.
#'
#' @keywords internal
rule_notices <- function(resets, register, directory, servers = list(),
                         sent = character(), now = Sys.time()) {
  stopifnot(
    is.data.frame(resets), is.data.frame(register),
    is.data.frame(directory), is.character(sent)
  )

  owner_of <- trimws(as.character(register[["owner"]] %||%
                                    rep("", nrow(register))))
  owner_of[is.na(owner_of)] <- ""
  names_of <- trimws(as.character(register[["username"]] %||%
                                    rep("", nrow(register))))

  # One item per owner of the rows, for one person and one key. The key
  # carries the referent, so that a referent whose mail failed is tried
  # again without the other one, whose mail left, being told twice.
  items <- list()
  each_owner <- function(tipo, rows, username, limit, off, key) {
    owners <- unique(owner_of[rows][nzchar(owner_of[rows])])
    owners <- owners[!duplicated(tolower(owners))]
    # As in the monthly report, nobody writes to a referent the directory
    # does not say is active: disabled, not found, or not judgeable.
    owners <- owners[vapply(owners, function(owner) {
      identical(report_account(directory, owner)[["stato"]], "attivo")
    }, logical(1), USE.NAMES = FALSE)]
    if (length(owners) == 0L) {
      return(list())
    }
    keys <- paste0(key, "/", tolower(owners))
    due <- !(keys %in% sent)
    lapply(which(due), function(o) {
      data.frame(
        tipo = tipo, referente = owners[[o]], username = username,
        data_limite = limit, disattivato = off, chiave = keys[[o]],
        stringsAsFactors = FALSE
      )
    })
  }

  for (i in seq_len(nrow(resets))) {
    id <- resets[["id"]][[i]]
    key <- paste0("reset/", id, "/", resets[["job"]][[i]])
    rows <- rule_rows_of(register, directory, id)
    if (length(rows) == 0L) {
      next
    }
    upn <- rule_upn_of(directory, id)
    username <- if (is.na(upn)) names_of[rows][[1L]] else upn
    items <- c(items, each_owner(
      "reset", rows, username, "", resets[["disattivato"]][[i]], key
    ))
  }

  # The accounts of the right age, with the key of the creation: few, and
  # only those are tied to the register.
  days <- rule_warning_days()
  today <- as.Date(format(now, "%Y-%m-%d", tz = "Europe/Rome"))
  created <- as.POSIXct(
    as.character(directory[["createdDateTime"]]),
    format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"
  )
  changed <- as.POSIXct(
    as.character(directory[["lastPasswordChangeDateTime"]]),
    format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC"
  )
  born <- as.Date(format(created, "%Y-%m-%d", tz = "Europe/Rome"))
  age <- as.integer(today - born)
  apart <- abs(as.numeric(difftime(changed, created, units = "secs")))
  candidates <- which(
    directory[["accountEnabled"]] %in% TRUE &
      !is.na(age) & age >= days[["da"]] & age < days[["a"]] &
      !is.na(apart) & apart <= report_tolerance() &
      !(tolower(trimws(as.character(directory[["id"]]))) %in%
          tolower(resets[["id"]]))
  )

  for (k in candidates) {
    id <- trimws(as.character(directory[["id"]][[k]]))
    stamp <- as.character(directory[["createdDateTime"]][[k]])
    key <- paste0("preavviso/", id, "/", stamp)
    upn <- trimws(as.character(directory[["userPrincipalName"]][[k]]))
    limit <- mail_first_signin_deadline(stamp)
    if (is.na(limit) || rule_entered(servers, upn)) {
      next
    }
    rows <- rule_rows_of(register, directory, id)
    if (length(rows) == 0L) {
      next
    }
    items <- c(items, each_owner("preavviso", rows, upn, limit, FALSE, key))
  }

  if (length(items) == 0L) {
    return(list())
  }
  all_items <- do.call(rbind, items)
  all_items[["chi"]] <- tolower(all_items[["referente"]])
  groups <- unique(all_items[c("tipo", "chi")])
  groups <- groups[order(groups[["tipo"]] != "reset", groups[["chi"]]), ,
                   drop = FALSE]

  lapply(seq_len(nrow(groups)), function(g) {
    mine <- all_items[
      all_items[["tipo"]] == groups[["tipo"]][[g]] &
        all_items[["chi"]] == groups[["chi"]][[g]], , drop = FALSE
    ]
    people <- mine[!duplicated(tolower(mine[["username"]])),
                   c("username", "data_limite", "disattivato"), drop = FALSE]
    # A person reset twice, and deactivated in one of the two runs, says so.
    people[["disattivato"]] <- vapply(people[["username"]], function(u) {
      any(mine[["disattivato"]][tolower(mine[["username"]]) == tolower(u)])
    }, logical(1), USE.NAMES = FALSE)
    rownames(people) <- NULL
    list(
      tipo = groups[["tipo"]][[g]],
      referente = mine[["referente"]][[1L]],
      persone = people,
      chiavi = unique(mine[["chiave"]])
    )
  })
}


#' Compose a notice of the rule
#'
#' The texts of the design of 2026-11-30, in Italian and then in English in
#' the same body, as every other message of the channel. The rule is never
#' described beyond what the mail with the key already says: the key is
#' valid for at least 60 days from the creation or from the last reset.
#'
#' @param notice One element of what `rule_notices()` answered.
#'
#' @return A list with `subject` and `body`.
#'
#' @keywords internal
rule_message <- function(notice) {
  stopifnot(is.list(notice), notice[["tipo"]] %in% c("reset", "preavviso"))

  people <- notice[["persone"]]

  if (identical(notice[["tipo"]], "preavviso")) {
    it <- c(
      paste0(
        "Queste persone, per cui hai chiesto l'accesso, non hanno ancora ",
        "fatto il primo accesso:"
      ),
      "",
      paste0("- ", people[["username"]], ": entro il ",
             people[["data_limite"]]),
      "",
      paste0(
        "Ricorda loro di entrare entro quella data. Dopo, la chiave ",
        "d'ingresso non vale piu': per una nuova rispondi a questa mail."
      )
    )
    en <- c(
      paste0(
        "These people, for whom you requested access, have not signed in ",
        "for the first time yet:"
      ),
      "",
      paste0("- ", people[["username"]], ": by ", people[["data_limite"]]),
      "",
      paste0(
        "Remind them to sign in by that date. After it, their sign-in key ",
        "no longer works: reply to this e-mail for a new one."
      )
    )
    subject <- paste0(
      "[REDCap] Primo accesso in scadenza // First sign-in due soon"
    )
  } else {
    off <- people[["disattivato"]]
    it <- c(
      paste0(
        "La chiave d'ingresso di queste persone, per cui hai chiesto ",
        "l'accesso, non vale piu', perche' il primo accesso non e' stato ",
        "fatto in tempo:"
      ),
      "",
      paste0("- ", people[["username"]],
             ifelse(off, " (account disattivato)", "")),
      "",
      paste0(
        "Se la persona ha ancora bisogno dell'account, rispondi a questa ",
        "mail: IT ti manda una chiave nuova."
      )
    )
    en <- c(
      paste0(
        "The sign-in key of these people, for whom you requested access, ",
        "no longer works, because they did not sign in for the first time ",
        "in time:"
      ),
      "",
      paste0("- ", people[["username"]],
             ifelse(off, " (account deactivated)", "")),
      "",
      paste0(
        "If the person still needs the account, reply to this e-mail: IT ",
        "will send you a new key."
      )
    )
    subject <- paste0(
      "[REDCap] Chiave d'ingresso non pi\u00f9 valida // ",
      "Sign-in key no longer valid"
    )
  }

  list(
    subject = subject,
    body = mail_bilingual_body(
      paste(it, collapse = "\n"), paste(en, collapse = "\n")
    )
  )
}


#' Where the ledger of the rule's notices lives
#'
#' One file for the whole job, beside the monthly ledgers of the report; a
#' redirected run keeps one of its own, as the report does.
#'
#' @param dir The job's state directory.
#' @param collaudo Whether the ledger is a redirected run's.
#'
#' @return A path.
#'
#' @keywords internal
rule_ledger_path <- function(dir, collaudo = FALSE) {
  file.path(
    dir, paste0("avvisi-regola", if (isTRUE(collaudo)) ".collaudo", ".json")
  )
}


#' Read the ledger of the rule's notices
#'
#' The keys of the notices sent, each with when it left:
#' `reset/<id>/<JobId>/<referent>` and
#' `preavviso/<id>/<createdDateTime>/<referent>`. Like the report's ledger, a
#' file that does not read is not read as empty: read as empty, it would send
#' every notice of the window again. A value that is not the minute of a send
#' makes it unreadable too.
#'
#' @param dir The job's state directory.
#' @param collaudo Whether to read a redirected run's ledger.
#'
#' @return A list with `ok`, `errors` and `chiavi`, a named character vector,
#'   key to `"%Y-%m-%d %H:%M"` in Rome.
#'
#' @keywords internal
rule_ledger_read <- function(dir, collaudo = FALSE) {
  path <- rule_ledger_path(dir, collaudo)
  none <- stats::setNames(character(), character())
  if (!file.exists(path)) {
    return(list(ok = TRUE, errors = character(), chiavi = none))
  }

  parsed <- tryCatch(
    jsonlite::fromJSON(path, simplifyVector = FALSE),
    error = function(e) NULL,
    warning = function(w) NULL
  )
  keys <- if (is.list(parsed)) parsed[["chiavi"]] else NULL
  # A value is the minute a notice left, as the ledger writes it: any other
  # text would make the pruning of the next write throw after the sending.
  stamped <- function(v) {
    is.character(v) && length(v) == 1L && !is.na(v) &&
      grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}$", v) &&
      !is.na(as.Date(substr(v, 1L, 10L), format = "%Y-%m-%d"))
  }
  readable <- is.list(keys) && (length(keys) == 0L || (
    !is.null(names(keys)) && all(nzchar(names(keys))) &&
      all(vapply(keys, stamped, NA))
  ))
  if (!readable) {
    return(list(ok = FALSE, errors = "REGOLA_AVVISI_ILLEGGIBILI",
                chiavi = none))
  }

  list(
    ok = TRUE, errors = character(),
    chiavi = if (length(keys) == 0L) none else unlist(keys)
  )
}


#' Write the ledger of the rule's notices whole
#'
#' The keys older than `rule_ledger_days()` are pruned on the way.
#'
#' @inheritParams rule_ledger_read
#' @param chiavi A named character vector, key to `"%Y-%m-%d %H:%M"`.
#' @param now When the run reads; the pruning counts from here.
#'
#' @return A list with `ok`, `errors` and `chiavi`, as written.
#'
#' @keywords internal
rule_ledger_write <- function(dir, chiavi, collaudo = FALSE,
                              now = Sys.time()) {
  stopifnot(is.character(chiavi))

  when <- as.Date(substr(chiavi, 1L, 10L), format = "%Y-%m-%d")
  today <- as.Date(format(now, "%Y-%m-%d", tz = "Europe/Rome"))
  kept <- chiavi[is.na(when) | today - when <= rule_ledger_days()]

  json <- jsonlite::toJSON(
    list(chiavi = as.list(kept)), auto_unbox = TRUE, pretty = TRUE
  )
  if (length(kept) == 0L) {
    json <- '{"chiavi": {}}'
  }
  if (!report_write_json(rule_ledger_path(dir, collaudo), json)) {
    return(list(ok = FALSE, errors = "REGOLA_AVVISI_NON_SCRITTI",
                chiavi = chiavi))
  }
  list(ok = TRUE, errors = character(), chiavi = kept)
}


#' One run of the rule's notices
#'
#' The notices due (`rule_notices()`), sent and recorded as the report's
#' reports are: send first, write after. The keys of a notice are written
#' only when its mail left, so a mail that failed is tried again the next
#' day, inside the window; a ledger that cannot be written after a send stops
#' the sending, and that notice may leave twice. Each notice goes to its
#' referent alone: IT is not in copy, and the replies reach IT through the
#' `reply_to` the runner's mailer sets.
#'
#' Nothing leaves, and nothing is written, without a mailer, when `send` is
#' false (a run with a forced month), or when the ledger does not read.
#'
#' @param lines The lines of the rule, as `rule_log_read()` answers them, or
#'   `NULL` when the source is off or did not read: then only the warnings
#'   before the deadline are due.
#' @inheritParams rule_notices
#' @param ledger_dir The job's state directory.
#' @param mailer `function(to, cc, subject, body)`, or `NULL` for no post.
#' @param redirect_to One address replacing every recipient, or `NULL`.
#' @param collaudo Whether the run is a redirected one, with a ledger of its
#'   own.
#' @param send Whether the run may send at all.
#'
#' An error the run did not foresee is not allowed to end the report's job
#' without its record: it comes back as `REGOLA_AVVISI_IMPREVISTO` in
#' `errors`, with no notice listed. What left before it is in the ledger,
#' written after each send, so nothing leaves twice the day after.
#'
#' @return A list with `errors` and `avvisi`, a data frame of `tipo`,
#'   `destinatario`, `persone` (how many) and `esito`, `mandato`, `fallito`
#'   or `non_mandato`.
#'
#' @keywords internal
rule_round <- function(lines, register, directory, servers, ledger_dir, now,
                       mailer = NULL, redirect_to = NULL, collaudo = FALSE,
                       send = TRUE) {
  tryCatch(
    rule_round_run(
      lines, register, directory, servers, ledger_dir, now, mailer,
      redirect_to, collaudo, send
    ),
    error = function(e) {
      list(
        errors = "REGOLA_AVVISI_IMPREVISTO",
        avvisi = data.frame(
          tipo = character(), destinatario = character(),
          persone = integer(), esito = character(), stringsAsFactors = FALSE
        )
      )
    }
  )
}


#' The run of `rule_round()`, with its errors left to throw
#'
#' @inheritParams rule_round
#'
#' @noRd
rule_round_run <- function(lines, register, directory, servers, ledger_dir,
                           now, mailer = NULL, redirect_to = NULL,
                           collaudo = FALSE, send = TRUE) {
  stopifnot(
    is.null(lines) || is.data.frame(lines),
    is.null(mailer) || is.function(mailer)
  )

  errors <- character()
  resets <- if (is.null(lines)) {
    rule_resets(data.frame(
      TimeGenerated = as.POSIXct(character(), tz = "UTC"),
      JobId = character(), testo = character()
    ))
  } else {
    rule_resets(lines, since = now - rule_window_days() * 86400)
  }

  ledger <- rule_ledger_read(ledger_dir, collaudo)
  errors <- c(errors, ledger[["errors"]])
  notices <- rule_notices(
    resets, register, directory, servers, names(ledger[["chiavi"]]), now
  )

  outcome <- rep("non_mandato", length(notices))
  keys <- ledger[["chiavi"]]
  can_send <- !is.null(mailer) && isTRUE(send) && isTRUE(ledger[["ok"]])
  at <- format(now, "%Y-%m-%d %H:%M", tz = "Europe/Rome")

  for (k in if (can_send) seq_along(notices) else integer()) {
    notice <- notices[[k]]
    answer <- report_deliver(
      mailer, to = notice[["referente"]], cc = NULL,
      message = rule_message(notice), redirect_to = redirect_to
    )
    if (!isTRUE(answer[["ok"]])) {
      outcome[[k]] <- "fallito"
      errors <- c(errors, answer[["errors"]])
      next
    }
    outcome[[k]] <- "mandato"
    keys[notice[["chiavi"]]] <- at
    written <- rule_ledger_write(ledger_dir, keys, collaudo, now)
    if (!isTRUE(written[["ok"]])) {
      errors <- c(errors, written[["errors"]])
      break
    }
    keys <- written[["chiavi"]]
  }

  list(
    errors = unique(errors),
    avvisi = data.frame(
      tipo = vapply(notices, `[[`, "", "tipo"),
      destinatario = vapply(notices, `[[`, "", "referente"),
      persone = vapply(notices, function(n) nrow(n[["persone"]]), 0L),
      esito = outcome,
      stringsAsFactors = FALSE
    )
  )
}


#' What the rule did in a month, for the mail to IT
#'
#' The actions done in the month (`rule_done()`), from its first day at
#' midnight in Rome to the next month's, by kind: keys replaced
#' (`rule_keys_replaced()`, the deactivated accounts included: the runbook
#' replaces their password first), accounts deactivated, licenses removed.
#' The first two are also counted on the accounts of the channel, those tied
#' to a row of the register (`rule_rows_of()`).
#'
#' @inheritParams rule_done
#' @param register The register as read, or `NULL`.
#' @param directory A directory frame, or `NULL`.
#' @param month The month, `"AAAA-MM"`.
#'
#' @return A list with `password`, `password_canale`, `disabilita`,
#'   `disabilita_canale` and `licenze`; the counts on the channel are `NA`
#'   without the register.
#'
#' @keywords internal
rule_month_counts <- function(lines, register, directory, month) {
  start <- as.POSIXct(paste0(month, "-01 00:00:00"), tz = "Europe/Rome")
  end <- as.POSIXct(
    paste0(report_shift_month(month, 1L), "-01 00:00:00"), tz = "Europe/Rome"
  )
  # Compared as numbers: the times are in UTC, the bounds in Rome.
  in_month <- function(frame) {
    moment <- as.numeric(frame[["tempo"]])
    frame[moment >= as.numeric(start) & moment < as.numeric(end), ,
          drop = FALSE]
  }
  done <- in_month(rule_done(lines))
  keys <- in_month(rule_keys_replaced(lines))

  on_channel <- function(ids) {
    if (is.null(register)) {
      return(rep(NA, length(ids)))
    }
    vapply(ids, function(id) {
      length(rule_rows_of(register, directory, id)) > 0L
    }, logical(1), USE.NAMES = FALSE)
  }
  of <- function(kind) done[["azione"]] == kind

  list(
    password = nrow(keys),
    password_canale = sum(on_channel(keys[["id"]])),
    disabilita = sum(of("disabilita")),
    disabilita_canale = sum(on_channel(done[["id"]][of("disabilita")])),
    licenze = sum(of("licenze"))
  )
}


#' The line of the rule in the mail to IT
#'
#' @param counts What `rule_month_counts()` answered, with `letta` true; or
#'   `list(letta = FALSE)` when the source did not read.
#' @param month The month covered, `"AAAA-MM"`.
#'
#' @return A character vector named `it` and `en`.
#'
#' @keywords internal
rule_month_line <- function(counts, month) {
  words <- report_month_words(month)

  if (!isTRUE(counts[["letta"]])) {
    return(c(
      it = paste0(
        "Regola sugli account mai usati, ", words[["it"]], ": le azioni non ",
        "si leggono dal log del runbook."
      ),
      en = paste0(
        "Rule on never-used accounts, ", words[["en"]], ": the actions ",
        "cannot be read from the runbook's log."
      )
    ))
  }

  of_channel <- function(n, it, en) {
    if (is.na(n)) {
      return(c(it = "", en = ""))
    }
    c(it = paste0(" (", n, it, ")"), en = paste0(" (", n, en, ")"))
  }
  keys <- of_channel(counts[["password_canale"]],
                     " di account chiesti col canale",
                     " of accounts requested through the channel")
  off <- of_channel(counts[["disabilita_canale"]], "", "")

  c(
    it = paste0(
      "Regola sugli account mai usati, ", words[["it"]], ": ",
      counts[["password"]], " chiavi sostituite", keys[["it"]], ", ",
      counts[["disabilita"]], " account disattivati", off[["it"]], ", ",
      counts[["licenze"]], " licenze tolte."
    ),
    en = paste0(
      "Rule on never-used accounts, ", words[["en"]], ": ",
      counts[["password"]], " keys replaced", keys[["en"]], ", ",
      counts[["disabilita"]], " accounts deactivated", off[["en"]], ", ",
      counts[["licenze"]], " licenses removed."
    )
  )
}
