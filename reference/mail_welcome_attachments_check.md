# Check that the welcome's attachments are there and are the approved ones

Every approved file has to exist and to have the approved SHA-256. It
stops at the first that does not, naming the file, so that the runner
can refuse to start a round: an account born without its instructions
costs more than a round that did not run.

## Usage

``` r
mail_welcome_attachments_check(
  dir = system.file("extdata", "benvenuto", package = "ubep.azure")
)
```

## Arguments

- dir:

  The folder the files are looked for in; the installed package's
  `extdata/benvenuto` by default.

## Value

`TRUE`, invisibly, or an error.
