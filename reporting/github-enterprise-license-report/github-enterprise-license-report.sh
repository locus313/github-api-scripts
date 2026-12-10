#!/usr/bin/env bash
# =============================================================================
# github-enterprise-license-report.sh
#
# Reports whole-enterprise license consumption, Security active committers, and
# available billing evidence, grouped by Entra ID or JumpCloud department.
# Writes self-contained HTML, JSON, and text summaries without individual identities.
# Unit prices come from the billing API; invoice frequency remains unconfirmed.
#
# Usage:
#   export GITHUB_TOKEN=ghp_yourtoken
#   export GITHUB_ENTERPRISE=my-enterprise
#   ./github-enterprise-license-report.sh
#
# Options:
#   -e, --enterprise SLUG  Enterprise slug (overrides GITHUB_ENTERPRISE)
#   -d, --upn-domain DOM   Fallback email domain (overrides UPN_DOMAIN)
#   --entra-tenant ID     Entra tenant (overrides ENTRA_TENANT)
#   --no-entra            Disable Entra enrichment
#   --no-jumpcloud        Disable JumpCloud enrichment
#   -h, --help            Show usage
#
# Environment variables:
#   GITHUB_TOKEN       Required. Classic PAT with read:enterprise and
#                      manage_billing:enterprise scopes; enterprise admin
#   GITHUB_ENTERPRISE  Required. GitHub Enterprise slug
#   BILLING_MONTH      Optional. YYYY-MM (default: previous calendar month)
#   REPORT_DIR         Optional. Output directory (default: ./reports)
#   API_URL_PREFIX     Optional. API base URL (default: https://api.github.com)
#   UPN_DOMAIN         Optional. Actual directory UPN domain for fallback after
#                      missing/unmatched email; may differ from the mail domain.
#                      Strips the final underscore suffix from managed logins
#   ENTRA_TENANT       Optional. Entra tenant; discovered from UPN_DOMAIN or
#                      defaults to the active az tenant
#   JUMPCLOUD_API_KEY  Optional. JumpCloud admin API key; takes priority over Entra
#   BRAND_LOGO        Optional. Path to a PNG, JPEG, GIF, or SVG logo, embedded
#   BRAND_NAME        Optional. Wordmark text above the title
#   BRAND_TITLE       Optional. HTML title (default: Enterprise license report)
#   BRAND_COLOR       Optional. Hex heading and first chart color, e.g. #0969da
#   BRAND_FOOTER      Optional. Extra HTML footer text
#   BRAND_PALETTE     Optional. Comma-separated hex colors replacing chart colors
#   BRAND_CSS         Optional. Path to CSS applied after default styles;
#                     BRAND_COLOR is exposed as --brand
#
# Requirements:
#   - bash 4+
#   - curl
#   - jq
#   - date, mkdir, mktemp, rm, mv, cat
#   - az (optional; az login with Graph User.Read.All for Entra enrichment)
#   - base64, tr (when BRAND_LOGO is set)
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/github-common.sh
source "${SCRIPT_DIR}/../../lib/github-common.sh"
# shellcheck source=../../lib/github-directory.sh
source "${SCRIPT_DIR}/../../lib/github-directory.sh"
# shellcheck source=../../lib/github-report-branding.sh
source "${SCRIPT_DIR}/../../lib/github-report-branding.sh"

