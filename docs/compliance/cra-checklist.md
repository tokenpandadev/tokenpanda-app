# tokenpanda CRA checklist

Version 1, 19.12.2026, at 76a49f8 on branch quality-0121 (0.1.21, unreleased). Regulation (EU) 2024/2847, the Cyber Resilience Act. Each duty is taken from the maintainer's CRA playbook, which was read against the regulation text. Not legal advice.

Status words: met, partly, open, n/a. Open rows name the gap.

## The product

- Intended purpose: a macOS menu bar app that tells the user if they are ahead of the clock on their Claude plan, or behind it, from Claude Code's status line feed and transcripts on the Mac, and shows the Mac's own figures (README).
- Identification: name tokenpanda, version in CFBundleShortVersionString and CFBundleVersion (the Info.plist that scripts/build-app.sh writes) and in the zip name `tokenpanda-<version>.zip` (README, Install).
- Channels: GitHub Releases and the Homebrew tap `tokenpandadev/tap` (README, Install). One build serves both: the cask downloads the release zip (Casks/tokenpanda.rb:10). No file limits the download by country, so it is available in the EU.
- Price: free, MIT licence (LICENSE). Donations on Ko-fi, GitHub Sponsors to follow (README, Licence and coffee).
- Not on the Annex III or IV lists: the playbook names a usage meter as not on them.

## Scope and dates

| Duty | Status | How, or the gap |
|---|---|---|
| In scope: commercial activity (recital 15) | open | The app is free and MIT. Recital 15 counts donations above cost and an intention to monetise as commercial. Ko-fi is live and Sponsors is planned (README). Whether tokenpanda is in scope is not decided in any file. The rows below are kept as if it is. |
| Art. 69(2): on the market before 11 Dec 2027 | met | Releases are on GitHub Releases now; 0.1.19 is published (docs/proof/2026-12-07-dd686a9.md, check installed-published). Annex I and Art. 13 then apply only after a substantial modification made from 11 Dec 2027. |
| Art. 69(3), Art. 14: reporting from 11 Sep 2026 | open | Applies already if in scope. See Reporting below. |
| Substantial modification test (Art. 3(30)) | partly | The intended purpose above is written down, so a later feature can be judged against it. No release step yet re-reads it before a feature release. |

## Reporting (Art. 14)

| Duty | Status | How, or the gap |
|---|---|---|
| Inbox where a report arrives | met | The private security advisory form on github.com/tokenpandadev/tokenpanda-app, and GitHub issues for anything not sensitive (SECURITY.md). |
| Read within a day | open | SECURITY.md promises a fix within 30 days of a confirmed report. No file promises reading within a day. |
| Early warning in 24 h, notification in 72 h, final report in 14 days (vulnerability) or one month (incident) to the CSIRT and ENISA | open | No written procedure in the repo. The coordinating CSIRT is not chosen: no EU establishment, no authorised representative, no importer named. |
| Inform affected users (Art. 14(8)) | partly | GitHub advisories and CHANGELOG.md reach users who look. The app has no network, so it cannot tell users itself (docs/spec.html:506). |

## Annex I Part I, the product

