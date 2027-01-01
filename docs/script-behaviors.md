# Script-Specific Behaviors

### `github-add-enterprise-team-read-permissions`

Uses GraphQL cursor-based pagination to enumerate all enterprise orgs, then assigns the `all_repo_read` org role (configurable via `ALL_REPO_READ_ROLE_NAME`) to the enterprise team in each org. Requires Bearer token authentication with `admin:enterprise` scope. The `ENTERPRISE_TEAM_SLUG` is the slug without the `"ent:"` prefix.

### `github-add-repo-collaborators-by-pattern`

Adds individual collaborators to org repos whose names match `REPO_NAME_REGEX` (ERE). Accepts a comma-separated `COLLABORATORS` list and an optional `REPO_EXCLUDE_REGEX` to skip matching repos. Uses `token` auth for all REST calls. Iterates all org repos paginated at 100 per page.

### `github-add-repo-permissions`

Grants team permissions across all repos in an org. Reads five space-separated team-slug lists (`REPO_ADMIN`, `REPO_MAINTAIN`, `REPO_PUSH`, `REPO_TRIAGE`, `REPO_PULL`). Optionally filters repos by name prefix via `REPO_NAME_FILTER`. Sleeps 5 s between each repo to stay within rate limits. Uses legacy `Accept: application/vnd.github.v3+json` and `token` auth.

### `github-archive-old-repos`

Calculates a cutoff date based on `YEARS_THRESHOLD` (default 5). Generates a timestamped CSV report under `reports/`, shows the top 10 oldest repos, and prompts for confirmation before archiving. Handles both BSD (`date -v`, macOS) and GNU (`date -d`, Linux) date syntax for cross-platform compatibility.

### `github-auto-repo-creation`

Creates private repos from a comma-separated `REPO_NAMES` list. Configures branch protection on the default branch, creates a CODEOWNERS file (Base64-encoded via API), and grants admin access to comma-separated `ADMIN_TEAMS`. All slug values in `REPO_NAMES`, `ADMIN_TEAMS`, and `REPO_OWNERS` are validated before use. Requires `base64` in addition to `curl` and `jq`.

### `github-close-archived-repo-security-alerts`

Dismisses open Dependabot, code-scanning, and secret-scanning alerts on all archived repos. Supports `--type` to target a single alert type and `--dry-run` to preview without changes. Generates a timestamped CSV report under `reports/`. Requires a token with `security_events` and `repo` scopes.

### `github-dockerfile-discovery`

Uses GitHub code-search API to find Dockerfiles across all enterprise orgs, then fetches and parses each file to extract `FROM` instructions (including multi-stage builds). Produces three timestamped reports in `REPORT_DIR`: a detail CSV, a summary CSV, and a plain-text summary. Supports `ORGS` override, `ORG_FILTER`/`ORG_EXCLUDE` regex filters (validated as syntactically correct ERE before use), and configurable sleep intervals (`SEARCH_SLEEP`, `CONTENT_SLEEP`). Both `gh_api` call sites handle sentinels: `__422__` or `__404__` on the code-search endpoint skips that org with a warning; `__404__` or `__422__` on the file-contents endpoint skips that individual file.

### `github-deploy-key-inventory`

Uses Bearer authentication and `gh_api` retries. Discovers enterprise organizations
through paginated REST with checked GraphQL cursor pagination; deliberately
avoids the shared resolver's `/user/orgs` fallback to keep enterprise scope.
Paginates organization repositories and deploy keys at 100 items per page.
Uses REST API version `2026-03-10` by default, overridable with `API_VERSION`
for older GHES hosts. Native `added_by`, `created_at`, and `last_used` metadata
provide creator, creation time, and last activity; unavailable optional values
are `unknown`, not evidence of inactivity. Preserves false boolean values.
Writes timestamped inventory and coverage CSVs and a branded HTML report to
`REPORT_DIR`; rows are collected as JSON lines so all three outputs share one
source. The HTML report uses `prepare_report_branding` and classes keys as
recently used, stale (older than `STALE_DAYS`), or no recorded use. Repository
admin access is required, including for read-only inventory. Failed listings
(including 404/422 and invalid JSON) are recorded in coverage and cause exit 1
after publishing partial reports. Hidden repositories cannot be detected.
Uses explicit checked pagination because `gh_api_paginate` silently discards
404/422 and malformed JSON.
GraphQL discovery rejects errors and malformed connections on every page rather
than publishing a partial organization list. GHES GraphQL uses `/api/graphql`.

