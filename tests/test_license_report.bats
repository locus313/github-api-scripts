#!/usr/bin/env bats

REPO_ROOT="${BATS_TEST_DIRNAME}/.."
SCRIPT="${REPO_ROOT}/reporting/github-enterprise-license-report/github-enterprise-license-report.sh"

setup() {
  WORK_DIR="$(mktemp -d)"
  mkdir "${WORK_DIR}/bin"
  cp "${BATS_TEST_DIRNAME}/mock_curl_licenses.sh" "${WORK_DIR}/bin/curl"
  cp "${BATS_TEST_DIRNAME}/mock_az_directory.sh" "${WORK_DIR}/bin/az"
  chmod +x "${WORK_DIR}/bin/curl" "${WORK_DIR}/bin/az"
  export PATH="${WORK_DIR}/bin:${PATH}"
  export GITHUB_TOKEN=fake GITHUB_ENTERPRISE=my-enterprise BILLING_MONTH=2026-11
  export REPORT_DIR="${WORK_DIR}/reports"
  unset MOCK_LICENSE_CODE MOCK_LICENSE_BODY MOCK_SECURITY_CODE MOCK_SECURITY_BODY
  unset MOCK_CODE_CODE MOCK_SECRET_CODE MOCK_BILLING_CODE MOCK_BILLING_BODY
  unset UPN_DOMAIN ENTRA_TENANT JUMPCLOUD_API_KEY MOCK_AZ_LOGGED_IN MOCK_AZ_TOKEN_FAIL
  unset MOCK_DIRECTORY_FAIL MOCK_DIRECTORY_BODY MOCK_LICENSE_PAGE2_BODY MOCK_LICENSE_PAGE2_CODE
  unset MOCK_SECURITY_PAGE2_BODY MOCK_SECURITY_PAGE2_CODE
  unset BRAND_LOGO BRAND_NAME BRAND_TITLE BRAND_COLOR BRAND_FOOTER BRAND_PALETTE BRAND_CSS
}

teardown() {
  rm -rf "${WORK_DIR}"
}

_report() {
  jq "$@" "${REPORT_DIR}"/license-report-*.json
}

@test "license report: uses global totals, not paginated details or prorated billing quantities" {
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.enterprise_licenses == {consumed:123,purchased:150}
    and .security_licenses.advanced_security.active_committers == 10
    and .billing.usageItems[0].netQuantity == 100.5
    and .billing.usageItems[0].netAmount == 2000
    and .billing.month == "2026-11"
    and .pricing.contract_rates == "unconfirmed"
    and .pricing.invoice_frequency == "unconfirmed"'
  [[ "$output" == *"Enterprise licenses in use: 123"* ]]
  [[ "$output" == *"Unit prices do not establish invoice frequency"* ]]
}

@test "license report: uses only API unit prices without requested or public-price comparisons" {
  export MOCK_BILLING_BODY='{"usageItems":[{"product":"GHEC","sku":"ghec_licenses","unitType":"user-months","pricePerUnit":22.5,"netQuantity":1,"grossAmount":22.5,"discountAmount":0,"netAmount":22.5},{"product":"Advanced Security","sku":"ghas_licenses","unitType":"user-months","pricePerUnit":47.5,"netQuantity":1,"grossAmount":47.5,"discountAmount":0,"netAmount":47.5}]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '(.billing.usageItems | map(.pricePerUnit)) == [22.5,47.5]
    and (.pricing | has("requested_monthly_rates_usd") or has("public_list_prices") | not)'
  grep -q '<td>22.5</td>' "${REPORT_DIR}"/license-report-*.html
  grep -q '<td>47.5</td>' "${REPORT_DIR}"/license-report-*.html
  [[ "$output" == *"GHEC | ghec_licenses | 22.5 | user-months"* ]]
  [[ "$output" == *"Advanced Security | ghas_licenses | 47.5 | user-months"* ]]
  run grep -Ei 'requested|public.?list|annual equivalents|assumed rates' \
    "${REPORT_DIR}"/license-report-*.html "${REPORT_DIR}"/license-report-*.txt
  [ "$status" -eq 1 ]
}

