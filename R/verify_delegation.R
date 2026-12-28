# Seconds a not-before time (delegation nbf, credential issuanceDate and
# validFrom) may lie ahead of the verifier clock. Expiry has no tolerance.
.ATX_CLOCK_TOLERANCE_SECONDS <- 60

#' Decode a JWT compact token without verifying.
#'
#' @param token A compact JWT (\code{header.payload.signature}).
#' @return A list with \code{header}, \code{payload} (parsed value trees),
#'   \code{signing_input} (raw bytes of \code{header.payload}), and
#'   \code{signature} (raw bytes).
#' @keywords internal
#' @export
atx_jwt_decode <- function(token) {
  if (!is.character(token) || length(token) != 1L) {
    stop("atx_jwt_decode: expected length-1 character")
  }
  parts <- strsplit(token, ".", fixed = TRUE)[[1]]
  if (length(parts) != 3L) stop("atx_jwt_decode: not a compact JWT")
  header <- atx_json_parse(atx_b64url_decode(parts[1]))
  payload <- atx_json_parse(atx_b64url_decode(parts[2]))
  signing_input <- charToRaw(paste0(parts[1], ".", parts[2]))
  signature <- atx_b64url_decode(parts[3])
  list(
    header = header,
    payload = payload,
    signing_input = signing_input,
    signature = signature
  )
}

#' Verify a single UCAN JWT (signature + alg + expiry + revocation).
#'
#' Mirrors the per-token checks in
#' \code{attestix/services/delegation_service.py::verify_delegation}. Only
#' \code{alg=EdDSA} is accepted; \code{alg:none} (and any other alg) is rejected.
#'
#' A token whose \code{nbf} is more than 60 seconds later than \code{now} is
#' not yet valid (clock tolerance for verifier clock drift). \code{exp} has no
#' tolerance.
#'
#' @param token A compact JWT string.
#' @param public_key The Ed25519 server public key (raw 32 bytes or hex).
#' @param now Reference time (POSIXct or ISO/epoch). Defaults to
#'   \code{Sys.time()}.
#' @param revoked_jti Optional character vector of revoked \code{jti} values.
#' @return A list with \code{signature_valid}, \code{not_expired},
#'   \code{not_before_ok}, \code{not_revoked}, \code{alg_ok}, \code{jti},
#'   \code{att}, and \code{valid}.
#' @keywords internal
#' @export
atx_verify_ucan_token <- function(token, public_key, now = Sys.time(),
                                  revoked_jti = character(0)) {
  pk <- if (is.character(public_key)) atx_hex_to_raw(public_key) else public_key
  dec <- .atx_decode_checked(token)

  alg <- dec$header[["alg"]]
  alg_ok <- is.character(alg) && identical(alg, "EdDSA")

  signature_valid <- alg_ok &&
    atx_ed25519_verify(dec$signing_input, dec$signature, pk)

  num <- function(x) as.numeric(if (inherits(x, "atx_number")) unclass(x) else x)
  now_epoch <- as.numeric(now)
  exp <- dec$payload[["exp"]]
  not_expired <- is.null(exp) || now_epoch < floor(num(exp))
  nbf <- dec$payload[["nbf"]]
  not_before_ok <- is.null(nbf) || num(nbf) <= now_epoch + .ATX_CLOCK_TOLERANCE_SECONDS

  jti <- dec$payload[["jti"]]
  not_revoked <- !(is.character(jti) && jti %in% revoked_jti)

  att <- dec$payload[["att"]]
  att_chr <- if (is.list(att)) vapply(att, as.character, character(1)) else as.character(att)

  list(
    signature_valid = isTRUE(signature_valid),
    not_expired = isTRUE(not_expired),
    not_before_ok = isTRUE(not_before_ok),
    not_revoked = isTRUE(not_revoked),
    alg_ok = isTRUE(alg_ok),
    jti = if (is.character(jti)) jti else NA_character_,
    att = att_chr,
    valid = isTRUE(signature_valid) && isTRUE(not_expired) &&
      isTRUE(not_before_ok) && isTRUE(not_revoked)
  )
}

