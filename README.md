# Attestix verifier for R

Offline verification of signed credentials and parent/child delegation pairs
issued by the [Attestix Python core](https://github.com/VibeTensor/attestix).
No Python runtime is required. This package checks technical evidence;
a valid signature does not establish the truth or legal conformity of its claims.

## Install from source

Requires R >= 4.0.0 and the `sodium`, `openssl` and `stringi` dependencies.
The `sodium` package may require system libsodium development headers.

```r
# install.packages("remotes")
remotes::install_github(
  "VibeTensor/attestix-r@v0.4.4"
)
```

The tag selects the source for [v0.4.4](https://github.com/VibeTensor/attestix-r/releases/tag/v0.4.4).
Review changes before choosing another release.

As checked on 2026-10-30, the [CRAN package index](https://cran.r-project.org/src/contrib/PACKAGES.gz)
lists `attestix` 0.4.1. `install.packages("attestix")` installs that CRAN version;
use the source above for 0.4.4. The GitHub release also provides
[`attestix_0.4.4.tar.gz`](https://github.com/VibeTensor/attestix-r/releases/download/v0.4.4/attestix_0.4.4.tar.gz).
Preparing a GitHub release does not update CRAN. See [SUBMITTING.md](SUBMITTING.md)
for the separate maintainer submission steps.

## Verify a credential

```r
library(attestix)
vc <- readChar("credential.json", file.info("credential.json")$size)
result <- atx_verify_credential(vc)
result$signature_valid
result$not_expired
result$not_before
result$not_revoked
result$structure_valid
result$verify
```

Use original JSON text or raw UTF-8 bytes when integer precision matters.
Converting JSON to ordinary R doubles first can lose integer precision.

Automatic key resolution uses the signed issuer's Ed25519 `did:key` and rejects
a conflicting `proof.verificationMethod`. An explicit `public_key` overrides
that resolution: the caller must obtain the key from a trusted source and bind
it to the expected issuer. Key resolution alone is not an issuer allowlist.

`expirationDate` is checked when present; a malformed present value fails.
`not_revoked` reads the supplied `credentialStatus.revoked` flag. The status is
excluded from the signed payload, and this offline verifier does not fetch an
external registry or establish current revocation status. Applications must
supply a separate trusted, fresh revocation policy and enforce their own expiry
requirements. Removing unsigned status cannot establish that a credential is live.

## Delegation and public API

| Function | Scope |
| --- | --- |
| `atx_verify_credential(vc, public_key, now)` | Credential signature, supplied expiry/status and structural checks, and `not_before`: a present `issuanceDate` or `validFrom` more than 60 s ahead of `now` fails. |
| `atx_verify_ucan_token(token, public_key, now, revoked_jti)` | EdDSA token checks with caller-supplied key, time (`exp`, and `nbf` with a 60 s clock tolerance) and revoked IDs. |
| `atx_verify_delegation_chain(chain, public_key, now, revoked_jti)` | Every token up to the root: signature, `exp`, `nbf`, revocation, and capability subset at every link. A `jti` may appear only once from the leaf to the root, in both forms. Also links: each parent is in its child's `prf` and `delegator` = parent `aud`. |
| `atx_canonicalize(obj)` | Attestix canonical bytes, rejecting normalized-key ambiguity and unsupported numbers. |
| `atx_decode_did_key(did)` | Raw Ed25519 key from `did:key`. |
| `atx_ed25519_verify(message, signature, public_key)` | Raw signature verification. |

A delegation without an `exp` claim does not expire; require one in the
application if you need it.

Pass the signed parent and child tokens, or the whole chain as a root-first
list, for delegation decisions. Both forms check every token embedded in the
child's `prf` up to the root, and every listed token must be linked to the one
before it. Caller-provided `parent_att`/`child_att` fields override the token
capability sets of the pair and must not be accepted from an untrusted request.
Applications apply their resource/action, identity and replay policies
separately.

## Canonicalization and interoperability

This is the custom Attestix v1 format, not strict RFC 8785/JCS or a general W3C
proof-suite implementation. It NFC-normalizes strings and object keys, sorts
keys and collapses supported whole-number floats to integers. Normalized-key
collisions and unsupported numeric values fail. JSON text preserves integer
lexemes; arbitrary floating-point interoperability is not guaranteed.

The [verification specification](https://github.com/VibeTensor/attestix/tree/main/spec/verify/v1)
and `inst/testdata/vectors.json` define the tested profile. Passing shared and
negative vectors establishes those cases, not universal standards conformance,
legal compliance, a SOC 2 report or ISO certification.

## Development

```r
# From the source checkout, with package dependencies installed:
roxygen2::roxygenise()
testthat::test_local()
```

CI checks release and old-release R, package examples, generated help and shared
vectors. Additional workflows check manual PDF/HTML and source-package contents.
These checks are engineering evidence, not a promise about every environment.

## Support

Support ongoing project maintenance through GitHub Sponsors.

<a href="https://github.com/sponsors/VibeTensor"><img src="https://img.shields.io/badge/Sponsor-GitHub%20Sponsors-ea4aaa?style=flat-square&logo=github" alt="GitHub Sponsors" /></a>

## License

[Apache-2.0](LICENSE). Project home: [attestix.io](https://attestix.io).
