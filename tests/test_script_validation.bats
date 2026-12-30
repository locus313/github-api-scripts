#!/usr/bin/env bats
# =============================================================================
# tests/test_script_validation.bats
#
# Per-script tests verifying:
#   - Required environment variables: missing var exits 1 before any API call
#   - CLI argument parsing: unknown args exit 1, --help exits 0, recognised
#     flags (--dry-run, --type) do not trigger "Unknown argument" errors
#   - Script-specific input validation: invalid enum values, invalid URL
#     allowlists, missing required positional args
#
# curl and gh are mocked in MOCK_BIN so no real network calls are made.
# Where a test needs to reach past the token-validation step, _mock_curl_200
# installs a mock that returns HTTP 200.
#
# Requirements:
#   - bats   (https://github.com/bats-core/bats-core / apt install bats)
#
# Usage:
#   bats tests/test_script_validation.bats
# =============================================================================

REPO_ROOT="${BATS_TEST_DIRNAME}/.."
MOCK_BIN=""

setup() {
  MOCK_BIN="$(mktemp -d)"
  # sleep mock: rate-limit delays in scripts and lib must not slow the suite
  printf '#!/bin/sh\nexit 0\n' > "$MOCK_BIN/sleep"
  chmod +x "$MOCK_BIN/sleep"
  # gh mock: fail all calls so GITHUB_TOKEN is never auto-resolved from a session
  printf '#!/bin/sh\nexit 1\n' > "$MOCK_BIN/gh"
  chmod +x "$MOCK_BIN/gh"
}

teardown() {
  rm -rf "$MOCK_BIN"
}

# Install a mock curl that always returns HTTP 200 with an empty body.
# Used for tests that need to pass token validation before reaching later checks.
_mock_curl_200() {
  export MOCK_CURL_CODE=200
  export MOCK_CURL_BODY=""
  export MOCK_CURL_LINK=""
  cp "${BATS_TEST_DIRNAME}/mock_curl.sh" "$MOCK_BIN/curl"
  chmod +x "$MOCK_BIN/curl"
}

# Run SCRIPT with MOCK_BIN prepended to PATH and an optional shell preamble.
# $1 = script path, $2 = preamble (env/unset shell statements, optional)
# $3 = script CLI arguments (optional)
_run_script() {
  local script="$1" preamble="${2:-}" args="${3:-}"
  run bash -c "export PATH='${MOCK_BIN}:${PATH}'; ${preamble} bash '${script}' ${args}"
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-enterprise-license-report
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-enterprise-license-report: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" \
    "unset GITHUB_TOKEN; export GITHUB_ENTERPRISE=my-enterprise;"
  [ "$status" -eq 1 ]
}

@test "github-enterprise-license-report: exits 1 when GITHUB_ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" \
    "export GITHUB_TOKEN=fake; unset GITHUB_ENTERPRISE;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Please set GITHUB_ENTERPRISE"* ]]
}

@test "github-enterprise-license-report: rejects unknown arguments" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" "" "--unknown"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown"* ]]
}

@test "github-enterprise-license-report: --help exits 0 without credentials" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" \
    "unset GITHUB_TOKEN GITHUB_ENTERPRISE;" "--help"
  [ "$status" -eq 0 ]
}

@test "github-enterprise-license-report: rejects invalid enterprise slug" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" \
    "export GITHUB_TOKEN=fake GITHUB_ENTERPRISE='../invalid';"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid GITHUB_ENTERPRISE"* ]]
}

@test "github-enterprise-license-report: rejects invalid billing month" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh" \
    "export GITHUB_TOKEN=fake GITHUB_ENTERPRISE=my-enterprise BILLING_MONTH=2026-13;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BILLING_MONTH must be"* ]]
}

@test "github-enterprise-license-report: directory flags are recognized and missing values rejected" {
  local script="${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh"
  _run_script "${script}" "unset GITHUB_TOKEN;" \
    "--enterprise my-enterprise --upn-domain example.com --entra-tenant example-tenant --no-entra --no-jumpcloud"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown"* ]]
  local flag
  for flag in --enterprise --upn-domain --entra-tenant; do
    _run_script "${script}" "" "${flag}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"requires a value"* ]]
  done
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-add-repo-collaborators-by-pattern
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-add-repo-collaborators-by-pattern: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-collaborators-by-pattern/github-add-repo-collaborators-by-pattern.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-collaborators-by-pattern: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-collaborators-by-pattern/github-add-repo-collaborators-by-pattern.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-collaborators-by-pattern: exits 1 when COLLABORATORS is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-collaborators-by-pattern/github-add-repo-collaborators-by-pattern.sh" "export GITHUB_TOKEN=fake; export ORG=test; unset COLLABORATORS;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-collaborators-by-pattern: exits 1 when REPO_NAME_REGEX is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-collaborators-by-pattern/github-add-repo-collaborators-by-pattern.sh" "export GITHUB_TOKEN=fake; export ORG=test; export COLLABORATORS=user1; unset REPO_NAME_REGEX;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-add-repo-permissions
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-add-repo-permissions: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-permissions: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" "export GITHUB_TOKEN=fake; export REPO_PULL=read-team; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-permissions: exits 1 when no permission level is set" {
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" "export GITHUB_TOKEN=fake; export ORG=test;"
  [ "$status" -eq 1 ]
}

@test "github-add-repo-permissions: skips repo listed in REPO_PULL_EXCLUDE for pull only" {
  cp "${BATS_TEST_DIRNAME}/mock_curl_permissions.sh" "$MOCK_BIN/curl"
  chmod +x "$MOCK_BIN/curl"
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" \
    "export GITHUB_TOKEN=fake; export ORG=test; export REPO_PULL=read-team; export REPO_PULL_EXCLUDE=repo-skip;"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Skipping pull on repo-skip (excluded)"* ]]
  [[ "$output" == *"Applied pull to read-team on repo-keep"* ]]
}