GITHUB_TOKEN=${GITHUB_TOKEN:-''}
GITHUB_ENTERPRISE=${GITHUB_ENTERPRISE:-''}
BILLING_MONTH=${BILLING_MONTH:-''}
REPORT_DIR=${REPORT_DIR:-./reports}
API_URL_PREFIX=${API_URL_PREFIX:-https://api.github.com}
UPN_DOMAIN=${UPN_DOMAIN:-''}
ENTRA_TENANT=${ENTRA_TENANT:-''}
JUMPCLOUD_API_KEY=${JUMPCLOUD_API_KEY:-''}
NO_ENTRA=false
NO_JUMPCLOUD=false

usage() {
  printf '%s\n' \
    'Usage: github-enterprise-license-report.sh [options]' \
    'Required: GITHUB_ENTERPRISE, GITHUB_TOKEN (or an active gh auth session).' \
    'Optional: BILLING_MONTH=YYYY-MM, REPORT_DIR=./reports, API_URL_PREFIX.' \
    'Output: self-contained HTML, JSON, and text reports in REPORT_DIR.' \
    'HTML branding (same options as the billing report):' \
    '  BRAND_LOGO        Path to a PNG, JPEG, GIF, or SVG logo to embed' \
    '  BRAND_NAME        Wordmark text above the title' \
    '  BRAND_TITLE       Report title (default: Enterprise license report)' \
    '  BRAND_COLOR       Hex heading and first chart color, e.g. #0969da' \
    '  BRAND_FOOTER      Extra footer text' \
    '  BRAND_PALETTE     Comma-separated hex chart colors' \
    '  BRAND_CSS         CSS file applied after default styles; exposes --brand' \
    'Directory: JUMPCLOUD_API_KEY takes priority; otherwise uses az login.' \
    '  -e, --enterprise SLUG  Override GITHUB_ENTERPRISE' \
    '  -d, --upn-domain DOM   Override UPN_DOMAIN for fallback email lookup' \
    '      --entra-tenant ID  Override ENTRA_TENANT' \
    '      --no-entra         Skip Entra lookup' \
    '      --no-jumpcloud     Skip JumpCloud lookup' \
    '  -h, --help             Show usage' \
    'Reports the whole enterprise, grouped by department; does not filter organizations.'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -e|--enterprise|-d|--upn-domain|--entra-tenant)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || err "$1 requires a value"
      case "$1" in
        -e|--enterprise) GITHUB_ENTERPRISE="$2" ;;
        -d|--upn-domain) UPN_DOMAIN="$2" ;;
        --entra-tenant) ENTRA_TENANT="$2" ;;
      esac
      shift 2
      ;;
    --no-entra) NO_ENTRA=true; shift ;;
    --no-jumpcloud) NO_JUMPCLOUD=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) err "Unknown option: $1" ;;
  esac
done

require_env_var GITHUB_TOKEN
require_env_var GITHUB_ENTERPRISE
validate_slug "${GITHUB_ENTERPRISE}" GITHUB_ENTERPRISE
require_command curl
require_command jq
[[ -z "${UPN_DOMAIN}" || "${UPN_DOMAIN}" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]] \
  || err "UPN_DOMAIN must be a domain name"
if [[ -z "${BILLING_MONTH}" ]]; then
  YEAR=$(date +%Y)
  MONTH=$((10#$(date +%m) - 1))
  if (( MONTH == 0 )); then
    YEAR=$((YEAR - 1))
    MONTH=12
  fi
  printf -v BILLING_MONTH '%04d-%02d' "${YEAR}" "${MONTH}"
fi
[[ "${BILLING_MONTH}" =~ ^[1-9][0-9]{3}-(0[1-9]|1[0-2])$ ]] \
  || err "BILLING_MONTH must be YYYY-MM with a month from 01 to 12"
prepare_report_branding
validate_github_token bearer

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT
BASE="/enterprises/${GITHUB_ENTERPRISE}"

LICENSES=$(gh_api "${BASE}/consumed-licenses?per_page=100&page=1") \
  || err "Could not fetch Enterprise license totals"
[[ "${LICENSES}" != "__404__" && "${LICENSES}" != "__422__" ]] \
  || err "Enterprise license totals unavailable (${LICENSES}); check access and enterprise slug"
jq -e '
  def count: type == "number" and . >= 0 and . == floor;
  (.total_seats_consumed | count) and (.total_seats_purchased | count)
' <<< "${LICENSES}" > /dev/null || err "Invalid Enterprise license totals response"
jq '{consumed: .total_seats_consumed, purchased: .total_seats_purchased}' \
  <<< "${LICENSES}" > "${WORK_DIR}/enterprise.json"

SEAT_TOTAL=$(jq '.total_seats_consumed' <<< "${LICENSES}")
PAGE=1
: > "${WORK_DIR}/users.ndjson"
while true; do
  jq -e --argjson total "${SEAT_TOTAL}" '
    .total_seats_consumed == $total and (.users | type == "array")
    and all(.users[]; type == "object")
  ' <<< "${LICENSES}" > /dev/null || err "Invalid or changed Enterprise license details; rerun the report"
  jq -c '.users[] | {
    login: ((.github_com_login // "") | ascii_downcase),
    email: (.github_com_verified_domain_emails[0] // "")
  }' <<< "${LICENSES}" >> "${WORK_DIR}/users.ndjson"
  [[ "$(jq '.users | length' <<< "${LICENSES}")" -eq 100 ]] || break
  PAGE=$((PAGE + 1))
  LICENSES=$(gh_api "${BASE}/consumed-licenses?per_page=100&page=${PAGE}") \
    || err "Could not fetch Enterprise license page ${PAGE}"
  [[ "${LICENSES}" != "__404__" && "${LICENSES}" != "__422__" ]] \
    || err "Enterprise license page ${PAGE} unavailable"
done
jq -s 'to_entries | map(.value + {
  key: (if .value.login != "" then "github:" + .value.login else "anonymous:" + (.key | tostring) end)
}) | group_by(.key) | map(sort_by(.email == "") | .[0])' \
  "${WORK_DIR}/users.ndjson" > "${WORK_DIR}/users.json"

fetch_security() {
  local product="$1" query='per_page=100' response first page=1
  [[ "${product}" == "advanced_security" ]] || query+="&advanced_security_product=${product}"
  response=$(gh_api "${BASE}/settings/billing/advanced-security?${query}&page=1") \
    || err "Could not fetch ${product} license totals"
  case "${response}" in
    __404__|__422__)
      jq -n --arg status "${response}" \
        '{status: "unavailable", http_status: ($status | gsub("_"; "") | tonumber),
          active_committers: null, purchased: null}'
      return
      ;;
  esac
  jq -e '
    def count: type == "number" and . >= 0 and . == floor;
    (.total_advanced_security_committers | count)
    and (.purchased_advanced_security_committers | . == null or count)
  ' <<< "${response}" > /dev/null || err "Invalid ${product} license totals response"
  jq '{status: "available", active_committers: .total_advanced_security_committers,
    purchased: .purchased_advanced_security_committers}' <<< "${response}"
  first=$(jq '.total_advanced_security_committers' <<< "${response}")
  : > "${WORK_DIR}/${product}-logins.ndjson"
  while true; do
    jq -e --argjson total "${first}" '
      .total_advanced_security_committers == $total and (.repositories | type == "array")
      and all(.repositories[]; (.advanced_security_committers_breakdown | type == "array"))
    ' <<< "${response}" > /dev/null || err "Invalid or changed ${product} committer details; rerun the report"
    jq -c '.repositories[].advanced_security_committers_breakdown[]
      | .user_login | select(type == "string" and . != "") | ascii_downcase' \
      <<< "${response}" >> "${WORK_DIR}/${product}-logins.ndjson"
    [[ "$(jq '.repositories | length' <<< "${response}")" -eq 100 ]] || break
    page=$((page + 1))
    response=$(gh_api "${BASE}/settings/billing/advanced-security?${query}&page=${page}") \
      || err "Could not fetch ${product} committer page ${page}"
    [[ "${response}" != "__404__" && "${response}" != "__422__" ]] \
      || err "${product} committer page ${page} unavailable"
  done
}

