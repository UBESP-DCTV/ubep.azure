# The directory a test hands the resolution is built through the same function
# the real sweep builds it with. A frame assembled by hand here would be a
# second opinion about the shape of the first, and the day the two diverge the
# resolution would be tested against a directory that never arrives.
dir_user <- function(...) {
  utils::modifyList(
    list(
      id = "00000000-0000-0000-0000-000000000001",
      userPrincipalName = "mario.rossi@ubep.unipd.it",
      givenName = "Mario",
      surname = "Rossi",
      mail = NULL,
      otherMails = list(),
      officeLocation = "mario.rossi@example.org",
      jobTitle = NULL,
      createdDateTime = "2026-01-01T00:00:00Z",
      accountEnabled = TRUE,
      userType = "Member"
    ),
    list(...)
  )
}

dir_frame <- function(...) {
  directory_frame(list(...))
}

# One register row, with the six fields the resolution reads.
a_request <- function(...) {
  utils::modifyList(
    list(
      record_id = "1",
      first_name = "Mario",
      last_name = "Rossi",
      contact_email = "mario.rossi@example.org",
      username = "",
      identity = ""
    ),
    list(...)
  )
}


test_that("one match on a member is existing, and the UPN becomes canonical", {
  # eval
  answer <- resolve_identity(a_request(), dir_frame(dir_user()))

  # test
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
  expect_equal(answer[["errors"]], character())
})


test_that("a match whose previous verdict was absent is created", {
  # eval
  # `created` carries no memory of its own: it is the row that was `absent`
  # last round and now has exactly one match, so the account came into being
  # because of this request. The memory lives in the register, which is where
  # this project keeps memory, and not in a local store — decision 4 of the
  # channel's design forbids the second.
  answer <- resolve_identity(
    a_request(identity = "absent"),
    dir_frame(dir_user())
  )

  # test
  expect_equal(answer[["identity"]], "created")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("one match on a deactivated account is disabled, not existing", {
  # eval
  answer <- resolve_identity(
    a_request(), dir_frame(dir_user(accountEnabled = FALSE))
  )

  # test
  # The person exists and cannot sign in. Called `existing`, the round would
  # grant the right and mail the person an access they cannot use. The UPN
  # travels beside the verdict, as a collision's proposal does: it is the
  # account IT has to reactivate.
  expect_equal(answer[["identity"]], "disabled")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
  expect_equal(answer[["errors"]], character())
})


test_that("a deactivated account is disabled even right after the creation", {
  # eval
  answer <- resolve_identity(
    a_request(identity = "absent"),
    dir_frame(dir_user(accountEnabled = FALSE))
  )

  # test
  expect_equal(answer[["identity"]], "disabled")
})


test_that("a deactivated account found by an internal contact is disabled", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "mario.rossi@ubep.unipd.it"),
    dir_frame(dir_user(accountEnabled = FALSE))
  )

  # test
  expect_equal(answer[["identity"]], "disabled")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("an account whose state was not read is not called disabled", {
  # eval
  answer <- resolve_identity(
    a_request(), dir_frame(dir_user(accountEnabled = NULL))
  )

  # test
  # The sweep always asks for `accountEnabled`, so a missing value is a
  # record this package does not understand, not an account somebody turned
  # off. It is judged as it was before the field was read.
  expect_equal(answer[["identity"]], "existing")
})


test_that("a disabled account is not admitted, and the request goes to IT", {
  # eval
  codes <- identity_stop_codes("disabled")

  # test
  # Nothing the referent can correct in the register: the account has to be
  # reactivated, and only IT does that. A `TRASPORTO_` code keeps the row in
  # the queue, so it comes back by itself once the account is enabled, and
  # the mail of the round goes with IT in copy.
  expect_false(identity_actionable("disabled"))
  expect_equal(codes, "TRASPORTO_ACCOUNT_DISATTIVATO")
  expect_equal(round_outcome_kind(codes, dry_run = FALSE), "transport_error")
})


test_that("no match and a free UPN is absent, with no username proposed", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ))
  )

  # test
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["username"]], "")
})


test_that("an empty directory is absent for everybody and not an error", {
  # eval
  answer <- resolve_identity(a_request(), dir_frame())

  # test
  # The sweep that read nothing never reaches here: `directory_users()` hands
  # back no frame at all on a failure, precisely so that "I could not ask"
  # cannot arrive dressed as an empty tenant.
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["errors"]], character())
})


test_that("no match but the composed UPN is taken is a collision", {
  # eval
  # Not a homonym: a homonym carries the surname, and the rule above would have
  # caught it as an ambiguity. Reaching here means the UPN this package would
  # compose is held by an account that does **not** carry that surname, which
  # is odd data in the tenant rather than two people with one name.
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "someone.else@example.org"
    ))
  )

  # test
  expect_equal(answer[["identity"]], "collision")
  # The proposal is what makes a collision workable: without it the row hands
  # a person two questions and no material. With it one question is left, and
  # it is the one only the referent can close.
  expect_equal(answer[["username"]], "mario.rossi.2@ubep.unipd.it")
})


test_that("a collision proposal takes the first free suffix, not always .2", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(
      dir_user(
        givenName = "Anna", surname = "Bianchi",
        officeLocation = "someone.else@example.org"
      ),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "mario.rossi.2@ubep.unipd.it",
        givenName = "Carla", surname = "Verdi",
        officeLocation = "another.one@example.org"
      ),
      dir_user(
        id = "00000000-0000-0000-0000-000000000003",
        userPrincipalName = "mario.rossi.3@ubep.unipd.it",
        givenName = "Dario", surname = "Neri",
        officeLocation = "a.third.one@example.org"
      )
    )
  )

  # test
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.4@ubep.unipd.it")
})


test_that("more than one match is ambiguous, and proposes nothing", {
  # eval
  # Measured on the tenant: many contact addresses appear on more than one
  # account. This branch is
  # not written for completeness — it will fire.
  answer <- resolve_identity(
    a_request(),
    dir_frame(
      dir_user(),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "mario.rossi.old@ubep.unipd.it"
      )
    )
  )

  # test
  expect_equal(answer[["identity"]], "ambiguous")
  # Nothing to propose: the answer picks between accounts that already exist,
  # and no UPN changes. The question belongs to the referent.
  expect_equal(answer[["username"]], "")
})


test_that("the contact is matched in otherMails as well as officeLocation", {
  # eval
  # `officeLocation` is where the historical flow put it, on thousands of
  # accounts; `otherMails` is where this package writes it from now on. Both
  # are read, and the fallback retires when the sweep counts zero of the
  # first — a number, not an intention.
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      otherMails = I("mario.rossi@example.org"),
      officeLocation = NULL
    ))
  )

  # test
  expect_equal(answer[["identity"]], "existing")
})


test_that("the comparison normalizes, because some accounts carry spaces", {
  # eval
  # An `eq` on the service side would have missed these in silence and
  # reported `absent` for people who exist — which is the verdict that opens
  # the creation branch. Reading the directory whole is what makes the
  # comparison ours, and therefore able to normalize at all.
  answer <- resolve_identity(
    a_request(contact_email = "  Mario.Rossi@Example.ORG "),
    dir_frame(dir_user(officeLocation = " mario.rossi@example.org  "))
  )

  # test
  expect_equal(answer[["identity"]], "existing")
})


test_that("a guest carrying the same address is not a candidate", {
  # eval
  # The tenant has 760 guests and they carry their external address in
  # `otherMails`, which is one of the two fields searched. A guest matching
  # alongside a member would produce an `ambiguous` that is not an ambiguity.
  answer <- resolve_identity(
    a_request(),
    dir_frame(
      dir_user(),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "mario.rossi_example.org#EXT#@ubep.onmicrosoft.com",
        otherMails = I("mario.rossi@example.org"),
        officeLocation = NULL,
        userType = "Guest"
      )
    )
  )

  # test
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("a UPN held by a guest is taken: the proposal skips it", {
  # eval
  # A guest is not a candidate, so it is no homonym and no match, but the
  # uniqueness of a UPN is tenant-wide. Looked for among the candidates
  # alone, the name the guest holds would be proposed for Mario.
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      officeLocation = "someone.else@example.org", userType = "Guest"
    ))
  )

  # test
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.2@ubep.unipd.it")
})