@test "github-add-repo-permissions: applies to all repos when exclude list is empty" {
  cp "${BATS_TEST_DIRNAME}/mock_curl_permissions.sh" "$MOCK_BIN/curl"
  chmod +x "$MOCK_BIN/curl"
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" \
    "export GITHUB_TOKEN=fake; export ORG=test; export REPO_PULL=read-team;"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Applied pull to read-team on repo-keep"* ]]
  [[ "$output" == *"Applied pull to read-team on repo-skip"* ]]
}

@test "github-add-repo-permissions: skips non-admin permissions but still applies admin on archived repos when SKIP_ARCHIVED is true" {
  cp "${BATS_TEST_DIRNAME}/mock_curl_permissions.sh" "$MOCK_BIN/curl"
  chmod +x "$MOCK_BIN/curl"
  _run_script "${REPO_ROOT}/org-admin/github-add-repo-permissions/github-add-repo-permissions.sh" \
    "export GITHUB_TOKEN=fake; export ORG=test; export REPO_ADMIN=owner-team; export REPO_PULL=read-team; export SKIP_ARCHIVED=true; export MOCK_REPOS_JSON='[{\"name\":\"repo-keep\",\"archived\":false},{\"name\":\"repo-old\",\"archived\":true}]';"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Applied pull to read-team on repo-keep"* ]]
  [[ "$output" == *"Applied admin to owner-team on repo-old"* ]]
  [[ "$output" != *"pull to read-team on repo-old"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-archive-old-repos
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-archive-old-repos: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-archive-old-repos/github-archive-old-repos.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-archive-old-repos: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-archive-old-repos/github-archive-old-repos.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-auto-repo-creation
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-auto-repo-creation: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-auto-repo-creation/github-auto-repo-creation.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-auto-repo-creation: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-auto-repo-creation/github-auto-repo-creation.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-auto-repo-creation: exits 1 when REPO_NAMES is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-auto-repo-creation/github-auto-repo-creation.sh" "export GITHUB_TOKEN=fake; export ORG=test; unset REPO_NAMES;"
  [ "$status" -eq 1 ]
}

@test "github-auto-repo-creation: exits 1 when REPO_OWNERS is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-auto-repo-creation/github-auto-repo-creation.sh" "export GITHUB_TOKEN=fake; export ORG=test; export REPO_NAMES=my-repo; unset REPO_OWNERS;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-close-archived-repo-security-alerts
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-close-archived-repo-security-alerts: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-close-archived-repo-security-alerts: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-close-archived-repo-security-alerts: exits 1 for unknown argument" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "unset GITHUB_TOKEN;" "--garbage"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown argument"* ]]
}

@test "github-close-archived-repo-security-alerts: exits 1 for invalid --type value" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "unset GITHUB_TOKEN;" "--type badtype"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid --type"* ]]
}

@test "github-close-archived-repo-security-alerts: --dry-run is recognised (fails at token check)" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "unset GITHUB_TOKEN;" "--dry-run"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown argument"* ]]
}

@test "github-close-archived-repo-security-alerts: exits 1 for invalid DEPENDABOT_REASON" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "export DEPENDABOT_REASON=bad-value; unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid DEPENDABOT_REASON"* ]]
}