fetch_security advanced_security > "${WORK_DIR}/security.json"
SECURITY_COMPLETE=true
if jq -e '.status == "available"' "${WORK_DIR}/security.json" > /dev/null; then
  jq '{advanced_security: .}' "${WORK_DIR}/security.json" > "${WORK_DIR}/products.json"
else
  print_warning "Bundled Security totals unavailable; checking standalone products." >&2
  fetch_security code_security > "${WORK_DIR}/code.json"
  fetch_security secret_protection > "${WORK_DIR}/secret.json"
  jq -n --slurpfile code "${WORK_DIR}/code.json" --slurpfile secret "${WORK_DIR}/secret.json" \
    '{code_security: $code[0], secret_protection: $secret[0]}' > "${WORK_DIR}/products.json"
  if ! jq -e 'all(.[]; .status == "available")' "${WORK_DIR}/products.json" > /dev/null; then
    SECURITY_COMPLETE=false
    print_warning "Security totals are incomplete. Unavailable does not mean zero or unlicensed; check the plan and token permissions." >&2
  fi
fi

initialize_directory
DIRECTORY_PROVIDER=none
[[ "${ENTRA_ENABLED}" != true ]] || DIRECTORY_PROVIDER=entra
[[ "${JUMPCLOUD_ENABLED}" != true ]] || DIRECTORY_PROVIDER=jumpcloud
jq -c '.[] + {product:"enterprise"}' "${WORK_DIR}/users.json" > "${WORK_DIR}/members.ndjson"
for product in advanced_security code_security secret_protection; do
  [[ -f "${WORK_DIR}/${product}-logins.ndjson" ]] || continue
  # The same committer can appear in many repositories and organizations.
  jq -sc --arg product "${product}" 'unique[] | {
    product:$product, key:("github:" + .), login:., email:""
  }' "${WORK_DIR}/${product}-logins.ndjson" >> "${WORK_DIR}/members.ndjson"
done
jq -s 'unique_by([.product, .key])' "${WORK_DIR}/members.ndjson" > "${WORK_DIR}/members.json"
jq -c 'group_by(.key)[] | sort_by(.email == "") | .[0]' \
  "${WORK_DIR}/members.json" > "${WORK_DIR}/identities.ndjson"