#' Verify a UCAN delegation chain (Ed25519 per link + attenuation)
#'
#' Mirrors the recursive \code{prf}-chain verification in
#' \code{attestix/services/delegation_service.py}. Each token in the chain is a
#' PyJWT EdDSA JWT; the signed message is the compact \code{header.payload}
#' form (base64url \strong{unpadded}), NOT the JCS canonical form.
#'
#' The chain verifies iff every token's signature is valid AND every token is
#' unexpired, past its \code{nbf}, and unrevoked AND each child's \code{att} is
#' a \strong{subset} of its parent's \code{att} (capability attenuation;
#' escalation is rejected). "Every token" includes the middle links of a token
#' list and, in both forms, every ancestor embedded in the child's \code{prf}
#' up to the root.
#' A \code{jti} repeated anywhere from the leaf to the root is rejected, in
#' both forms. Each parent must be in its
#' child's \code{prf}, and at every link the child's \code{delegator} must be
#' the parent's \code{aud}.
#'
#' @param chain A list describing the chain. Accepts the conformance-vector
#'   shape: \code{parent_token}, \code{token} (child), and optionally
#'   \code{parent_att} / \code{child_att}. Alternatively a list of compact JWT
#'   strings ordered root-first.
#' @param public_key The Ed25519 server public key (raw 32 bytes or hex).
#' @param now Reference time. Defaults to \code{Sys.time()}.
#' @param revoked_jti Optional revoked \code{jti} character vector.
#' @return A list with \code{parent_signature_valid},
#'   \code{child_signature_valid}, \code{attenuation_is_subset}, the overall
#'   \code{verify}, and \code{broken_link} (\code{NULL}, or why a child is not
#'   linked to its parent).
#' @examples
#' \dontrun{
#' atx_verify_delegation_chain(list(parent_token = pt, token = ct), pk)
#' }
#' @export
atx_verify_delegation_chain <- function(chain, public_key, now = Sys.time(),
                                        revoked_jti = character(0)) {
  pk <- if (is.character(public_key)) atx_hex_to_raw(public_key) else public_key

  # Normalize input into an ordered list of token strings (root first).
  parent_token <- chain[["parent_token"]]
  child_token <- chain[["token"]]
  tokens <- NULL
  if (is.null(child_token)) child_token <- chain[["child_token"]]

  if (is.null(parent_token) && is.null(child_token)) {
    # Maybe chain is itself a list of token strings.
    if (is.list(chain) && all(vapply(chain, is.character, logical(1)))) {
      tokens <- unlist(chain, use.names = FALSE)
      parent_token <- tokens[1]
      child_token <- if (length(tokens) >= 2L) tokens[length(tokens)] else NULL
    }
  }

  if (is.null(tokens)) tokens <- c(parent_token, child_token)

  parent_res <- atx_verify_ucan_token(parent_token, pk, now, revoked_jti)
  child_res <- atx_verify_ucan_token(child_token, pk, now, revoked_jti)

  # Attenuation: child att subset of parent att. Prefer the token claims;
  # fall back to declared *_att fields if provided.
  parent_att <- parent_res$att
  child_att <- child_res$att
  if (!is.null(chain[["parent_att"]])) {
    parent_att <- .atx_as_chr_vec(chain[["parent_att"]])
  }
  if (!is.null(chain[["child_att"]])) {
    child_att <- .atx_as_chr_vec(chain[["child_att"]])
  }
  attenuation_is_subset <- all(child_att %in% parent_att)

  # Cycle detection on jti.
  jtis <- c(parent_res$jti, child_res$jti)
  jtis <- jtis[!is.na(jtis)]
  no_cycle <- length(jtis) == length(unique(jtis))

  broken_link <- NULL
  if (isTRUE(parent_res$signature_valid) && isTRUE(child_res$signature_valid)) {
    broken_link <- .atx_broken_link(tokens, pk)
  }

  # Every ancestor of the child up to the root, which includes every listed
  # token once broken_link is NULL.
  ancestry_ok <- is.null(broken_link) &&
    .atx_ancestry_ok(child_token, pk, now, revoked_jti)

  verify <- isTRUE(parent_res$valid) && isTRUE(child_res$valid) &&
    isTRUE(attenuation_is_subset) && isTRUE(no_cycle) && is.null(broken_link) &&
    isTRUE(ancestry_ok)

  list(
    parent_signature_valid = isTRUE(parent_res$signature_valid),
    child_signature_valid = isTRUE(child_res$signature_valid),
    attenuation_is_subset = isTRUE(attenuation_is_subset),
    verify = verify,
    broken_link = broken_link
  )
}