test_that("a contact address on a differently named account is irrelevant", {
  # eval
  # Two hundred accounts may carry one address -- a shared mailbox, a lab whose
  # collaborators were all filed under the head's address, a bulk import that
  # repeated a cell. None of them is this person, and the surname says so at
  # once. Measured: 99 contact addresses sit on more than one account, 221
  # accounts involved. Read as matches, that is 3% of the population stopped
  # for an ambiguity that does not exist.
  answer <- resolve_identity(
    a_request(),
    dir_frame(
      dir_user(
        userPrincipalName = "anna.bianchi@ubep.unipd.it",
        givenName = "Anna", surname = "Bianchi"
      ),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "carla.verdi@ubep.unipd.it",
        givenName = "Carla", surname = "Verdi"
      )
    )
  )

  # test
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["errors"]], character())
})


test_that("one account with the surname and another address is ambiguous", {
  # eval
  # One homonym is enough. Nothing here tells "the same person, with an address
  # we did not know" from "somebody else with the same name", and the second
  # reading is the one that would have the round create a duplicate.
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(officeLocation = "an.older.address@example.org"))
  )

  # test
  expect_equal(answer[["identity"]], "ambiguous")
  expect_equal(answer[["username"]], "")
})


test_that("an account with a surname and no given name still counts", {
  # eval
  # The historical flow did not always fill both. An account carrying the
  # surname and nothing else is not a different person, it is a person the
  # directory says less about -- and the given name confirms only when it is
  # there.
  matched <- resolve_identity(
    a_request(),
    dir_frame(dir_user(givenName = NULL))
  )
  homonym <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      givenName = NULL, officeLocation = "an.older.address@example.org"
    ))
  )

  # test
  expect_equal(matched[["identity"]], "existing")
  expect_equal(homonym[["identity"]], "ambiguous")
})


test_that("the same surname and the same address twice is ambiguous", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(
      dir_user(),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002",
        userPrincipalName = "mario.rossi.old@ubep.unipd.it"
      )
    )
  )

  # test
  # A duplicate record rather than a question about who is meant. Choosing
  # which of the two to grant under is still not ours.
  expect_equal(answer[["identity"]], "ambiguous")
})


test_that("an internal contact on a differently named account is an error", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "anna.bianchi@ubep.unipd.it"),
    dir_frame(dir_user(
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi"
    ))
  )

  # test
  # An address in the domain names one account outright, so this row makes two
  # claims of identity that cannot both hold: this login, and that surname.
  # Only the filer knows which human they meant.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_NOME_DIVERGENTE")
})


test_that("a contact on an account with no surname cannot be judged", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(givenName = NULL, surname = NULL))
  )

  # test
  # The one case the surname rule cannot answer. Not a different person -- a
  # person the directory says nothing about -- and letting it fall through
  # would create a second account for somebody who already has one. Addressed
  # to us, because a filer cannot fill in an attribute on a directory account.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "TRASPORTO_NOME_NON_LEGGIBILE")
})


test_that("the name comparison folds case and accents, as the UPN does", {
  # eval
  answer <- resolve_identity(
    a_request(first_name = "  nicolò ", last_name = "DE ROSSI"),
    dir_frame(dir_user(givenName = "Nicolo", surname = "De Rossi"))
  )

  # test
  # Same normalizer the UPN is composed with, so what counts as the same name
  # here and what the composed UPN looks like cannot drift apart.
  expect_equal(answer[["identity"]], "existing")
})


test_that("a match with no name at all is not confirmable, and stops", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(givenName = NULL, surname = NULL))
  )

  # test
  # A name that is absent does not diverge -- but it does not confirm either,
  # and the name is the only thing that confirms here. Addressed to IT and not
  # to the referent: whoever filed the request cannot fill in an attribute on
  # a directory account, and telling them "you are not authorized" sends the
  # one person who cannot fix it to go and argue.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "TRASPORTO_NOME_NON_LEGGIBILE")
})


test_that("a match we cannot classify as member or guest stops the row", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(userType = NULL))
  )

  # test
  # It stayed a candidate so that it could not silently become "nobody
  # matched", which would have created a second account for a person who
  # already has one. Having matched, it still does not grant: it could be a
  # guest, and the invariant admits no guests.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "TRASPORTO_TIPO_UTENTE_NON_LEGGIBILE")
})


test_that("an alias the account carries confirms it, and the UPN replaces it", {
  # eval
  answer <- resolve_identity(
    a_request(username = "M.Rossi@unipd.it"),
    dir_frame(dir_user(mail = "m.rossi@unipd.it"))
  )

  # test
  # The comparison is between identities and not between strings. An alias, an
  # `@unipd.it` address that is the same institution but not the tenant's
  # domain, a shared mailbox: divergence between the UPN and an address the
  # same person writes from is ordinary, and refusing it would refuse the
  # ordinary case.
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("a declared UPN the account does not carry is the filer's error", {
  # eval
  answer <- resolve_identity(
    a_request(username = "anna.bianchi@unipd.it"),
    dir_frame(dir_user())
  )

  # test
  # The row now carries two incompatible claims of identity, and this one is
  # the filer's: only they know which human they meant.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_UTENTE_DICHIARATO_DIVERSO")
})


test_that("an internal contact and a different internal username diverge", {
  # eval
  answer <- resolve_identity(
    a_request(
      contact_email = "mario.rossi@ubep.unipd.it",
      username = "m.rossi@ubep.unipd.it"
    ),
    dir_frame(dir_user())
  )

  # test
  # Whoever holds an address in the domain uses it, and that is where we write
  # to them. An internal contact different from the UPN would describe a person
  # who receives mail at one address and authenticates with another, which does
  # not exist in the tenant.
  expect_equal(answer[["errors"]], "DATO_RECAPITO_INTERNO_DIVERGENTE")
})


test_that("the internal rule holds in the other direction too", {
  # eval
  answer <- resolve_identity(
    a_request(username = "mario.rossi@ubep.unipd.it"),
    dir_frame(dir_user())
  )

  # test
  # Declared internal, contact external: the rule is stated in both directions,
  # so this is the same badly filled row seen from the other end.
  expect_equal(answer[["errors"]], "DATO_RECAPITO_INTERNO_DIVERGENTE")
})


test_that("an internal contact with no username fills it in and confirms it", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "mario.rossi@ubep.unipd.it"),
    dir_frame(dir_user())
  )

  # test
  # Nothing to compose: the address is the UPN. It resolves by being found as
  # one, which is why the criterion reads the UPN alongside the two contact
  # carriers.
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("an internal contact that matches nobody is a typo, not an absence", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "mario.rossii@ubep.unipd.it"),
    dir_frame(dir_user(
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ))
  )

  # test
  # The one place `absent` is suppressed, and it is counter-intuitive: the
  # general rule says "not there, so create", and here it says "not there, so
  # somebody mistyped". An address in the domain that does not exist is a typo,
  # and creating it would fabricate the account the typo describes.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_RECAPITO_INTERNO_INESISTENTE")
})


test_that("an external contact that matches nobody stays absent", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "mario.rossi@phd.units.it"),
    dir_frame(dir_user(
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ))
  )

  # test
  # The ordinary case, and the branch above would eat it if it were written
  # one comparison too wide. Somebody from outside is not a row to refuse: the
  # invariant says "or we create them one and they use that", so it is a row
  # to create.
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["errors"]], character())
})