### `github-enable-issues`

Iterates all non-archived repos in an org and enables the Issues feature on any repo where it is disabled. Supports `--dry-run` to list affected repos without making changes.

### `github-get-audit-log-by-ip`

Queries `/enterprises/{ENTERPRISE}/audit-log` with `phrase=actor_ip:<ACTOR_IP>` and `include=all` (Git events are omitted by default) through `gh_api_paginate`, then prints all events as one JSON array. Bearer auth; requires an enterprise owner token with `read:audit_log`. `ACTOR_IP` is restricted to hex digits, dots and colons before it is placed in the query string. A 404/422 yields `[]`. Results are empty unless source IP disclosure is enabled for the enterprise.

### `github-get-consumed-licenses`

Calls the enterprise consumed-licenses endpoint using Bearer authentication. Requires `read:enterprise` scope. Returns seat consumption and purchase counts. Token-only script; no pagination or retry logic beyond what the single API call provides.

### `github-get-public-repos`

Discovers all enterprise orgs (three-tier fallback via `get_enterprise_orgs`), fetches all repos in each, and filters to public visibility in `jq` (does not rely on `?type=public` query param, which is unreliable for enterprise-managed orgs). Writes a timestamped CSV to `REPORT_DIR`. Supports `ORGS` override and `ORG_FILTER`/`ORG_EXCLUDE` ERE regex filters.

### `github-get-repo-list`

Outputs a CSV row per repository (full name, owner, visibility, URL, description, fork flag, pushed/created/updated timestamps) to stdout. Pagination handled at 100 repos per page via `get_repo_page_count`.

### `github-import-repo`

Performs a full bare clone (`git clone --mirror`) of a source repo and pushes all branches, tags, and history to a new private destination repo. Validates `GIT_URL_PREFIX` against a GitHub-host allowlist before running any git operations to prevent credential leakage. Repo names and `OWNER_USERNAME` are validated as slugs.

### `github-migrate-internal-repos-to-private`

Fetches all repos with internal visibility (paginated) and converts each to private via PATCH. Logs success or failure per repo. This operation cannot be undone via the API — converting internal to private removes access from members of other enterprise orgs.

### `github-monthly-issues-report`

Generates a complete HTML report of non-PR issues created in the inclusive `MONTH_START`/`MONTH_END` date range that currently carry the hardcoded `Linked [AC]` label. Follows REST pagination for issue lists and timeline events, attributing each issue to the most recent matching labeler. Outputs to `REPORT_DIR/issues-report-<timestamp>.html` (`REPORT_DIR` defaults to `./reports`). Issues that no longer carry the label are excluded.

### `github-organize-stars`

Uses `gh` CLI GraphQL (not `curl`) to fetch all starred repos. Accepts `GITHUB_TOKEN` env var or an active `gh` auth session for authentication. Categorizes by primary language, GitHub topics, and name keywords using a `RULES` array (pipe-delimited: `List Name|LANGUAGES|TOPICS|NAME_KEYWORDS`; first matching rule wins). Caches stars at `~/.cache/gh-star-organizer/stars.json`. Supports `--dry-run`, `-y` (skip confirm), `--show-repos`, and `--no-cache`. Adds repos to Lists in batches of 25.

### `github-repo-from-template`

Creates a private repo from `TEMPLATE_REPO` (including all branches), assigns admin permissions to space-separated `REPO_ADMIN` teams, write permissions to `REPO_WRITE` teams, then invites `CD_USERNAME` as a collaborator using `CD_GITHUB_TOKEN` and auto-accepts the invitation. All slug values are validated before use.

### `github-repo-permissions-report`

