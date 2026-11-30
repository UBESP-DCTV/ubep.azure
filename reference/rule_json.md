# Read the JSON that follows a prefix of the rule's lines

Read the JSON that follows a prefix of the rule's lines

## Usage

``` r
rule_json(text, prefix)
```

## Arguments

- text:

  The lines.

- prefix:

  The prefix, with the space that follows it.

## Value

A list as long as `text`: the object read, or `NULL` where the line does
not start with the prefix or what follows is not an object.