@test "license report: detects standalone Security products without adding their seats" {
  export MOCK_SECURITY_CODE=422 MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.license_counts_complete
    and .security_licenses.code_security.active_committers == 8
    and .security_licenses.secret_protection.active_committers == 9
    and (.security_licenses | has("advanced_security") | not)
    and .department_breakdown.products.code_security.departments[0] == {department:"Engineering",licenses:1}
    and .department_breakdown.products.secret_protection.departments[0] == {department:"Finance",licenses:1}'
}

@test "license report: unavailable Security is unknown, saves partial report and exits 1" {
  export MOCK_SECURITY_CODE=404 MOCK_CODE_CODE=404 MOCK_SECRET_CODE=422
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  _report -e '(.license_counts_complete | not)
    and .security_licenses.code_security.active_committers == null
    and .security_licenses.secret_protection.http_status == 422'
  [[ "$output" == *"UNKNOWN"* ]]
  grep -q 'Partial license data' "${REPORT_DIR}"/license-report-*.html
  grep -q '<p class="n">Unavailable</p>' "${REPORT_DIR}"/license-report-*.html
}

@test "license report: unavailable billing preserves counts and flags missing evidence" {
  export MOCK_BILLING_CODE=404
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.billing.status == "unavailable" and .billing.usageItems == null
    and .enterprise_licenses.consumed == 123'
  [[ "$output" == *"consult your invoice or contract"* ]]
  grep -q 'Billing evidence unavailable' "${REPORT_DIR}"/license-report-*.html
}

@test "license report: zero seats and empty billing are not missing fields" {
  export MOCK_LICENSE_BODY='{"total_seats_consumed":0,"total_seats_purchased":0,"users":[]}'
  export MOCK_SECURITY_BODY='{"total_advanced_security_committers":0,"repositories":[]}'
  export MOCK_BILLING_BODY='{"usageItems":[]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.enterprise_licenses.consumed == 0
    and .security_licenses.advanced_security.active_committers == 0
    and .billing.usageItems == []'
  grep -q 'No licenses in use' "${REPORT_DIR}"/license-report-*.html
  grep -q 'This does not establish zero cost' "${REPORT_DIR}"/license-report-*.html
}

@test "license report: creates self-contained HTML with matching department counts and billing evidence" {
  export MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  local html_files=("${REPORT_DIR}"/license-report-*.html)
  [ "${#html_files[@]}" -eq 1 ]
  local html="${html_files[0]}"
  [ -s "${html}" ]
  grep -q '<tr><th scope="row">Engineering</th><td>1</td><td>1</td></tr>' "${html}"
  grep -q '<td>123</td><td>10</td>' "${html}"
  grep -q '<svg role="img"' "${html}"
  grep -q '<code>ghec_licenses</code>' "${html}"
  grep -q 'API-reported pricing' "${html}"
  run grep -E '<script|<link|<iframe|<img' "${html}"
  [ "$status" -eq 1 ]
}

@test "license report: HTML escapes directory departments and billing labels" {
  export MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com
  export MOCK_DIRECTORY_BODY='{"value":[{"department":"R&D <Platform> \"Ops\""}]}'
  export MOCK_BILLING_BODY='{"usageItems":[{"product":"ghec <img src=x>","sku":"licenses</td><script>alert(1)</script>","unitType":"user-months","pricePerUnit":21,"netQuantity":1,"grossAmount":21,"discountAmount":0,"netAmount":21}]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  local html_files=("${REPORT_DIR}"/license-report-*.html)
  local html="${html_files[0]}"
  grep -q 'R&amp;D &lt;Platform&gt; &quot;Ops&quot;' "${html}"
  grep -q 'ghec &lt;img src=x&gt;' "${html}"
  grep -q 'licenses&lt;/td&gt;&lt;script&gt;alert(1)&lt;/script&gt;' "${html}"
  run grep -E '<script|<img' "${html}"
  [ "$status" -eq 1 ]
}