Uses `curl` for all API calls. Accepts `GITHUB_TOKEN` env var or an active `gh` auth session (token auto-resolved at lib source time) for authentication. Accepts `-r OWNER/REPO`, `-b BRANCH`, and `-o FILE` flags. Outputs a CSV with two record types: `permission` (all users/teams) and `bypass_actor` (explicit PR approval bypass entries). Reports both branch protection rules and repository rulesets.

### `github-copilot-report`

Uses `curl` for all GitHub API calls. Accepts `GITHUB_TOKEN` env var (PAT with `read:enterprise` and `manage_billing:enterprise` scopes) or an active `gh` auth session (token auto-resolved at lib source time) for authentication. Directory initialization and user lookups are shared with the license report in `lib/github-directory.sh`. JumpCloud takes priority when `JUMPCLOUD_API_KEY` is set; otherwise an authenticated `az` CLI session supplies a Microsoft Graph token for `curl` lookups. Missing directory authentication produces a warning; disabled providers retain the Copilot CSV's `N/A` department behavior. Failed, malformed, or ambiguous directory lookups produce warnings and `Unknown`, rather than silently selecting a user. JumpCloud responses can be arrays or wrapped in `results`. Copilot CSV fields remain unchanged.

The shared `enrich_user_info` accepts an optional fallback UPN. Copilot passes
the login-derived UPN when `UPN_DOMAIN` is set, even when a seat or verified
email exists. A `not_found` or `no_identity` response triggers the fallback;
matched identities, ambiguous results, and API failures do not. The CSV lookup
column reflects the UPN when the fallback was attempted. The UPN domain can
differ from the email domain.

Auto-detects credits per seat from a promo/standard table keyed on plan type and today's date (promo period Jun 1 – Sep 1, 2026); override with `--credits N` or `$CREDITS_PER_SEAT_OVERRIDE`. Credits are pooled enterprise-wide, not per-user buckets. Code completions are not billed in AI credits.

### `github-copilot-budget-advisor`

Reads every page of the enterprise budget list via `gh_api` (Bearer, API
version `2026-03-10`), following the response's `has_next_page` field. Only
Universal (`multi_user_customer`) and `user` budgets for `ai_credits` are
included. Budget expiration dates before today's UTC date are excluded, and
user budgets match seat logins case-insensitively. If any page fails or the
results are ambiguous, the advisor warns and shows only usage-based estimates;
it does not treat an incomplete list as evidence that budgets are absent.
The advisor never writes budget settings.

The terminal summary and branded HTML report use the same usage thresholds and
user budget recommendations. The HTML renderer is embedded in the advisor
script, so no separate template file is required. For the embedded jq renderer
and custom stylesheet pattern, see the
[Enterprise License Report](../reporting/github-enterprise-license-report/github-enterprise-license-report.sh).
The HTML embeds the shared report theme, optional logo, palette, and custom CSS;
it does not need a web server or external chart library. Custom CSS is loaded
after the default theme in its own style block so leading `@import` rules remain
valid. Imported assets may require network access. The script prints the final
report path under `REPORT_DIR`
(default `./reports`). The report includes individual GitHub logins and budget
amounts when verified.

The [advisor validation test](../tests/test_script_validation.bats) renders from
an isolated copy of the script and its shared runtime files. Set
`REPORT_TEST_CHROME` to a Chrome executable when running Bats locally to also
check look-back metadata contrast and narrow-screen overflow with mock data.
CI enables the browser check on a fresh checkout.

### `github-enterprise-license-report`

Read-only whole-enterprise license snapshot using `gh_api` and Bearer authentication.
Requires an enterprise admin classic PAT with `read:enterprise` and
`manage_billing:enterprise`, or an equivalent active `gh` session.
`GITHUB_ENTERPRISE` (or `-e`/`--enterprise`) selects the enterprise. There is no
organization filter. Calls `/consumed-licenses` and
`/settings/billing/advanced-security` with `per_page=100`, fetching every page
of users/repositories. Global counts come from the top-level totals; department
counts come from the user details. Normalizes GitHub logins to lowercase and
deduplicates Security committers across all repositories per product.
A bundled Security 404/422 triggers separate requests with
`advanced_security_product=code_security` and `secret_protection`; each product
is counted separately and never summed. Missing Security totals remain null,
produce warnings, and cause exit 1 after saving a partial report. A product
404/422 cannot distinguish absent subscriptions from access restrictions.

