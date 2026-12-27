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
    verdict <- function(chain) tryCatch(
      atx_verify_delegation_chain(chain, doc$pubkey_raw_hex, now = doc$now)$verify,
      error = function(e) FALSE
    )
    pair <- list(parent_token = case$chain[[n - 1L]], token = case$chain[[n]])
    expect_identical(verdict(pair), case$valid, info = "pair")
    expect_identical(verdict(case$chain), case$valid, info = "list")
  })
}

test_that("a revoked middle or root token rejects the chain in both forms", {
  chain <- doc$cases[[2L]]$chain
  jtis <- vapply(chain, function(t) atx_jwt_decode(t)$payload$jti, character(1))
  pair <- list(parent_token = chain[[2L]], token = chain[[3L]])
  ok <- function(x, revoked) {
    atx_verify_delegation_chain(x, doc$pubkey_raw_hex, now = doc$now,
                                revoked_jti = revoked)$verify
  }
  expect_true(ok(chain, character(0)))
  expect_true(ok(pair, character(0)))
  for (revoked in jtis[1:2]) {
    expect_false(ok(chain, revoked))
    expect_false(ok(pair, revoked))
  }
})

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
