# Changelog

## [0.4.5] - RELEASE_DATE

### Security

- `atx_decode_did_key` refuses small-order and non-canonical Ed25519 keys, as
  the strict policy shared by all Attestix SDKs requires.

## [0.4.4] - 2026-12-28

- Delegation chains: check every token for signature, expiry, `nbf` and
  `revoked_jti`, including the middle links of a token list and, in both the
  pair and the list form, every ancestor embedded in the child's `prf`, as the
  help page states. Capabilities must narrow at every link. Before, only the
  first and last token were checked.
- Delegation chains: reject a `jti` that repeats anywhere between the leaf and
  the root, in both the pair and the list form. Before, the list form compared
  only its first and last token and the pair form only the pair, so a repeat
  by a middle link or an ancestor in `prf` was accepted.
- `atx_verify_ucan_token` rejects a token whose `nbf` is more than 60 seconds
  later than `now` and reports `not_before_ok`. The 60 s tolerance covers
  verifier clock drift and is the same in every Attestix SDK; `exp` has none.
- `atx_verify_credential` rejects a credential whose `issuanceDate` or
  `validFrom` is more than 60 seconds later than `now`, and reports
  `not_before`. A missing date passes; a malformed one fails. Before, a
  credential was accepted before its issuance date.

## [0.4.3] - 2026-12-27

- Delegation chains: reject a child whose `delegator` is not the audience of its
  parent, at every link of the proof chain.
- Delegation chains: reject a parent token that is not in its child's `prf`, for
  every adjacent pair of a token list. The result gains `broken_link`.
- JSON that repeats an object key or nests more than 127 levels deep is an error, in credentials and tokens.
- Delegation tokens: a claim of the wrong type is an error.
- Read long JSON text in linear time. The time grew with the square of the length.
- Correct the source-install revision to the reviewed 0.4.2 release.
- Distinguish GitHub 0.4.2 availability from CRAN 0.4.1 as checked on 2026-10-30,
  and update the maintainer submission instructions to use the 0.4.2 tarball.
- Update the TeX package manager before installing manual fonts in CI.

## [0.4.2] - 2026-10-12

- Reject ambiguous normalized keys, malformed present expiry, and unsafe numeric coercion.

- Clarify the R verifier capabilities currently present on main and source-install requirements.
- Document caller trust, expiry/revocation, canonicalization or capture boundaries without legal-assurance claims.
- Refresh development examples and remove unverified publication/readiness statements.

- Include the verifier hardening merged after 0.4.1; previous artifacts remain unchanged.