Shares directory helpers with Copilot through `lib/github-directory.sh`.
`JUMPCLOUD_API_KEY` selects JumpCloud unless `--no-jumpcloud` is set; otherwise
Entra uses `az login`, `User.Read.All`, and optional `ENTRA_TENANT`
(`--entra-tenant`). `UPN_DOMAIN` (`-d`/`--upn-domain`) supports tenant discovery
and fallback UPNs, stripping the last underscore suffix from managed-user
logins. Verified domain emails from consumed licenses take priority, but an
unmatched email retries the derived UPN. `UPN_DOMAIN` must be the actual
directory UPN domain, which can differ from the email domain. Each
identity is looked up once and reused across products; commit emails are not
treated as verified identity information.

`department_breakdown` in JSON contains the provider, lookup error count,
`lookup_outcomes` counts by status, `upn_fallback_matches`, and per-product
department counts, totals, and unattributed remainder. Text includes a matching
department table and identity match/miss counts. Unmatched identities warn
about checking the UPN domain; zero API errors does not imply matching succeeded.
Unknown means a missing department, no match,
disabled provider, or failed/ambiguous lookup; failures warn explicitly.
Unattributed reconciles API totals that lack user detail. Counts exceeding the
API total, totals changing between pages, or unavailable subsequent pages fail
rather than presenting an incomplete breakdown as complete. Identity data is
kept in a temporary directory cleaned on exit, not in saved reports.

Fetches `/settings/billing/usage/summary` with API version `2026-03-10` for
`BILLING_MONTH` (`YYYY-MM`, default previous calendar month). A billing 404/422
is explicitly unavailable evidence, with a warning; license counts remain usable.
Other API failures and malformed responses are fatal. Retains the full billing
summary in JSON and highlights Enterprise/Security products and SKUs in text.
Snapshot counts and historical prorated billing quantities are deliberately
separate. Pricing uses only the billing API's `pricePerUnit` and `unitType`;
HTML, text, and JSON exclude fixed public prices, requested-rate comparisons,
and assumed annual equivalents. Invoice frequency remains unconfirmed; the
script never infers a contract or zero cost from missing rows.
Writes timestamped HTML/JSON/text files under `REPORT_DIR` (default `./reports`).
The HTML uses inline CSS and accessible inline SVG department charts, following
the Enterprise billing report style. Includes summary cards, per-product counts,
identity coverage, a full department table with reconciled totals, billing
evidence, and pricing/attribution limitations. Escapes data inserted into HTML.
Unavailable products remain unavailable rather than becoming zero, and partial
reports still produce all three formats before exit 1. No JavaScript, external
assets, or PDF renderer is needed. HTML rounds billing quantities and amounts to
two decimals; JSON retains full precision. Check screen/print-width layout using
`./tools/screenshot-html.sh <report.html>`.

HTML branding shares `prepare_report_branding` in `lib/github-report-branding.sh`
with the billing report. Supports the same `BRAND_LOGO`, `BRAND_NAME`,
`BRAND_TITLE`, `BRAND_COLOR`, `BRAND_FOOTER`, `BRAND_PALETTE`, and `BRAND_CSS`
variables and corresponding `brand-*` Action inputs. The default title is
`Enterprise license report`. Logos are base64-embedded; custom CSS is inlined
after default styles and can use `var(--brand)`. Keep any assets referenced by
custom CSS inline for offline use. Brand text is HTML-escaped. Invalid hex
colors, missing assets, unsupported logo extensions, and CSS containing closing
markup fail before API calls. A palette overrides chart colors starting with
Enterprise, cycling when needed; otherwise the accent overrides only the
Enterprise chart color. Unknown/Unattributed bars remain neutral. Branding does
not alter JSON, text, license counts, or directory matching.
Shared defaults in `lib/github-report-theme.css` expose `--report-*` variables
for fonts, surfaces, text, borders, warnings, unresolved attribution, and logo
sizing. Root class `.report--license` and `.report-chart*` classes support
external theme styles without company-specific template logic.
Custom CSS is loaded after the shared defaults and accent shortcut. It is
streamed to jq through a file descriptor, so large embedded-font stylesheets
avoid command-line size limits; validated stylesheet content is preserved.

