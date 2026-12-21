# The entry of a row waiting for its account's access

A row whose account was born in the round gets the access in the next
one. A row that shares another row's creation (the same person on more
requests in the same round) names that request, whose owner receives the
key. Any other waiting row, a namesake of somebody created in the round
among them, is taken up again by the next round; the text of today, and
the work instruction, ask the referent to write to IT only if it lasts a
day.

## Usage

``` r
mail_round_pending(id, born_with)
```

## Arguments

- id:

  The row's `record_id`, as the entry writes it.

- born_with:

  Empty when no account was born for the row in the round; the row's own
  `record_id` when its creation made the account; another row's
  `record_id` when it shares that row's creation.

## Value

A list with `group`, `it` and `en`.
