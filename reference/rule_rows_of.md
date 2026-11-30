# The rows of the register tied to an account of the directory

A row is tied to an account when its `applied_entra_id` is the account's
`id`. A row without `applied_entra_id`, executed before the field
existed, is tied by its `username`, compared without regard to case with
the UPN the directory gives for that `id`; a row whose
`applied_entra_id` names another account is not tied, whatever its name
says.

## Usage

``` r
rule_rows_of(register, directory, id)
```

## Arguments

- register:

  The register, with `username` and, when there is one,
  `applied_entra_id`.

- directory:

  A directory frame, as
  [`directory_users()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_users.md)
  returns it, or `NULL`.

- id:

  The account's `id`.

## Value

The indexes of the rows.