test_that("a row with no contact address has no criterion, and says so", {
  # eval
  answer <- resolve_identity(a_request(contact_email = ""), dir_frame())

  # test
  # `absent` here would create an account for a row that carries no address to
  # send the credential to. The field is required on the form; the API is not
  # the form.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_RECAPITO_ASSENTE")
})


test_that("the internal typo is named even when a homonym holds the UPN", {
  # eval
  answer <- resolve_identity(
    a_request(contact_email = "mario.rossii@ubep.unipd.it"),
    dir_frame(dir_user(officeLocation = "someone.else@example.org"))
  )

  # test
  # The order between the two suppressed branches, which the design leaves
  # open because it names only `absent`. Both stop the row, so nothing is
  # granted either way -- what differs is the sentence a person reads. "There
  # is already a mario.rossi, is it the same person?" sends them to look at a
  # homonym who has nothing to do with the problem; the problem is that the
  # address they typed is not in the domain they think it is.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_RECAPITO_INTERNO_INESISTENTE")
})


test_that("the gate admits only a confirmed identity", {
  # test
  expect_true(identity_actionable("existing"))
  expect_true(identity_actionable("created"))
  expect_false(identity_actionable("absent"))
  expect_false(identity_actionable("collision"))
  expect_false(identity_actionable("ambiguous"))
})


test_that("the gate refuses the empty verdict, which is the case of today", {
  # test
  # `identity` is empty on every row of the live register, because nothing has
  # ever written it. A gate that admitted the empty one would be a gate that
  # admits everything the day it is switched on, and it is the case that gets
  # forgotten precisely because it is the current one.
  expect_false(identity_actionable(""))
  expect_false(identity_actionable(NA_character_))
  # No rows, no answers: the gate is a per-row question, so an empty column
  # gets an empty verdict rather than a scalar `FALSE` that would then be
  # recycled against something.
  expect_equal(identity_actionable(character()), logical(0))
})


test_that("the gate folds case and spaces, and answers per row", {
  # eval
  verdicts <- c(" Existing ", "AMBIGUOUS", "created", "")

  # test
  # Read straight out of a register column, so it meets whatever REDCap hands
  # back rather than a value this package normalized on the way in.
  expect_equal(
    identity_actionable(verdicts), c(TRUE, FALSE, TRUE, FALSE)
  )
})


test_that("a row with no surname has no criterion either", {
  # eval
  answer <- resolve_identity(
    a_request(last_name = ""),
    dir_frame(dir_user(givenName = NULL, surname = NULL))
  )

  # test
  # The other half of the criterion. Without it every account the directory
  # has no surname for would answer at once, and the round would go on to
  # create an account whose UPN is composed from a blank.
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "DATO_COGNOME_ASSENTE")
})


test_that("an ambiguity is reported with the code that names what to correct", { # nolint: line_length_linter.
  # eval
  codes <- identity_stop_codes("ambiguous")

  # test
  # The code is what sub-project 5 will write the mail from, so it has to name
  # the field the referent can act on and the property it has to acquire --
  # "give a contact address that identifies only her" -- and not the state the
  # round observed, which is already in `identity` and tells nobody what to do.
  expect_equal(codes, "DATO_RECAPITO_NON_IDENTIFICA")
})


test_that("a collision is reported under its own code", {
  # eval
  codes <- identity_stop_codes("collision")

  # test
  # A different question with a different owner: not "which of these people",
  # but "is the account already there the one you mean". The proposal the
  # referent is answering about travels beside it, in the row's `username`.
  expect_equal(codes, "DATO_IDENTITA_IN_COLLISIONE")
})


test_that("il codice di una collisione porta la proposta", {
  # eval
  codici <- identity_stop_codes(
    "collision", proposal = "mario.rossi.2@ubep.unipd.it"
  )

  # test
  # Decided on 2026-10-27, as `SIGILLO_DIVERSO:<seal>` carries its seal: a
  # proposal that moves changes the outcome, and the message leaves again
  # with the new one to paste. Only the collision carries it.
  expect_equal(
    codici, "DATO_IDENTITA_IN_COLLISIONE:mario.rossi.2@ubep.unipd.it"
  )
  expect_equal(round_outcome_kind(codici, dry_run = FALSE), "data_error")
  expect_equal(
    identity_stop_codes("ambiguous", proposal = "x@ubep.unipd.it"),
    "DATO_RECAPITO_NON_IDENTIFICA"
  )
  expect_equal(
    identity_stop_codes("disabled", proposal = "x@ubep.unipd.it"),
    "TRASPORTO_ACCOUNT_DISATTIVATO"
  )
})


test_that("both refusals are addressed to whoever filed the row", {
  # eval
  codes <- c(identity_stop_codes("ambiguous"), identity_stop_codes("collision"))

  # test
  # The prefix is a delivery address and not a label, so this is where the
  # decision of 2026-08-15 is pinned: both go back to the referent as data
  # errors, which is what makes A-13 mail them. A code renamed with another
  # prefix would silently turn into a transport error and go to IT instead --
  # a change nothing else in the package would notice.
  expect_equal(round_outcome_kind(codes, dry_run = TRUE), "data_error")
  expect_equal(round_outcome_kind(codes, dry_run = FALSE), "data_error")
})


test_that("an absence is not an error and carries no code", {
  # eval

  # test
  # `absent` is a verdict the round acts on by itself: the account is created
  # in the same pass and the row becomes `created`. Reporting it as an error
  # would mail a referent about a row nobody has to touch.
  expect_equal(identity_stop_codes("absent"), character())
})


test_that("a resolution's own codes are what a stopped row reports", {
  # eval
  codes <- identity_stop_codes("", c("DATO_RECAPITO_ASSENTE"))

  # test
  # The specific reason wins over the generic one. A row stopped before any
  # verdict already knows exactly what is wrong with it, and replacing that
  # with the three-word summary would cost the referent the one sentence they
  # can act on.
  expect_equal(codes, "DATO_RECAPITO_ASSENTE")
})


test_that("a verdict the gate admits is not a refusal at all", {
  # eval

  # test
  # Never reached from the round, which asks this only of what the gate
  # refused. Pinned anyway: it is the answer that keeps a misplaced call from
  # inventing an error for a row that resolved.
  expect_equal(identity_stop_codes("existing"), character())
  expect_equal(identity_stop_codes("created"), character())
})


test_that("an absence carries the very name the creation has to use", {
  # eval
  answer <- resolve_identity(
    a_request(),
    dir_frame(dir_user(
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.bianchi@example.org"
    ))
  )

  # test
  # The verdict is `absent` **because** that name was free, so the creation has
  # to create that one. Composing it a second time on the way to Graph would be
  # two paths to one answer: the day somebody hands a domain to one and not to
  # the other, the round checks that one name is free and creates another --
  # a UPN nobody has checked for a collision. The register still gets an empty
  # `username`, because a name that does not exist yet is not a confirmation.
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["username"]], "")
  expect_equal(answer[["composed"]], compose_upn("Mario", "Rossi"))
})


test_that("a username the round itself wrote is not read back as a declaration", { # nolint: line_length_linter.
  # eval
  answer <- resolve_identity(
    a_request(username = "mario.rossi@ubep.unipd.it", identity = "existing"),
    dir_frame(dir_user())
  )

  # test
  # `username` and `identity` are only ever written together -- decision 5, and
  # `identity_payload()` is the one door -- so a row carrying a verdict carries
  # a username this round wrote. Read as a declaration it is our own
  # handwriting taken for somebody else's, and decision 12 then refuses the
  # ordinary case: an internal UPN beside an external contact address, which is
  # the two-address model the spike settled on and not a badly filled row.
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
  expect_equal(answer[["errors"]], character())
})


