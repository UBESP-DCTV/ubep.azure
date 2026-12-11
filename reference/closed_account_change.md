# Whether the person written on a closed row resolves to another account

C2 of the review of the 0.30.2, decided on 2026-12-11 for the 0.31.0. A
closed row, revoked when its person was gone from Entra and sealed under
the empty name, left revoked with the person rewritten: the rule of the
pair reads the name the channel granted on it, and a person written that
resolves to another name stops on `DATO_COPPIA_CAMBIATA`. A person
written that resolves to the same name passed, also when the name is
held now by another account: the contact of a namesake who holds the
name, written by the referent or by an import, and the revocation took
that name off the project, also an access the namesake held there by a
request of his own.

## Usage

``` r
closed_account_change(
  resolved_username,
  believed_id,
  directory,
  folds = directory_folds(directory)
)
```

## Arguments

- resolved_username:

  The username the resolution names now.

- believed_id:

  The identifier believed, never empty.

- directory:

  The sweep, as
  [`directory_users()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_users.md)
  returns it.

- folds:

  The sweep folded,
  [`directory_folds()`](https://ubesp-dctv.github.io/ubep.azure/reference/directory_folds.md),
  made from `directory`; by default folded here.

## Value

`TRASPORTO_ACCOUNT_DIVERSO` or `""`.

## Details

The name the round would revoke is compared with the identifier the
channel wrote at the first execution, `applied_entra_id`, against the
sweep: held by one account with another identifier,
`TRASPORTO_ACCOUNT_DIVERSO`, for IT, and the row does not revoke. Held
by the account of the identifier, a correction of the same person,
nothing: the revocation goes on as before. Nobody holding it, two
accounts holding it, an account with no identifier: nothing, as in
[`entra_account_change()`](https://ubesp-dctv.github.io/ubep.azure/reference/entra_account_change.md).

Pure: the caller asks only on a closed row left revoked, with the person
rewritten, a name granted on it, a resolution that names an account and
an identifier believed.
