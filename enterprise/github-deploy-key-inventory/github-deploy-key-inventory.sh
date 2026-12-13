#!/usr/bin/env bash
# =============================================================================
# github-deploy-key-inventory.sh
#
# Inventories SSH deploy keys across all accessible repositories in an
# enterprise, including creator, creation time, and last use when available.
# Writes inventory and scan-coverage CSV reports plus a branded HTML report;
# incomplete scans exit 1.
#
# Usage:
#   export GITHUB_TOKEN=ghp_yourtoken
#   export ENTERPRISE=my-enterprise
#   ./github-deploy-key-inventory.sh
#
# Options:
#   --help         Show usage without making API calls
#
# Environment variables:
#   GITHUB_TOKEN    Required. PAT with repo, read:org, read:enterprise scopes
#   ENTERPRISE      Required. GitHub Enterprise slug
#   API_URL_PREFIX  Optional. API base URL (default: https://api.github.com)
#   API_VERSION     Optional. REST API version (default: 2026-03-10)
#   REPORT_DIR      Optional. Output directory (default: ./reports)
#   STALE_DAYS      Optional. Days without use before a key is stale (default: 90)
#   BRAND_LOGO      Optional. Path to a PNG, JPEG, GIF, or SVG logo, embedded
#   BRAND_NAME      Optional. Wordmark text above the title
#   BRAND_TITLE     Optional. HTML title (default: Deploy key inventory)
#   BRAND_COLOR     Optional. Hex heading color, e.g. #0969da
#   BRAND_FOOTER    Optional. Extra HTML footer text
#   BRAND_CSS       Optional. Path to CSS applied after default styles;
#                   BRAND_COLOR is exposed as --brand
#
# Requirements:
#   - bash 4+
#   - curl
#   - jq
#   - base64, tr (when BRAND_LOGO is set)
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/github-common.sh
source "${SCRIPT_DIR}/../../lib/github-common.sh"
# shellcheck source=../../lib/github-report-branding.sh
source "${SCRIPT_DIR}/../../lib/github-report-branding.sh"
print_status()  { printf '[INFO] %s\n' "$*" >&2; }
print_success() { printf '[SUCCESS] %s\n' "$*" >&2; }
print_warning() { printf '[WARNING] %s\n' "$*" >&2; }
trap 'print_error "Inventory failed at line ${LINENO}."' ERR

GITHUB_TOKEN=${GITHUB_TOKEN:-''}
ENTERPRISE=${ENTERPRISE:-''}
API_URL_PREFIX=${API_URL_PREFIX:-'https://api.github.com'}
API_VERSION=${API_VERSION:-'2026-03-10'}
REPORT_DIR=${REPORT_DIR:-'./reports'}
STALE_DAYS=${STALE_DAYS:-'90'}

for arg in "$@"; do
  case "${arg}" in
    --help|-h)
      printf 'Usage: GITHUB_TOKEN=<token> ENTERPRISE=<slug> %s\n' "${0##*/}"
      exit 0
      ;;
    *) err "Unknown argument: ${arg}" ;;
  esac
done

