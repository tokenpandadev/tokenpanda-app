# Contributing

Issues are welcome: bugs, wrong figures, ideas. A screenshot of the popover and your macOS version help most.

Pull requests are welcome too. Keep them small, one change each, and run `swift build`, `swiftlint lint --strict` and the tests before you open one (the README has the test command). A change in behaviour comes with a test for it.

The app keeps a few rules, and a change that needs to break one will not be merged:

- No network calls of any kind. No analytics, no update check, no price fetch.
- Plan figures come only from Claude Code's documented status line feed. No Keychain, no token, no private endpoint.
- Transcripts are read for the fields the privacy page names and nothing else; `memory/` and `tool-results/` are never opened.
- `settings.json` is touched only on a click, and only its `statusLine` key changes.
- Cost is labelled list price equivalent, never spent.
- No em dash, en dash, middle dot or pipe in the UI or the docs.

## Releasing

Run `scripts/preflight.sh` first: it runs every step CI runs, the tests in three time zones, and the checks earlier releases missed. Set the version's heading in `CHANGELOG.md` from "unreleased" to the release date, then push the tag `v<version>`. The tag runs `.github/workflows/release.yml` on GitHub's machines: it runs the tests, checks that the release builds, and opens a draft release with the version's CHANGELOG section as its notes. It stops when that section is missing, empty or still says "unreleased". A re-run replaces the draft's notes; a release already published is left alone.

The release files are made on the maintainer's Mac, where the Developer ID key stays:

```sh
TOKENPANDA_SIGN_ID="Developer ID Application: <name> (<team>)" scripts/build-app.sh <version>
scripts/notarise.sh <version>        # Apple's notary service, staple, Gatekeeper check, new zip and SHA-256
scripts/release-upload.sh <version>  # zip, SHA-256 and SBOM into the draft; a published release is never touched
```

`notarise.sh` needs the Apple login saved once with `xcrun notarytool store-credentials tokenpanda`. Try the zip from the draft on a clean Mac, then publish the draft by hand. The cask's `sha256` is the one in the draft's `tokenpanda-<version>.zip.sha256`. After each audit, `python3 -I scripts/audit-page.py <audit folders>` rebuilds `docs/audit.html`.