@test "github-close-archived-repo-security-alerts: exits 1 for invalid SECRET_SCANNING_RESOLUTION" {
  _run_script "${REPO_ROOT}/org-admin/github-close-archived-repo-security-alerts/github-close-archived-repo-security-alerts.sh" "export SECRET_SCANNING_RESOLUTION=bad-value; unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid SECRET_SCANNING_RESOLUTION"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-enable-issues
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-enable-issues: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-enable-issues/github-enable-issues.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-enable-issues: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-enable-issues/github-enable-issues.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-enable-issues: --help exits 0" {
  _run_script "${REPO_ROOT}/org-admin/github-enable-issues/github-enable-issues.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-enable-issues: exits 1 for unknown argument" {
  _run_script "${REPO_ROOT}/org-admin/github-enable-issues/github-enable-issues.sh" "unset GITHUB_TOKEN;" "--garbage"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown argument"* ]]
}

@test "github-enable-issues: --dry-run is recognised (fails at token check)" {
  _run_script "${REPO_ROOT}/org-admin/github-enable-issues/github-enable-issues.sh" "unset GITHUB_TOKEN;" "--dry-run"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown argument"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-get-repo-list
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-get-repo-list: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-get-repo-list/github-get-repo-list.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-get-repo-list: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-get-repo-list/github-get-repo-list.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-import-repo
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-import-repo: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-import-repo/github-import-repo.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-import-repo: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-import-repo/github-import-repo.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-import-repo: exits 1 for non-GitHub GIT_URL_PREFIX" {
  # Needs to pass past require_env_var and validate_github_token before hitting the allowlist check
  _mock_curl_200
  run bash -c "
    export PATH='${MOCK_BIN}:${PATH}'
    export GITHUB_TOKEN=fake
    export ORG=test-org
    export OWNER_USERNAME=user
    export GIT_URL_PREFIX=https://evil.example.com
    export API_URL_PREFIX=https://api.github.com
    bash '${REPO_ROOT}/org-admin/github-import-repo/github-import-repo.sh' src dest
  "
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a recognised GitHub host"* ]]
}

@test "github-import-repo: accepts default GIT_URL_PREFIX (github.com)" {
  # Verify the allowlist itself passes for the default value — reaches git, not the guard
  _mock_curl_200
  run bash -c "
    export PATH='${MOCK_BIN}:${PATH}'
    export GITHUB_TOKEN=fake
    export ORG=test-org
    export OWNER_USERNAME=user
    export GIT_URL_PREFIX=https://github.com
    export API_URL_PREFIX=https://api.github.com
    bash '${REPO_ROOT}/org-admin/github-import-repo/github-import-repo.sh' src dest 2>&1 || true
  "
  [[ "$output" != *"not a recognised GitHub host"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-migrate-internal-repos-to-private
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-migrate-internal-repos-to-private: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-migrate-internal-repos-to-private/github-migrate-internal-repos-to-private.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-migrate-internal-repos-to-private: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-migrate-internal-repos-to-private/github-migrate-internal-repos-to-private.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# org-admin/github-repo-from-template
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-repo-from-template: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-repo-from-template/github-repo-from-template.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-repo-from-template: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-repo-from-template/github-repo-from-template.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-repo-from-template: exits 1 when TEMPLATE_REPO is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-repo-from-template/github-repo-from-template.sh" "export GITHUB_TOKEN=fake; export ORG=test; unset TEMPLATE_REPO;"
  [ "$status" -eq 1 ]
}

@test "github-repo-from-template: exits 1 when CD_USERNAME is not set" {
  _run_script "${REPO_ROOT}/org-admin/github-repo-from-template/github-repo-from-template.sh" "export GITHUB_TOKEN=fake; export ORG=test; export TEMPLATE_REPO=my-template; unset CD_USERNAME;"
  [ "$status" -eq 1 ]
}

@test "github-repo-from-template: exits 1 when CD_GITHUB_TOKEN is not set" {
  # CD_GITHUB_TOKEN is checked after validate_github_token — needs mocked curl
  _mock_curl_200
  run bash -c "
    export PATH='${MOCK_BIN}:${PATH}'
    export GITHUB_TOKEN=fake
    export ORG=test
    export TEMPLATE_REPO=my-template
    export CD_USERNAME=cduser
    export REPO_NAME=new-repo
    unset CD_GITHUB_TOKEN
    export API_URL_PREFIX=https://api.github.com
    bash '${REPO_ROOT}/org-admin/github-repo-from-template/github-repo-from-template.sh'
  "
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-add-enterprise-team-read-permissions
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-add-enterprise-team-read-permissions: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-add-enterprise-team-read-permissions/github-add-enterprise-team-read-permissions.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-add-enterprise-team-read-permissions: exits 1 when ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-add-enterprise-team-read-permissions/github-add-enterprise-team-read-permissions.sh" "export GITHUB_TOKEN=fake; unset ENTERPRISE;"
  [ "$status" -eq 1 ]
}

@test "github-add-enterprise-team-read-permissions: exits 1 when ENTERPRISE_TEAM_SLUG is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-add-enterprise-team-read-permissions/github-add-enterprise-team-read-permissions.sh" "export GITHUB_TOKEN=fake; export ENTERPRISE=my-ent; unset ENTERPRISE_TEAM_SLUG;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-dockerfile-discovery
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-dockerfile-discovery: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-dockerfile-discovery/github-dockerfile-discovery.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-get-consumed-licenses
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-get-consumed-licenses: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-get-consumed-licenses/github-get-consumed-licenses.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-get-consumed-licenses: exits 1 when ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-get-consumed-licenses/github-get-consumed-licenses.sh" "export GITHUB_TOKEN=fake; unset ENTERPRISE;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-get-audit-log-by-ip
# ═══════════════════════════════════════════════════════════════════════════════

AUDIT_IP_SCRIPT="${REPO_ROOT}/enterprise/github-get-audit-log-by-ip/github-get-audit-log-by-ip.sh"

@test "github-get-audit-log-by-ip: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${AUDIT_IP_SCRIPT}" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-get-audit-log-by-ip: exits 1 when ENTERPRISE is not set" {
  _run_script "${AUDIT_IP_SCRIPT}" "export GITHUB_TOKEN=fake; unset ENTERPRISE;"
  [ "$status" -eq 1 ]
}

@test "github-get-audit-log-by-ip: exits 1 when ACTOR_IP is not set" {
  _run_script "${AUDIT_IP_SCRIPT}" "export GITHUB_TOKEN=fake ENTERPRISE=my-ent; unset ACTOR_IP;"
  [ "$status" -eq 1 ]
}

@test "github-get-audit-log-by-ip: exits 1 when ACTOR_IP contains query characters" {
  _run_script "${AUDIT_IP_SCRIPT}" "export GITHUB_TOKEN=fake ENTERPRISE=my-ent ACTOR_IP='203.0.113.10&include=web';"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid ACTOR_IP"* ]]
}

@test "github-get-audit-log-by-ip: prints matching events as a JSON array" {
  _mock_curl_200
  export MOCK_CURL_BODY='[{"action":"repo.create","actor_ip":"203.0.113.10"}]'
  _run_script "${AUDIT_IP_SCRIPT}" "export GITHUB_TOKEN=fake ENTERPRISE=my-ent ACTOR_IP=203.0.113.10;"
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r '.[0].action')" = "repo.create" ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-get-public-repos
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-get-public-repos: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-get-public-repos/github-get-public-repos.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-install-enterprise-app
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-install-enterprise-app: exits 1 when ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-install-enterprise-app/github-install-enterprise-app.sh" "unset ENTERPRISE;"
  [ "$status" -eq 1 ]
}

@test "github-install-enterprise-app: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-install-enterprise-app/github-install-enterprise-app.sh" "export ENTERPRISE=my-ent; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-install-enterprise-app: exits 1 when INSTALLER_APP_CLIENT_ID is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-install-enterprise-app/github-install-enterprise-app.sh" "export ENTERPRISE=my-ent; export ORG=test; unset INSTALLER_APP_CLIENT_ID;"
  [ "$status" -eq 1 ]
}

@test "github-install-enterprise-app: exits 1 for unknown argument" {
  _run_script "${REPO_ROOT}/enterprise/github-install-enterprise-app/github-install-enterprise-app.sh" "unset ENTERPRISE;" "--garbage"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown option"* ]]
}

