# MovieBox upstream updates

Exalere's MovieBox engine tracks
[mesamirh/MovieBox-TUI](https://github.com/mesamirh/MovieBox-TUI). There are two
layers, so routine upstream changes usually need no app rebuild.

## 1. Runtime sync (automatic)

`MovieBoxConfigService` downloads the three files that define the MovieBox
visitor API and parses them with `MovieBoxUpstreamParser`:

| Upstream file | What Exalere reads |
|---|---|
| `src/providers/moviebox/client.rs` | `HOST_POOL`, `RETRY_STATUS_CODES` |
| `src/providers/moviebox/crypto.rs` | `DEFAULT_SECRET_BYTES` (HMAC key), `STOCK_CERT_SHA256`, `BUILD_TAG_SALT`, `package_name`, `version_name`, `sp_code`, `version_codes` |
| `src/providers/moviebox/mod.rs` | `STREAM_REFERER` |

The result is cached in SharedPreferences (`moviebox_upstream_config`) and
refreshed at startup when older than four hours. When every host fails,
`MovieBoxClient` runs a forced sync and retries the request once with the fresh
host pool, key and build-tag material.

`MovieBoxCrypto` uses those values for every request:

- `x-tr-signature`: HMAC-MD5 over the canonical request (sorted query, body
  length/hash capped at 102 400 bytes).
- `x-client-token`: timestamp plus reversed-timestamp MD5.
- `x-client-build` + `X-Client-Build` inside `x-client-info`: dynamic tag
  `md5(certSha256 + buildTagSalt + stamp)`, generated per request. Missing or
  incomplete build tags make MovieBox answer series with a placeholder clip.

## 2. Pinning defaults to a new upstream revision (one command)

The built-in defaults live in the generated file
`lib/services/moviebox_upstream_defaults.g.dart`. Refresh and pin them with:

```powershell
dart run tool/update_moviebox_api.dart
```

Options:

```text
--check              Exit 1 if the generated defaults differ from upstream or
                     upstream endpoint paths drift from MovieBoxEndpoints.
--source <dir>       Read files from a local MovieBox-TUI checkout (offline).
--ref <git-ref>      Upstream ref to fetch (default: main).
--repo <owner/name>  Upstream repository (default: mesamirh/MovieBox-TUI).
--out <file>         Output file (default: lib/services/moviebox_upstream_defaults.g.dart).
```

The updater uses the same `MovieBoxUpstreamParser` as runtime sync, formats the
generated file, and compares upstream endpoint paths against
`MovieBoxEndpoints.all`. It prints any new or removed upstream endpoints; with
`--check` that drift also exits 1, so a response-shape change cannot pass
silently. The nightly `providers.yml` monitor runs `--check` with
distinct exit codes: `1` (stale defaults or endpoint drift) or `2` (upstream
parse failure) fail the monitor with an annotation, while `75` (GitHub/network
unavailable) only warns and skips the gate. Pull-request CI stays deterministic
and never depends on live GitHub availability.

## What still needs a code port

Value changes (hosts, key, client identity, build-tag certificate/salt, referer,
retry codes) are handled by the updater/runtime sync. If upstream changes how
responses are interpreted, port the change in:

- `lib/services/moviebox_endpoints.dart` — API path templates.
- `lib/services/moviebox_provider.dart` — parsers mirrored from upstream
  `src/providers/moviebox/adapt.rs` and `mod.rs`:
  - `resourceDetectors` (signed CDN files, `resolutionList` and single
    `downloadUrl` entries, UA-only headers).
  - `resource/v2` exact-episode listing and `resource-position/v2` placeholder
    recovery.
  - `play-info/v2` direct/DASH streams and CloudFront/Edge-Cache sign-cookie
    manifest resolution.
  - placeholder URL detection (`macdn.aoneroom.com/other/…`, notice hashes) and
    caption filtering.
- `lib/services/moviebox_client.dart` — redirect/retry/session behavior.

## Verify

```powershell
dart run tool/update_moviebox_api.dart --check
flutter test test/moviebox_upstream_test.dart
flutter test test/moviebox_client_test.dart
flutter test test/provider_selftest_test.dart --dart-define=PROVIDERS=moviebox
flutter test test/provider_selftest_test.dart --dart-define=PROVIDERS=moviebox --dart-define=QUERY="one piece"
flutter test test/verified_providers_test.dart test/verified_install_test.dart
```

The self-test must report `verdict : PLAYS` and must not report a shared
placeholder URL between two differently titled subjects.
