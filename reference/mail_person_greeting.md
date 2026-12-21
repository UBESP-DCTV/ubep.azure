# The greeting of a mail to a person, for `mail_frame()`

"Ciao Anna" and "Hi Anna", the form of the approved drafts: no comma,
since
[`mail_frame()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_frame.md)
joins the two with " // " and writes "(English below)". A missing name
leaves the bare "Ciao" and "Hi".

## Usage

``` r
mail_person_greeting(first_name)
```

## Arguments

- first_name:

  The person's first name, from the row.

## Value

A character vector named `it` and `en`.