# Why the root-first `tokens` are not one proof chain, or NULL when they are.
.atx_broken_link <- function(tokens, pk) {
  for (i in seq_along(tokens)[-1L]) {
    if (!(tokens[i - 1L] %in% .atx_proofs(.atx_decode_checked(tokens[i])$payload))) {
      return("Broken chain: a listed parent is not in the child proof chain")
    }
  }
  .atx_broken_above(.atx_decode_checked(tokens[length(tokens)])$payload, pk)
}

# Whether every token above `token` is valid (signature, exp, nbf, revocation)
# and grants a superset of its child's capabilities, and no jti repeats on the
# way to the root. `seen` holds the jtis below `token`.
.atx_ancestry_ok <- function(token, pk, now, revoked_jti, seen = character(0)) {
  child <- atx_verify_ucan_token(token, pk, now, revoked_jti)
  if (!is.na(child$jti)) {
    if (child$jti %in% seen) return(FALSE)
    seen <- c(seen, child$jti)
  }
  for (parent in .atx_proofs(.atx_decode_checked(token)$payload)) {
    res <- atx_verify_ucan_token(parent, pk, now, revoked_jti)
    if (!isTRUE(res$valid) || !all(child$att %in% res$att) ||
          !.atx_ancestry_ok(parent, pk, now, revoked_jti, seen)) {
      return(FALSE)
    }
  }
  TRUE
}

# First break in delegator/audience continuity above `child`, or NULL.
.atx_broken_above <- function(child, pk) {
  delegator <- child[["delegator"]]
  for (token in .atx_proofs(child)) {
    parent <- .atx_decode_checked(token)
    if (!identical(parent$header[["alg"]], "EdDSA") ||
          !isTRUE(atx_ed25519_verify(parent$signing_input, parent$signature, pk))) {
      return("Broken chain: invalid parent signature")
    }
    if (!is.character(delegator) || !nzchar(delegator) ||
          !identical(delegator, parent$payload[["aud"]])) {
      return("Broken chain: delegator is not the parent's audience")
    }
    above <- .atx_broken_above(parent$payload, pk)
    if (!is.null(above)) return(above)
  }
  NULL
}

# Decode a token and refuse claims of the wrong type, which would otherwise
# read as absent.
.atx_decode_checked <- function(token) {
  dec <- atx_jwt_decode(token)
  claims <- dec$payload
  if (!is.list(claims) || is.null(names(claims)) ||
        !is.list(dec$header) || is.null(names(dec$header))) {
    stop("malformed token: not a JSON object")
  }
  is_number <- function(x) inherits(x, "atx_number")
  is_text <- function(x) is.character(x) && !is_number(x)
  check <- function(fields, ok, what) {
    for (f in intersect(fields, names(claims))) {
      if (!ok(claims[[f]])) stop("malformed token: ", f, " is not ", what)
    }
  }
  check(c("iss", "aud", "sub", "delegator", "jti"), is_text, "a string")
  check(c("exp", "nbf", "iat"), function(x) {
    is_number(x) && is.finite(suppressWarnings(as.numeric(unclass(x))))
  }, "a number")
  check(c("att", "prf"), function(x) {
    is.list(x) && is.null(names(x)) && all(vapply(x, is_text, logical(1)))
  }, "a list of strings")
  dec
}

.atx_proofs <- function(payload) .atx_as_chr_vec(as.list(payload[["prf"]]))

.atx_as_chr_vec <- function(x) {
  if (is.list(x)) return(vapply(x, as.character, character(1)))
  as.character(x)
}
