# Put a message in Italian and in English between the English markers

The English text goes between `=== ENGLISH START ===` and
`=== ENGLISH END ===`, with two blank lines around each marker, so that
a reader (or a filter) that wants only one language finds the cut at
once. There is no greeting and no sign-off: the monthly report wraps its
own body with this and keeps its own head and tail.

## Usage

``` r
mail_bilingual_body(it, en)
```

## Arguments

- it, en:

  The Italian and the English text, one string each.

## Value

One string.