@test "github-install-enterprise-app: --help exits 0" {
  _run_script "${REPO_ROOT}/enterprise/github-install-enterprise-app/github-install-enterprise-app.sh" "" "--help"
  [ "$status" -eq 0 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-monthly-issues-report
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-monthly-issues-report: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-monthly-issues-report: exits 1 when ORG is not set" {
  _run_script "${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh" "export GITHUB_TOKEN=fake; unset ORG;"
  [ "$status" -eq 1 ]
}

@test "github-monthly-issues-report: exits 1 when REPO is not set" {
  _run_script "${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh" "export GITHUB_TOKEN=fake; export ORG=test; unset REPO;"
  [ "$status" -eq 1 ]
}

@test "github-monthly-issues-report: exits 1 when MONTH_START is not set" {
  _run_script "${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh" "export GITHUB_TOKEN=fake; export ORG=test; export REPO=my-repo; unset MONTH_START;"
  [ "$status" -eq 1 ]
}

@test "github-monthly-issues-report: exits 1 when MONTH_END is not set" {
  _run_script "${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh" "export GITHUB_TOKEN=fake; export ORG=test; export REPO=my-repo; export MONTH_START=2024-01-01; unset MONTH_END;"
  [ "$status" -eq 1 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-repo-permissions-report
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-repo-permissions-report: exits 1 when -r is not provided" {
  _run_script "${REPO_ROOT}/reporting/github-repo-permissions-report/github-repo-permissions-report.sh" "export GITHUB_TOKEN=fake;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Repository is required"* ]]
}

@test "github-repo-permissions-report: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-repo-permissions-report/github-repo-permissions-report.sh" "unset GITHUB_TOKEN;" "-r org/repo"
  [ "$status" -eq 1 ]
}

@test "github-repo-permissions-report: --help exits 0" {
  _run_script "${REPO_ROOT}/reporting/github-repo-permissions-report/github-repo-permissions-report.sh" "" "--help"
  [ "$status" -eq 0 ]
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-copilot-report
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-copilot-report: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-report/github-copilot-report.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
}

@test "github-copilot-report: --help exits 0" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-report/github-copilot-report.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-copilot-report: --no-budgets is recognised (fails at token check)" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-report/github-copilot-report.sh" "unset GITHUB_TOKEN;" "--no-budgets"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
}

@test "github-copilot-report: --no-jumpcloud is recognised (fails at token check)" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-report/github-copilot-report.sh" "unset GITHUB_TOKEN;" "--no-jumpcloud"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# personal/github-organize-stars
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-organize-stars: exits 1 when not authenticated (no token, no gh session)" {
  _run_script "${REPO_ROOT}/personal/github-organize-stars/github-organize-stars.sh" "unset GITHUB_TOKEN;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Not authenticated"* ]]
}

@test "github-organize-stars: --help exits 0" {
  _run_script "${REPO_ROOT}/personal/github-organize-stars/github-organize-stars.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-organize-stars: --dry-run is recognised (fails at auth check, not arg parse)" {
  _run_script "${REPO_ROOT}/personal/github-organize-stars/github-organize-stars.sh" "unset GITHUB_TOKEN;" "--dry-run"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-copilot-budget-advisor
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-copilot-budget-advisor: exits 1 when GITHUB_ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "export GITHUB_TOKEN=fake; unset GITHUB_ENTERPRISE;"
  [ "$status" -eq 1 ]
}

@test "github-copilot-budget-advisor: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "unset GITHUB_TOKEN; export GITHUB_ENTERPRISE=my-ent;"
  [ "$status" -eq 1 ]
}

@test "github-copilot-budget-advisor: --help exits 0" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-copilot-budget-advisor: unknown option exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent;" "--unknown-flag"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown option"* ]]
}

@test "github-copilot-budget-advisor: --days out of range exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "" "--days 99"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--days must be"* ]]
}

@test "github-copilot-budget-advisor: --days non-numeric exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "" "--days foo"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--days must be"* ]]
}

@test "github-copilot-budget-advisor: --days is recognised (fails at enterprise check, not arg parse)" {
  _run_script "${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh" "export GITHUB_TOKEN=fake; unset GITHUB_ENTERPRISE;" "--days 14"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
  [[ "$output" != *"--days must be"* ]]
}

_run_budget_advisor() {
  cp "${BATS_TEST_DIRNAME}/mock_curl_copilot_budget.sh" "$MOCK_BIN/curl"
  chmod +x "$MOCK_BIN/curl"
  export MOCK_CURL_BASE="${BATS_TEST_DIRNAME}/mock_curl.sh"
  export MOCK_BUDGETS="$1"
  export REPORT_DIR="${BATS_TEST_TMPDIR}/advisor reports"
  _run_script "${2:-${REPO_ROOT}/reporting/github-copilot-budget-advisor/github-copilot-budget-advisor.sh}" \
    "export GITHUB_TOKEN=fake GITHUB_ENTERPRISE=my-ent;" "--days 1"
}

