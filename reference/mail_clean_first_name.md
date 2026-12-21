# The first name of a person as a greeting can print it

The cleaning
[`mail_greeting()`](https://ubesp-dctv.github.io/ubep.azure/reference/mail_greeting.md)
does, on its own: white space inside the name, a line break included,
becomes one space, and a name that is missing or only white space is
empty.

## Usage

``` r
mail_clean_first_name(first_name)
```

## Arguments

- first_name:

  The person's first name, from the row.

## Value

One string, possibly empty.
