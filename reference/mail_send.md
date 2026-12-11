# Hand one message to the mail service

REDCap on the register's instance does not send over SMTP: it sends
through its mail provider's HTTP API. So does this, which is why no new
dependency appears – the call is a JSON POST, the same shape
[`module_call()`](https://ubesp-dctv.github.io/ubep.azure/reference/module_call.md)
already uses.

## Usage

``` r
mail_send(
  api_key,
  from,
  to,
  subject,
  body,
  cc = NULL,
  reply_to = NULL,
  attachments = NULL
)
```

## Arguments

- api_key:

  The service key, which the runner reads from Key Vault.

- from:

  The verified sender identity.

- to:

  Recipient addresses: one, or more for the access message of a row
  whose contact is internal
  ([`mail_access_recipients()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_access_recipients.md)).
  All go in one personalization, so the service sends one message that
  names them all; an address repeated in it is refused, which is why the
  caller drops duplicates first.

- subject, body:

  The composed message.

- cc:

  Optional address in copy.

- reply_to:

  Optional address replies should reach.

- attachments:

  `NULL` for none, or a list of attachments, each a list with `path`
  (the file, read as bytes), `name` (the file name the recipient sees)
  and `type` (its media type). They go in the JSON as base64 with
  `disposition = "attachment"`. Without any, the body is the one this
  function sent before attachments existed: no key `attachments`.

## Value

A list with `ok` and `errors`.

## Details

`202` is what success looks like, and it means "accepted", not
"delivered". A bounce happens afterwards and asynchronously, and never
comes back into the round. What the round can promise is that it did not
lose the message through a fault of its own; it cannot promise the
referent read it.

`from` is not a choice: the account has one verified sender identity and
any other address is refused. It arrives as an argument all the same,
because a resource name written into a public repository is a resource
name published.