test_that("the resolution is a fixed point once the round has written it back", { # nolint: line_length_linter.
  # eval
  # The property the round needs and that a pure test on a hand-built row
  # cannot see: feed the answer back into the row it came from, the way
  # `provisioning_reconcile()` does through the register, and it has to stop
  # moving. Before this it oscillated with period two -- `existing`, then
  # `DATO_RECAPITO_INTERNO_DIVERGENTE`, then `existing` again -- so every other
  # round closed the row against the referent and mailed them about it.
  directory <- dir_frame(dir_user())
  row <- a_request()
  verdicts <- character()
  for (round in 1:4) {
    answer <- resolve_identity(row, directory)
    verdicts <- c(verdicts, answer[["identity"]])
    row[["username"]] <- answer[["username"]]
    row[["identity"]] <- answer[["identity"]]
  }

  # test
  expect_equal(verdicts, rep("existing", 4L))
  expect_equal(row[["username"]], "mario.rossi@ubep.unipd.it")
})


test_that("the resolution is a fixed point on a row an error of data stopped", { # nolint: line_length_linter.
  # eval
  # The row the test above could not be. It iterates the ordinary row, which
  # resolves and converges anyway, so it asserted the property where it could
  # not break: erasing a username only ever happens to a row that stops, and
  # that row is the one nothing iterated.
  #
  # This one stops. Its contact address is in the domain and the username its
  # filer typed is a different address in the domain, which is the shape
  # decision 12 refuses in both directions.
  directory <- dir_frame(dir_user(
    userPrincipalName = "spike.uno@ubep.unipd.it",
    givenName = "Spike", surname = "Uno",
    officeLocation = "spike.uno@example.org"
  ))
  row <- a_request(
    contact_email = "spike.uno@ubep.unipd.it",
    username = "altro.utente@ubep.unipd.it"
  )
  codes <- character()
  for (round in 1:4) {
    answer <- resolve_identity(row, directory)
    codes <- c(codes, answer[["errors"]])
    row[["username"]] <- answer[["username"]]
    row[["identity"]] <- answer[["identity"]]
  }

  # test
  # Measured on rows 2 to 4 of the live register on 2026-08-16: the first round
  # emptied the username, and the second read that emptiness back as a field
  # the referent had left blank -- because a row an error stops carries an empty
  # `identity` by construction, so the rule of `51602c1` does not speak. From
  # there decision 12 took its other branch, filled the username in from the
  # internal contact, and found the account's surname was somebody else's:
  # `DATO_NOME_DIVERGENTE`. Two different diagnoses for a row nobody touched.
  expect_equal(codes, rep("DATO_RECAPITO_INTERNO_DIVERGENTE", 4L))
  # And what the referent typed is still in the field they have to correct.
  # Blanking it leaves them a row to fix and no sight of the mistake.
  expect_equal(row[["username"]], "altro.utente@ubep.unipd.it")
})


test_that("a username the round wrote does not outlive the verdict behind it", { # nolint: line_length_linter.
  # eval
  # The other half, and the reason the rule is not "never empty it on an error
  # of data". This row is `existing`, so its username is the canonical UPN the
  # round itself wrote -- in the tenant's domain, beside an external contact
  # address, which is the ordinary two-address shape. Then the account's
  # `userType` stops being readable and the round can no longer stand behind
  # the verdict.
  directory <- dir_frame(dir_user(userType = ""))
  row <- a_request(
    username = "mario.rossi@ubep.unipd.it", identity = "existing"
  )
  codes <- character()
  for (round in 1:3) {
    answer <- resolve_identity(row, directory)
    codes <- c(codes, answer[["errors"]])
    row[["username"]] <- answer[["username"]]
    row[["identity"]] <- answer[["identity"]]
  }

  # test
  # Kept, that username would be read back as a declaration the moment its
  # verdict went -- an internal address beside an external contact -- and
  # decision 12 would close the row with `DATO_RECAPITO_INTERNO_DIVERGENTE`,
  # blaming the referent for a word the round wrote. That is the oscillation of
  # `51602c1` again, moved from the reading side to the writing side.
  #
  # So the discriminator is not the verdict but `previous`, exactly as it is
  # when the username is read: the round erases its own handwriting and keeps
  # whatever it did not write.
  expect_equal(codes, rep("TRASPORTO_TIPO_UTENTE_NON_LEGGIBILE", 3L))
  expect_equal(row[["username"]], "")
})


test_that("a username the register hands back as missing goes back as a string", { # nolint: line_length_linter.
  # eval
  # A field REDCap left unset arrives as `NA` and not as `""`, and giving the
  # row back what it came with is a road that value could not travel before:
  # every stopped verdict used to carry the empty string this function makes.
  answer <- resolve_identity(
    a_request(contact_email = "", username = NA),
    dir_frame(dir_user())
  )

  # test
  # `identity_payload()` takes a string and would accept `NA_character_`
  # without complaining, and what a referent would then read in the field is
  # the two letters of a missing value.
  expect_equal(answer[["errors"]], "DATO_RECAPITO_ASSENTE")
  expect_identical(answer[["username"]], "")
})


test_that("a declaration is still a declaration before the first verdict", {
  # eval
  answer <- resolve_identity(
    a_request(username = "mario.rossi@ubep.unipd.it", identity = ""),
    dir_frame(dir_user())
  )

  # test
  # The other side of the rule above, and the one that must not move: with no
  # verdict beside it the username is what the referent typed, and decision 12
  # judges it. What tells the two apart is `identity`, because nothing can
  # write a username without writing it.
  expect_equal(answer[["errors"]], "DATO_RECAPITO_INTERNO_DIVERGENTE")
})


test_that("una creazione per nome: la stessa persona la condivide, un omonimo aspetta", { # nolint: line_length_linter.
  # eval
  righe <- data.frame(
    first_name = c("Mario", "mario", "Mario", "Luca", "Mario"),
    last_name = c("Rossi", "Rossì", "Rossi", "Bianchi", "Rossi"),
    contact_email = c(
      "mario.rossi@example.org", " Mario.Rossi@example.org",
      "altro.rossi@example.org", "luca.bianchi@example.org",
      "mario.rossi@example.org"
    ),
    stringsAsFactors = FALSE
  )
  nomi <- c(
    "mario.rossi@ubep.unipd.it", "mario.rossi@ubep.unipd.it",
    "mario.rossi@ubep.unipd.it", "luca.bianchi@ubep.unipd.it",
    "mario.rossi.2@ubep.unipd.it"
  )

  # test
  # The first row makes the name; the second is the same person, folded as
  # the resolution folds a name and an address, and shares it; the third has
  # another address and waits. A name of its own makes its own creation.
  expect_identical(creation_shares(righe, nomi), c(1L, 1L, NA, 4L, 5L))
  expect_identical(creation_shares(righe[0, ], character()), integer())
})


test_that("una creazione per nome la fa la riga piu' vecchia per record_id, non la prima letta", { # nolint: line_length_linter.
  # eval
  # Record 10 read before record 9, as an export out of numeric order would
  # give them: the same person on the first two, a namesake on the last two.
  stessa <- data.frame(
    record_id = c("10", "9"),
    first_name = "Mario", last_name = "Rossi",
    contact_email = "mario.rossi@example.org",
    stringsAsFactors = FALSE
  )
  omonimi <- utils::modifyList(stessa, list(
    contact_email = c("mario.rossi@example.org", "altro.rossi@example.org")
  ))
  nomi <- rep("mario.rossi@ubep.unipd.it", 2L)

  # test
  # Age is the record_id, as `register_to_desired()` reads it for a repeated
  # pair: record 9 makes the account and its referent gets the key, and
  # record 10 shares it, or waits when it is somebody else.
  expect_identical(creation_shares(stessa, nomi), c(2L, 2L))
  expect_identical(creation_shares(omonimi, nomi), c(NA, 2L))
})


# The tenant of a collision: the name the row composes, `mario.rossi`, is held
# by an account that does not answer to it.
occupante <- function() {
  dir_user(
    givenName = "Anna", surname = "Bianchi",
    officeLocation = "anna.bianchi@example.org"
  )
}


