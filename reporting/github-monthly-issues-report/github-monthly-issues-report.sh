#!/usr/bin/env bash
# =============================================================================
# github-monthly-issues-report.sh
#
# Generates a complete HTML report for issues created in a date range that
# currently carry the "Linked [AC]" label, grouped by author and most recent
# matching labeler. Pull requests are excluded.
#
# Usage:
#   export GITHUB_TOKEN=ghp_yourtoken
#   export ORG=my-org
#   export REPO=my-repo
#   export MONTH_START=2025-01-01
#   export MONTH_END=2025-01-31
#   ./github-monthly-issues-report.sh
#
# Environment variables:
#   GITHUB_TOKEN    Required. Token with Issues: read (classic PATs may use repo)
#   ORG             Required. GitHub organization name
#   REPO            Required. Repository name
#   MONTH_START     Required. Start of reporting period (YYYY-MM-DD)
#   MONTH_END       Required. End of reporting period (YYYY-MM-DD)
#   REPORT_DIR      Optional. Output directory (default: ./reports)
#   API_URL_PREFIX  Optional. GitHub API base URL (default: https://api.github.com)
#
# Requirements:
#   - curl
#   - jq
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/github-common.sh
source "${SCRIPT_DIR}/../../lib/github-common.sh"

### GLOBAL VARIABLES
GITHUB_TOKEN=${GITHUB_TOKEN:-''}
ORG=${ORG:-''}
REPO=${REPO:-''}
API_URL_PREFIX=${API_URL_PREFIX:-'https://api.github.com'}
GIT_URL_PREFIX=${GIT_URL_PREFIX:-'https://github.com'}
MONTH_START=${MONTH_START:-''}
MONTH_END=${MONTH_END:-''}
REPORT_DIR="${REPORT_DIR:-./reports}"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
OUTPUT_FILE="${REPORT_DIR}/issues-report-${TIMESTAMP}.html"

require_env_var GITHUB_TOKEN "GitHub token"
require_env_var ORG "GitHub organization"
require_env_var REPO "GitHub repository"
require_env_var MONTH_START "Month start date (YYYY-MM-DD)"
require_env_var MONTH_END "Month end date (YYYY-MM-DD)"
require_command jq
validate_github_token

valid_iso_date() {
  local candidate="$1"
  local normalized
  if is_bsd_date; then
    normalized=$(date -j -u -f "%Y-%m-%d" "${candidate}" +%Y-%m-%d 2>/dev/null) || return 1
  else
    normalized=$(date -u -d "${candidate}" +%Y-%m-%d 2>/dev/null) || return 1
  fi
  [[ "${normalized}" == "${candidate}" ]]
}

# Validate exact calendar dates and chronological order.
if ! [[ "${MONTH_START}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! valid_iso_date "${MONTH_START}"; then
  err "MONTH_START must be a valid calendar date in YYYY-MM-DD format, got: ${MONTH_START}"
fi
if ! [[ "${MONTH_END}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || ! valid_iso_date "${MONTH_END}"; then
  err "MONTH_END must be a valid calendar date in YYYY-MM-DD format, got: ${MONTH_END}"
fi
if [[ "${MONTH_END}" < "${MONTH_START}" ]]; then
  err "MONTH_END must be on or after MONTH_START"
fi

ISSUES_TEMP=$(mktemp)
trap 'rm -f "${ISSUES_TEMP}"' EXIT
mkdir -p "${REPORT_DIR}"

repo_issues () {
  local issue_list issue_payload issue_number issue_author issue_title issue_url
  local timeline_events issue_labeled_by

  issue_list=$(gh_api_paginate \
    "/repos/${ORG}/${REPO}/issues?state=all&labels=Linked%20%5BAC%5D&per_page=100" \
    '.[]') || err "Could not fetch repository issues"

  while IFS= read -r issue_payload; do
    [ -z "${issue_payload}" ] && continue
    if ! jq -e --arg start "${MONTH_START}" --arg end "${MONTH_END}" \
      '.pull_request == null and (.created_at[0:10] >= $start and .created_at[0:10] <= $end)' \
      <<< "${issue_payload}" > /dev/null; then
      continue
    fi

    issue_number=$(jq -r '.number' <<< "${issue_payload}")
    issue_author=$(jq -r '.user.login // "Unknown"' <<< "${issue_payload}")
    issue_title=$(jq -r '.title // ""' <<< "${issue_payload}")
    issue_url=$(jq -r '.html_url // ""' <<< "${issue_payload}")

    timeline_events=$(gh_api_paginate \
      "/repos/${ORG}/${REPO}/issues/${issue_number}/timeline?per_page=100" \
      '.[] | select(.event == "labeled" and .label.name == "Linked [AC]")') \
      || err "Could not fetch timeline for issue #${issue_number}"
    issue_labeled_by=$(printf '%s\n' "${timeline_events}" | jq -sr \
      '[.[]] | sort_by(.created_at) | last.actor.login // "Unknown"')

    jq -n \
      --arg author "${issue_author}" \
      --arg title "${issue_title}" \
      --arg url "${issue_url}" \
      --arg contrib "${issue_labeled_by}" \
      '{"author":$author,"title":$title,"issue_url":$url,"contributor":$contrib}' \
      >> "${ISSUES_TEMP}"
  done <<< "${issue_list}"
}

table_rows () {
  local field="$1"
  local issue_count
  issue_count=$(jq -s 'length' "${ISSUES_TEMP}")
  if [[ "${issue_count}" -eq 0 ]]; then
    printf '<tr><td colspan="2">No matching issues</td></tr>\n'
    return 0
  fi

  jq -sr --arg field "${field}" '
    map(.[$field] // "Unknown")
    | group_by(.)
    | map({login:.[0],count:length})
    | sort_by(-.count, .login)
    | .[]
    | "<tr><td><a href=\"https://github.com/" + (.login | @uri) + "\">" + (.login | @html) + "</a></td><td>" + (.count | tostring) + "</td></tr>"
  ' "${ISSUES_TEMP}"
}

write_report () {
  local issue_count escaped_repo
  issue_count=$(jq -s 'length' "${ISSUES_TEMP}")
  escaped_repo=$(jq -nr --arg org "${ORG}" --arg repo "${REPO}" '($org + "/" + $repo) | @html')

  {
    printf '%s\n' '<!doctype html>' '<html lang="en">' '<head>'
    printf '%s\n' '  <meta charset="utf-8">' '  <meta name="viewport" content="width=device-width, initial-scale=1">'
    printf '  <title>Monthly issue report — %s</title>\n' "${escaped_repo}"
    printf '%s\n' '</head>' '<body>'
    printf '  <h1>Monthly issue report for %s</h1>\n' "${escaped_repo}"
    printf '  <p>Period: %s through %s · Label: <code>Linked [AC]</code> · Issues: %s</p>\n' \
      "${MONTH_START}" "${MONTH_END}" "${issue_count}"
    printf '%s\n' '  <h2>Issues by author</h2>' '  <table>' '    <thead><tr><th>Author</th><th>Issue count</th></tr></thead>' '    <tbody>'
    table_rows author
    printf '%s\n' '    </tbody>' '  </table>' '  <h2>Issues by labeler</h2>' '  <table>' '    <thead><tr><th>Labeler</th><th>Issue count</th></tr></thead>' '    <tbody>'
    table_rows contributor
    printf '%s\n' '    </tbody>' '  </table>' '</body>' '</html>'
  } > "${OUTPUT_FILE}"
}

repo_issues
write_report
