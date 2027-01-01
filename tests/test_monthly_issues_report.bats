#!/usr/bin/env bats

REPO_ROOT="${BATS_TEST_DIRNAME}/.."
SCRIPT="${REPO_ROOT}/reporting/github-monthly-issues-report/github-monthly-issues-report.sh"

setup() {
  WORK_DIR="$(mktemp -d)"
  mkdir -p "${WORK_DIR}/bin"
  cp "${BATS_TEST_DIRNAME}/mock_curl_monthly.sh" "${WORK_DIR}/bin/curl"
  chmod +x "${WORK_DIR}/bin/curl"
  export PATH="${WORK_DIR}/bin:${PATH}"
  export GITHUB_TOKEN=fake ORG=test REPO=sample
  export MONTH_START=2025-01-01 MONTH_END=2025-01-31
  export API_URL_PREFIX=https://api.github.com
  export REPORT_DIR="${WORK_DIR}/reports"
  export MOCK_CURL_LOG="${WORK_DIR}/curl.log"
  export MOCK_ISSUES_PAGE1='[]' MOCK_ISSUES_PAGE2='[]' MOCK_ISSUES_NEXT=''
  export MOCK_TIMELINE_1_PAGE1='[]' MOCK_TIMELINE_1_PAGE2='[]' MOCK_TIMELINE_1_NEXT=''
  export MOCK_TIMELINE_2_PAGE1='[]'
  export GH_API_RATE_LIMIT_SLEEP=0 GH_API_ERROR_SLEEP=0
}

teardown() {
  rm -rf "${WORK_DIR}"
}

_report_file() {
  printf '%s\n' "${REPORT_DIR}"/issues-report-*.html
}

@test "monthly report includes the whole end date, excludes PRs and out-of-range issues" {
  export MOCK_ISSUES_PAGE1='[
    {"number":1,"created_at":"2025-01-31T23:59:59Z","title":"late issue","html_url":"https://github.com/test/sample/issues/1","user":{"login":"alice"}},
    {"number":4,"created_at":"2025-01-01T00:00:00Z","title":"start boundary","html_url":"https://github.com/test/sample/issues/4","user":{"login":"start-author"}},
    {"number":2,"created_at":"2025-01-31T23:30:00Z","title":"pull request","html_url":"https://github.com/test/sample/pull/2","user":{"login":"pr-author"},"pull_request":{"url":"https://api.github.com/repos/test/sample/pulls/2"}},
    {"number":3,"created_at":"2025-02-01T00:00:00Z","title":"next month","html_url":"https://github.com/test/sample/issues/3","user":{"login":"feb-author"}}
  ]'
  export MOCK_TIMELINE_1_PAGE1='[{"event":"labeled","label":{"name":"Linked [AC]"},"actor":{"login":"triager"}}]'

  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  [ -f "$(_report_file)" ]
  grep -q '<!doctype html>' "$(_report_file)"
  grep -q 'Issues: 2' "$(_report_file)"
  grep -q 'alice' "$(_report_file)"
  grep -q 'start-author' "$(_report_file)"
  grep -q 'triager' "$(_report_file)"
  ! grep -q 'pr-author\|feb-author' "$(_report_file)"
}

@test "monthly report follows pagination for issue and timeline endpoints" {
  export MOCK_ISSUES_PAGE1='[{"number":1,"created_at":"2025-01-15T12:00:00Z","title":"first","html_url":"https://github.com/test/sample/issues/1","user":{"login":"alice"}}]'
  export MOCK_ISSUES_PAGE2='[{"number":2,"created_at":"2025-01-20T12:00:00Z","title":"second","html_url":"https://github.com/test/sample/issues/2","user":{"login":"bob"}}]'
  export MOCK_ISSUES_NEXT='https://api.github.com/repos/test/sample/issues?state=all&labels=Linked%20%5BAC%5D&per_page=100&page=2'
  export MOCK_TIMELINE_1_PAGE1='[{"event":"labeled","created_at":"2025-01-20T12:00:00Z","label":{"name":"Linked [AC]"},"actor":{"login":"page-one-newest-triager"}}]'
  export MOCK_TIMELINE_1_NEXT='https://api.github.com/repos/test/sample/issues/1/timeline?per_page=100&page=2'
  export MOCK_TIMELINE_1_PAGE2='[{"event":"labeled","created_at":"2025-01-10T12:00:00Z","label":{"name":"Linked [AC]"},"actor":{"login":"page-two-older-triager"}}]'
  export MOCK_TIMELINE_2_PAGE1='[{"event":"labeled","label":{"name":"Linked [AC]"},"actor":{"login":"other-triager"}}]'

  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q 'Issues: 2' "$(_report_file)"
  grep -q 'alice' "$(_report_file)"
  grep -q 'bob' "$(_report_file)"
  grep -q 'page-one-newest-triager' "$(_report_file)"
  ! grep -q 'page-two-older-triager' "$(_report_file)"
  grep -q 'other-triager' "$(_report_file)"
  grep -q 'page=2' "$MOCK_CURL_LOG"
}

@test "monthly report escapes login text and URI-encodes profile links" {
  export MOCK_ISSUES_PAGE1='[{"number":1,"created_at":"2025-01-15T12:00:00Z","title":"test","html_url":"https://github.com/test/sample/issues/1","user":{"login":"author<name>"}}]'
  export MOCK_TIMELINE_1_PAGE1='[{"event":"labeled","created_at":"2025-01-16T12:00:00Z","label":{"name":"Linked [AC]"},"actor":{"login":"labeler&name"}}]'

  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q 'author&lt;name&gt;' "$(_report_file)"
  grep -q 'href="https://github.com/author%3Cname%3E"' "$(_report_file)"
  grep -q 'labeler&amp;name' "$(_report_file)"
  grep -q 'href="https://github.com/labeler%26name"' "$(_report_file)"
  ! grep -q '<script\|<img' "$(_report_file)"
}

@test "monthly report creates empty tables when there are no matching issues" {
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q 'Issues: 0' "$(_report_file)"
  grep -q 'No matching issues' "$(_report_file)"
  grep -q '</html>' "$(_report_file)"
}

@test "monthly report rejects impossible dates" {
  export MONTH_START=2025-02-30
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"valid calendar date"* ]]
}

@test "monthly report rejects an end date before the start date" {
  export MONTH_START=2025-02-01 MONTH_END=2025-01-31
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be on or after MONTH_START"* ]]
}
