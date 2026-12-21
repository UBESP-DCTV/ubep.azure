# The text a referent copies into a new e-mail to the person, with the key

Proposed by the coordinator of the referents on 2026-11-19 and decided
the same day: with written steps for the first sign-in many people get
in who would not with the welcome alone, so the mail of the keys brings
them ready, one text per language, for the referent to copy. It carries
the person's first name, the key, the date of the first sign-in and the
steps, and nothing of the context: no instance address, no project, no
username. Those reach the person in the welcome and, for the project, in
My Projects when the access e-mail arrives; the text says where to find
them. Key and context do not travel together.

## Usage

``` r
mail_credential_ready_text(first_name, credential, deadline)
```

## Arguments

- first_name:

  The person's first name, from the row; missing or empty leaves the
  greeting without it. The referent fills the field, so white space
  inside it, a line break included, becomes one space: the greeting
  stays one line.

- credential:

  What the account was born with.

- deadline:

  The date of the first sign-in, from
  [`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md);
  `NULL`, `NA` or empty leaves the sentence on the date out.

## Value

A list with `it` and `en`, each a character vector of lines, the
delimiters included.

## Details

The mails the text names are cited with their subject,
`[REDCap] Il tuo account UBEP` and `[REDCap] Hai accesso al progetto`,
and the date of the first sign-in comes first in the sentence that says
where the welcome is, so that without a date the sentence simply starts
later.

The steps are those of the work instruction on the first sign-in, cut to
what a person needs on the day, with three choices made there: a private
window always, the second factor with `Microsoft Authenticator`, through
`Verified IDs` and `Scan QR code`, and `Yes` to `Stay signed in?`. The
self-service reset asks for two methods, Authenticator and an e-mail
address confirmed with a code, and no longer accepts a phone, so after
Authenticator the person gives an address of their own (decided on
2026-11-24, seen on a test account). The Italian text gives the Italian
label with the English one in brackets where that test or the work
instruction 00.06 shows it (`Avanti`, `Fine`, `Metodo 2 di 2`), and the
English label alone elsewhere.

Step 5 closes with what to do when the code for the recovery address
does not arrive, not even in the junk folder (decided on 2026-12-02,
after a hospital mailbox held back the mail of Microsoft): close the
private window, open a new one with the REDCap address, sign in again
with the password just chosen and give another address of one's own, a
personal one too. A new private window, as in step 1, because the normal
browser may already be signed in to another Microsoft account, the
hospital's. Signing in again brings the registration back: with "Require
users to register when signing in", a user who cancels it or closes the
window is asked to register at each sign-in until the registration is
complete (Microsoft Learn, "How it works: Microsoft Entra self-service
password reset", section "Require users to register when they sign in").

The sentence that says where the welcome is also says what to do if it
is not there, whether it was lost, went to the junk folder or never
arrived: write to the referent (decided on 2026-11-25). The ban on
`Skip for now` opens step 4, before the instructions of the step: the
first page of the step is the one that offers it.

Each text sits between two delimiter lines, because the line with the
username stands above it in the same message, and a referent copying by
hand should know where to stop: they are the only marks of where the
text starts and ends, whatever stands around it in the message.

With `first_name = "<<NOME>>"` and `credential = "<<CHIAVE>>"` the text
is the one with the placeholders, the form the mail of the keys uses
from four people on
([`mail_keys_message()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_keys_message.md));
for the English one, a second call with `<<NAME>>` and `<<KEY>>`.