| Item | Status | How, or the gap |
|---|---|---|
| (1) Cybersecurity based on the risks | partly | Risks in docs/security/threat-model.md. A per item applicability statement is this table. |
| (2)(a) No known exploitable vulnerabilities | met | Release audit of 05.12.2026 at 404d020: the findings still open are low with no user impact (tokenpanda.dev/audit, docs/audit.html). Pentest PASS (docs/proof/pentest-2026-12-05-404d020.md). 0.1.21 not audited yet. |
| (2)(b) Secure by default, reset to the original state | met | Keep awake, Open at login and Reopen are off by default; Install writes settings.json only on a click (README). Remove puts the previous status line entry back (README, Privacy rule 4). |
| (2)(c) Security updates; automatic where applicable | partly | Updates ship as new releases; `brew upgrade` or a new download (README, Update). No automatic update: the app makes no network call by design (docs/spec.html:506). The justification is to be written into the risk assessment. |
| (2)(d) Protection from unauthorised access | n/a | No accounts, no login, no server, no listening port (README, By the rules). Local files rely on macOS user rights; restore.json is 0600 (Sources/Feed/Restore.swift:128). |
| (2)(e) Confidentiality of data | met | No network code (docs/privacy.html). No encryption at rest by the app; FileVault is the user's (threat model S13). |
| (2)(f) Integrity of programs and configuration | met | Developer ID, hardened runtime, notarised and stapled (scripts/build-app.sh:71-72, scripts/notarise.sh:55-59). settings.json written only when unchanged since read (Sources/Feed/Hook.swift:327). |
| (2)(g) Data minimisation | met | From a transcript line only type, time, ids, model, folder name and token counts are kept (README, Privacy rule 2). |
| (2)(h) Availability, incl. against denial of service | met | File size caps: 1 MB JSON (Sources/Feed/SafeFile.swift:10), 10 MB transcript line (Sources/Transcripts/Store.swift:81), 64 KB session file (Sources/Feed/Launch.swift:106). Load tests in docs/proof/load-test-*.txt. |
| (2)(i) Little harm to other devices or networks | met | No network calls (docs/privacy.html). |
| (2)(j) Limited attack surface | met | No network, no URL scheme in Info.plist (scripts/build-app.sh), no web view (docs/audit.html, V3.2.1). |
| (2)(k) Exploitation mitigation | met | Hardened runtime with no entitlements (scripts/build-app.sh:69-72). Not sandboxed, with the reason (docs/spec.html:74). |
| (2)(l) Recording of relevant internal activity, with opt-out | partly | Reopen steps go to the macOS log, with no ids or paths (README, Privacy). No opt-out in the app. The log inventory in the docs leaves out lines the code writes (audit F-113, open). |
| (2)(m) Remove all data and settings | met | `brew uninstall --zap` puts the previous status line back, then trashes the data folder and the preferences (Casks/tokenpanda.rb, zap). Remove in Settings for a plain uninstall (README). Edge cases accepted in the audit: F-100, F-101, F-102, F-103; F-110 (a status line kept beside settings.json when the entry is gone) fixed in 0.1.21. Transfer: n/a, nothing to transfer. |

## Annex I Part II, vulnerability handling