# What the round asks of a row in collision: the referent's answer beside the
# proposal the resolution has just made.
risposta_di <- function(risposta, richiesta = a_request(),
                        directory = dir_frame(occupante())) {
  riga <- as.data.frame(
    utils::modifyList(richiesta, list(distinct_username = risposta)),
    stringsAsFactors = FALSE
  )
  collision_answered(
    riga, list(resolve_identity(as.list(riga), directory))
  )
}


test_that("una risposta uguale alla proposta apre la creazione di una collisione", { # nolint: line_length_linter.
  # test
  # The referent pastes the proposal they were sent: the name is somebody
  # else's, and a new account under the proposal is what they ask for.
  expect_true(risposta_di("mario.rossi.2@ubep.unipd.it"))
})


test_that("una risposta diversa dalla proposta non apre niente", {
  # test
  # The answer is bound to the proposal it answers, and to no other: one that
  # does not match it, or nothing, opens nothing, and the row stays stopped.
  expect_false(risposta_di("mario.rossi.3@ubep.unipd.it"))
  expect_false(risposta_di("mario.rossi@ubep.unipd.it"))
  expect_false(risposta_di(""))
  expect_false(risposta_di(NA_character_))
})


test_that("la risposta si confronta senza maiuscole e senza spazi ai bordi", {
  # test
  # Folded as every address is folded, on both sides.
  expect_true(risposta_di("  Mario.Rossi.2@UBEP.unipd.it "))
})


test_that("una risposta su una riga che non e' in collisione e' ignorata", {
  # eval
  esistente <- dir_frame(dir_user())
  creato <- dir_frame(occupante(), dir_user(
    id = "00000000-0000-0000-0000-000000000002",
    userPrincipalName = "mario.rossi.2@ubep.unipd.it"
  ))

  # test
  # Only a collision asks the question. On every other verdict the field is
  # read by nobody: after the creation it stays on the row as the trace of
  # the answer, equal to the account's own name.
  expect_false(risposta_di("mario.rossi@ubep.unipd.it", directory = esistente))
  expect_false(
    risposta_di("mario.rossi@ubep.unipd.it", directory = dir_frame())
  )
  expect_false(risposta_di(
    "mario.rossi.2@ubep.unipd.it",
    richiesta = a_request(
      identity = "collision", username = "mario.rossi.2@ubep.unipd.it"
    ),
    directory = creato
  ))
  expect_false(collision_answered(
    data.frame(distinct_username = "mario.rossi.2@ubep.unipd.it"),
    list(identity_verdict("ambiguous", "mario.rossi.2@ubep.unipd.it"))
  ))
})


test_that("una risposta non lega mai la riga all'account che porta quel nome", {
  # eval
  # The answer names the account that holds the composed name, and then the
  # account of somebody else altogether.
  occupato <- resolve_identity(
    a_request(distinct_username = "mario.rossi@ubep.unipd.it"),
    dir_frame(occupante())
  )
  altrui <- resolve_identity(
    a_request(
      identity = "collision", username = "mario.rossi.2@ubep.unipd.it",
      distinct_username = "anna.bianchi@ubep.unipd.it"
    ),
    dir_frame(occupante(), dir_user(
      id = "00000000-0000-0000-0000-000000000002",
      userPrincipalName = "anna.bianchi@ubep.unipd.it",
      givenName = "Anna", surname = "Bianchi",
      officeLocation = "anna.b@example.org"
    ))
  )

  # test
  # The field is compared, never taken as a name: what the row resolves to
  # comes from the directory alone, and a collision only ever opens a new
  # account under the proposal.
  expect_equal(occupato[["identity"]], "collision")
  expect_equal(occupato[["username"]], "mario.rossi.2@ubep.unipd.it")
  expect_equal(altrui[["identity"]], "collision")
  expect_equal(altrui[["username"]], "mario.rossi.2@ubep.unipd.it")
})


test_that("l'account nato da una risposta risolve created al giro dopo", {
  # eval
  # The round after the creation: the proposal is now an account carrying the
  # row's name and contact address, and the row still says `collision`.
  nato <- dir_frame(occupante(), dir_user(
    id = "00000000-0000-0000-0000-000000000002",
    userPrincipalName = "mario.rossi.2@ubep.unipd.it"
  ))
  dopo <- function(risposta) {
    resolve_identity(
      a_request(
        identity = "collision", username = "mario.rossi.2@ubep.unipd.it",
        distinct_username = risposta
      ),
      nato
    )
  }

  # test
  # The account came into being because of this request, as after `absent`.
  # Without the answer, or with another one, it was not the round's to make,
  # and the row finds an account that exists.
  expect_equal(dopo("Mario.Rossi.2@ubep.unipd.it ")[["identity"]], "created")
  expect_equal(
    dopo("mario.rossi.2@ubep.unipd.it")[["username"]],
    "mario.rossi.2@ubep.unipd.it"
  )
  expect_equal(dopo("")[["identity"]], "existing")
  expect_equal(dopo("mario.rossi.3@ubep.unipd.it")[["identity"]], "existing")
})


# The two addresses the access message of a row with an internal contact goes
# to, read from the account the row resolved to. Decided on 2026-11-10: the
# UPN alone is no mailbox, and a send to an UPN without one is refused and then
# suppressed for good by the mail service.
caselle_di <- function(..., upn = "mario.rossi@ubep.unipd.it") {
  directory_mailboxes(dir_frame(dir_user(...)), upn)
}


test_that("la casella e' il campo mail, l'esterno il primo otherMails fuori dominio", { # nolint: line_length_linter.
  # eval
  trovate <- caselle_di(
    mail = "Mario.Rossi@ubep.unipd.it",
    otherMails = I(c("mario.privato@example.org", "mario.altro@example.net"))
  )

  # test
  expect_equal(trovate[["mailbox"]], "Mario.Rossi@ubep.unipd.it")
  expect_equal(trovate[["external"]], "mario.privato@example.org")
})


test_that("senza mail resta l'esterno, senza esterno resta la casella", {
  # eval
  solo_mail <- caselle_di(
    mail = "mario.rossi@ubep.unipd.it", officeLocation = ""
  )
  solo_altri <- caselle_di(
    otherMails = I("mario.privato@example.org"), officeLocation = ""
  )

  # test
  expect_equal(solo_mail[["mailbox"]], "mario.rossi@ubep.unipd.it")
  expect_equal(solo_mail[["external"]], "")
  expect_equal(solo_altri[["mailbox"]], "")
  expect_equal(solo_altri[["external"]], "mario.privato@example.org")
})


test_that("officeLocation vale come esterno solo se ha la forma di un indirizzo", { # nolint: line_length_linter.
  # eval
  indirizzo <- caselle_di(officeLocation = " mario.rossi@example.org ")
  stanza <- caselle_di(officeLocation = "Stanza 12, secondo piano")

  # test
  # The historical carrier: on about 6.500 accounts it holds the address the
  # old flow wrote there, and on others a room.
  expect_equal(indirizzo[["external"]], "mario.rossi@example.org")
  expect_equal(stanza[["external"]], "")
  expect_equal(stanza[["mailbox"]], "")
})


test_that("un indirizzo nel dominio non e' un esterno, e si passa al seguente", { # nolint: line_length_linter.
  # eval
  trovate <- caselle_di(
    otherMails = I("mario.alias@UBEP.unipd.it"),
    officeLocation = "mario.rossi@example.org"
  )
  nessuno <- caselle_di(
    otherMails = I("mario.alias@ubep.unipd.it"),
    officeLocation = "mario.rossi@ubep.unipd.it"
  )

  # test
  expect_equal(trovate[["external"]], "mario.rossi@example.org")
  expect_equal(nessuno[["external"]], "")
})


