# One attachment, as the mail service takes it

The file is read here, as bytes, and sent as base64 without line breaks.
A file that is not there, or is there and cannot be read, is a
programming or installation fault, not an outcome of the post: the call
stops with an error that names the attachment the recipient would have
seen, and nothing is sent for that message.
[`mail_send()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_send.md)
lets the error through. In a round that creates accounts the files are
checked right before the first creation
([`mail_welcome_attachments_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments_check.md)),
so this stop needs a file that disappears or becomes unreadable in
between; when it happens
[`mail_round()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_round.md)
catches it: that welcome is counted lost (`POSTA_BENVENUTO_PERSO`), the
error goes to the journal, and the keys and the messages after it leave.

## Usage

``` r
mail_attachment_json(attachment)
```

## Arguments

- attachment:

  A list with `path`, `name` and `type`.

## Value

A list for the `attachments` array of the JSON.
