# One run of the rule's notices

The notices due
([`rule_notices()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_notices.md)),
sent and recorded as the report's reports are: send first, write after.
The keys of a notice are written only when its mail left, so a mail that
failed is tried again the next day, inside the window; a ledger that
cannot be written after a send stops the sending, and that notice may
leave twice. Each notice goes to its referent alone: IT is not in copy,
and the replies reach IT through the `reply_to` the runner's mailer
sets.

## Usage

``` r
rule_round(
  lines,
  register,
  directory,
  servers,
  ledger_dir,
  now,
  mailer = NULL,
  redirect_to = NULL,
  collaudo = FALSE,
  send = TRUE
)
```

## Arguments

- lines:

  The lines of the rule, as
  [`rule_log_read()`](https://ubesp-dctv.github.io/ubep.azure/reference/rule_log_read.md)
  answers them, or `NULL` when the source is off or did not read: then
  only the warnings before the deadline are due.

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

- ledger_dir:

  The job's state directory.

- now:

  When the run reads.

- mailer:

  `function(to, cc, subject, body)`, or `NULL` for no post.

- redirect_to:

  One address replacing every recipient, or `NULL`.

- collaudo:

  Whether the run is a redirected one, with a ledger of its own.

- send:

  Whether the run may send at all.

  An error the run did not foresee is not allowed to end the report's
  job without its record: it comes back as `REGOLA_AVVISI_IMPREVISTO` in
  `errors`, with no notice listed. What left before it is in the ledger,
  written after each send, so nothing leaves twice the day after.

## Value

A list with `errors` and `avvisi`, a data frame of `tipo`,
`destinatario`, `persone` (how many) and `esito`, `mandato`, `fallito`
or `non_mandato`.

## Details

Nothing leaves, and nothing is written, without a mailer, when `send` is
false (a run with a forced month), or when the ledger does not read.
