# A jti may appear once on a chain. Before, the list form compared only its
# first and last token, and the pair form only the pair, so a repeat between
# a middle link (or an ancestor in prf) and the leaf was accepted.

jti_key <- sodium::sig_keygen()
jti_pub <- sodium::sig_pubkey(jti_key)

jti_token <- function(jti, aud, delegator, prf = list()) {
  enc <- function(r) sub("=+$", "", atx_b64url_encode(r))
  header <- enc(charToRaw('{"alg":"EdDSA","typ":"JWT"}'))
  payload <- enc(charToRaw(as.character(jsonlite::toJSON(list(
    iss = "did:key:zServer", aud = aud, jti = jti, delegator = delegator,
    att = list("read"), prf = prf
  ), auto_unbox = TRUE))))
  input <- paste(header, payload, sep = ".")
  paste(input, enc(sodium::sig_sign(charToRaw(input), jti_key)), sep = ".")
}

jti_chain <- function(root_jti, middle_jti, leaf_jti) {
  root <- jti_token(root_jti, "did:b", "did:a")
  middle <- jti_token(middle_jti, "did:c", "did:b", list(root))
  leaf <- jti_token(leaf_jti, "did:d", "did:c", list(middle))
  list(root, middle, leaf)
}

verdicts <- function(chain) {
  c(
    list = atx_verify_delegation_chain(chain, jti_pub)$verify,
    pair = atx_verify_delegation_chain(
      list(parent_token = chain[[2]], token = chain[[3]]), jti_pub)$verify
  )
}

test_that("distinct jtis verify in both forms", {
  expect_identical(verdicts(jti_chain("r", "m", "l")), c(list = TRUE, pair = TRUE))
})

test_that("a middle token and the leaf sharing a jti are rejected", {
  expect_identical(verdicts(jti_chain("r", "x", "x")), c(list = FALSE, pair = FALSE))
})

test_that("the root and the leaf sharing a jti are rejected", {
  expect_identical(verdicts(jti_chain("x", "m", "x")), c(list = FALSE, pair = FALSE))
})

test_that("the root and a middle token sharing a jti are rejected", {
  expect_identical(verdicts(jti_chain("x", "x", "l")), c(list = FALSE, pair = FALSE))
})