require_env_var GITHUB_TOKEN
require_env_var ENTERPRISE
validate_slug "${ENTERPRISE}" ENTERPRISE
[[ "${API_VERSION}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || err "Invalid API_VERSION: use YYYY-MM-DD"
[[ "${STALE_DAYS}" =~ ^[1-9][0-9]*$ ]] || err "Invalid STALE_DAYS: use a positive whole number"
require_command curl
require_command jq
prepare_report_branding
validate_github_token bearer

# gh_api_paginate silently drops 404/422 and malformed JSON; inventory must
# distinguish inaccessible endpoints from genuinely empty lists.
list_pages() {
  local path="$1" selector="${2:-.}" page=1 response items count
  while true; do
    response=$(gh_api "${path}?per_page=100&page=${page}" --api-version "${API_VERSION}") || return 1
    case "${response}" in
      __404__|__422__) print_error "Cannot inventory ${path}: ${response}"; return 1 ;;
    esac
    if ! items=$(printf '%s' "${response}" | jq -ce "${selector} | if type == \"array\" and all(.[]; type == \"object\") then . else error(\"Expected object array\") end"); then
      print_error "Invalid list response for ${path}"
      return 1
    fi
    count=$(printf '%s' "${items}" | jq 'length') || return 1
    printf '%s\n' "${items}"
    [[ "${count}" -eq 100 ]] || break
    page=$((page + 1))
  done
}

graphql_orgs() {
  local cursor=null query response connection next_cursor
  while true; do
    query=$(jq -nc --arg slug "${ENTERPRISE}" --argjson cursor "${cursor}" '{
      query: "query($slug: String!, $cursor: String) { enterprise(slug: $slug) { organizations(first: 100, after: $cursor) { nodes { login } pageInfo { hasNextPage endCursor } } } }",
      variables: {slug: $slug, cursor: $cursor}
    }') || return 1
    # GHES GraphQL lives at /api/graphql, not beneath the REST /api/v3 prefix.
    response=$(gh_api "${API_URL_PREFIX%/v3}/graphql" --api-version "${API_VERSION}" \
      -X POST -H 'Content-Type: application/json' -d "${query}") || return 1
    if ! connection=$(printf '%s' "${response}" | jq -ce '
      if (.errors // [] | length) > 0 then error("GraphQL errors") else
        .data.enterprise.organizations |
        if (.nodes | type) == "array" and (.pageInfo.hasNextPage | type) == "boolean"
        then . else error("Invalid organization connection") end
      end
    '); then
      print_error "Invalid enterprise GraphQL response."
      return 1
    fi
    printf '%s' "${connection}" | jq -r '.nodes[].login' || return 1
    [[ "$(printf '%s' "${connection}" | jq '.pageInfo.hasNextPage')" == true ]] || break
    next_cursor=$(printf '%s' "${connection}" | jq -ce '.pageInfo.endCursor | select(type == "string" and length > 0)') || return 1
    [[ "${next_cursor}" != "${cursor}" ]] || return 1
    cursor="${next_cursor}"
  done
}

# Never fall back to /user/orgs: those organizations may not belong to ENTERPRISE.
# REST enterprise org listing 404s for non-owner tokens; GraphQL covers members.
if org_pages=$(list_pages "/enterprises/${ENTERPRISE}/organizations" '.organizations' 2>/dev/null); then
  orgs=$(printf '%s\n' "${org_pages}" | jq -sr 'add | .[] | .login')
else
  print_status "REST enterprise discovery unavailable; trying GraphQL."
  orgs=$(graphql_orgs) || err "Cannot discover enterprise organizations."
fi
[[ -n "${orgs}" ]] || err "No enterprise organizations found; check enterprise access."
orgs=$(printf '%s\n' "${orgs}" | sort -u)
while IFS= read -r org; do
  validate_slug "${org}" "organization"
done <<< "${orgs}"

mkdir -p "${REPORT_DIR}"
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "${TEMP_DIR}"' EXIT
# JSON lines are the single source for the CSV and HTML outputs.
INVENTORY="${TEMP_DIR}/inventory.jsonl"
COVERAGE="${TEMP_DIR}/coverage.jsonl"
: > "${INVENTORY}"
: > "${COVERAGE}"
failed=0
total_keys=0

while IFS= read -r org; do
  print_status "Scanning organization: ${org}"
  if ! repo_pages=$(list_pages "/orgs/${org}/repos"); then
    jq -nc --arg org "${org}" '{org: $org, repo: "", status: "error_listing_repositories", key_count: null}' >> "${COVERAGE}"
    failed=1
    continue
  fi
  repos=$(printf '%s\n' "${repo_pages}" | jq -sr 'add | .[] | .full_name')
  while IFS= read -r repo; do
    [[ -n "${repo}" ]] || continue
    if ! key_pages=$(list_pages "/repos/${repo}/keys"); then
      jq -nc --arg org "${org}" --arg repo "${repo}" '{org: $org, repo: $repo, status: "error_listing_keys", key_count: null}' >> "${COVERAGE}"
      failed=1
      continue
    fi
    keys=$(printf '%s\n' "${key_pages}" | jq -s 'add')
    count=$(printf '%s' "${keys}" | jq 'length')
    printf '%s' "${keys}" | jq -c --arg org "${org}" --arg repo "${repo}" \
      '.[] | {org: $org, repo: $repo, id, title, key, added_by, created_at, last_used, read_only, verified, enabled}' \
      >> "${INVENTORY}"
    jq -nc --arg org "${org}" --arg repo "${repo}" --argjson count "${count}" \
      '{org: $org, repo: $repo, status: "ok", key_count: $count}' >> "${COVERAGE}"
    total_keys=$((total_keys + count))
  done <<< "${repos}"
done <<< "${orgs}"

# Key column shows only the key type and tail; the full public key is in the CSV.
JQ_HTML='
def esc: tostring | @html;
def known: if . == null then "unknown" else tostring end;
def epoch: try (sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) catch null;
def activity:
  (if .last_used == null then null else (.last_used | epoch) end) as $t
  | if $t == null then "none" elif ($now - $t) <= $stale_days * 86400 then "active" else "stale" end;
def activity_label: {active: "Used recently", stale: "Stale", none: "No recorded use"}[.];
(if $heading == "" then "Deploy key inventory" else $heading end) as $title
| (.keys | map(. + {activity: activity})) as $keys
| [.coverage[] | select(.status == "ok")] as $scanned
| [.coverage[] | select(.status != "ok")] as $errors
| [
  "<!DOCTYPE html>",
  "<html lang=\"en\" class=\"report report--deploy-keys\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
  "<title>\($title | esc): \($enterprise | esc)</title><style>",
  ":root{color-scheme:light;--brand:#0969da}*{box-sizing:border-box}body{max-width:1200px;margin:2rem auto;padding:0 1.25rem;line-height:1.5}h1{font-size:2rem;line-height:1.2;margin:.4rem 0}h2{font-size:1.35rem;margin:0 0 .75rem}header{border-bottom:3px solid var(--brand);padding-bottom:1.25rem}header p{margin:.4rem 0}.eyebrow{font-size:.75rem;font-weight:650;letter-spacing:.14em;text-transform:uppercase}.muted{font-size:.85rem}nav{display:flex;flex-wrap:wrap;gap:.5rem 1.25rem;margin:1rem 0}section{margin:2rem 0}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:1rem}.card{border:1px solid;padding:1rem}.card h3{margin:0;font-size:.9rem;font-weight:600}.card .n{font-size:2.25rem;font-weight:700;line-height:1.3;margin:.5rem 0 0}.note{border-left:4px solid;padding:.8rem 1rem;margin:1rem 0}.note p{margin:.3rem 0}table{border-collapse:collapse;width:100%;font-size:.8rem;margin:1rem 0}caption{text-align:left;font-weight:650;margin-bottom:.5rem}th,td{border:1px solid;padding:.4rem .5rem;text-align:left;vertical-align:top}code{font-size:.85em;overflow-wrap:anywhere}.badge{display:inline-block;padding:0 .45rem;border:1px solid var(--report-border);border-radius:999px;font-size:.75rem;white-space:nowrap}.rw{font-weight:650}footer{border-top:1px solid;margin-top:2rem;padding:1rem 0;font-size:.8rem}@media print{body{max-width:none;margin:0;padding:0;font-size:9pt}nav{display:none}thead{display:table-header-group}tr,.card{break-inside:avoid}a{color:inherit;text-decoration:none}}",
  ".brand{display:flex;align-items:center;flex-wrap:wrap;gap:.6rem;font-weight:600;letter-spacing:.15em;overflow-wrap:anywhere}.brand img{width:auto;max-width:100%;object-fit:contain}",
  $theme,
  (if $color == "" then "" else ":root{--brand:\($color);--report-heading:\($color)}" end),
  "</style>", (if $css == "" then "" else "<style>\($css)</style>" end),
  "</head><body><header>",
  (if $logo == "" and $name == "" then "" else "<div class=\"brand\">\(if $logo == "" then "" else "<img class=\"logo\" src=\"\($logo)\" alt=\"\">" end)\($name | esc)</div>" end),
  "<p class=\"eyebrow\">GitHub Enterprise | Deploy key inventory</p><h1>\($title | esc)</h1>",
  "<p>\($enterprise | esc)</p><p class=\"muted\">Generated: <time datetime=\"\($generated | esc)\">\($generated | esc)</time></p></header>",
  "<nav aria-label=\"Report sections\"><a href=\"#overview\">Overview</a><a href=\"#keys\">Deploy keys</a><a href=\"#coverage\">Scan coverage</a></nav><main>",
  "<section id=\"overview\"><h2>Overview</h2><div class=\"cards\">",
  ([["Deploy keys", ($keys | length)],
    ["Repositories with keys", ($keys | map(.repo) | unique | length)],
    ["Repositories scanned", ($scanned | length)],
    ["Read-write keys", ([$keys[] | select(.read_only == false)] | length)],
    ["Used in last \($stale_days) days", ([$keys[] | select(.activity == "active")] | length)],
    ["Stale or no recorded use", ([$keys[] | select(.activity != "active")] | length)],
    ["Scan errors", ($errors | length)]
   ] | map("<article class=\"card\"><h3>\(.[0] | esc)</h3><p class=\"n\">\(.[1])</p></article>") | join("")),
  "</div>",
  (if ($errors | length) > 0 then "<div class=\"note warning\"><p><strong>Incomplete inventory.</strong> \($errors | length) listing(s) failed. Keys in those repositories are not shown; see Scan coverage.</p></div>" else "" end),
  "<div class=\"note\"><p>Read-write deploy keys can push to the repository. <strong>No recorded use</strong> means GitHub returned no last-used time; it does not prove the key was never used. Repositories hidden from the scanning token are not listed.</p></div></section>",
  "<section id=\"keys\"><h2>Deploy keys</h2>",
  (if ($keys | length) == 0 then "<p>No deploy keys were found in the scanned repositories.</p>" else
   "<div class=\"table-wrap\" role=\"region\" aria-label=\"Deploy keys\" tabindex=\"0\"><table><caption>Deploy keys by repository</caption><thead><tr><th scope=\"col\">Repository</th><th scope=\"col\">Title</th><th scope=\"col\">Access</th><th scope=\"col\">Created by</th><th scope=\"col\">Created</th><th scope=\"col\">Last used</th><th scope=\"col\">Activity</th><th scope=\"col\">Key</th></tr></thead><tbody>"
   + ([$keys | sort_by(.org, .repo, .id)[]
       | "<tr><th scope=\"row\">\(.repo | esc)</th><td>\(.title | known | esc)</td>"
       + "<td\(if .read_only == false then " class=\"rw\"" else "" end)>\(if .read_only == false then "Read-write" elif .read_only == true then "Read-only" else "unknown" end)</td>"
       + "<td>\(.added_by | known | esc)</td><td>\(.created_at | known | esc)</td><td>\(.last_used | known | esc)</td>"
       + "<td><span class=\"badge badge--\(.activity)\">\(.activity | activity_label)</span></td>"
       + "<td><code>\((.key // "" | split(" ")) as $p | (($p[0] // "") + " ..." + (($p[1] // "") | .[-12:])) | esc)</code></td></tr>"
     ] | join(""))
   + "</tbody></table></div>" end),
  "</section>",
  "<section id=\"coverage\"><h2>Scan coverage</h2>",
  "<p>\($scanned | length) repositories scanned successfully; \($errors | length) listing(s) failed.</p>",
  (if ($errors | length) == 0 then "" else
   "<div class=\"table-wrap\" role=\"region\" aria-label=\"Scan errors\" tabindex=\"0\"><table><caption>Failed listings</caption><thead><tr><th scope=\"col\">Organization</th><th scope=\"col\">Repository</th><th scope=\"col\">Status</th></tr></thead><tbody>"
   + ([$errors[] | "<tr><th scope=\"row\">\(.org | esc)</th><td>\(if .repo == "" then "All repositories" else (.repo | esc) end)</td><td>\(.status | esc)</td></tr>"] | join(""))
   + "</tbody></table></div><p class=\"muted\">Listing deploy keys requires admin access to each repository. Check repository permissions and SSO authorization for the scanning token.</p>" end),
  "</section></main>",
  "<footer><p>Generated \($generated | esc). Public keys only; private key material is never available through the API.</p>",
  (if $footer == "" then "" else "<p>\($footer | esc)</p>" end),
  "</footer></body></html>"
] | join("\n")
'

TIMESTAMP=$(date -u +'%Y%m%d_%H%M%S')
REPORT_CSV="${REPORT_DIR}/deploy_keys_${TIMESTAMP}.csv"
COVERAGE_CSV="${REPORT_DIR}/deploy_key_coverage_${TIMESTAMP}.csv"
REPORT_HTML="${REPORT_DIR}/deploy_keys_${TIMESTAMP}.html"
jq -sr --arg enterprise "${ENTERPRISE}" '
  "enterprise,org,repo,key_id,title,key,created_by,created_at,last_used,read_only,verified,enabled",
  (.[] | [
    $enterprise, .org, .repo, .id, .title, .key,
    (.added_by // "unknown"), .created_at, (.last_used // "unknown"),
    .read_only, .verified, (if .enabled == null then "unknown" else .enabled end)
  ] | @csv)
' "${INVENTORY}" > "${REPORT_CSV}"
jq -sr '"org,repo,status,key_count", (.[] | [.org, .repo, .status, (.key_count // "")] | @csv)' \
  "${COVERAGE}" > "${COVERAGE_CSV}"
jq -n -r --slurpfile keys "${INVENTORY}" --slurpfile coverage "${COVERAGE}" \
  --arg enterprise "${ENTERPRISE}" --arg generated "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
  --argjson now "$(date -u +%s)" --argjson stale_days "${STALE_DAYS}" \
  --arg heading "${BRAND_TITLE}" --arg color "${BRAND_COLOR}" \
  --arg name "${BRAND_NAME}" --arg logo "${LOGO_URI}" --arg footer "${BRAND_FOOTER}" \
  --rawfile css <(printf '%s' "${CSS_TEXT}") --arg theme "${REPORT_THEME_CSS}" \
  "{keys: \$keys, coverage: \$coverage} | ${JQ_HTML}" > "${REPORT_HTML}"
print_status "Deploy keys: ${total_keys}. Inventory: ${REPORT_CSV}. Coverage: ${COVERAGE_CSV}. HTML: ${REPORT_HTML}"
if [[ "${failed}" -ne 0 ]]; then
  err "Inventory is incomplete. Review the coverage report and repository admin permissions."
fi
print_success "Inventory complete for repositories visible to the token."
