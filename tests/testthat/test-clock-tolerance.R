# One clock tolerance (60 s) for every not-before check: delegation `nbf` and
# credential `issuanceDate` / `validFrom`. Expiry has no tolerance.

tol_path <- system.file("testdata", "vectors.json", package = "attestix")
if (!nzchar(tol_path)) {
  tol_path <- testthat::test_path("..", "..", "inst", "testdata", "vectors.json")
}
tol_doc <- atx_json_parse(paste(readLines(tol_path, warn = FALSE, encoding = "UTF-8"),
                                collapse = "\n"))
tol_key <- atx_hex_to_raw(tol_doc$issuer_pubkey_raw_hex)
tol_vector <- function(id) {
  for (v in tol_doc$vectors) if (identical(v$id, id)) return(v)
  NULL
}
at <- function(epoch) as.POSIXct(epoch, origin = "1970-01-01", tz = "UTC")

test_that("nbf up to 60 s ahead is accepted, more is rejected", {
  chain <- tol_vector("ucan-chain-valid-001")$input
  nbf <- 1767225600
  ok <- function(now) atx_verify_delegation_chain(chain, tol_key, now = at(now))$verify
  expect_true(ok(nbf - 30))
  expect_false(ok(nbf - 120))
})

test_that("issuanceDate up to 60 s ahead is accepted, more is rejected", {
  vc <- tol_vector("vc-valid-001")$input
  issued <- 1767225600 # 2026-01-01T00:00:00+00:00
  early <- atx_verify_credential(vc, public_key = tol_key, now = at(issued - 30))
  expect_true(early$not_before)
  expect_true(early$verify)
  late <- atx_verify_credential(vc, public_key = tol_key, now = at(issued - 120))
  expect_false(late$not_before)
  expect_false(late$verify)
})

test_that("validFrom up to 60 s ahead is accepted, more is rejected", {
  vc <- tol_vector("vc-valid-001")$input
  now <- at(1767225600)
  vc$validFrom <- "2026-01-01T00:00:30+00:00"
  expect_true(atx_verify_credential(vc, public_key = tol_key, now = now)$not_before)
  vc$validFrom <- "2026-01-01T00:02:00+00:00"
  expect_false(atx_verify_credential(vc, public_key = tol_key, now = now)$not_before)
})

test_that("a malformed validFrom fails closed and a missing one passes", {
  vc <- tol_vector("vc-valid-001")$input
  now <- at(1767225600 + 3600)
  expect_true(atx_verify_credential(vc, public_key = tol_key, now = now)$not_before)
  vc$validFrom <- "not a date"
  expect_false(atx_verify_credential(vc, public_key = tol_key, now = now)$not_before)
})
