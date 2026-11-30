# The notices of the rule due to the referents today

Two kinds, one mail per referent and per kind, with the list of the
people:

## Usage

``` r
rule_notices(
  resets,
  register,
  directory,
  servers = list(),
  sent = character(),
  now = Sys.time()
)
```

## Arguments

- resets:

  What
  [`rule_resets()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_resets.md)
  answered.

- register:

  The register, with `owner`, the owner the log names today, `""` where
  none is established.

- directory:

  A directory frame, as
  [`directory_users()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_users.md)
  returns it; it also says which referents are active.

- servers:

  What
  [`report_server_reads()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_server_reads.md)
  answered.

- sent:

  The keys of the ledger, `reset/<id>/<JobId>/<referent>` and
  `preavviso/<id>/<createdDateTime>/<referent>`, the referent in lower
  case.

- now:

  When the run reads.

## Value

A list of notices, each a list of `tipo`, `referente`, `persone` (a data
frame of `username`, `data_limite` and `disattivato`) and `chiavi`;
resets first, then by referent.

## Details

- `reset`, the key the rule replaced, from `resets`: to the owner of
  every row tied to the account
  ([`rule_rows_of()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_rows_of.md)).
  An account with no row has no referent to tell, and nobody is told; a
  key reset by IT leaves no line, and no notice;

- `preavviso`, the first sign-in due soon, for every account tied to a
  row with an owner that is enabled, between
  [`rule_warning_days()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_warning_days.md)
  days old on the calendar of Rome, with its key still the one of the
  creation (the two dates within
  [`report_tolerance()`](https://ubesp-dctv.github.io/ubep.azure/reference/report_tolerance.md):
  a key reset by IT has its own date, which IT writes to the referent)
  and no first visit on any server that was read. The date said is
  [`mail_first_signin_deadline()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_first_signin_deadline.md),
  the one of the mail with the key. An account the rule has just reset
  is not warned.

A notice goes only to a referent the directory says is active (enabled),
as the monthly report does: a referent disabled, or not in the
directory, is not written to, and an account with no other referent is
told to nobody. The mail to IT still counts it among the channel's
accounts: its line tells the accounts tied to a row from the others, and
not who their referent is.

The ledger keeps a key for each referent: a notice is not due to a
referent whose key for that person is in the ledger, and is still due to
another whose mail did not leave. Rows of different owners give one
notice each; rows of the same owner, compared without regard to case,
one.