: > "${WORK_DIR}/departments.ndjson"
while IFS= read -r identity; do
  login=$(jq -r '.login' <<< "${identity}")
  lookup=$(jq -r '.email' <<< "${identity}")
  fallback_upn=""
  if [[ -n "${login}" && -n "${UPN_DOMAIN}" ]]; then
    fallback_upn=$(derive_upn "${login}" "${UPN_DOMAIN}")
  fi
  if [[ -z "${lookup}" && -n "${login}" ]]; then
    lookup=$(derive_upn "${login}" "${UPN_DOMAIN}")
  fi
  if [[ "${DIRECTORY_PROVIDER}" == none ]]; then
    info=$(directory_unknown disabled)
  else
    info=$(enrich_user_info "${lookup}" "${fallback_upn}")
  fi
  jq -c --argjson identity "${identity}" \
    '{key:$identity.key, department, lookup_status, lookup_source}' <<< "${info}" >> "${WORK_DIR}/departments.ndjson"
done < "${WORK_DIR}/identities.ndjson"

jq -n --arg provider "${DIRECTORY_PROVIDER}" \
  --slurpfile seats "${WORK_DIR}/enterprise.json" \
  --slurpfile security "${WORK_DIR}/products.json" \
  --slurpfile members "${WORK_DIR}/members.json" \
  --slurpfile directory "${WORK_DIR}/departments.ndjson" '
  ($directory | map({key:.key,value:.department}) | from_entries) as $departments
  | ({enterprise:$seats[0].consumed} + ($security[0] | map_values(.active_committers))) as $totals
  | {
    provider:$provider,
    lookup_errors: ([$directory[] | select(.lookup_status == "error" or .lookup_status == "ambiguous")] | length),
    lookup_outcomes: ($directory | group_by(.lookup_status)
      | map({key:.[0].lookup_status,value:length}) | from_entries),
    upn_fallback_matches: ([$directory[] | select(.lookup_source == "upn_fallback" and .lookup_status == "matched")] | length),
    products: ($totals | to_entries | map(
      .key as $product | .value as $total
      | [$members[0][] | select(.product == $product)] as $users
      | {key:$product,value:(
        if $total == null then {total:null,unattributed:null,departments:null}
        elif ($users | length) > $total then error("License details exceed total for " + $product + "; rerun the report")
        else {
          total:$total, unattributed:($total - ($users | length)),
          departments: (
            [$users[] | $departments[.key] // "Unknown"]
            | group_by(.) | map({department:.[0],licenses:length})
          ) + (if ($users | length) < $total then
            [{department:"Unattributed",licenses:($total - ($users | length))}] else [] end)
        } end)}
    ) | from_entries)
  }' > "${WORK_DIR}/breakdown.json" || err "Could not reconcile department license counts"
if jq -e 'any(.products[]; (.unattributed // 0) > 0)' "${WORK_DIR}/breakdown.json" > /dev/null; then
  print_warning "Some licenses have no attributable user detail; see Unattributed in the department breakdown." >&2
fi
if jq -e '(.lookup_outcomes.not_found // 0) > 0' "${WORK_DIR}/breakdown.json" > /dev/null; then
  print_warning "Some GitHub identities did not match the directory. Verify --upn-domain; the Entra UPN domain may differ from the email domain." >&2
fi

BILLING=$(gh_api "${BASE}/settings/billing/usage/summary?year=${BILLING_MONTH%-*}&month=$((10#${BILLING_MONTH#*-}))" \
  --api-version 2026-03-10) || err "Could not fetch billing evidence"
case "${BILLING}" in
  __404__|__422__)
    print_warning "Billing evidence unavailable for ${BILLING_MONTH} (${BILLING}); consult your invoice or contract." >&2
    printf '%s\n' '{"status":"unavailable","usageItems":null}' > "${WORK_DIR}/billing.json"
    ;;
  *)
    jq -e '
      (.usageItems | type == "array") and all(.usageItems[];
        (.product | type == "string") and (.sku | type == "string")
        and (.unitType | type == "string") and (.pricePerUnit | type == "number")
        and (.netQuantity | type == "number") and (.netAmount | type == "number")
        and (.grossAmount | type == "number") and (.discountAmount | type == "number"))
    ' <<< "${BILLING}" > /dev/null || err "Invalid billing summary response"
    jq '{status: "available", usageItems}' <<< "${BILLING}" > "${WORK_DIR}/billing.json"
    ;;
esac

