doc <- jsonlite::fromJSON(test_path("chain-links.json"), simplifyVector = FALSE)

expect_links <- function(chain, case, shape) {
  res <- atx_verify_delegation_chain(chain, doc$pubkey_raw_hex, now = doc$now)
  expect_identical(res$verify, is.null(case$reason), info = paste(shape, case$name))
  expect_identical(res$broken_link, case$reason, info = paste(shape, case$name))
}

for (case in doc$cases) {
  n <- length(case$chain)
  test_that(paste("delegation chain links:", case$name), {
    expect_links(list(parent_token = case$chain[[n - 1L]], token = case$chain[[n]]),
                 case, "pair")
    expect_links(case$chain, case, "list")
  })
}

test_that("a token list with an unlinked middle token is rejected", {
  chain <- doc$cases[[2L]]$chain
  chain[[2L]] <- doc$cases[[3L]]$chain[[2L]]
  res <- atx_verify_delegation_chain(chain, doc$pubkey_raw_hex, now = doc$now)
  expect_false(res$verify)
})

for (case in doc$malformed) {
  n <- length(case$chain)
  test_that(paste("malformed token:", case$name), {
    chain <- list(parent_token = case$chain[[n - 1L]], token = case$chain[[n]])
    verified <- tryCatch(
      atx_verify_delegation_chain(chain, doc$pubkey_raw_hex, now = doc$now)$verify,
      error = function(e) FALSE
    )
    expect_identical(verified, case$valid)
  })
}

test_that("repeated JSON keys are refused", {
  expect_error(atx_json_parse('{"a":1,"\\u0061":2}'), "repeated object key")
  expect_error(atx_canonicalize('{"a":[{"b":1,"b":1}]}'), "repeated object key")
})

test_that("long JSON is read in linear time", {
  skip_on_cran()
  text <- strrep("a", 200000L)
  keys <- paste0('"k', seq_len(20000L), '":1', collapse = ",")
  took <- system.time({
    expect_identical(atx_json_parse(paste0('"', text, '"')), text)
    expect_length(atx_json_parse(paste0("{", keys, "}")), 20000L)
  })[["elapsed"]]
  expect_lt(took, 10)
})