test_that("un nome che non e' un account del tenant non ha caselle", {
  # eval
  # The second account has no UPN at all, which Graph never sends: it is
  # here so that an empty name has something to match by mistake.
  trovate <- directory_mailboxes(
    dir_frame(
      dir_user(mail = "mario.rossi@ubep.unipd.it"),
      dir_user(
        id = "00000000-0000-0000-0000-000000000002", userPrincipalName = "",
        mail = "nessuno@ubep.unipd.it", officeLocation = "nessuno@example.org"
      )
    ),
    c("mario.rossi.2@ubep.unipd.it", "", NA_character_,
      " MARIO.ROSSI@ubep.unipd.it")
  )

  # test
  # One answer per name, in order; a proposal of a collision, an empty name
  # and a missing one name no account.
  expect_equal(trovate[["mailbox"]], c("", "", "", "mario.rossi@ubep.unipd.it"))
  expect_equal(trovate[["external"]], c("", "", "", "mario.rossi@example.org"))
})


# `officeLocation` is free text, written by the historical flow as the
# spreadsheet had it. A value with punctuation around the address would go,
# unread, into the same personalization as the mailbox, and a mail service
# that refuses one address of a personalization refuses the whole message:
# the mailbox, which received it before, would lose it too.
test_that("un esterno sporco si pulisce agli estremi e torna in minuscolo", {
  # eval
  esterno_di <- function(valore) {
    caselle_di(officeLocation = valore)[["external"]]
  }

  # test
  for (valore in c(
    "mario.privato@example.org,", "mario.privato@example.org;",
    "mario.privato@example.org.", "<mario.privato@example.org>",
    "mailto:mario.privato@example.org", "(mario.privato@example.org)",
    "'mario.privato@example.org'", "\"mario.privato@example.org\"",
    " <MAILTO:Mario.Privato@Example.org>; ", "Mario.Privato@Example.ORG"
  )) {
    expect_equal(esterno_di(valore), "mario.privato@example.org", info = valore)
  }
})


test_that("un valore che pulito non e' un indirizzo non e' un esterno", {
  # eval
  esterno_di <- function(valore) {
    caselle_di(officeLocation = valore)[["external"]]
  }

  # test
  for (valore in c(
    "Stanza 12", "mario.privato@example", "mario.privato@example.123",
    "mario@@example.org", "mario privato@example.org",
    "mario.privato@example.org, altro@example.org", "mailto:", "@example.org",
    "mario.privato@-example.org", "mario.privato@example..org",
    "mario.@example.org", "mario..privato@example.org"
  )) {
    expect_equal(esterno_di(valore), "", info = valore)
  }
})


test_that("la pulizia non fa di un valore un altro indirizzo plausibile", {
  # eval
  # A separator on the left is not a wrapper: taken off, `.mario@...` would
  # become `mario@...`, which may be somebody else's mailbox. The value stays
  # as it is, the strict form refuses it, and the next candidate is read.
  esterno_di <- function(valore) {
    caselle_di(
      otherMails = I(valore), officeLocation = "mario.rossi@example.org"
    )[["external"]]
  }

  # test
  for (valore in c(
    ".mario@example.org", ",mario@example.org", ";mario@example.org",
    " .mario@example.org>", "mailto:.mario@example.org"
  )) {
    expect_equal(esterno_di(valore), "mario.rossi@example.org", info = valore)
    expect_equal(directory_address(valore), "", info = valore)
  }
})


test_that("un otherMails sporco si pulisce, e uno che non e' un indirizzo si salta", { # nolint: line_length_linter.
  # eval
  pulito <- caselle_di(
    otherMails = I("<Mario.Privato@example.org>"), officeLocation = ""
  )
  saltato <- caselle_di(
    otherMails = I("mario.privato@example"),
    officeLocation = "mario.rossi@example.org;"
  )

  # test
  expect_equal(pulito[["external"]], "mario.privato@example.org")
  expect_equal(saltato[["external"]], "mario.rossi@example.org")
})


test_that("un apice sbilanciato resta, perche' e' un carattere dell'indirizzo", { # nolint: line_length_linter.
  # eval
  # A quote is a character of the local part, so one without its partner is
  # part of what was written: taken off, `'mario'@example.org` would become
  # `mario'@example.org`, another address of valid form. Quotes go only in
  # pairs around the whole value.
  valori <- c(
    "'mario'@example.org", "'mario@example.org", "mario@example.org'",
    "'mario@example.org'", "\"mario@example.org\"", "<'mario@example.org'>"
  )

  # test
  expect_equal(
    directory_address(valori),
    c(
      "'mario'@example.org", "'mario@example.org", "",
      "mario@example.org", "mario@example.org", "mario@example.org"
    )
  )
})


test_that("uno spazio non separabile attorno all'indirizzo si toglie", {
  # eval
  # Frequent in a value copied from a page or from a mail client, and not a
  # character of an address: left on, it would lose the address.
  valori <- c(
    "mario@example.org\u00a0", "\u00a0mario@example.org",
    "\u00a0<mario@example.org>;\u00a0"
  )

  # test
  expect_equal(directory_address(valori), rep("mario@example.org", 3L))
})


test_that("directory_address() su un vettore vuoto da' un vettore di caratteri", { # nolint: line_length_linter.
  # test
  expect_identical(directory_address(character()), character())
  expect_identical(directory_address(NA_character_), "")
})


# --- un nome che REDCap conosce ancora (0.26.0, voce 4) ----------------------

# Un account del tenant che tiene il nome composto e non e' la persona della
# riga: la collisione di Entra.
occupante_del_composto <- function() {
  dir_user(
    givenName = "Anna", surname = "Bianchi",
    officeLocation = "anna.bianchi@example.org"
  )
}

# Che cosa le istanze di produzione hanno detto: i nomi chiesti e quelli che
# REDCap conosce, fra account e diritti.
redcap_ha_detto <- function(noti = character(), chiesti = NULL,
                            richiesta = a_request(),
                            directory = dir_frame()) {
  if (is.null(chiesti)) {
    chiesti <- upn_window(
      "mario.rossi@ubep.unipd.it",
      identity_normalize(directory[["userPrincipalName"]])
    )
  }
  resolve_identity(
    richiesta, directory, redcap = list(asked = chiesti, known = noti)
  )
}


test_that("la finestra chiede il composto libero e i primi cinque suffissi liberi", { # nolint: line_length_linter.
  # test
  expect_equal(
    upn_window("mario.rossi@ubep.unipd.it", character()),
    c(
      "mario.rossi@ubep.unipd.it", "mario.rossi.2@ubep.unipd.it",
      "mario.rossi.3@ubep.unipd.it", "mario.rossi.4@ubep.unipd.it",
      "mario.rossi.5@ubep.unipd.it", "mario.rossi.6@ubep.unipd.it"
    )
  )
})


test_that("la finestra salta i nomi presi su Entra, composto compreso", {
  # eval
  presi <- c("mario.rossi@ubep.unipd.it", "mario.rossi.3@ubep.unipd.it")

  # test
  expect_equal(
    upn_window("Mario.Rossi@ubep.unipd.it", presi),
    c(
      "Mario.Rossi.2@ubep.unipd.it", "Mario.Rossi.4@ubep.unipd.it",
      "Mario.Rossi.5@ubep.unipd.it", "Mario.Rossi.6@ubep.unipd.it",
      "Mario.Rossi.7@ubep.unipd.it"
    )
  )
})


test_that("senza la risposta di REDCap la risoluzione e' quella di prima", {
  # eval
  prima <- resolve_identity(a_request(), dir_frame())
  occupato <- resolve_identity(a_request(), dir_frame(occupante_del_composto()))

  # test
  expect_equal(prima[["identity"]], "absent")
  expect_false(isTRUE(prima[["known_to_redcap"]]))
  expect_equal(occupato[["identity"]], "collision")
  expect_equal(occupato[["username"]], "mario.rossi.2@ubep.unipd.it")
  expect_false(isTRUE(occupato[["known_to_redcap"]]))
})


