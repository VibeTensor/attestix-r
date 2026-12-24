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