_check_budget_report_in_chrome() {
  local html probe="${BATS_TEST_TMPDIR}/budget-contrast.html"
  html=$(< "$1")
  printf '%s\n' "${html%</body></html>}" '<script>
    const metadata = document.querySelector("time").parentElement;
    const rgb = color => color.match(/[\d.]+/g).map(Number);
    let surface = metadata;
    while (surface && getComputedStyle(surface).backgroundColor === "rgba(0, 0, 0, 0)") {
      surface = surface.parentElement;
    }
    const bg = rgb(getComputedStyle(surface).backgroundColor);
    const alpha = Number(getComputedStyle(metadata).opacity);
    const fg = rgb(getComputedStyle(metadata).color).map((value, i) => value * alpha + bg[i] * (1 - alpha));
    const luminance = color => color.reduce((sum, channel, i) => {
      const v = channel / 255;
      return sum + [0.2126, 0.7152, 0.0722][i] * (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
    }, 0);
    const levels = [luminance(fg), luminance(bg)];
    const ratio = (Math.max(...levels) + 0.05) / (Math.min(...levels) + 0.05);
    const root = document.documentElement;
    const overflow = root.scrollWidth > root.clientWidth;
    const result = root.clientWidth <= 520 && !overflow && ratio >= 4.5;
    document.body.textContent = `Readability ${result ? "PASS" : "FAIL"}: contrast=${ratio.toFixed(2)}:1 viewport=${root.clientWidth}px overflow=${overflow}`;
  </script></body></html>' > "$probe"
  run "$REPORT_TEST_CHROME" --headless --disable-background-networking --no-first-run \
    --user-data-dir="${BATS_TEST_TMPDIR}/chrome-profile" --window-size=500,850 \
    --dump-dom "file://${probe}"
  [ "$status" -eq 0 ]
  local result
  result=$(printf '%s\n' "$output" | grep -oE 'Readability (PASS|FAIL): contrast=[0-9.]+:1 viewport=[0-9]+px overflow=(true|false)') || {
    printf '%s\n' "$output"
    return 1
  }
  printf '%s\n' "$result"
  [[ "$result" == "Readability PASS:"* ]]
}

@test "github-copilot-budget-advisor: compares existing Universal and user budgets across pages" {
  _run_budget_advisor existing
  [ "$status" -eq 0 ]
  [[ "$output" == *'Current Universal budget: $60.00 per user'* ]]
  [[ "$output" == *'Suggested Universal budget: $40.00 per user  (4000 credits)'* ]]
  [[ "$output" == *"Edit the existing Universal budget"* ]]
  [[ "$output" != *'$900.00'* ]]
  [[ "$output" == *'COVERED: $75.00'* ]]
  [[ "$output" != *'$99.00'* ]]
  printf '%s\n' "$output" | grep -Eq '^  needs-raise +1200 +\$12\.00 +\$10\.00 +\$20\.00 +Update$'
  printf '%s\n' "$output" | grep -Eq '^  outlier +6500 +\$65\.00 +None +\$70\.00 +Create$'
  [[ "$output" != *$'\n  covered '* ]]
}

@test "github-copilot-budget-advisor: recommends creation when the API confirms no budgets" {
  _run_budget_advisor empty
  [ "$status" -eq 0 ]
  [[ "$output" == *"No active Universal budget found"* ]]
  [[ "$output" == *"No active user budgets found"* ]]
  [[ "$output" == *"Create a Universal budget"* ]]
  printf '%s\n' "$output" | grep -Eq '^  covered +5500 +\$55\.00 +None +\$60\.00 +Create$'
}

@test "github-copilot-budget-advisor: does not infer missing budgets if a page fails" {
  _run_budget_advisor unavailable
  [ "$status" -eq 0 ]
  [[ "$output" == *"Budget list page 2 is unavailable (404)"* ]]
  [[ "$output" == *"Could not verify existing AI credit budgets"* ]]
  [[ "$output" == *"Suggested Universal budget"* ]]
  [[ "$output" != *'Current Universal budget: $60.00'* ]]
  [[ "$output" != *"Create a Universal budget"* ]]
  [[ "$output" != *"Individual user budget suggestions"* ]]
  local html=("$REPORT_DIR"/copilot-budget-advisor-my-ent-*.html)
  [ "${#html[@]}" -eq 1 ]
  grep -Fq 'Existing budgets could not be verified' "${html[0]}"
  grep -Fq 'Suggested Universal budget</h3><p class="n">$40.00' "${html[0]}"
  ! grep -Eq 'Not configured|Recommended budget changes' "${html[0]}"
}

@test "github-copilot-budget-advisor: writes a self-contained branded HTML budget report" {
  export BRAND_NAME='Acme & Partners' BRAND_TITLE='Copilot <Budget> Review'
  export BRAND_COLOR='#123456' BRAND_PALETTE='#654321,#234567'
  export BRAND_FOOTER='Internal <review>'
  export BRAND_LOGO="${BATS_TEST_TMPDIR}/logo.svg" BRAND_CSS="${BATS_TEST_TMPDIR}/brand.css"
  printf '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>' > "$BRAND_LOGO"
  printf '%s\n' \
    '@import url("data:text/css,body%7B--test-brand-import%3A1%7D");' \
    ':root{--report-page:#fafafa}' \
    'header{color:#fff;background:#653fee linear-gradient(115deg,#4303a9,#653fee)}' \
    'header p{opacity:.85}' > "$BRAND_CSS"
  # Only ship the script and its shared runtime files into this test checkout.
  local snapshot="${BATS_TEST_TMPDIR}/snapshot"
  local advisor="reporting/github-copilot-budget-advisor"
  mkdir -p "$snapshot/$advisor" "$snapshot/lib"
  cp "${REPO_ROOT}/${advisor}/github-copilot-budget-advisor.sh" "$snapshot/$advisor/"
  cp "${REPO_ROOT}/lib/"{github-common.sh,github-report-branding.sh,github-report-theme.css} "$snapshot/lib/"
  _run_budget_advisor existing "${snapshot}/${advisor}/github-copilot-budget-advisor.sh"
  [ "$status" -eq 0 ]
  local html=("$REPORT_DIR"/copilot-budget-advisor-my-ent-*.html)
  [ "${#html[@]}" -eq 1 ]
  [[ "$output" == *"HTML report written: ${html[0]}"* ]]
  grep -Fq '<img class="logo" src="data:image/svg+xml;base64,' "${html[0]}"
  grep -Fq '<figure class="chart"><figcaption>' "${html[0]}"
  grep -Fq '<style>@import url("data:text/css,' "${html[0]}"
  grep -Fq 'Acme &amp; Partners' "${html[0]}"
  grep -Fq '<h1>Copilot &lt;Budget&gt; Review</h1>' "${html[0]}"
  grep -Fq 'Internal &lt;review&gt;' "${html[0]}"
  grep -Fq -- '--report-heading:#123456' "${html[0]}"
  grep -Fq 'background:#654321' "${html[0]}"
  grep -Fq -- '--report-page:#fafafa' "${html[0]}"
  awk '
    /<main>/ { in_main = 1 }
    /Look-back: 1 day \(/ { seen++; if (!in_main) in_banner = 1 }
    END { exit !(seen == 1 && !in_banner) }
  ' "${html[0]}"
  grep -Fq 'Current Universal budget</h3><p class="n">$60.00' "${html[0]}"
  grep -Fq 'Suggested Universal budget</h3><p class="n">$40.00' "${html[0]}"
  grep -Fq '<th scope="row">COVERED</th><td>$75.00</td>' "${html[0]}"
  grep -Fq '<th scope="row">needs-raise</th><td>1200</td><td>$12.00</td><td>$10.00</td><td>$20.00</td><td>Update</td>' "${html[0]}"
  grep -Fq '<th scope="row">outlier</th><td>6500</td><td>$65.00</td><td>None</td><td>$70.00</td><td>Create</td>' "${html[0]}"
  if [[ -n "${REPORT_TEST_CHROME:-}" ]]; then
    _check_budget_report_in_chrome "${html[0]}"
  fi
}

# ═══════════════════════════════════════════════════════════════════════════════
# reporting/github-enterprise-billing-report
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-enterprise-billing-report: exits 1 when GITHUB_ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; unset GITHUB_ENTERPRISE;"
  [ "$status" -eq 1 ]
}

@test "github-enterprise-billing-report: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "unset GITHUB_TOKEN; export GITHUB_ENTERPRISE=my-ent;"
  [ "$status" -eq 1 ]
}