test_that("un composto libero e sconosciuto a REDCap resta absent", {
  # eval
  answer <- redcap_ha_detto()

  # test
  expect_equal(answer[["identity"]], "absent")
  expect_equal(answer[["composed"]], "mario.rossi@ubep.unipd.it")
})


test_that("un composto libero su Entra e noto a REDCap e' una collisione", {
  # eval
  answer <- redcap_ha_detto(noti = "mario.rossi@ubep.unipd.it")

  # test
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.2@ubep.unipd.it")
  expect_equal(answer[["composed"]], "mario.rossi@ubep.unipd.it")
  expect_true(answer[["known_to_redcap"]])
  expect_equal(
    identity_stop_codes(
      answer[["identity"]], answer[["errors"]], answer[["username"]]
    ),
    "DATO_IDENTITA_IN_COLLISIONE:mario.rossi.2@ubep.unipd.it"
  )
})


test_that("la proposta salta anche i suffissi noti a REDCap", {
  # eval
  answer <- redcap_ha_detto(
    noti = c("mario.rossi@ubep.unipd.it", "mario.rossi.2@ubep.unipd.it")
  )

  # test
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.3@ubep.unipd.it")
})


test_that("un composto preso su Entra con il .2 noto a REDCap propone il .3", {
  # eval
  directory <- dir_frame(occupante_del_composto())
  answer <- redcap_ha_detto(
    noti = "mario.rossi.2@ubep.unipd.it", directory = directory
  )

  # test
  # La collisione di Entra di sempre, con la proposta che salta il nome noto:
  # il composto non e' noto a REDCap, la mail resta quella di Entra.
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.3@ubep.unipd.it")
  expect_false(answer[["known_to_redcap"]])
})


test_that("un nome noto con altre maiuscole e' preso", {
  # eval
  answer <- redcap_ha_detto(noti = " Mario.Rossi@UBEP.unipd.it ")

  # test
  expect_equal(answer[["identity"]], "collision")
  expect_equal(answer[["username"]], "mario.rossi.2@ubep.unipd.it")
})


test_that("una finestra tutta nota a REDCap ferma la riga senza proposta", {
  # eval
  finestra <- upn_window("mario.rossi@ubep.unipd.it", character())
  answer <- redcap_ha_detto(noti = finestra)

  # test
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "TRASPORTO_NOME_NON_VERIFICATO")
  expect_equal(answer[["username"]], "")
})


test_that("un nome della finestra non chiesto non e' verificato", {
  # eval
  # Una produzione non letta: il giro non ha chiesto niente.
  answer <- redcap_ha_detto(chiesti = character())

  # test
  expect_equal(answer[["identity"]], "")
  expect_equal(answer[["errors"]], "TRASPORTO_NOME_NON_VERIFICATO")
})


test_that("la risposta di REDCap non tocca un verdetto che non crea", {
  # eval
  # La persona c'e' su Entra: il nome che REDCap conosce e' il suo.
  answer <- redcap_ha_detto(
    noti = "mario.rossi@ubep.unipd.it", chiesti = character(),
    directory = dir_frame(dir_user())
  )

  # test
  expect_equal(answer[["identity"]], "existing")
  expect_equal(answer[["username"]], "mario.rossi@ubep.unipd.it")
})


# The references the round used until the 0.27.0: one fold per element, and one
# `identity_normalize()` per row for the contacts. The vector forms have to
# answer the same on every directory, and the tests below say so on names that
# a fold has tripped on, not on a tidy one.
reference_named <- function(directory, first_name, last_name) {
  wanted_first <- clean_string(as.character(first_name))
  wanted_last <- clean_string(as.character(last_name))
  surnames <- vapply(directory[["surname"]], clean_string, character(1))
  givens <- vapply(directory[["givenName"]], clean_string, character(1))
  # `vapply()` named the result after the surnames. Nobody reads the names,
  # which are a by-product, and the vector form does not carry them.
  unname(
    nzchar(surnames) &
      surnames == wanted_last &
      (!nzchar(givens) | givens == wanted_first)
  )
}

reference_contacts <- function(directory) {
  lapply(seq_len(nrow(directory)), function(i) {
    addresses <- identity_normalize(c(
      directory[["otherMails"]][[i]],
      directory[["officeLocation"]][[i]],
      directory[["userPrincipalName"]][[i]]
    ))
    addresses[nzchar(addresses)]
  })
}

hard_directory <- function() {
  surnames <- c(
    "Rossi", "ROSSI", " rossi ", "O'Brien", "O\u2019Brien", "de   Luca",
    "Nu\u00f1ez", "Nu\u006e\u0303ez", "M\u00fcller", "Mu\u0308ller",
    "\u0160koda", "Bianchi-Verdi", "\u0418\u0432\u0430\u043d\u043e\u0432",
    "", "Rossi", "Garc\u00eda L\u00f3pez"
  )
  givens <- c(
    "Anna Maria", "anna  maria", "Zo\u00eb", "Zoe\u0308", "", "Jean-Luc",
    "Andr\u00e9", "Andre\u0301", "\u00c9lodie", "Li", "", "Paolo",
    "Fran\u00e7ois", "Li", "", "Zo\u00eb"
  )
  # `otherMails` goes in as `I()`, as the rest of this file writes it: a plain
  # list handed to `dir_user()` is emptied by `modifyList()`, and the frame
  # would carry no `otherMails` at all. Rows 7 and 16 carry no address anywhere
  # (the last one is the case a row-index that loses its tail would miss).
  bare <- c(7L, 16L)
  directory_frame(Map(
    function(surname, given, i) {
      dir_user(
        id = sprintf("id-%03d", i),
        userPrincipalName = if (i %in% bare) {
          ""
        } else {
          sprintf("persona.%03d@ubep.unipd.it", i)
        },
        givenName = given,
        surname = surname,
        otherMails = if (i %in% bare) {
          I(character())
        } else if (i %% 3L == 0L) {
          I(c(sprintf("  Altra.%03d@Example.org ", i), ""))
        } else if (i %% 3L == 1L) {
          I(sprintf("altra.%03d@example.org", i))
        } else {
          I(character())
        },
        officeLocation = if (i %% 4L == 0L || i %in% bare) {
          ""
        } else {
          sprintf("Old.%03d@x.org", i)
        }
      )
    },
    surnames, givens, seq_along(surnames)
  ))
}

test_that("directory_named is the element-by-element rule, on hard names", {
  directory <- hard_directory()
  # The frame as the sweep hands it carries `NA` nowhere, but the rule is
  # pinned on it too: it is what the per-element fold did with a hole.
  with_holes <- directory
  with_holes[["surname"]][2L] <- NA_character_
  with_holes[["givenName"]][3L] <- NA_character_

  asked <- list(
    c("Anna Maria", "Rossi"), c("anna maria", "ROSSI"), c("Zo\u00eb", "Rossi"),
    c("Zoe", "Rossi"), c("", "Rossi"), c("", ""), c("Li", "O\u2019Brien"),
    c("Andr\u00e9", "Nu\u00f1ez"), c("Jean-Luc", "Bianchi-Verdi"),
    c("Anna", "de Luca"), c("Zo\u00eb", "Mu\u0308ller")
  )

  for (frame in list(directory, with_holes)) {
    for (who in asked) {
      expect_identical(
        unname(directory_named(frame, who[[1L]], who[[2L]])),
        reference_named(frame, who[[1L]], who[[2L]]),
        info = paste(who, collapse = " / ")
      )
    }
  }
  expect_true(any(directory_named(directory, "Anna Maria", "Rossi")))
  # Among the four accounts of surname Rossi: the one given "Zoë" folds to
  # the same name as "Zoe", the one with no given name stays in play, and the
  # two given another name are out.
  expect_identical(
    which(directory_named(directory, "Zoe", "Rossi")), c(3L, 15L)
  )
})