GENERATED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
jq -n --arg enterprise "${GITHUB_ENTERPRISE}" --arg generated_at "${GENERATED_AT}" \
  --arg month "${BILLING_MONTH}" --argjson complete "${SECURITY_COMPLETE}" \
  --slurpfile seats "${WORK_DIR}/enterprise.json" \
  --slurpfile security "${WORK_DIR}/products.json" \
  --slurpfile departments "${WORK_DIR}/breakdown.json" \
  --slurpfile billing "${WORK_DIR}/billing.json" '
  {
    enterprise: $enterprise, scope: "whole enterprise", generated_at: $generated_at,
    license_counts_complete: $complete, enterprise_licenses: $seats[0],
    security_licenses: $security[0], department_breakdown: $departments[0],
    billing: ($billing[0] + {month: $month}),
    pricing: {
      contract_rates: "unconfirmed", invoice_frequency: "unconfirmed",
      note: "Prices are taken from the billing API for the reporting month. Unit prices do not establish invoice frequency. Consult the contract or invoice for payment terms."
    },
    notes: [
      "Enterprise totals may include connected GitHub Enterprise Server and Visual Studio subscription users; do not multiply all seats by one price.",
      "Security counts are unique active committers per product. Do not sum repositories or standalone products into one license count.",
      "Unknown means no department match; Unattributed reconciles license totals not represented by user detail. Individual identities are not saved.",
      "Departments reflect the current directory. Historical billing remains enterprise-wide, not a department invoice.",
      "License counts are current snapshots; billing is historical and quantities may be prorated. Missing billing rows do not mean zero cost."
    ]
  }' > "${WORK_DIR}/report.json"

