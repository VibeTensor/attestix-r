# Shared Ed25519 key and signature policy vectors, copied verbatim from the
# foundation repo at VibeTensor/attestix:spec/verify/ed25519-policy/ (see
# inst/testdata/ed25519-policy/README.md for format, sources and licences).

policy_path <- function() {
  path <- system.file("testdata", "ed25519-policy", "vectors.json",
                      package = "attestix")
  if (!nzchar(path)) {
    path <- testthat::test_path("..", "..", "inst", "testdata",
                                "ed25519-policy", "vectors.json")
  }
  path
}

policy_text <- paste(readLines(policy_path(), warn = FALSE, encoding = "UTF-8"),
                     collapse = "\n")
policy_doc <- jsonlite::fromJSON(policy_text, simplifyVector = FALSE,
                                 simplifyDataFrame = FALSE)
# Credentials are canonicalised from the package's own exact parse.
policy_exact <- atx_json_parse(policy_text)
policy_now <- as.POSIXct(policy_doc$now_reference, format = "%Y-%m-%dT%H:%M:%SZ",
                         tz = "UTC")

test_that("ed25519-policy vectors.json loaded and well-formed", {
  expect_equal(policy_doc$spec, "attestix-ed25519-policy")
  expect_equal(length(policy_doc$vectors), policy_doc$vector_count)
  expect_false(is.na(policy_now))
})

for (i in seq_along(policy_doc$vectors)) {
  v <- policy_doc$vectors[[i]]
  exact <- policy_exact$vectors[[i]]
  test_that(paste0(v$id, " (", v$kind, ")"), {
    expect_identical(exact$id, v$id)
    exp <- v$expected
    if (v$kind == "verify_credential") {
      # A refused issuer did:key is an error: the signature is not valid.
      res <- tryCatch(atx_verify_credential(exact$input, now = policy_now),
                      error = function(e) list(signature_valid = FALSE,
                                               verify = FALSE))
      expect_identical(res$signature_valid, exp$signature_valid)
      expect_identical(res$verify, exp$verify)
    } else if (v$kind == "did_key_refused") {
      expect_error(atx_decode_did_key(v$input$did), exp$reason, fixed = TRUE)
    } else if (v$kind == "did_key_decode") {
      expect_identical(atx_raw_to_hex(atx_decode_did_key(v$input$did)),
                       exp$pubkey_raw_hex)
    } else if (v$kind == "ed25519_verify") {
      got <- atx_ed25519_verify(atx_hex_to_raw(v$input$msg_hex),
                                atx_hex_to_raw(v$input$sig_hex),
                                atx_hex_to_raw(v$input$pubkey_hex))
      expect_identical(got, exp$valid)
    } else {
      fail(paste("unknown vector kind", v$kind))
    }
  })
}
