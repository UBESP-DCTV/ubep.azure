# The attachments the welcome carries, as approved

The work instruction on the first sign-in (UBEP-WI_004b, version 01.00),
in Italian and in English, as PDF. They sit in
`inst/extdata/benvenuto/`, and this is where the approved version is
fixed: the file in the package, the name the recipient sees, the media
type and the SHA-256 of the bytes. Another version of the document is
another file, another name here and another hash, in the same commit as
the change to the test that repeats them.

## Usage

``` r
mail_welcome_attachments(
  dir = system.file("extdata", "benvenuto", package = "ubep.azure")
)
```

## Arguments

- dir:

  The folder the files are looked for in; the installed package's
  `extdata/benvenuto` by default.

## Value

A list of attachments, each a list with `file`, `path`, `name`, `type`
and `sha256`; `path` is where the file is expected, whether or not it is
there
([`mail_welcome_attachments_check()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_welcome_attachments_check.md)
says that).