jq -r '
  "Enterprise license report: \(.enterprise)",
  "Scope: \(.scope) | Snapshot: \(.generated_at)",
  "Enterprise licenses in use: \(.enterprise_licenses.consumed)",
  "Enterprise licenses purchased: \(.enterprise_licenses.purchased)",
  (.security_licenses | to_entries[] |
    "\(.key) active committers: \(.value.active_committers // "UNKNOWN") | purchased: \(.value.purchased // "not reported") | \(.value.status)"),
  "",
  "Department breakdown | Directory: \(.department_breakdown.provider) | Lookup errors: \(.department_breakdown.lookup_errors)",
  "Directory identities: matched \(.department_breakdown.lookup_outcomes.matched // 0) | not found \(.department_breakdown.lookup_outcomes.not_found // 0) | no identity \(.department_breakdown.lookup_outcomes.no_identity // 0) | UPN fallback matches \(.department_breakdown.upn_fallback_matches)",
  (.department_breakdown.products as $products | ($products | keys) as $columns |
    (["Department"] + $columns | join(" | ")),
    (([$products[].departments[]?.department] | unique)[] as $department |
      ([$department] + [$columns[] as $product |
        if $products[$product].total == null then "UNKNOWN"
        else ([$products[$product].departments[] | select(.department == $department) | .licenses] | add // 0 | tostring)
        end] | join(" | "))),
    (["TOTAL"] + [$columns[] | $products[.].total // "UNKNOWN" | tostring] | join(" | "))),
  "",
  "Billing evidence for \(.billing.month): \(.billing.status)",
  "Product | SKU | API unit price | Unit | Net quantity | Gross | Discount | Net amount",
  ((.billing.usageItems // [])[] |
    select((.product + " " + .sku) | test("ghec|ghas|enterprise|security|secret"; "i")) |
    "\(.product) | \(.sku) | \(.pricePerUnit) | \(.unitType) | \(.netQuantity) | \(.grossAmount) | \(.discountAmount) | \(.netAmount)"),
  "Full billing summary is retained in the JSON report, including unrecognized SKUs.",
  "",
  .pricing.note, (.notes[])
' "${WORK_DIR}/report.json" > "${WORK_DIR}/report.txt"

JQ_HTML='
def esc: tostring | @html;
def pname: {
  enterprise:"Enterprise", advanced_security:"Advanced Security",
  code_security:"Code Security", secret_protection:"Secret Protection"
}[.] // .;
def count: if . == null then "Unavailable" else tostring end;
def rounded: (. * 100 | round) / 100;
. as $report
| .department_breakdown as $coverage
| $coverage.products as $products
| (["enterprise"] + ($products | keys | map(select(. != "enterprise")))) as $columns
| def color($product):
    if ($palette | length) > 0 then $palette[($columns | index($product)) % ($palette | length)]
    elif $product == "enterprise" and $color != "" then $color
    else {enterprise:"#0969da", advanced_security:"#1a7f37",
          code_security:"#8250df", secret_protection:"#bf3989"}[$product] end;
  (if $heading == "" then "Enterprise license report" else $heading end) as $title
| ([$products[].departments[]?.department] | unique
    | sort_by(. == "Unknown" or . == "Unattributed", .)) as $departments
| [.billing.usageItems[]? | select((.product + " " + .sku)
    | test("ghec|ghas|enterprise|security|secret"; "i"))] as $billing
| def chart($product):
    $products[$product] as $data
    | "<figure class=\"report-chart-frame\"><figcaption>\($product | pname | esc)</figcaption>"
    + (if $data.total == null then "<p class=\"note\">License data unavailable, not zero.</p>"
       elif ($data.departments | length) == 0 then "<p>No licenses in use.</p>"
       else
         ($data.departments | sort_by(.department == "Unknown" or .department == "Unattributed", -.licenses, .department)) as $rows
         | ([$rows[].licenses, 1] | max) as $max
         | "<svg role=\"img\" class=\"report-chart\" aria-labelledby=\"\($product | esc)-title \($product | esc)-desc\" viewBox=\"0 0 520 \(($rows | length) * 28 + 16)\" xmlns=\"http://www.w3.org/2000/svg\">"
         + "<title id=\"\($product | esc)-title\">\($product | pname | esc) licenses by department</title>"
         + "<desc id=\"\($product | esc)-desc\">Each bar shows one department. Exact counts and full department names appear in the table below. Products are counted separately.</desc>"
         + ([$rows | to_entries[] | .value as $row | (.key * 28 + 8) as $y
             | ($row.licenses / $max * 230) as $width
             | "<g><title>\($row.department | esc): \($row.licenses)</title>"
             + "<text class=\"report-chart-label\" x=\"0\" y=\"\($y + 14)\">\((if ($row.department | length) > 32 then $row.department[:29] + "..." else $row.department end) | esc)</text>"
             + "<rect class=\"report-chart-bar\(if $row.department == "Unknown" or $row.department == "Unattributed" then " report-chart-unresolved" else "" end)\" x=\"240\" y=\"\($y)\" width=\"\($width)\" height=\"20\" rx=\"3\" fill=\"\(if $row.department == "Unknown" or $row.department == "Unattributed" then "#6e7781" else color($product) end)\"/>"
             + "<text class=\"report-chart-value\" x=\"\(240 + $width + 6)\" y=\"\($y + 14)\">\($row.licenses)</text></g>"
           ] | join(""))
         + "</svg>"
       end) + "</figure>";

[
  "<!DOCTYPE html>",
  "<html lang=\"en\" class=\"report report--license\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
  "<title>\($title | esc): \(.enterprise | esc)</title>",
  "<style>",
  ":root{color-scheme:light;--brand:#0969da}*{box-sizing:border-box}body{font-family:system-ui,-apple-system,BlinkMacSystemFont,Segoe UI,sans-serif;max-width:1100px;margin:2rem auto;padding:0 1.25rem;color:#1f2328;background:#fff;line-height:1.5}h1{font-size:2rem;line-height:1.2;margin:.4rem 0}h2{font-size:1.35rem;margin:0 0 .75rem}h3{font-size:1rem}a{color:var(--brand)}header{border-bottom:3px solid var(--brand);padding-bottom:1.25rem}header p{margin:.4rem 0}.eyebrow{font-size:.75rem;font-weight:650;letter-spacing:.14em;text-transform:uppercase;color:#59636e}.muted{color:#59636e;font-size:.85rem}nav{display:flex;flex-wrap:wrap;gap:.5rem 1.25rem;margin:1rem 0}section{margin:2rem 0}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:1rem}.card{border:1px solid #d0d7de;border-radius:8px;padding:1rem}.card h3{margin:0;color:#59636e;font-weight:600}.card .n{font-size:2.25rem;font-weight:700;line-height:1.3;margin:.5rem 0}.card p{margin:.25rem 0}.note{border-left:4px solid #d0d7de;background:#f6f8fa;padding:.8rem 1rem;margin:1rem 0}.warning{border-color:#9a6700;background:#fff8c5}.note p{margin:.3rem 0}.coverage{display:flex;flex-wrap:wrap;gap:1rem 2rem;padding:1rem;background:#f6f8fa;border-radius:6px}.coverage div{min-width:100px}.coverage dt{font-size:.8rem;color:#59636e}.coverage dd{font-size:1.25rem;font-weight:650;margin:0}.grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:1.5rem}figure{margin:0}figcaption{font-weight:650;margin:.5rem 0}svg{display:block;width:100%;height:auto}svg text{font:12px system-ui,sans-serif;fill:#1f2328}.table-wrap{overflow-x:auto}table{border-collapse:collapse;width:100%;font-size:.85rem;margin:1rem 0}caption{text-align:left;font-weight:650;margin-bottom:.5rem}th,td{border:1px solid #d0d7de;padding:.5rem;text-align:right}th[scope=row],thead th:first-child{text-align:left}thead,tfoot{background:#f6f8fa}tfoot{font-weight:650}.text{text-align:left}.unresolved{background:#fff8c5}code{font-size:.85em;overflow-wrap:anywhere}footer{border-top:1px solid #d0d7de;margin-top:2rem;padding:1rem 0;color:#59636e;font-size:.8rem}li{margin:.35rem 0}@media(max-width:700px){body{margin:1rem auto}.grid{grid-template-columns:1fr}h1{font-size:1.6rem}}@media print{body{max-width:none;margin:0;padding:0;font-size:10pt}nav{display:none}.grid{grid-template-columns:1fr}figure,.card{break-inside:avoid}thead{display:table-header-group}tr{break-inside:avoid}th,td{padding:.3rem}table{font-size:.75rem}a{color:inherit;text-decoration:none}}",
  ".brand{display:flex;align-items:center;flex-wrap:wrap;gap:.6rem;font-weight:600;letter-spacing:.15em;overflow-wrap:anywhere}.brand img{height:2rem;width:auto;max-width:100%;object-fit:contain}",
  $theme,
  (if $color == "" then "" else ":root{--brand:\($color);--report-heading:\($color)}" end),
  "</style>", (if $css == "" then "" else "<style>\($css)</style>" end),
  "</head><body><header>",
  (if $logo == "" and $name == "" then "" else "<div class=\"brand\">\(if $logo == "" then "" else "<img class=\"logo\" src=\"\($logo)\" alt=\"\">" end)\($name | esc)</div>" end),
  "<p class=\"eyebrow\">GitHub Enterprise | License report</p><h1>\($title | esc)</h1>",
  "<p>\(.enterprise | esc) | \(.scope | esc)</p><p class=\"muted\">Snapshot: <time datetime=\"\(.generated_at | esc)\">\(.generated_at | esc)</time> | Billing evidence: \(.billing.month | esc)</p></header>",
  "<nav aria-label=\"Report sections\"><a href=\"#overview\">Overview</a><a href=\"#departments\">Departments</a><a href=\"#billing\">Billing evidence</a><a href=\"#notes\">Notes</a></nav><main>",
  "<section id=\"overview\"><h2>License overview</h2><div class=\"cards\">",
  ([$columns[] as $product
    | "<article class=\"card\"><h3>\($product | pname | esc)</h3><p class=\"n\">\($products[$product].total | count)</p>"
    + "<p>\(if $product == "enterprise" then "Licenses in use" else "Unique active committers" end)</p>"
    + "<p class=\"muted\">Purchased: \((if $product == "enterprise" then $report.enterprise_licenses.purchased else $report.security_licenses[$product].purchased end) | if . == null then "Not reported" else tostring end)</p></article>"
  ] | join("")),
  "</div><p class=\"muted\">Current license counts, not prorated billing quantities. Security products are counted separately; do not add them into one seat total.</p>",
  (if .license_counts_complete then "" else "<div class=\"note warning\"><strong>Partial license data.</strong> One or more Security products could not be confirmed. Unavailable does not mean zero or unlicensed.</div>" end),
  "</section>",
  "<section id=\"departments\"><h2>Licenses by department</h2>",
  "<p>Directory provider: <strong>\((if $coverage.provider == "entra" then "Entra ID" elif $coverage.provider == "jumpcloud" then "JumpCloud" else "Disabled / unavailable" end) | esc)</strong>. Counts reflect current directory attributes.</p>",
  "<dl class=\"coverage\"><div><dt>Matched identities</dt><dd>\($coverage.lookup_outcomes.matched // 0)</dd></div><div><dt>Not found</dt><dd>\($coverage.lookup_outcomes.not_found // 0)</dd></div><div><dt>No identity</dt><dd>\($coverage.lookup_outcomes.no_identity // 0)</dd></div><div><dt>Lookup errors</dt><dd>\($coverage.lookup_errors)</dd></div><div><dt>UPN fallback matches</dt><dd>\($coverage.upn_fallback_matches)</dd></div></dl>",
  "<div class=\"note\"><p><strong>Unknown</strong>: no department match, missing directory attributes, disabled enrichment, or a failed lookup. Matching an identity does not guarantee its department is populated.</p><p><strong>Unattributed</strong>: license totals not represented by available user details. These counts are included so the table reconciles with the API totals.</p></div>",
  "<div class=\"grid\">", ([$columns[] | chart(.)] | join("\n")), "</div>",
  "<div class=\"table-wrap\" role=\"region\" aria-label=\"Department license counts\" tabindex=\"0\"><table id=\"department-table\"><caption>Current licenses in use by department</caption><thead><tr><th scope=\"col\">Department</th>",
  ([$columns[] | "<th scope=\"col\">\(pname | esc)</th>"] | join("")),
  "</tr></thead><tbody>",
  (if ($departments | length) == 0 then "<tr><td colspan=\"\(($columns | length) + 1)\" class=\"text\">No department-level license records were returned.</td></tr>"
   else [$departments[] as $department
     | "<tr\(if $department == "Unknown" or $department == "Unattributed" then " class=\"unresolved\"" else "" end)><th scope=\"row\">\($department | esc)</th>"
     + ([$columns[] as $product
       | "<td>\(if $products[$product].total == null then "Unavailable" else ([$products[$product].departments[] | select(.department == $department) | .licenses] | add // 0 | tostring) end)</td>"] | join(""))
     + "</tr>"] | join("") end),
  "</tbody><tfoot><tr><th scope=\"row\">Total</th>", ([$columns[] | "<td>\($products[.].total | count)</td>"] | join("")),
  "</tr></tfoot></table></div></section>",
  "<section id=\"billing\"><h2>Pricing and billing evidence</h2>",
  "<div class=\"note warning\"><p><strong>API-reported pricing</strong></p><p>\(.pricing.note | esc)</p><p>Current departments are not used to allocate historical charges.</p></div>",
  "<h3>Billing evidence for \(.billing.month | esc)</h3>",
  (if .billing.status != "available" then "<p>Billing evidence unavailable. Consult the contract or invoice; missing data does not establish zero cost.</p>"
   elif ($billing | length) == 0 then "<p>No Enterprise or Security billing rows were returned for this month. This does not establish zero cost.</p>"
   else "<p class=\"muted\">Amounts in USD as returned by GitHub. Quantities may be prorated and are rounded to two decimal places below. The JSON report retains full precision and the complete billing summary.</p>"
     + "<div class=\"table-wrap\" role=\"region\" aria-label=\"License billing evidence\" tabindex=\"0\"><table><caption>Enterprise and Security billing SKUs</caption><thead><tr><th scope=\"col\">Product</th><th scope=\"col\">SKU</th><th scope=\"col\">API unit price</th><th scope=\"col\">Unit</th><th scope=\"col\">Net quantity</th><th scope=\"col\">Gross USD</th><th scope=\"col\">Discount USD</th><th scope=\"col\">Net USD</th></tr></thead><tbody>"
     + ([$billing[] | "<tr><th scope=\"row\">\(.product | esc)</th><td class=\"text\"><code>\(.sku | esc)</code></td><td>\(.pricePerUnit | tostring)</td><td class=\"text\">\(.unitType | esc)</td><td>\(.netQuantity | rounded)</td><td>\(.grossAmount | rounded)</td><td>\(.discountAmount | rounded)</td><td>\(.netAmount | rounded)</td></tr>"] | join(""))
     + "</tbody></table></div>" end),
  "</section>",
  "<section id=\"notes\"><h2>Scope and limitations</h2><ul>",
  ([.notes[] | "<li>\(esc)</li>"] | join("")),
  "</ul></section></main>",
  "<footer><p>Generated \(.generated_at | esc). Aggregate report only; individual logins, email addresses, and directory credentials are not included. Data may differ from your invoice.</p>",
  (if $footer == "" then "" else "<p>\($footer | esc)</p>" end),
  "</footer></body></html>"
] | join("\n")
'
jq -r --arg heading "${BRAND_TITLE}" --arg color "${BRAND_COLOR}" \
  --arg name "${BRAND_NAME}" --arg logo "${LOGO_URI}" --arg footer "${BRAND_FOOTER}" \
  --argjson palette "${PALETTE_JSON}" --rawfile css <(printf '%s' "${CSS_TEXT}") \
  --arg theme "${REPORT_THEME_CSS}" \
  "${JQ_HTML}" "${WORK_DIR}/report.json" > "${WORK_DIR}/report.html" \
  || err "Could not render the HTML license report"

mkdir -p "${REPORT_DIR}"
REPORT_BASE="${REPORT_DIR}/license-report-${GITHUB_ENTERPRISE}-$(date -u +%Y%m%dT%H%M%SZ)"
mv "${WORK_DIR}/report.json" "${REPORT_BASE}.json"
mv "${WORK_DIR}/report.txt" "${REPORT_BASE}.txt"
mv "${WORK_DIR}/report.html" "${REPORT_BASE}.html"
cat "${REPORT_BASE}.txt"
print_success "Reports written: ${REPORT_BASE}.{html,json,txt}"
[[ "${SECURITY_COMPLETE}" == true ]] || exit 1