@test "github-enterprise-billing-report: --help exits 0" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-enterprise-billing-report: unknown option exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent;" "--unknown-flag"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown option"* ]]
}

@test "github-enterprise-billing-report: MONTHS above 24 exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=25;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"MONTHS must be"* ]]
}

@test "github-enterprise-billing-report: non-numeric MONTHS exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=foo;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"MONTHS must be"* ]]
}

@test "github-enterprise-billing-report: --no-pdf is recognised (fails at token check, not arg parse)" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "unset GITHUB_TOKEN; export GITHUB_ENTERPRISE=my-ent;" "--no-pdf"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
}

@test "github-enterprise-billing-report: writes HTML and CSV with each billing product" {
  _mock_curl_200
  export MOCK_CURL_BODY='{"usageItems":[{"product":"actions","sku":"actions_linux","grossAmount":12.5,"discountAmount":2.5,"netAmount":10,"organizationName":"acme","repositoryName":"api"},{"product":"copilot","sku":"copilot_ai_credits","grossAmount":30,"discountAmount":0,"netAmount":30,"organizationName":"other"},{"product":"copilot","sku":"copilot_business","grossAmount":5,"discountAmount":0,"netAmount":5,"organizationName":""}]}'
  local dir="${BATS_TEST_TMPDIR}/reports"
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=2; export REPORT_DIR='${dir}';" "--no-pdf"
  [ "$status" -eq 0 ]
  html=$(ls "${dir}"/billing-report-my-ent-*.html)
  grep -q "actions" "${html}"
  grep -q "copilot" "${html}"
  grep -q "not available from the billing API" "${html}"
  grep -q "Top organizations" "${html}"
  grep -q 'acme/api</th><td>$10.00</td><td>$10.00</td><td>$20.00</td>' "${html}"
  grep -q '>copilot_business</th><td>$5.00</td><td>$5.00</td><td>$10.00</td>' "${html}"
  grep -q 'Linux runner minutes <small>actions_linux</small></th><td>$10.00</td><td>$10.00</td><td>$25.00</td><td>$5.00</td><td>$20.00</td>' "${html}"
  grep -q '<dt>Actions</dt><dd>Minutes on GitHub-hosted runners' "${html}"
  grep -q '"Actions"' "${dir}"/billing-report-my-ent-*.csv
}

@test "github-enterprise-billing-report: ORGS limits the top organizations" {
  _mock_curl_200
  export MOCK_CURL_BODY='{"usageItems":[{"product":"actions","sku":"actions_linux","grossAmount":10,"discountAmount":0,"netAmount":10,"organizationName":"acme"},{"product":"actions","sku":"actions_linux","grossAmount":5,"discountAmount":0,"netAmount":5,"organizationName":"other"}]}'
  local dir="${BATS_TEST_TMPDIR}/reports"
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=1; export ORGS=acme; export REPORT_DIR='${dir}';" "--no-pdf"
  [ "$status" -eq 0 ]
  html=$(ls "${dir}"/billing-report-my-ent-*.html)
  grep -q ">acme<" "${html}"
  ! grep -q ">other<" "${html}"
}

@test "github-enterprise-billing-report: invalid BRAND_COLOR exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export BRAND_COLOR=blue;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_COLOR must be"* ]]
}

@test "github-enterprise-billing-report: missing BRAND_LOGO file exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export BRAND_LOGO=/nonexistent/logo.png;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_LOGO file not found"* ]]
}

@test "github-enterprise-billing-report: invalid BRAND_PALETTE exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export BRAND_PALETTE='#0969da,red';"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_PALETTE must be"* ]]
}

@test "github-enterprise-billing-report: missing BRAND_CSS file exits 1" {
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export BRAND_CSS=/nonexistent/theme.css;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_CSS file not found"* ]]
}

@test "github-enterprise-billing-report: BRAND_CSS containing markup exits 1" {
  printf 'body{}</style><script>x</script>' > "${BATS_TEST_TMPDIR}/theme.css"
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export BRAND_CSS='${BATS_TEST_TMPDIR}/theme.css';"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_CSS must not contain markup"* ]]
}

