# The whole body of a channel mail

Greeting, an optional TL;DR, the bilingual body
([`mail_bilingual_body()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_bilingual_body.md)),
an optional line for questions and the closing (`MAIL_CLOSING`), in this
order. The greeting reads `<it> // <en> (English below)`, the Italian
and the English greeting. The TL;DR is a block of one line per entry,
each "it // en", closed by a rule line; without entries there is no
block and no rule, since a rule that closes nothing is noise.

## Usage

``` r
mail_frame(
  it,
  en,
  greeting = c(it = "Ciao", en = "Hi"),
  tldr = NULL,
  reply = NULL
)
```

## Arguments

- it, en:

  The Italian and the English text of the body.

- greeting:

  A named character vector with `it` and `en`: the greeting in each
  language, comma included when the caller wants one.

- tldr:

  `NULL`, or a list of named character vectors with `it` and `en`, one
  per TL;DR line.

- reply:

  `NULL`, or a named character vector with `it` and `en`: the line
  placed before the closing.

## Value

One string: the whole body.