test_that("directory_named folds the directory whole, not once per row", {
  # Fixed by what is called, not by how long it takes: a count of calls does
  # not flake on a slow runner. Per-element folding made it grow with the
  # directory, and the round pays that for every register row.
  calls <- 0L
  counting <- function(string) {
    calls <<- calls + 1L
    stringr::str_to_lower(string)
  }
  directory <- hard_directory()
  local_mocked_bindings(clean_string = counting)

  directory_named(directory, "Anna Maria", "Rossi")

  expect_lte(calls, 4L)
})

test_that("directory_contacts is the per-row rule, on hard frames", {
  directory <- hard_directory()
  # The fixture has to carry what the test says it tests: `otherMails` on
  # some rows, and rows with no address at all.
  expect_gt(sum(lengths(directory[["otherMails"]])), 0L)
  expect_true(any(lengths(directory_contacts(directory)) == 0L))

  expect_identical(directory_contacts(directory), reference_contacts(directory))
  expect_identical(
    directory_contacts(directory[0L, , drop = FALSE]),
    reference_contacts(directory[0L, , drop = FALSE])
  )

  with_holes <- directory
  with_holes[["officeLocation"]][2L] <- NA_character_
  with_holes[["otherMails"]][5L] <- list(NULL)
  expect_identical(
    directory_contacts(with_holes), reference_contacts(with_holes)
  )
})

test_that("directory_contacts stops on a frame it cannot line up", {
  # Shapes `directory_frame()` does not produce. The row index is built apart
  # from the addresses, and what the per-row rule did here was to leave every
  # address on its own row; the vector form must stop, not hand an address to
  # the next account.
  directory <- hard_directory()

  no_office <- directory
  no_office[["officeLocation"]] <- NULL
  expect_error(directory_contacts(no_office))

  no_other <- directory
  no_other[["otherMails"]] <- NULL
  expect_error(directory_contacts(no_other))

  nested <- directory
  nested[["otherMails"]][[2L]] <- list("a@x.org", NULL)
  expect_error(directory_contacts(nested), "out of step")
})

test_that("directory_folds holds what the directory gives, field by field", {
  directory <- hard_directory()
  folds <- directory_folds(directory)

  expect_identical(folds[["rows"]], nrow(directory))
  expect_identical(folds[["candidate"]], directory_is_candidate(directory))
  expect_identical(folds[["surnames"]], clean_string(directory[["surname"]]))
  expect_identical(folds[["givens"]], clean_string(directory[["givenName"]]))
  expect_identical(folds[["contacts"]], directory_contacts(directory))
  expect_identical(
    folds[["upns"]], identity_normalize(directory[["userPrincipalName"]])
  )
  expect_identical(folds[["ids"]], identity_normalize(directory[["id"]]))
})

test_that("directory_carrying is the per-account rule, on hard frames", {
  directory <- hard_directory()
  with_holes <- directory
  with_holes[["officeLocation"]][2L] <- NA_character_
  with_holes[["otherMails"]][5L] <- list(NULL)

  for (frame in list(directory, with_holes, directory[0L, , drop = FALSE])) {
    contacts <- directory_contacts(frame)
    folds <- directory_folds(frame)
    asked <- c(
      unique(unlist(contacts)), "", NA_character_, "nessuno@example.org",
      "altra.003@example.org", "persona.001@ubep.unipd.it"
    )
    for (contact in asked) {
      expect_identical(
        directory_carrying(folds, contact),
        vapply(contacts, function(a) contact %in% a, logical(1)),
        info = contact
      )
    }
  }
})

test_that("one fold for many rows answers as a fold for each row", {
  directory <- hard_directory()
  shared <- directory_folds(directory)
  names_of <- list(
    c("Anna Maria", "Rossi"), c("Zoe", "Rossi"), c("", "Rossi"),
    c("Li", "O’Brien"), c("André", "Nuñez"),
    c("Paolo", "Bianchi-Verdi"), c("Mario", "Nessuno"), c("Mario", "")
  )
  contacts <- c(
    unique(unlist(directory_contacts(directory))), "nessuno@example.org",
    "", "nuovo.utente@ubep.unipd.it"
  )
  asked <- 0L
  for (who in names_of) {
    for (contact in contacts) {
      for (previous in c("", "existing")) {
        request <- a_request(
          first_name = who[[1L]], last_name = who[[2L]],
          contact_email = contact, identity = previous
        )
        expect_identical(
          resolve_identity(request, directory, folds = shared),
          resolve_identity(request, directory),
          info = paste(c(who, contact, previous), collapse = " / ")
        )
        asked <- asked + 1L
      }
    }
  }
  expect_gt(asked, 100L)
})

test_that("the folds are computed when first read, and once", {
  # A row that stops before the directory is looked at reads none of it, as
  # before the folds; and the rows after the first read what the first did.
  calls <- 0L
  counting <- function(directory) {
    calls <<- calls + 1L
    reference_contacts(directory)
  }
  local_mocked_bindings(directory_contacts = counting)
  directory <- hard_directory()
  folds <- directory_folds(directory)

  resolve_identity(a_request(contact_email = ""), directory, folds = folds)
  expect_identical(calls, 0L)

  for (k in 1:5) {
    resolve_identity(a_request(), directory, folds = folds)
  }
  expect_identical(calls, 1L)
})

test_that("folds made from another directory are refused", {
  directory <- hard_directory()
  other <- directory_folds(directory[1:3, , drop = FALSE])
  expect_error(
    resolve_identity(a_request(), directory, folds = other),
    "another directory"
  )
})

# Two accounts, for the tests of folds and directory coming apart: a
# directory with the same rows in another order is the case a count of rows
# cannot tell from the one the folds were made from.
two_accounts <- function() {
  dir_frame(
    dir_user(),
    dir_user(
      id = "00000000-0000-0000-0000-000000000002",
      userPrincipalName = "anna.verdi@ubep.unipd.it",
      givenName = "Anna", surname = "Verdi",
      officeLocation = "anna.verdi@example.org"
    )
  )
}

test_that("the folds are of the directory they were made from, not of the variable later", { # nolint: line_length_linter.
  # L1 of the review of the 0.28.0: an argument left a promise until the
  # first field is read would fold whatever the caller's variable holds by
  # then.
  directory <- two_accounts()
  folds <- directory_folds(directory)
  directory <- directory[2:1, , drop = FALSE]
  expect_identical(
    folds[["upns"]],
    c("mario.rossi@ubep.unipd.it", "anna.verdi@ubep.unipd.it")
  )
})

test_that("folds of the same accounts in another order are refused by the resolution", { # nolint: line_length_linter.
  # L2 of the review of the 0.28.0: the folds hand out positions, and the
  # positions are read on the directory passed. A count of rows let these
  # through, and the answer named the account the folds believed.
  directory <- two_accounts()
  folds <- directory_folds(directory)
  swapped <- directory[2:1, , drop = FALSE]
  expect_error(
    resolve_identity(a_request(), swapped, folds = folds),
    "another directory"
  )
})

test_that("folds of another directory are refused by the checks of the Entra account", { # nolint: line_length_linter.
  # L3 of the review of the 0.28.0: without a guard `entra_fill()` gave
  # Anna's id for Mario's name, and `entra_account_change()` saw Mario's
  # account renamed to Anna's.
  directory <- two_accounts()
  folds <- directory_folds(directory)
  swapped <- directory[2:1, , drop = FALSE]
  expect_error(
    entra_fill(
      "mario.rossi@ubep.unipd.it", swapped, "2026-06-01 10:00",
      folds = folds
    ),
    "another directory"
  )
  expect_error(
    entra_account_change(
      "nessuno@ubep.unipd.it", "00000000-0000-0000-0000-000000000001",
      swapped, folds = folds
    ),
    "another directory"
  )
})