@test "github-enterprise-billing-report: GHEC product is named, shows seats, and suppresses the missing-licence note" {
  _mock_curl_200
  export MOCK_CURL_BODY='{"usageItems":[{"product":"GHEC","sku":"ghec_licenses","grossAmount":31.5,"discountAmount":0,"netAmount":31.5,"netQuantity":1.5,"unitType":"user-months","pricePerUnit":21,"organizationName":""}]}'
  local dir="${BATS_TEST_TMPDIR}/reports"
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=1; export REPORT_DIR='${dir}';" "--no-pdf"
  [ "$status" -eq 0 ]
  ! grep -q "licence seats" "${dir}"/billing-report-my-ent-*.html
  grep -q '<dt>GitHub Enterprise Cloud</dt>' "${dir}"/billing-report-my-ent-*.html
  grep -q '>Enterprise Cloud user licences</th>' "${dir}"/billing-report-my-ent-*.html
  grep -q '<td>$31.50<small>1.5 seats × $21.00</small></td>' "${dir}"/billing-report-my-ent-*.html
  grep -q '"GitHub Enterprise Cloud"' "${dir}"/billing-report-my-ent-*.csv
}

@test "github-enterprise-billing-report: applies branding to the HTML" {
  _mock_curl_200
  export MOCK_CURL_BODY='{"usageItems":[{"product":"actions","sku":"actions_linux","grossAmount":12.5,"discountAmount":2.5,"netAmount":10}]}'
  local dir="${BATS_TEST_TMPDIR}/reports"
  printf '<svg xmlns="http://www.w3.org/2000/svg"/>' > "${BATS_TEST_TMPDIR}/logo.svg"
  jq -nr '"/*" + ("x" * 1048576) + "*/\n:root{--report-font-heading:Georgia;--report-page:#eef2f6}"' > "${BATS_TEST_TMPDIR}/theme.css"
  _run_script "${REPO_ROOT}/reporting/github-enterprise-billing-report/github-enterprise-billing-report.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent; export MONTHS=2; export REPORT_DIR='${dir}'; export BRAND_LOGO='${BATS_TEST_TMPDIR}/logo.svg'; export BRAND_NAME='Acme'; export BRAND_TITLE='Acme Corp spend'; export BRAND_COLOR='#0969da'; export BRAND_FOOTER='Prepared by Platform'; export BRAND_PALETTE='#abcdef,#123456'; export BRAND_CSS='${BATS_TEST_TMPDIR}/theme.css';" "--no-pdf"
  [ "$status" -eq 0 ]
  html=$(ls "${dir}"/billing-report-my-ent-*.html)
  grep -q "Acme Corp spend" "${html}"
  grep -q "#0969da" "${html}"
  grep -q "Prepared by Platform" "${html}"
  grep -q "data:image/svg+xml;base64," "${html}"
  grep -q ">Acme<" "${html}"
  grep -q "#abcdef" "${html}"
  grep -qF ':root{--report-font-heading:Georgia;--report-page:#eef2f6}' "${html}"
}

# ═══════════════════════════════════════════════════════════════════════════════
# enterprise/github-increase-copilot-user-budget
# ═══════════════════════════════════════════════════════════════════════════════

@test "github-increase-copilot-user-budget: exits 1 when GITHUB_ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_TOKEN=fake; unset GITHUB_ENTERPRISE;" "-u octocat"
  [ "$status" -eq 1 ]
}

@test "github-increase-copilot-user-budget: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "unset GITHUB_TOKEN; export GITHUB_ENTERPRISE=my-ent;" "-u octocat"
  [ "$status" -eq 1 ]
}

@test "github-increase-copilot-user-budget: --help exits 0" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "" "--help"
  [ "$status" -eq 0 ]
}

@test "github-increase-copilot-user-budget: unknown option exits 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_TOKEN=fake; export GITHUB_ENTERPRISE=my-ent;" "--unknown-flag"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown option"* ]]
}

@test "github-increase-copilot-user-budget: invalid user slug exits 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent;" "-u 'bad/user'"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid user"* ]]
}

@test "github-increase-copilot-user-budget: --increase non-numeric exits 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent;" "--increase abc"
  [ "$status" -eq 1 ]
  [[ "$output" == *"--increase must be"* ]]
}

@test "github-increase-copilot-user-budget: --increase and --amount together exit 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent;" "--increase 50 --amount 100"
  [ "$status" -eq 1 ]
  [[ "$output" == *"mutually exclusive"* ]]
}

@test "github-increase-copilot-user-budget: --expires bad format exits 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent;" "--expires 01/02/2099"
  [ "$status" -eq 1 ]
  [[ "$output" == *"YYYY-MM-DD"* ]]
}

@test "github-increase-copilot-user-budget: --expires past date exits 1" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent;" "--expires 2000-01-01"
  [ "$status" -eq 1 ]
  [[ "$output" == *"future date"* ]]
}

@test "github-increase-copilot-user-budget: --dry-run, --yes and --allow-decrease are recognised" {
  _run_script "${REPO_ROOT}/enterprise/github-increase-copilot-user-budget/github-increase-copilot-user-budget.sh" "export GITHUB_ENTERPRISE=my-ent; unset GITHUB_TOKEN;" "-u octocat --dry-run -y --allow-decrease"
  [ "$status" -eq 1 ]
  [[ "$output" != *"Unknown option"* ]]
}

# =============================================================================
# enterprise/github-deploy-key-inventory
# =============================================================================

@test "github-deploy-key-inventory: exits 1 when GITHUB_TOKEN is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "unset GITHUB_TOKEN; export ENTERPRISE=my-enterprise;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Please set GITHUB_TOKEN"* ]]
}

@test "github-deploy-key-inventory: exits 1 when ENTERPRISE is not set" {
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "export GITHUB_TOKEN=fake; unset ENTERPRISE;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Please set ENTERPRISE"* ]]
}