@test "license report: applies all billing-compatible branding options only to HTML" {
  export MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com
  export BRAND_LOGO="${WORK_DIR}/logo path.svg" BRAND_CSS="${WORK_DIR}/theme.css"
  export BRAND_NAME='Acme <Platform> & "Ops"' BRAND_TITLE='License <Review>'
  export BRAND_COLOR='#654321' BRAND_FOOTER='Prepared <Finance>'
  export BRAND_PALETTE='#123456,#abcdef'
  printf '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32"><rect width="32" height="32" fill="#654321"/></svg>' > "${BRAND_LOGO}"
  printf 'header{border-top:5px solid var(--brand)}' > "${BRAND_CSS}"
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  local html_files=("${REPORT_DIR}"/license-report-*.html)
  local html="${html_files[0]}"
  grep -q '<h1>License &lt;Review&gt;</h1>' "${html}"
  grep -q 'Acme &lt;Platform&gt; &amp; &quot;Ops&quot;' "${html}"
  grep -q 'Prepared &lt;Finance&gt;' "${html}"
  grep -q "data:image/svg+xml;base64,$(base64 < "${BRAND_LOGO}" | tr -d '\n')" "${html}"
  grep -qF ':root{--brand:#654321;--report-heading:#654321}' "${html}"
  grep -q 'fill="#123456"' "${html}"
  grep -q 'fill="#abcdef"' "${html}"
  grep -qF '<style>header{border-top:5px solid var(--brand)}</style>' "${html}"
  run grep -E 'Acme|License &lt;Review|Prepared' "${REPORT_DIR}"/*.json "${REPORT_DIR}"/*.txt
  [ "$status" -eq 1 ]
}

@test "license report: BRAND_COLOR supplies the first chart color without a custom palette" {
  export MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com BRAND_COLOR='#654321'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q 'fill="#654321"' "${REPORT_DIR}"/license-report-*.html
  grep -q 'fill="#1a7f37"' "${REPORT_DIR}"/license-report-*.html
}

@test "license report: embeds large font stylesheets without command-line size limits" {
  export BRAND_CSS="${WORK_DIR}/fonts.css"
  jq -nr '"/*" + ("x" * 1048576) + "*/\n:root{--report-page:#eef2f6}"' > "${BRAND_CSS}"
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -qF ':root{--report-page:#eef2f6}</style>' "${REPORT_DIR}"/license-report-*.html
  _report -e '.enterprise_licenses.consumed == 123 and .security_licenses.advanced_security.active_committers == 10'
}

@test "license report: rejects invalid branding colors and missing assets before API calls" {
  export MOCK_LICENSE_CODE=500
  local setting
  for setting in 'BRAND_COLOR=blue' 'BRAND_PALETTE=#123456,red' \
    "BRAND_LOGO=${WORK_DIR}/missing.svg" "BRAND_CSS=${WORK_DIR}/missing.css"; do
    run env "${setting}" bash "${SCRIPT}"
    [ "$status" -eq 1 ]
    [[ "$output" == *"${setting%%=*}"* ]]
    [ ! -d "${REPORT_DIR}" ]
  done
}

@test "license report: rejects stylesheet markup before API calls" {
  export MOCK_LICENSE_CODE=500 BRAND_CSS="${WORK_DIR}/theme.css"
  printf 'body{}</style><script>alert(1)</script>' > "${BRAND_CSS}"
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_CSS must not contain markup"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: rejects unsupported logo formats before API calls" {
  export MOCK_LICENSE_CODE=500 BRAND_LOGO="${WORK_DIR}/logo.txt"
  printf 'logo' > "${BRAND_LOGO}"
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"BRAND_LOGO must be a .png, .jpg, .gif or .svg file"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: rejects missing Enterprise totals and unavailable Enterprise endpoint" {
  export MOCK_LICENSE_BODY='{}'
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid Enterprise license totals response"* ]]
  export MOCK_LICENSE_CODE=404
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Enterprise license totals unavailable"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: rejects missing Security totals instead of reporting zero" {
  export MOCK_SECURITY_BODY='{"repositories":[]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid advanced_security license totals response"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: rejects malformed billing evidence instead of confirming rates" {
  export MOCK_BILLING_BODY='{"usageItems":[{"product":"ghec"}]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Invalid billing summary response"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: groups Entra departments using verified emails and managed-user UPN fallback" {
  export MOCK_AZ_LOGGED_IN=true UPN_DOMAIN=example.com
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown as $b | $b.provider == "entra"
    and $b.lookup_errors == 0
    and $b.products.enterprise.departments == [
      {department:"Engineering",licenses:1},{department:"Finance",licenses:1},
      {department:"Unattributed",licenses:121}]
    and $b.products.advanced_security.departments == [
      {department:"Engineering",licenses:1},{department:"Finance",licenses:1},
      {department:"Unattributed",licenses:8}]
    and all($b.products[]; ([.departments[].licenses] | add) == .total)'
  [[ "$output" == *"Engineering | 1 | 1"* ]]
  run grep -E 'alice_example|alice@example.com|bob_example|fake-graph-token' "${REPORT_DIR}"/*
  [ "$status" -eq 1 ]
}

@test "license report: retries a non-matching verified email using the configured Entra UPN domain" {
  export MOCK_AZ_LOGGED_IN=true
  export MOCK_LICENSE_BODY='{"total_seats_consumed":1,"total_seats_purchased":1,"users":[{"github_com_login":"alice_example","github_com_verified_domain_emails":["alice.alias@source.example.net"]}]}'
  export MOCK_SECURITY_BODY='{"total_advanced_security_committers":1,"repositories":[{"advanced_security_committers_breakdown":[{"user_login":"alice_example"}]}]}'
  run bash "${SCRIPT}" --upn-domain example.com
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown.products as $p |
    $p.enterprise.departments == [{department:"Engineering",licenses:1}]
    and $p.advanced_security.departments == [{department:"Engineering",licenses:1}]'
  _report -e '.department_breakdown.lookup_outcomes.matched == 1
    and .department_breakdown.upn_fallback_matches == 1'
}

@test "license report: JumpCloud takes priority and can be disabled in favor of Entra" {
  export MOCK_AZ_LOGGED_IN=true JUMPCLOUD_API_KEY=fake UPN_DOMAIN=example.com
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown.provider == "jumpcloud"
    and .department_breakdown.products.enterprise.departments[0].department == "Engineering"'
  run bash "${SCRIPT}" --no-jumpcloud
  [ "$status" -eq 0 ]
  [[ "$output" == *"Directory: entra"* ]]
}

@test "license report: directory failures and no matches remain Unknown without losing seats" {
  export MOCK_AZ_LOGGED_IN=true MOCK_DIRECTORY_FAIL=true UPN_DOMAIN=example.com
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown.lookup_errors == 2
    and .department_breakdown.products.enterprise.departments[0] == {department:"Unknown",licenses:2}'
  [[ "$output" == *"lookup failed"* ]]
  unset MOCK_DIRECTORY_FAIL
  export MOCK_DIRECTORY_BODY='{"value":[]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Unknown | 2 | 2"* ]]
  [[ "$output" == *"Entra UPN domain may differ from the email domain"* ]]
  _report -e '.department_breakdown.lookup_outcomes.not_found == 2'
}

@test "license report: disabled directories make no provider queries and report Unknown" {
  export JUMPCLOUD_API_KEY=fake MOCK_AZ_LOGGED_IN=true MOCK_DIRECTORY_FAIL=true
  run bash "${SCRIPT}" --no-entra --no-jumpcloud
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown.provider == "none"
    and .department_breakdown.lookup_errors == 0
    and .department_breakdown.products.enterprise.departments[0] == {department:"Unknown",licenses:2}'
}

@test "license report: missing Graph access disables enrichment with an explicit warning" {
  export MOCK_AZ_LOGGED_IN=true MOCK_AZ_TOKEN_FAIL=true MOCK_DIRECTORY_FAIL=true
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Could not get a Graph token"* ]]
  _report -e '.department_breakdown.provider == "none"
    and .department_breakdown.products.enterprise.departments[0] == {department:"Unknown",licenses:2}'
}

@test "license report: fetches later license and repository pages and deduplicates committers" {
  export MOCK_AZ_LOGGED_IN=true
  MOCK_LICENSE_BODY="$(jq -cn '{total_seats_consumed:101,total_seats_purchased:150,
    users:[range(100) | {github_com_login:("user" + tostring)}]}')"
  export MOCK_LICENSE_BODY
  export MOCK_LICENSE_PAGE2_BODY='{"total_seats_consumed":101,"users":[{"github_com_login":"alice_example","github_com_verified_domain_emails":["alice@example.com"]}]}'
  MOCK_SECURITY_BODY="$(jq -cn '{total_advanced_security_committers:2,
    repositories:[range(100) | {advanced_security_committers_breakdown:[{user_login:"USER0"}]}]}')"
  export MOCK_SECURITY_BODY
  export MOCK_SECURITY_PAGE2_BODY='{"total_advanced_security_committers":2,"repositories":[{"advanced_security_committers_breakdown":[{"user_login":"alice_example"},{"user_login":"user0"}]}]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 0 ]
  _report -e '.department_breakdown.products as $p |
    $p.enterprise.unattributed == 0
    and $p.enterprise.departments == [{department:"Engineering",licenses:1},{department:"Unknown",licenses:100}]
    and $p.advanced_security.departments == [{department:"Engineering",licenses:1},{department:"Unknown",licenses:1}]'
}

@test "license report: missing subsequent pages fail rather than undercount departments" {
  MOCK_LICENSE_BODY="$(jq -cn '{total_seats_consumed:101,total_seats_purchased:150,
    users:[range(100) | {github_com_login:("user" + tostring)}]}')"
  export MOCK_LICENSE_BODY
  export MOCK_LICENSE_PAGE2_CODE=404
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Enterprise license page 2 unavailable"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "license report: inconsistent snapshot details fail rather than fabricate reconciled counts" {
  export MOCK_LICENSE_BODY='{"total_seats_consumed":1,"total_seats_purchased":150,"users":[{"github_com_login":"alice"},{"github_com_login":"bob"}]}'
  run bash "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"License details exceed total for enterprise"* ]]
  [ ! -d "${REPORT_DIR}" ]
}

@test "directory helper: preserves Copilot fields for Graph and JumpCloud array responses" {
  export MOCK_DIRECTORY_BODY='[{"department":"Engineering","firstname":"Jane","lastname":"Doe","jobTitle":"Developer","email":"jane.doe@example.com"}]'
  run bash -c 'source "$1/lib/github-common.sh"; source "$1/lib/github-directory.sh";
    JUMPCLOUD_ENABLED=true; JUMPCLOUD_API_KEY=fake; enrich_user_info jane.doe@example.com' _ "${REPO_ROOT}"
  [ "$status" -eq 0 ]
  printf '%s' "$output" | jq -e '.department == "Engineering" and .displayName == "Jane Doe"
    and .jobTitle == "Developer" and .mail == "jane.doe@example.com"'
  unset MOCK_DIRECTORY_BODY
  run bash -c 'source "$1/lib/github-common.sh"; source "$1/lib/github-directory.sh";
    ENTRA_ENABLED=true; GRAPH_TOKEN=fake; enrich_user_info alice@example.com bob@example.com' _ "${REPO_ROOT}"
  [ "$status" -eq 0 ]
  printf '%s' "$output" | jq -e '.department == "Engineering" and .displayName == "Example User"
    and .jobTitle == "Developer" and .mail == "example@example.com" and .lookup_source == "primary"'
}

@test "directory helper: malformed and ambiguous directory results explicitly remain Unknown" {
  export MOCK_DIRECTORY_BODY='{"value":[{"department":"Engineering"},{"department":"Finance"}]}'
  run bash -c 'source "$1/lib/github-common.sh"; source "$1/lib/github-directory.sh";
    ENTRA_ENABLED=true; GRAPH_TOKEN=fake; enrich_user_info alice@example.com bob@example.com' _ "${REPO_ROOT}"
  [ "$status" -eq 0 ]
  [[ "$output" == *"matched multiple users"* ]]
  [[ "$output" == *'"department":"Unknown"'* ]]
  [[ "$output" == *'"lookup_source":"primary"'* ]]
  export MOCK_DIRECTORY_BODY='{}'
  run bash -c 'source "$1/lib/github-common.sh"; source "$1/lib/github-directory.sh";
    ENTRA_ENABLED=true; GRAPH_TOKEN=fake; enrich_user_info alice@example.com' _ "${REPO_ROOT}"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Invalid Microsoft Graph response"* ]]
}
