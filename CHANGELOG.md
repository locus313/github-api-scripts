# Changelog

All notable changes to this project will be documented in this file.

This changelog is automatically maintained by [Release Please](https://github.com/googleapis/release-please) using [Conventional Commits](https://www.conventionalcommits.org/). Do not edit the versioned sections manually.

## [1.14.2](https://github.com/locus313/github-api-scripts/compare/v1.14.1...v1.14.2) (2027-01-01)


### Bug Fixes

* harden monthly issue report pagination and output ([#85](https://github.com/locus313/github-api-scripts/issues/85)) ([baeaaf2](https://github.com/locus313/github-api-scripts/commit/baeaaf272b85ab59e192fbeebcaf9e3c456c0152))

## [1.14.1](https://github.com/locus313/github-api-scripts/compare/v1.14.0...v1.14.1) (2027-01-01)


### Bug Fixes

* handle successful API statuses and pagination links ([#83](https://github.com/locus313/github-api-scripts/issues/83)) ([25c2408](https://github.com/locus313/github-api-scripts/commit/25c2408f90c2daffd4edcaef9356b524a03aaa9d))

## [1.14.0](https://github.com/locus313/github-api-scripts/compare/v1.13.0...v1.14.0) (2026-12-30)


### Features

* add branded Copilot budget advisory reports ([#79](https://github.com/locus313/github-api-scripts/issues/79)) ([308b8a1](https://github.com/locus313/github-api-scripts/commit/308b8a1f29dbb5de37e48bfa2116dca1c4ce4516))

## [1.13.0](https://github.com/locus313/github-api-scripts/compare/v1.12.0...v1.13.0) (2026-12-13)


### Features

* add enterprise deploy key inventory ([#77](https://github.com/locus313/github-api-scripts/issues/77)) ([2b8dc37](https://github.com/locus313/github-api-scripts/commit/2b8dc3758248ba454bae5bc0999278a0cd082f15))

## [1.12.0](https://github.com/locus313/github-api-scripts/compare/v1.11.0...v1.12.0) (2026-12-11)


### Features

* **enterprise:** export audit log events by IP ([#75](https://github.com/locus313/github-api-scripts/issues/75)) ([8ef5425](https://github.com/locus313/github-api-scripts/commit/8ef542570f0738d97eeeaa65dc5906daed2bfe98))

## [1.11.0](https://github.com/locus313/github-api-scripts/compare/v1.10.0...v1.11.0) (2026-12-10)


### Features

* **reporting:** add enterprise license reports by department ([#73](https://github.com/locus313/github-api-scripts/issues/73)) ([99cf81d](https://github.com/locus313/github-api-scripts/commit/99cf81d8b5cc7878a0ea334b07fe2e8f39954e39))

## [1.10.0](https://github.com/locus313/github-api-scripts/compare/v1.9.0...v1.10.0) (2026-11-13)


### Features

* improve billing report SKU names, number formatting and layout ([#71](https://github.com/locus313/github-api-scripts/issues/71)) ([8ac25d2](https://github.com/locus313/github-api-scripts/commit/8ac25d25c4be4ef289f2f174a0d2b31899efb7c0))

## [1.9.0](https://github.com/locus313/github-api-scripts/compare/v1.8.0...v1.9.0) (2026-11-12)


### Features

* explain billing products and show seats in billing report ([#69](https://github.com/locus313/github-api-scripts/issues/69)) ([37d99da](https://github.com/locus313/github-api-scripts/commit/37d99da5304470d2ae0a178f449e894d8f8a1323))

## [1.8.0](https://github.com/locus313/github-api-scripts/compare/v1.7.0...v1.8.0) (2026-11-12)


### Features

* add github-enterprise-billing-report with configurable branding ([#66](https://github.com/locus313/github-api-scripts/issues/66)) ([88ca1e8](https://github.com/locus313/github-api-scripts/commit/88ca1e877758e6aa84aabec2a920817de6926e17))

## [1.7.0](https://github.com/locus313/github-api-scripts/compare/v1.6.0...v1.7.0) (2026-10-14)


### Features

* add github-increase-copilot-user-budget script ([#63](https://github.com/locus313/github-api-scripts/issues/63)) ([5c07c2e](https://github.com/locus313/github-api-scripts/commit/5c07c2e5cbfd7ea6fe537fcaad6d2f037f105970))

## [1.6.0](https://github.com/locus313/github-api-scripts/compare/v1.5.0...v1.6.0) (2026-09-15)


### Features

* add JumpCloud department enrichment to github-copilot-report ([#61](https://github.com/locus313/github-api-scripts/issues/61)) ([03fa55d](https://github.com/locus313/github-api-scripts/commit/03fa55dbceef8b12507a6dd6caeaf629fd936c6f))

## [1.5.0](https://github.com/locus313/github-api-scripts/compare/v1.4.3...v1.5.0) (2026-08-21)


### Features

* add SKIP_ARCHIVED option to github-add-repo-permissions ([#59](https://github.com/locus313/github-api-scripts/issues/59)) ([4e45402](https://github.com/locus313/github-api-scripts/commit/4e45402eae5f4a0e0ad7625edd6d01f136c6258e))

## [1.4.3](https://github.com/locus313/github-api-scripts/compare/v1.4.2...v1.4.3) (2026-08-05)


### Bug Fixes

* standardize CSV/report output locations across scripts ([#56](https://github.com/locus313/github-api-scripts/issues/56)) ([9de57d0](https://github.com/locus313/github-api-scripts/commit/9de57d02fc0f8db261a76f8fbbbc649be62b9c48))


### Code Refactoring

* extract csv_escape helper to lib/github-common.sh ([#57](https://github.com/locus313/github-api-scripts/issues/57)) ([cf3111a](https://github.com/locus313/github-api-scripts/commit/cf3111a7a0b0b22979e6cbf45f7983eecab442ae))

## [1.4.2](https://github.com/locus313/github-api-scripts/compare/v1.4.1...v1.4.2) (2026-08-05)


### Code Refactoring

* extract is_bsd_date helper to lib/github-common.sh ([#54](https://github.com/locus313/github-api-scripts/issues/54)) ([7d2ed18](https://github.com/locus313/github-api-scripts/commit/7d2ed18231565a6c2ddcac2aebf40ab745b47ed6))

## [1.4.1](https://github.com/locus313/github-api-scripts/compare/v1.4.0...v1.4.1) (2026-07-14)


### Code Refactoring

* simplify seat probe diagnostics in copilot-report ([#50](https://github.com/locus313/github-api-scripts/issues/50)) ([aff647c](https://github.com/locus313/github-api-scripts/commit/aff647c70b8435608d3543e9ac1435d755747c23))

## [1.4.0](https://github.com/locus313/github-api-scripts/compare/v1.3.1...v1.4.0) (2026-07-09)


### Features

* add per-permission-level repo exclusions to github-add-repo-permissions ([#48](https://github.com/locus313/github-api-scripts/issues/48)) ([e37ffb3](https://github.com/locus313/github-api-scripts/commit/e37ffb31f1d080862390ca6537d85714daa34895))

## [1.3.1](https://github.com/locus313/github-api-scripts/compare/v1.3.0...v1.3.1) (2026-07-08)


### Code Refactoring

* replace get_all_pages with gh_api_paginate and use err() helper ([89bbeab](https://github.com/locus313/github-api-scripts/commit/89bbeab1ee06ba8e203e73881c1cc0593ccd6cc2))

## [1.3.0](https://github.com/locus313/github-api-scripts/compare/v1.2.1...v1.3.0) (2026-07-08)


### Features

* add Copilot Budget Advisor script and validation tests ([c57bfc9](https://github.com/locus313/github-api-scripts/commit/c57bfc92a912c6cfc430139dc6a08154fd204d99))

## [1.2.1](https://github.com/locus313/github-api-scripts/compare/v1.2.0...v1.2.1) (2026-06-27)


### Code Refactoring

* eliminate plan_credits duplication, _copilot_api wrapper, and test boilerplate ([#43](https://github.com/locus313/github-api-scripts/issues/43)) ([16fe695](https://github.com/locus313/github-api-scripts/commit/16fe695965b589dbb59e39e8715882aa0cc38463))
* is now visible in Release Please (section: Code Refactoring) ([834f342](https://github.com/locus313/github-api-scripts/commit/834f3428c39c8c3afeeb505a64c1d7b5607ac281))

## [1.2.0](https://github.com/locus313/github-api-scripts/compare/v1.1.8...v1.2.0) (2026-06-27)


### Features

* add bats unit tests for lib/github-common.sh ([#41](https://github.com/locus313/github-api-scripts/issues/41)) ([226c1f3](https://github.com/locus313/github-api-scripts/commit/226c1f360b24a95c033ab292ece3ef6bea65ef33))

## [1.1.8](https://github.com/locus313/github-api-scripts/compare/v1.1.7...v1.1.8) (2026-06-27)


### Bug Fixes

* add packages section to release-please config ([#39](https://github.com/locus313/github-api-scripts/issues/39)) ([cb1a6a4](https://github.com/locus313/github-api-scripts/commit/cb1a6a481eea212d5bd2cda13601e9c60258e636))
* use config-file/manifest-file inputs so version-file is honoured ([#38](https://github.com/locus313/github-api-scripts/issues/38)) ([8ab12ac](https://github.com/locus313/github-api-scripts/commit/8ab12ac8145e9f087b6c84a470ed8e970ea88484))

## [1.1.7](https://github.com/locus313/github-api-scripts/compare/v1.1.6...v1.1.7) (2026-06-27)


### Bug Fixes

* pass version-file to release-please action ([#36](https://github.com/locus313/github-api-scripts/issues/36)) ([5f2cfc4](https://github.com/locus313/github-api-scripts/commit/5f2cfc42991de3c0fcefaa561d5a908471cb3c63))

## [1.1.6](https://github.com/locus313/github-api-scripts/compare/v1.1.5...v1.1.6) (2026-06-27)


### Bug Fixes

* sync VERSION to v1.1.5 ([#34](https://github.com/locus313/github-api-scripts/issues/34)) ([207c76c](https://github.com/locus313/github-api-scripts/commit/207c76cc62f5a4048c12c7c66ced8c9d911d095f))

## [1.1.5](https://github.com/locus313/github-api-scripts/compare/v1.1.4...v1.1.5) (2026-06-27)


### Bug Fixes

* point release-please to VERSION file ([#32](https://github.com/locus313/github-api-scripts/issues/32)) ([21e9641](https://github.com/locus313/github-api-scripts/commit/21e96419bbbe8b224106eb1168da39072ada220b))

## [1.1.4](https://github.com/locus313/github-api-scripts/compare/v1.1.3...v1.1.4) (2026-06-27)


### Bug Fixes

* ponytail audit — remove ~330 lines of redundant code ([#30](https://github.com/locus313/github-api-scripts/issues/30)) ([042d71e](https://github.com/locus313/github-api-scripts/commit/042d71e3d5d1f36f8e164993115bf708aa0143c7))

## [1.1.3](https://github.com/locus313/github-api-scripts/compare/v1.1.2...v1.1.3) (2026-06-27)


### Bug Fixes

* mark all shell scripts as executable ([#28](https://github.com/locus313/github-api-scripts/issues/28)) ([5ae37b9](https://github.com/locus313/github-api-scripts/commit/5ae37b9f4f9e56f61cc0e8a7ae14b196bf38e45f))

## [1.1.2](https://github.com/locus313/github-api-scripts/compare/v1.1.1...v1.1.2) (2026-06-26)


### Bug Fixes

* handle __404__ sentinel in github-dockerfile-discovery ([#25](https://github.com/locus313/github-api-scripts/issues/25)) ([6ab08f1](https://github.com/locus313/github-api-scripts/commit/6ab08f1c82d328fadc306707c544b62cc233a2ea))

## [1.1.1](https://github.com/locus313/github-api-scripts/compare/v1.1.0...v1.1.1) (2026-06-26)


### Bug Fixes

* **scripts:** BSD head portability and restore billing and Entra ID features ([#23](https://github.com/locus313/github-api-scripts/issues/23)) ([e5a17af](https://github.com/locus313/github-api-scripts/commit/e5a17af719dbf48d0597146d28b8e8e12aa01a0a))

## [1.1.0](https://github.com/locus313/github-api-scripts/compare/v1.0.0...v1.1.0) (2026-06-26)


### Features

* add dual-auth support (GITHUB_TOKEN + gh CLI) across all scripts ([#21](https://github.com/locus313/github-api-scripts/issues/21)) ([d45fe33](https://github.com/locus313/github-api-scripts/commit/d45fe33ce2ef61ad9be6efc57d9e456eb32964c0))

## 1.0.0 (2026-06-26)


### Features

* add advanced issue search documentation ([e2634db](https://github.com/locus313/github-api-scripts/commit/e2634dbb1059eae5b90e88c850a769e76cbc4f62))
* add CI workflow to handle documentation-only pull requests ([da4a2b4](https://github.com/locus313/github-api-scripts/commit/da4a2b4d6b09d6c8bd873e631d8d5ac45d9da73e))
* add composite actions, automated releases, and Conventional Commits workflow ([f16f4a8](https://github.com/locus313/github-api-scripts/commit/f16f4a88c481bfa31df697604e3d41c5e6445890))
* add Copilot skills and path-scoped instructions ([#11](https://github.com/locus313/github-api-scripts/issues/11)) ([4c7b045](https://github.com/locus313/github-api-scripts/commit/4c7b045bae258314f374b92a30e0d628a1b521be))
* add GitHub API helpers for organization management and enhance existing functions ([35a40a1](https://github.com/locus313/github-api-scripts/commit/35a40a1268539a99f414e11d32cc235924aef0d3))
* add github-organize-stars script for organizing starred repositories into GitHub Lists ([00f3ad0](https://github.com/locus313/github-api-scripts/commit/00f3ad04ea5b3a227946eb24dcd9c60b972d0f4d))
* add pre-commit hooks for secret scanning and shell script security checks ([032685f](https://github.com/locus313/github-api-scripts/commit/032685f70f0be425075a3f6a3a26839de1bba16f))
* add repository name filtering option for permission management script ([761a84b](https://github.com/locus313/github-api-scripts/commit/761a84beaf3c217e715562773bca925321f1f3ba))
* add script to programmatically install enterprise-owned GitHub App ([f9f5e0c](https://github.com/locus313/github-api-scripts/commit/f9f5e0c50e030b7be9dfa56eeca9eb1a7453cdee))
* create issue templates for consistent reporting ([e2634db](https://github.com/locus313/github-api-scripts/commit/e2634dbb1059eae5b90e88c850a769e76cbc4f62))
* **docs:** add comprehensive Copilot instructions for GitHub API scripts ([42a6622](https://github.com/locus313/github-api-scripts/commit/42a66227ba9d220b79e3bbf2645ecbcaa1dd1a1b))
* document sub-issues and parent issues functionality ([e2634db](https://github.com/locus313/github-api-scripts/commit/e2634dbb1059eae5b90e88c850a769e76cbc4f62))
* enhance documentation and error handling across scripts for improved usability and validation ([5aa10f7](https://github.com/locus313/github-api-scripts/commit/5aa10f7cf2ab882367b2458bfab631fa60a2ff63))
* enhance error handling by adding informative messages for missing environment variables ([bb511bd](https://github.com/locus313/github-api-scripts/commit/bb511bd7560994b56aaf120c31644d54ff4fc32a))
* enhance scripts with validation functions and improve reporting output ([c57e562](https://github.com/locus313/github-api-scripts/commit/c57e56266e65e3f82fbaf62d281462a9a7aa244b))
* enhance validation and payload handling across multiple scripts ([7a22e3c](https://github.com/locus313/github-api-scripts/commit/7a22e3c83117352366affbf331e49365e27b82dc))
* enhance validation for user inputs and improve error handling across scripts ([d7e0c44](https://github.com/locus313/github-api-scripts/commit/d7e0c44837ee937934b159aabbe0b207571ffb13))
* **GH:** add sponsor link ([#6](https://github.com/locus313/github-api-scripts/issues/6)) ([e71f11c](https://github.com/locus313/github-api-scripts/commit/e71f11cfb13c1f93d798efd37587570d56efbc7c))
* implement GitHub release skill documentation ([e2634db](https://github.com/locus313/github-api-scripts/commit/e2634dbb1059eae5b90e88c850a769e76cbc4f62))
* introduce github-add-repo-permissions script for flexible team permission management ([b5c651d](https://github.com/locus313/github-api-scripts/commit/b5c651dee021502c00ed17a792147e696b6cc141))
* make repo AI-ready ([#10](https://github.com/locus313/github-api-scripts/issues/10)) ([af1a0e4](https://github.com/locus313/github-api-scripts/commit/af1a0e44cfa5e818ce4aab1422dc862aeaec2fe3))
* **README:** description and installation ([#3](https://github.com/locus313/github-api-scripts/issues/3)) ([5bf42eb](https://github.com/locus313/github-api-scripts/commit/5bf42ebbe5df81951b167782b6f3e8b79ee20c4d))
* **Script:** initial github-add-repo-admin.sh ([#5](https://github.com/locus313/github-api-scripts/issues/5)) ([0f46010](https://github.com/locus313/github-api-scripts/commit/0f460102b67f9711f9b3d8235da3867d8e2a2a14))
* **Script:** initial github-get-consumed-licenses.sh ([#8](https://github.com/locus313/github-api-scripts/issues/8)) ([dedf034](https://github.com/locus313/github-api-scripts/commit/dedf034c72236a7f391a680db13c85d134459810))
* **Script:** initial github-import-repo.sh ([#1](https://github.com/locus313/github-api-scripts/issues/1)) ([2fa4c1a](https://github.com/locus313/github-api-scripts/commit/2fa4c1a9725f6dae66691227b5fd9315adc84670))
* **Script:** initial github-monthly-issues-report.sh ([#4](https://github.com/locus313/github-api-scripts/issues/4)) ([c0cf62d](https://github.com/locus313/github-api-scripts/commit/c0cf62d33c18e4640e207006f5bec75b28c4f9ad))
* **Script:** initial github-repo-from-template.sh ([#2](https://github.com/locus313/github-api-scripts/issues/2)) ([0143bce](https://github.com/locus313/github-api-scripts/commit/0143bceae0e13452f1f480ee8d7a29540e2e86e5))
* update README with GitHub Actions integration examples and improve script usage instructions ([c5716e9](https://github.com/locus313/github-api-scripts/commit/c5716e922347ca11b81c7d2d536416124c6bbf06))


### Bug Fixes

* improve echo messages and formatting for better readability in scripts ([b547df5](https://github.com/locus313/github-api-scripts/commit/b547df56490eb05250537edca4f524ab00203c64))
* improve JWT signing error handling and response parsing in installation script ([c9a3810](https://github.com/locus313/github-api-scripts/commit/c9a3810fb8b6c6869e88893c9af6f2cf64761682))
* open PR instead of pushing directly to protected main branch ([#14](https://github.com/locus313/github-api-scripts/issues/14)) ([37982f2](https://github.com/locus313/github-api-scripts/commit/37982f260b2b5306ca390c4f7e6b8fcdd1e40f8b))
* update shebang from /bin/bash to /usr/bin/env bash in multiple scripts ([bcdc7db](https://github.com/locus313/github-api-scripts/commit/bcdc7dba96881a7e300746aac71a69de487b3ebd))

---

## Pre-release history

### 2026-06-26

- feat: composite `action.yml` for all 16 automation scripts — each script is now usable as a `uses:` step in GitHub Actions workflows, enabling Dependabot to track and bump version pins automatically
- feat: Release Please workflow for automated releases on push to `main`
- feat: `github-install-enterprise-app` — programmatically installs an enterprise-owned GitHub App using a second installer app (JWT flow); supports `--dry-run`
- feat: `github-copilot-report` — Copilot usage report with Entra ID enrichment, AI credit accounting, and new usage-metrics endpoints
- fix: `github-archive-old-repos` — `REPORT_DIR` is now overridable via environment variable
- chore: remove `update-readme-sha.yml` workflow (superseded by release tags)
- docs: GitHub Actions section in README restructured to lead with composite action `uses:` syntax

### 2026-06-21

- feat: `github-copilot-report` — NDJSON usage-metrics endpoints, Entra ID enrichment via `az rest`, credits per seat auto-detection
- docs: GitHub Actions integration examples (workflow_dispatch, artifact upload, environment protection)
- fix: validated all required environment variables across all scripts before any API calls

### 2026-06-20

- feat: `github-add-repo-permissions` — `REPO_NAME_FILTER` option to restrict permission grants to repos matching a name prefix
- fix: enhanced validation for user-supplied inputs (slugs, regex patterns, date formats) across multiple scripts


## [2026-06-19]

### Added
- `github-copilot-report` — Copilot usage report with per-user seat data, AI credit calculations, and optional Entra ID department/job-title enrichment
- `github-repo-permissions-report` — CSV report of all user/team permissions and branch-protection bypass actors for a given repo and branch; uses `gh` CLI
- `.githooks/pre-commit` — secret scanning (gitleaks or built-in regex) + shellcheck on staged `.sh` files
- `install-hooks.sh` — one-command hook installer (`git config core.hooksPath .githooks`)

### Changed
- Standardized all scripts to the `# ===` 79-char header block with full env-var and requirements documentation
- Added `--dry-run` flag documentation to `github-close-archived-repo-security-alerts` and `github-enable-issues`

---

## [2026-06-18]

### Added
- `lib/github-common.sh` — shared utility library: `print_status/success/warning/error`, `require_env_var`, `require_command`, `validate_github_token`, `validate_token`, `validate_slug`, `gh_api` (Bearer auth + 5-retry rate-limit handling), `get_repo_page_count`, `get_enterprise_orgs` (three-tier fallback)
- `github-enable-issues` — enables GitHub Issues on all repos in an org that have it disabled; supports `--dry-run`
- `github-get-repo-list` — exports a CSV of all repos in an org (visibility, URL, timestamps)
- `github-get-public-repos` — discovers all public repos across all enterprise orgs; writes timestamped CSV
- `github-migrate-internal-repos-to-private` — bulk-converts internal repos to private via PATCH
- `github-archive-old-repos` — archives repos not pushed to in N years; generates CSV report; prompts for confirmation
- `github-auto-repo-creation` — creates private repos with branch protection, CODEOWNERS, and admin team grants
- `github-close-archived-repo-security-alerts` — dismisses open Dependabot, code-scanning, and secret-scanning alerts on archived repos; supports `--type` and `--dry-run`
- `github-add-enterprise-team-read-permissions` — grants `all_repo_read` org role to an enterprise team across all enterprise orgs via GraphQL pagination
- `github-dockerfile-discovery` — code-searches all enterprise orgs for Dockerfiles, extracts `FROM` instructions, produces detail + summary CSVs
- Reorganized all scripts into domain subdirectories: `org-admin/`, `enterprise/`, `reporting/`, `personal/`
- `.github` instructions and agent profiles for Copilot

### Changed
- All scripts refactored to source `lib/github-common.sh` for shared validation and output helpers
- `github-repo-from-template`: added `CD_GITHUB_TOKEN` auto-accept collaborator invitation flow
- `github-add-repo-collaborators-by-pattern` (formerly `github-add-repo-admin`): expanded to support `REPO_EXCLUDE_REGEX` and comma-separated `COLLABORATORS`
- README: comprehensive rewrite with per-script env var tables, usage examples, and GitHub Actions integration guide

---

## [2026-03-12]

### Added
- `github-organize-stars` — fetches all starred repos via `gh` CLI GraphQL, categorizes by language/topic/name-keyword rules, and adds repos to GitHub Lists in batches of 25; supports `--dry-run`, `-y`, `--show-repos`, `--no-cache`

---

## [2025-10-31]

### Added
- `github-add-repo-permissions` — grants configurable team permissions (`admin`, `maintain`, `push`, `triage`, `pull`) across all repos in an org
- `.github/copilot-instructions.md` — initial AI agent instructions with architecture overview, API patterns, script-specific behaviors, and common pitfalls

### Changed
- Standardized shebang to `#!/bin/bash` and improved `GITHUB_TOKEN` validation across all scripts
- Enhanced error messages for missing environment variables
- Improved output formatting and readability

---

## [2025-03-26]

### Added
- `github-get-consumed-licenses` — calls the enterprise consumed-licenses endpoint to return seat consumption and purchase counts

---

## [2024-09-02]

### Changed
- `github-repo-from-template`: improved handling of template repo options and team permission assignment

---

## [2021-07-09]

### Added
- `github-add-repo-admin` (later renamed `github-add-repo-collaborators-by-pattern`) — adds collaborators to repos matching a name pattern

---

## [2021-07-04] — Initial release

### Added
- `github-import-repo` — bare-clones a source repo and mirror-pushes to a new private destination repo
- `github-repo-from-template` — creates a private repo from a template, assigns admin teams, and invites a CD user
- `github-monthly-issues-report` — generates an HTML report of issues created in a date range with label/timeline tracking
- README with project overview and installation instructions