@test "github-deploy-key-inventory: rejects unknown arguments" {
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" "" "--unknown"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown argument"* ]]
}

@test "github-deploy-key-inventory: --help exits 0 without credentials" {
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "unset GITHUB_TOKEN ENTERPRISE;" "--help"
  [ "$status" -eq 0 ]
}

@test "github-deploy-key-inventory: rejects unsafe enterprise and API version" {
  local preamble
  for preamble in "export ENTERPRISE='../invalid';" "export ENTERPRISE=my-enterprise API_VERSION=invalid;" "export ENTERPRISE=my-enterprise STALE_DAYS=0;"; do
    _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
      "export GITHUB_TOKEN=fake; ${preamble}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Invalid"* ]]
  done
}

_run_deploy_inventory() {
  local scenario="$1"
  cp "${BATS_TEST_DIRNAME}/mock_curl_deploy_keys.sh" "${MOCK_BIN}/curl"
  chmod +x "${MOCK_BIN}/curl"
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "export GITHUB_TOKEN=fake ENTERPRISE=my-enterprise REPORT_DIR='${MOCK_BIN}/reports' MOCK_DEPLOY_SCENARIO='${scenario}';"
}

@test "github-deploy-key-inventory: exports native metadata and preserves false values" {
  _run_deploy_inventory normal
  [ "$status" -eq 0 ]
  local inventory coverage
  inventory=$(find "${MOCK_BIN}/reports" -name 'deploy_keys_*.csv')
  coverage=$(find "${MOCK_BIN}/reports" -name 'deploy_key_coverage_*.csv')
  grep -F '"my-enterprise","my-org","my-org/app",1,"CI, ""primary""","ssh-ed25519 BBBB","jane-doe","2026-01-02T00:00:00Z","2026-12-01T12:00:00Z",false,false,false' "${inventory}"
  grep -F '"my-org","my-org/no-keys","ok",0' "${coverage}"
}

@test "github-deploy-key-inventory: writes an escaped, branded HTML report" {
  cp "${BATS_TEST_DIRNAME}/mock_curl_deploy_keys.sh" "${MOCK_BIN}/curl"
  chmod +x "${MOCK_BIN}/curl"
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "export GITHUB_TOKEN=fake ENTERPRISE=my-enterprise REPORT_DIR='${MOCK_BIN}/reports' BRAND_NAME='Acme <Corp>' BRAND_COLOR='#123456';"
  [ "$status" -eq 0 ]
  local html
  html=$(find "${MOCK_BIN}/reports" -name 'deploy_keys_*.html')
  grep -F 'Acme &lt;Corp&gt;' "${html}"
  grep -F -- '--brand:#123456' "${html}"
  grep -F 'CI, &quot;primary&quot;' "${html}"
  grep -F 'class="rw">Read-write' "${html}"
  grep -F 'Used recently' "${html}"
}

@test "github-deploy-key-inventory: rejects invalid branding before API calls" {
  _run_script "${REPO_ROOT}/enterprise/github-deploy-key-inventory/github-deploy-key-inventory.sh" \
    "export GITHUB_TOKEN=fake ENTERPRISE=my-enterprise BRAND_COLOR=blue;"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_COLOR must be"* ]]
}

@test "github-deploy-key-inventory: paginates organizations repos and keys, retaining unknown metadata" {
  _run_deploy_inventory pagination
  [ "$status" -eq 0 ]
  local inventory coverage
  inventory=$(find "${MOCK_BIN}/reports" -name 'deploy_keys_*.csv')
  coverage=$(find "${MOCK_BIN}/reports" -name 'deploy_key_coverage_*.csv')
  [ "$(wc -l < "${coverage}" | tr -d ' ')" -eq 102 ]
  grep -F '"my-org","my-org/app","ok",102' "${coverage}"
  grep -F '"my-enterprise","my-org","my-org/app",101,"CI, ""primary"""' "${inventory}"
  grep -F '"my-enterprise","my-org","my-org/app",102,"line' "${inventory}"
  grep -F '"ssh-ed25519 CCCC","unknown","2026-01-03T00:00:00Z","unknown",true,true,"unknown"' "${inventory}"
}

@test "github-deploy-key-inventory: failed key listings are incomplete rather than empty" {
  local scenario coverage
  for scenario in forbidden missing invalid-status malformed wrong-shape; do
    _run_deploy_inventory "${scenario}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Inventory is incomplete"* ]]
    coverage=$(find "${MOCK_BIN}/reports" -name 'deploy_key_coverage_*.csv' | head -1)
    grep -F '"my-org","my-org/app","error_listing_keys",""' "${coverage}"
    grep -F '"my-org","my-org/no-keys","ok",0' "${coverage}"
  done
}

@test "github-deploy-key-inventory: failed organization listings publish incomplete coverage" {
  _run_deploy_inventory org-error
  [ "$status" -eq 1 ]
  local coverage
  coverage=$(find "${MOCK_BIN}/reports" -name 'deploy_key_coverage_*.csv')
  grep -F '"my-org","","error_listing_repositories",""' "${coverage}"
}

@test "github-deploy-key-inventory: GraphQL fallback stays enterprise scoped" {
  _run_deploy_inventory graphql
  [ "$status" -eq 0 ]
  [[ "$output" == *"trying GraphQL"* ]]
  _run_deploy_inventory denied
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cannot discover enterprise organizations"* ]]
}

@test "github-deploy-key-inventory: GraphQL pagination rejects partial and malformed discovery" {
  _run_deploy_inventory graphql-pagination
  [ "$status" -eq 0 ]
  [[ "$output" == *"Scanning organization: org-1"* ]]
  local scenario
  for scenario in graphql-partial graphql-malformed; do
    _run_deploy_inventory "${scenario}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Cannot discover enterprise organizations"* ]]
    [[ "$output" != *"Scanning organization"* ]]
  done
}