| Item | Status | How, or the gap |
|---|---|---|
| (1) Identify components; SBOM | met | CycloneDX SBOM per release gate run (docs/proof/*.cdx.json) and per release (scripts/sbom.sh, uploaded by scripts/release-upload.sh). No third party package. Gap: the SBOM of 07.12.2026 names version 0.1.16 for commit dd686a9 (docs/proof/2026-12-07-dd686a9.cdx.json). |
| (2) Fix without delay; security updates apart from features where feasible | partly | Fix within 30 days, sooner for a high one (SECURITY.md). Security fixes ship in the next release; there is no separate security release line. |
| (3) Regular security tests | met | Pentest per release (docs/proof/pentest-*.md), release audits against OWASP ASVS 5.0.0 Level 2 (SECURITY.md), CodeQL and Scorecard workflows (.github/workflows/codeql.yml, scorecard.yml). |
| (4) Publish fixed vulnerabilities | partly | Audit page lists every finding (tokenpanda.dev/audit); SECURITY.md promises an answer in the advisory and credit in the changelog. No rule says a GitHub advisory is published once a fix ships. |
| (5) Coordinated disclosure policy | met | SECURITY.md. |
| (6) Contact address for reports | met | SECURITY.md. A security.txt on tokenpanda.dev is not checked here. |
| (7) Secure update distribution | met | Signed, notarised zip with its SHA-256; the cask pins the sha256 (Casks/tokenpanda.rb:8); release-upload.sh refuses a zip that is not notarised or does not match (scripts/release-upload.sh:19-44). |
| (8) Updates free, with advisory messages | partly | Every release is free (LICENSE, README). Advisory messages: CHANGELOG.md only; no in-app notice (no network). |

## Article 13, the manufacturer

| Duty | Status | How, or the gap |
|---|---|---|
| (2) to (4) Documented risk assessment, kept updated | partly | docs/security/threat-model.md and this checklist. Not yet tied to a release step. |
| (5), (6) Due diligence on components | met | No third party package (Package.swift; scripts/sbom.sh). Actions pinned by commit (.github/workflows/release.yml:10). |
| (7) Document security aspects and third party reports | partly | Audit findings on tokenpanda.dev/audit. No file records third party reports yet; none are known. |
| (8) Support period of at least five years, with reasons | open | No support period is declared anywhere. |
| (9) Each security update downloadable for 10 years | partly | Each version stays on GitHub Releases (README, Install). No file commits to keeping them 10 years. |
| (10) Only the latest version fixed, free for all | met | Fixes go into the latest version; every user can move to it free (LICENSE, README, Update). |
| (11) Public archive warns about unsupported versions | open | Older releases on GitHub carry no such warning. |
| (12) Technical file, conformity assessment, EU declaration, CE mark | open | None exists. Needed before a substantial modification from 11 Dec 2027 (Art. 69(2)). |
| (13) Keep technical file and declaration 10 years | open | Follows (12). |
| (15) Identification | met | Name and version (the Info.plist that scripts/build-app.sh writes). The problem report holds the version (docs/spec.html, 22.1). |
| (16), (17) Name, postal address, email; single point of contact | open | Contact through GitHub (SECURITY.md). No postal address and no email in README, SECURITY.md or docs/privacy.html. |
| (18) User information per Annex II, online 10 years | partly | README, docs/privacy.html, docs/spec.html, SECURITY.md. Missing: support end date, declaration address, manufacturer address. |
| (19) Support end date shown at download; notice at end of support | open | Not shown on the releases page, README or tokenpanda.dev. No in-app notice. |
| (20) Copy of the declaration of conformity | open | Follows (12). |
| (21) to (23) Corrective action, authorities, end of operations | open | No written procedure. |

## Annex II, what goes with the product

| Item | Status | Where, or the gap |
|---|---|---|
| Manufacturer name and contacts | partly | "Made by halftone" and GitHub (README). No postal address. |
| Point of contact and disclosure policy | met | SECURITY.md. |
| Name, type, identification | met | README, zip name, Info.plist. |
| Intended purpose, essential functions, security properties | met | README, docs/spec.html, docs/privacy.html. |
| Known circumstances leading to risk | partly | Known issues and the permission checks note on Reopen (README). Not written as a security section. |
| Declaration of conformity address | open | None exists. |
| Kind of security support and support end date | open | Fix time only (SECURITY.md). No end date. |
| Secure set-up and use; installing updates | met | README, Install and Update. |
| Secure decommissioning and data removal | met | README, uninstall with `--zap`; Casks/tokenpanda.rb. |
| Turning off automatic updates | n/a | No automatic updates (docs/spec.html:506). |
| Where the SBOM is | partly | docs/proof (docs/proof/README.md) and the release assets. Not named in README. |

## Gaps to close

1. Decide whether tokenpanda is in scope (donations, recital 15).
2. Declare a support period and show its end date (month and year) at download.
3. Write the Art. 14 reporting procedure and a read-within-a-day rule for the inbox.
4. Put a postal address and an email for the manufacturer with the product.
5. Commit to keeping each release on GitHub for 10 years, and mark unsupported releases.
6. Fix the version in the SBOM metadata (0.1.16 at dd686a9).
7. Before a substantial modification from 11 Dec 2027: technical file, conformity assessment, declaration, CE mark.