### `github-enterprise-billing-report`

Branding preparation is shared with the license report through
`prepare_report_branding` in `lib/github-report-branding.sh`; billing defaults,
HTML/PDF branding, and chart behavior are unchanged.
Uses the same `lib/github-report-theme.css` hooks as the license report,
with `.report--billing` on the root and `.report-chart*` classes on figures
and SVGs. `--report-growth-increase` and `--report-growth-decrease` style
cost-change bars independently of the product palette. Custom CSS follows
the default styles and is streamed to jq, supporting embedded fonts without
command-line size limits. No theme changes the underlying billing figures or CSV.

Uses `gh_api` with Bearer auth and API version `2026-03-10` against `GET /enterprises/{enterprise}/settings/billing/usage/summary`, one call per month (`year`/`month`, plus `organization` per entry of `ORGS`). `gh_api` returns `__404__`/`__422__` sentinels for months GitHub has no data for; those months are skipped with a warning and the script exits 1 only if no month returns data. The window is the last `MONTHS` complete months; the current month is excluded. Growth compares the first and last month in the window. The summary items carry no organization name, so each month also calls `GET /enterprises/{enterprise}/settings/billing/usage` (itemised, with `organizationName` and `repositoryName`) and reduces it to per-month organization and repository net totals for the top-10 tables (ranked by window total). That endpoint ignores `organization=`, so `ORGS` is applied in jq; usage with an empty `organizationName` (seat licences billed to the enterprise account directly, and older months where GitHub returned usage without organization detail, such as a whole month of Advanced Security seats) is excluded from the organization ranking and shown in its own table by billing product and SKU, and usage without a repository, or with a repository but no organization (the repository name is not unique without its organization), is left out of the repository table. Writes HTML (inline SVG, no JavaScript), CSV, and a PDF rendered by headless Chrome/Chromium or `wkhtmltopdf` (skipped with a warning when neither is installed or `--no-pdf` is set). Amounts use `netAmount`; gross and discount appear in the SKU tables and CSV. Branding (`BRAND_LOGO`, `BRAND_TITLE`, `BRAND_COLOR`, `BRAND_FOOTER`) applies to the HTML and therefore the PDF only: the logo is base64-embedded so the file stays self-contained, `BRAND_COLOR` must be a `#rrggbb` hex value and replaces the first chart color and heading color, `BRAND_PALETTE` replaces the whole chart palette, `BRAND_CSS` inlines a stylesheet after the defaults (the report has a `<header>`, a `<main>` holding all sections, and a `<footer>`, and exposes `BRAND_COLOR` as `--brand`), and invalid values exit 1 before any API call.

The report HTML is built by one jq program (`JQ_REPORT`) held in a single-quoted bash string, so it cannot contain an apostrophe; write "does not" rather than "doesn't" in jq string literals. `label` is a reserved word in jq, so the month-label helper is `mlabel`. Readable product and SKU names and the product descriptions live in `JQ_NAMES`, which is prepended to both jq programs; the summary endpoint returns SKU codes (`ghec_licenses`) while the itemised endpoint returns lowercase product codes and SKU display names (`ghec`, `Enterprise Cloud`), so both forms are listed, and unlisted codes are shown as returned. The CSV `product` column uses the readable product name. SKU table cells show `netQuantity` and `pricePerUnit` from the summary endpoint; `user-months` is shown as seats (prorated by day, so fractional), and unit prices under $1 are printed unrounded because Actions minutes cost fractions of a cent. Check layout changes with `./tools/screenshot-html.sh <report.html>`, which captures the report at screen and print widths.

Uses API version `2026-03-10` and the new usage-metrics NDJSON endpoints (signed download links). The legacy `/copilot/metrics` and `/copilot/usage` endpoints were closed Apr 2, 2026.
