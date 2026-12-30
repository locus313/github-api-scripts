#!/usr/bin/env bash
# =============================================================================
# github-copilot-budget-advisor.sh
#
# Analyses per-user GitHub Copilot AI credit consumption over the last 30 days
# and compares its recommendations with existing Universal and user budgets
# (Enterprise → Policies → Copilot → Budgets). Prints a summary and writes a
# self-contained HTML report. Does not change budgets.
#
# Usage:
#   export GITHUB_TOKEN=ghp_yourtoken
#   export GITHUB_ENTERPRISE=my-enterprise
#   ./github-copilot-budget-advisor.sh [OPTIONS]
#
# Options:
#   -e, --enterprise SLUG  GitHub Enterprise slug  (or $GITHUB_ENTERPRISE)
#       --days N           Look-back window in days (1–60, default: 30)
#   -h, --help             Show this message
#
# Environment variables:
#   GITHUB_TOKEN        Required. PAT with read:enterprise and
#                       manage_billing:enterprise scopes.
#                       OR resolved automatically from an active gh auth session.
#   GITHUB_ENTERPRISE   Required. GitHub Enterprise slug
#   API_URL_PREFIX      Optional. GitHub API base URL (default: https://api.github.com)
#   REPORT_DIR          Optional. HTML output directory (default: ./reports)
#   BRAND_LOGO          Optional. Path to a PNG, JPEG, GIF, or SVG logo
#   BRAND_NAME          Optional. Wordmark text
#   BRAND_TITLE         Optional. HTML report title (default: Copilot Budget Advisor)
#   BRAND_COLOR         Optional. Hex accent color
#   BRAND_FOOTER        Optional. Extra footer text
#   BRAND_PALETTE       Optional. Comma-separated hex chart colors
#   BRAND_CSS           Optional. Path to a custom stylesheet
#
# Budget recommendation logic:
#   The script calculates per-user AI credit consumption across the look-back
#   window, then recommends the 90th-percentile value rounded up to the nearest
#   100 credits as the suggested Universal budget.
#
#   1 AI credit ≈ $0.01 USD. Code completions are NOT billed in AI credits.
#
# Requirements:
#   - Bash 4+, curl, jq, awk
#   - cat, cut, date, dirname, grep, mkdir, mktemp, mv, rm, sed, sort, tail, tr, wc
#   - base64 (when BRAND_LOGO is set)
#   - gh (optional, for authentication)
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/github-common.sh
source "${SCRIPT_DIR}/../../lib/github-common.sh"
# shellcheck source=../../lib/github-report-branding.sh
source "${SCRIPT_DIR}/../../lib/github-report-branding.sh"

# ── Defaults ──────────────────────────────────────────────────────────────────
GITHUB_ENTERPRISE="${GITHUB_ENTERPRISE:-}"
GITHUB_TOKEN="${GITHUB_TOKEN:-}"
API_URL_PREFIX="${API_URL_PREFIX:-https://api.github.com}"
REPORT_DIR="${REPORT_DIR:-./reports}"
LOOKBACK_DAYS=30

# ── Help ──────────────────────────────────────────────────────────────────────
usage() {
    cat <<'EOF'
Usage: github-copilot-budget-advisor.sh [OPTIONS]

Analyses per-user GitHub Copilot AI credit consumption over the last 30 days
and compares budget recommendations with existing Universal and user budgets.
Prints a terminal summary and saves a self-contained HTML report in REPORT_DIR
(default: ./reports). The report supports BRAND_LOGO, BRAND_NAME, BRAND_TITLE,
BRAND_COLOR, BRAND_FOOTER, BRAND_PALETTE, and BRAND_CSS.

Authentication:
  GitHub  →  export GITHUB_TOKEN=ghp_yourtoken
             (read:enterprise and manage_billing:enterprise scopes required)
             OR resolved automatically from an active gh auth session

Options:
  -e, --enterprise SLUG  GitHub Enterprise slug  (or $GITHUB_ENTERPRISE)
      --days N           Look-back window in days (1–60, default: 30)
  -h, --help             Show this message

Required GITHUB_TOKEN scopes:
  read:enterprise
  manage_billing:enterprise

Example:
  export GITHUB_TOKEN=ghp_xxxxx
  export GITHUB_ENTERPRISE=my-enterprise
  ./github-copilot-budget-advisor.sh
  ./github-copilot-budget-advisor.sh -e my-enterprise --days 14
EOF
}

# ── Argument parsing ──────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        -e|--enterprise)
            GITHUB_ENTERPRISE="$2"
            shift 2
            ;;
        --days)
            LOOKBACK_DAYS="$2"
            if ! [[ "$LOOKBACK_DAYS" =~ ^[0-9]+$ ]] || \
               [[ "$LOOKBACK_DAYS" -lt 1 ]] || \
               [[ "$LOOKBACK_DAYS" -gt 60 ]]; then
                err "--days must be a number between 1 and 60"
            fi
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

# ── Pre-flight ────────────────────────────────────────────────────────────────
[[ -z "$GITHUB_ENTERPRISE" ]] && \
    err "GitHub Enterprise slug is required  (-e / \$GITHUB_ENTERPRISE)"

validate_slug "$GITHUB_ENTERPRISE" "GITHUB_ENTERPRISE"

require_command jq
require_command awk

require_env_var GITHUB_TOKEN
prepare_report_branding
validate_github_token "bearer"

# ── Date arithmetic (portable: BSD/macOS and GNU/Linux) ───────────────────────
_CURR_YEAR=$(date +%Y)
_CURR_MONTH=$(( 10#$(date +%m) ))   # strip leading zero for arithmetic
_CURR_DAY=$(( 10#$(date +%d) ))

if is_bsd_date; then
    # BSD date (macOS)
    _PREV_YEAR=$(date -v-1m +%Y)
    _PREV_MONTH=$(( 10#$(date -v-1m +%m) ))
    _DAYS_IN_PREV_MONTH=$(( 10#$(date -v1d -v-1d +%d) ))
else
    # GNU date (Linux)
    _PREV_YEAR=$(date -d "$(date +%Y-%m-01) -1 month" +%Y)
    _PREV_MONTH=$(( 10#$(date -d "$(date +%Y-%m-01) -1 month" +%m) ))
    _DAYS_IN_PREV_MONTH=$(( 10#$(date -d "$(date +%Y-%m-01) -1 day" +%d) ))
fi

# Days to pull from the previous month:
# If look-back > days elapsed in current month, we need some days from previous month.
_PREV_DAYS_NEEDED=$(( LOOKBACK_DAYS - _CURR_DAY ))
[[ "$_PREV_DAYS_NEEDED" -lt 0 ]] && _PREV_DAYS_NEEDED=0

_WINDOW_START_LABEL=""
if [[ "$_PREV_DAYS_NEEDED" -gt 0 ]]; then
    _WINDOW_START_LABEL="${_PREV_YEAR}-$(printf '%02d' "$_PREV_MONTH") (partial) + ${_CURR_YEAR}-$(printf '%02d' "$_CURR_MONTH") (to date)"
else
    _WINDOW_START_LABEL="${_CURR_YEAR}-$(printf '%02d' "$_CURR_MONTH") (to date)"
fi

# ── Fetch all active Copilot seats ────────────────────────────────────────────
print_status "Fetching Copilot seats for enterprise '${GITHUB_ENTERPRISE}'..."
SEATS_RAW=$(gh_api_paginate \
    "/enterprises/${GITHUB_ENTERPRISE}/copilot/billing/seats" \
    '.seats[]' \
    '2026-03-10' \
    | jq -s '.')

# Deduplicate by login (keep first occurrence)
SEATS=$(echo "$SEATS_RAW" | jq 'group_by(.assignee.login) | map(.[0])')
SEAT_COUNT=$(echo "$SEATS" | jq 'length')

if [[ "$SEAT_COUNT" -eq 0 ]]; then
    err "No Copilot seats found for enterprise '${GITHUB_ENTERPRISE}'. Verify the slug and token scopes."
fi

print_status "Found ${SEAT_COUNT} unique licensed user(s)."

# The budget list uses has_next_page, not Link headers.
fetch_ai_budgets() {
    local page=1 response next_page rows today
    today=$(date -u +%Y-%m-%d) || return 1
    while :; do
        response=$(gh_api \
            "/enterprises/${GITHUB_ENTERPRISE}/settings/billing/budgets?per_page=100&page=${page}" \
            --api-version 2026-03-10) || return 1
        if [[ "$response" == "__404__" || "$response" == "__422__" ]]; then
            print_warning "Budget list page ${page} is unavailable (${response//_/})." >&2
            return 1
        fi
        next_page=$(jq -er '
            if (.budgets | type) == "array" and
               (.has_next_page == null or (.has_next_page | type) == "boolean")
            then (.has_next_page // false | tostring)
            else error("Invalid budget list response")
            end
        ' <<< "$response") || return 1
        rows=$(jq -c --arg today "$today" '
            .budgets[]
            | select(.budget_product_sku == "ai_credits")
            | select(.budget_scope == "multi_user_customer" or .budget_scope == "user")
            | select((.expires_at // $today) >= $today)
            | if (.budget_amount | type) != "number" or .budget_amount < 0 or
                  (.budget_amount | floor) != .budget_amount or
                  (.budget_scope == "user" and ((.user | type) != "string" or .user == ""))
              then error("Invalid AI credit budget")
              else .
              end
        ' <<< "$response") || return 1
        printf '%s\n' "$rows"
        [[ "$next_page" == "true" ]] || break
        page=$(( page + 1 ))
    done
}

print_status "Fetching existing enterprise AI credit budgets..."
if _budgets=$(fetch_ai_budgets | jq -sc '
    group_by(if .budget_scope == "user" then (.user | ascii_downcase) else "" end)
    | if any(.[]; length > 1) then error("Multiple active AI credit budgets for the same scope and user")
      else map(.[0])
      end
'); then
    _budgets_verified=true
    _universal_amount=$(jq -r '.[] | select(.budget_scope == "multi_user_customer") | .budget_amount' <<< "$_budgets")
    _user_budgets=$(jq -r '.[] | select(.budget_scope == "user") | [.user, .budget_amount] | @tsv' <<< "$_budgets")
else
    _budgets_verified=false
    print_warning "Could not verify existing AI credit budgets. Check enterprise budget access and token scopes."
fi

# ── Fetch per-user AI credit usage ────────────────────────────────────────────
print_status "Fetching AI credit usage for the last ${LOOKBACK_DAYS} days (${_WINDOW_START_LABEL})..."

declare -A _CURR_CREDITS
declare -A _PREV_CREDITS
_ALL_LOGINS=$(echo "$SEATS" | jq -r '.[].assignee.login')
_LOGIN_COUNT=$(echo "$_ALL_LOGINS" | wc -l | tr -d ' ')
_login_i=0
_billing_errors=0

while IFS= read -r _login; do
    [[ -z "$_login" ]] && continue
    _login_i=$(( _login_i + 1 ))
    printf '\r  [%d/%d] %-40s' "$_login_i" "$_LOGIN_COUNT" "$_login" >&2

    # Current month usage
    _resp=$(gh_api \
        "/enterprises/${GITHUB_ENTERPRISE}/settings/billing/ai_credit/usage?user=${_login}&year=${_CURR_YEAR}&month=${_CURR_MONTH}" \
        --api-version 2026-03-10) || _resp=""
    if [[ "${_resp}" == "__404__" || "${_resp}" == "__422__" || -z "$_resp" ]]; then
        _CURR_CREDITS["$_login"]=0
        [[ -z "$_resp" ]] && _billing_errors=$(( _billing_errors + 1 ))
    else
        _CURR_CREDITS["$_login"]=$(echo "$_resp" | \
            jq '[.usageItems[]?.grossQuantity // 0] | add // 0 | round' 2>/dev/null || echo "0")
    fi

    # Previous month usage (only when the look-back window extends into it)
    if [[ "$_PREV_DAYS_NEEDED" -gt 0 ]]; then
        _resp=$(gh_api \
            "/enterprises/${GITHUB_ENTERPRISE}/settings/billing/ai_credit/usage?user=${_login}&year=${_PREV_YEAR}&month=${_PREV_MONTH}" \
            --api-version 2026-03-10) || _resp=""
        if [[ "${_resp}" == "__404__" || "${_resp}" == "__422__" || -z "$_resp" ]]; then
            _PREV_CREDITS["$_login"]=0
        else
            _PREV_CREDITS["$_login"]=$(echo "$_resp" | \
                jq '[.usageItems[]?.grossQuantity // 0] | add // 0 | round' 2>/dev/null || echo "0")
        fi
    else
        _PREV_CREDITS["$_login"]=0
    fi
done <<< "$_ALL_LOGINS"
printf '\r%-60s\r' '' >&2   # clear progress line

if [[ "$_billing_errors" -gt 0 ]]; then
    print_warning "${_billing_errors} billing API call(s) returned empty responses."
    print_warning "Ensure GITHUB_TOKEN has the manage_billing:enterprise scope."
fi

# ── Compute prorated 30-day usage per user ────────────────────────────────────
# Current month: full usage to date (already covers _CURR_DAY days).
# Previous month: scale to _PREV_DAYS_NEEDED / _DAYS_IN_PREV_MONTH.
declare -A _USER_30D
declare -a _USAGE_VALUES
_USAGE_VALUES=()

while IFS= read -r _login; do
    [[ -z "$_login" ]] && continue
    _curr="${_CURR_CREDITS[$_login]:-0}"
    _prev="${_PREV_CREDITS[$_login]:-0}"

    if [[ "$_PREV_DAYS_NEEDED" -gt 0 && "$_DAYS_IN_PREV_MONTH" -gt 0 ]]; then
        _prev_contrib=$(awk \
            "BEGIN { printf \"%d\", int(${_prev} * ${_PREV_DAYS_NEEDED} / ${_DAYS_IN_PREV_MONTH} + 0.5) }")
    else
        _prev_contrib=0
    fi

    _total=$(( _curr + _prev_contrib ))
    _USER_30D["$_login"]="$_total"
    _USAGE_VALUES+=("$_total")
done <<< "$_ALL_LOGINS"

# ── Statistical analysis ──────────────────────────────────────────────────────
_num_users="${#_USAGE_VALUES[@]}"

IFS=$'\n' mapfile -t _sorted < <(printf '%s\n' "${_USAGE_VALUES[@]}" | sort -n)

_stats=$(printf '%s\n' "${_sorted[@]}" | awk '
BEGIN { sum=0; count=0 }
{ vals[count++] = $1; sum += $1 }
END {
    if (count == 0) { print "count=0"; exit }
    mean = sum / count
    # nearest-rank percentile indices (1-based ceiling, clamped)
    p50i = int(50 * count / 100 + 0.999999) - 1; if (p50i < 0) p50i = 0; if (p50i >= count) p50i = count-1
    p75i = int(75 * count / 100 + 0.999999) - 1; if (p75i < 0) p75i = 0; if (p75i >= count) p75i = count-1
    p90i = int(90 * count / 100 + 0.999999) - 1; if (p90i < 0) p90i = 0; if (p90i >= count) p90i = count-1
    p95i = int(95 * count / 100 + 0.999999) - 1; if (p95i < 0) p95i = 0; if (p95i >= count) p95i = count-1
    printf "count=%d\n",  count
    printf "sum=%d\n",    sum
    printf "mean=%d\n",   int(mean + 0.5)
    printf "max=%d\n",    vals[count-1]
    printf "p50=%d\n",    vals[p50i]
    printf "p75=%d\n",    vals[p75i]
    printf "p90=%d\n",    vals[p90i]
    printf "p95=%d\n",    vals[p95i]
}')

_count=$(echo "$_stats" | grep "^count=" | cut -d= -f2)
_sum=$(echo "$_stats"   | grep "^sum="   | cut -d= -f2)
_mean=$(echo "$_stats"  | grep "^mean="  | cut -d= -f2)
_max=$(echo "$_stats"   | grep "^max="   | cut -d= -f2)
_p50=$(echo "$_stats"   | grep "^p50="   | cut -d= -f2)
_p75=$(echo "$_stats"   | grep "^p75="   | cut -d= -f2)
_p90=$(echo "$_stats"   | grep "^p90="   | cut -d= -f2)
_p95=$(echo "$_stats"   | grep "^p95="   | cut -d= -f2)

# Suggested budget: P90 rounded up to the nearest 100, minimum 100.
_suggested=$(awk "BEGIN {
    v = ${_p90}
    r = (v == 0) ? 100 : int((v + 99) / 100) * 100
    print r
}")

# Helper: convert credits to a dollar string with 2 decimal places (1 credit = $0.01)
_to_usd() { awk "BEGIN { printf \"%.2f\", $1 / 100 }"; }

_suggested_usd=$(_to_usd "$_suggested")
_p75_suggested=$(awk "BEGIN { v=${_p75}; print (v==0)?100:int((v+99)/100)*100 }")
_p95_suggested=$(awk "BEGIN { v=${_p95}; print (v==0)?100:int((v+99)/100)*100 }")
_p75_usd=$(_to_usd "$_p75_suggested")
_p95_usd=$(_to_usd "$_p95_suggested")

# ── Users affected at each threshold ─────────────────────────────────────────
_count_above() {
    printf '%s\n' "${_sorted[@]}" | awk -v t="$1" 'BEGIN{c=0} $1>t{c++} END{print c}'
}
_affected_p50=$(_count_above "$_p50")
_affected_p75=$(_count_above "$_p75")
_affected_p90=$(_count_above "$_p90")
_affected_p95=$(_count_above "$_p95")

_distribution=$(
    printf '%s\t%d\t%s\t%d\n' \
        P50 "$_p50" "\$$(_to_usd "$_p50")" "$_affected_p50" \
        P75 "$_p75" "\$$(_to_usd "$_p75")" "$_affected_p75" \
        P90 "$_p90" "\$$(_to_usd "$_p90")" "$_affected_p90" \
        P95 "$_p95" "\$$(_to_usd "$_p95")" "$_affected_p95" \
        Max "$_max" "\$$(_to_usd "$_max")" 0
)

if [[ "$_budgets_verified" != "true" ]]; then
    _universal_advice="Usage-based estimate only. Verify existing budgets in GitHub before making changes."
elif [[ -z "$_universal_amount" ]]; then
    _universal_advice="Create a Universal budget if you want to apply this recommendation."
elif (( _universal_amount * 100 == _suggested )); then
    _universal_advice="The existing Universal budget matches this recommendation."
else
    _universal_advice="Edit the existing Universal budget only if you want to adopt the suggested amount."
fi

individual_suggestions() {
    local login amount current action credits usage
    local -A user_budget_amounts=()
    while IFS=$'\t' read -r login amount; do
        [[ -n "$login" ]] || continue
        user_budget_amounts["${login,,}"]="$amount"
    done <<< "$_user_budgets"

    while IFS=$'\t' read -r usage login; do
        amount="${user_budget_amounts[${login,,}]:-}"
        if [[ -n "$amount" ]]; then
            (( usage > amount * 100 )) || continue
            current=$(printf '$%d.00' "$amount")
            action=Update
        else
            (( usage > _suggested )) || continue
            current=None
            action=Create
        fi
        credits=$(( (usage + 999) / 1000 * 1000 ))
        printf '%s\t%d\t%s\t%s\t%s\t%s\n' \
            "$login" "$usage" "\$$(_to_usd "$usage")" "$current" "\$$(_to_usd "$credits")" "$action"
    done < <(
        for login in "${!_USER_30D[@]}"; do
            printf '%d\t%s\n' "${_USER_30D[$login]}" "$login"
        done | sort -rn
    )
}

_recommendations=""
if [[ "$_budgets_verified" == "true" ]]; then
    _recommendations=$(individual_suggestions)
fi

# ── Console output ────────────────────────────────────────────────────────────
echo ""
echo "═══════════════════════════════════════════════════════════════════"
printf "  Copilot Budget Advisor  ·  %s  ·  Enterprise: %s\n" \
       "$(date +%Y-%m-%d)" "$GITHUB_ENTERPRISE"
echo "═══════════════════════════════════════════════════════════════════"
echo ""
printf "  Look-back window : %d days  (%s)\n" "$LOOKBACK_DAYS" "$_WINDOW_START_LABEL"
printf "  Licensed users   : %d\n"             "$_count"
printf "  Total AI credits : %d  (mean %d / user)\n" "$_sum" "$_mean"
echo ""

echo "  ── Per-user usage distribution ───────────────────────────────────"
printf "  %-6s  %8s  %7s  %-s\n" "Pctile" "Credits" "USD" "Users that would exceed this limit"
printf "  %-6s  %8s  %7s  %-s\n" "──────" "────────" "───────" "──────────────────────────────────"
while IFS=$'\t' read -r _label _credits _usd _affected; do
    if [[ "$_label" == "Max" ]]; then
        printf "  %-6s  %8d  %7s  %s\n" "$_label" "$_credits" "$_usd" "0 (no cap on current patterns)"
    else
        printf "  %-6s  %8d  %7s  %d of %d (%.0f%%)\n" \
               "$_label" "$_credits" "$_usd" "$_affected" "$_count" \
               "$(awk -v affected="$_affected" -v count="$_count" 'BEGIN { printf "%.0f", affected / count * 100 }')"
    fi
done <<< "$_distribution"
echo ""

if [[ "$_budgets_verified" == "true" ]]; then
    echo "  ── Existing AI credit budgets ─────────────────────────────────────"
    if [[ -n "$_universal_amount" ]]; then
        printf "  Current Universal budget: \$%d.00 per user\n" "$_universal_amount"
    else
        echo "  No active Universal budget found."
    fi
    if [[ -n "$_user_budgets" ]]; then
        echo "  Active user budgets:"
        while IFS=$'\t' read -r _login _amount; do
            printf "    %s: \$%d.00\n" "$_login" "$_amount"
        done <<< "$_user_budgets"
    else
        echo "  No active user budgets found."
    fi
    echo ""
fi

echo "  ── Suggested Universal budget ────────────────────────────────────"
printf "  \033[1m\$%s per user\033[0m  (%d credits)\n\n" "$_suggested_usd" "$_suggested"
echo "  Based on: P90 (${_p90} credits) rounded up to the nearest 100."
printf '  %s\n' "$_universal_advice"
if [[ "$_budgets_verified" == "true" ]]; then
    if [[ -z "$_universal_amount" ]]; then
        echo "    Enterprise → Policies → Copilot → Budgets → Create budget"
        echo "    Scope: Users  |  Type: Universal"
    elif (( _universal_amount * 100 != _suggested )); then
        echo "    Enterprise → Policies → Copilot → Budgets"
    fi
fi
echo ""
printf "  Adjust upward   → \$%s / user (P95, %d credits) for minimal disruption.\n" \
       "$_p95_usd" "$_p95_suggested"
printf "  Adjust downward → \$%s / user (P75, %d credits) for tighter cost control.\n" \
       "$_p75_usd" "$_p75_suggested"
echo ""
echo "  1 AI credit = \$0.01 USD. Code completions are NOT billed in AI credits."
echo "  Budget tracks both included and additional (overage) usage."
echo ""

if [[ -n "$_recommendations" ]]; then
    echo "  ── Individual user budget suggestions ────────────────────────────"
    printf "  Usage exceeds the existing user budget or, if none exists, the suggested Universal budget (\$%s).\n\n" \
           "$_suggested_usd"
    printf "  %-32s  %14s  %9s  %12s  %12s  %s\n" \
           "Login" "Credits (${LOOKBACK_DAYS}d)" "USD" "Current user" "Suggested" "Action"
    while IFS=$'\t' read -r _login _usage _usd _current _recommended _action; do
        printf "  %-32s  %14d  %9s  %12s  %12s  %s\n" \
               "$_login" "$_usage" "$_usd" "$_current" "$_recommended" "$_action"
    done <<< "$_recommendations"
    echo ""
    echo "  Suggested amounts round look-back usage up to the nearest \$10."
    echo "  To apply a suggestion, open Enterprise → Policies → Copilot → Budgets."
    echo "  Edit the user's existing budget or create an Individual user budget as indicated."
    echo ""
fi

JQ_HTML='
def esc: tostring | @html;
def rows: split("\n") | map(select(length > 0) | split("\t"));
def table($label; $headings; $rows):
    "<div class=\"table-wrap\" role=\"region\" aria-label=\"\($label | esc)\" tabindex=\"0\"><table>"
    + "<caption>\($label | esc)</caption><thead><tr>"
    + ([$headings[] | "<th scope=\"col\">\(esc)</th>"] | join(""))
    + "</tr></thead><tbody>"
    + ([$rows[] | "<tr><th scope=\"row\">\(.[0] | esc)</th>"
        + ([.[1:][] | "<td>\(esc)</td>"] | join("")) + "</tr>"] | join("\n"))
    + "</tbody></table></div>";

($distribution | rows) as $usage
| ($usage[-1][1] | tonumber | if . == 0 then 1 else . end) as $max
| ($budgets | rows) as $user_budgets
| ($recommendations | rows) as $suggestions
| [
    "<!doctype html>",
    "<html lang=\"en\" class=\"report report--budget-advisor\"><head>",
    "<meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">",
    "<title>\($title | esc): \($enterprise | esc)</title>",
    "<style>",
    "*{box-sizing:border-box}body{max-width:1050px;margin:2rem auto;padding:0 1.25rem;line-height:1.55}",
    "header{border-bottom:3px solid;padding-bottom:1rem}header p{margin:.4rem 0}h1{font-size:clamp(1.6rem,4vw,2.4rem);line-height:1.2;margin:.4rem 0;overflow-wrap:anywhere}",
    ".eyebrow{font-size:.8rem;text-transform:uppercase;letter-spacing:.12em;font-weight:650}.brand{display:flex;align-items:center;gap:.65rem;flex-wrap:wrap;font-weight:650;overflow-wrap:anywhere}.brand img{width:auto;max-width:100%;object-fit:contain}",
    "section{margin:1.75rem 0}h2{font-size:1.3rem;margin:0 0 .75rem}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:.75rem}.card{border:1px solid;padding:.85rem 1rem}.card h3{margin:0;font-size:.95rem}.card p{margin:.25rem 0}.card .n{font-size:1.5rem;font-weight:700}",
    ".note{border-left:4px solid;padding:.65rem 1rem}.note p{margin:.25rem 0}table{border-collapse:collapse;width:100%;margin:.75rem 0;font-size:.9rem}caption{text-align:left;font-weight:650;margin-bottom:.35rem}th,td{text-align:left;border:1px solid;padding:.45rem .6rem}td{overflow-wrap:anywhere}",
    "figure{margin:1rem 0}figcaption{font-weight:650}.chart-row{display:grid;grid-template-columns:3rem minmax(0,1fr) 5rem;align-items:center;gap:.6rem;margin:.45rem 0;font-variant-numeric:tabular-nums}.chart-row span:last-child{text-align:right}.chart-track{background:var(--report-surface-muted);border-radius:3px;overflow:hidden}.chart-bar{display:block;height:.75rem;border-radius:3px}",
    "footer{border-top:1px solid;margin-top:1.5rem;padding:1rem 0;font-size:.85rem}",
    "@media print{body{margin:0;padding:0;max-width:none}figure,.card,tr{break-inside:avoid}thead{display:table-header-group}.chart-bar{print-color-adjust:exact;-webkit-print-color-adjust:exact}}",
    $theme,
    (if $color == "" then "" else ":root{--brand:\($color);--report-heading:\($color)}" end),
    "</style>",
    (if $css == "" then "" else "<style>\($css)</style>" end),
    "</head><body><header>",
    (if $name == "" and $logo == "" then "" else "<div class=\"brand\">"
        + (if $logo == "" then "" else "<img class=\"logo\" src=\"\($logo | esc)\" alt=\"\(if $name == "" then "Brand logo" else "" end)\">" end)
        + ($name | esc) + "</div>" end),
    "<p class=\"eyebrow\">GitHub Enterprise | Copilot AI credits</p><h1>\($title | esc)</h1>",
    "<p>Enterprise: <strong>\($enterprise | esc)</strong></p>",
    "</header><main><section><h2>Budget overview</h2>",
    "<p>Generated <time datetime=\"\($generated | esc)\">\($generated | esc)</time> | Look-back: \($days | esc) \(if $days == "1" then "day" else "days" end) (\($window | esc))</p>",
    "<div class=\"cards\">",
    "<article class=\"card\"><h3>Current Universal budget</h3><p class=\"n\">\(if $verified | not then "Unverified" elif $current == "" then "Not configured" else "$\($current | esc).00" end)</p></article>",
    "<article class=\"card\"><h3>Suggested Universal budget</h3><p class=\"n\">$\($suggested | esc)</p><p>Per user, based on the 90th percentile rounded up to the next 100 credits.</p></article>",
    "<article class=\"card\"><h3>Licensed users</h3><p class=\"n\">\($users | esc)</p></article>",
    "<article class=\"card\"><h3>Total AI credits</h3><p class=\"n\">\($total | esc)</p><p>\($mean | esc) average per user</p></article></div>",
    "<div class=\"note\(if $verified then "" else " warning" end)\">"
        + (if $verified then "" else "<p><strong>Existing budgets could not be verified.</strong></p>" end)
        + "<p>\($advice | esc)</p></div>",
    "<p>Alternative Universal amounts: $\($p75 | esc) per user at P75 or $\($p95 | esc) at P95.</p>",
    (if $usage_errors == "0" then "" else "<p class=\"note warning\">\($usage_errors | esc) billing API calls returned empty responses. Usage estimates may be incomplete.</p>" end),
    "</section><section><h2>Per-user usage distribution</h2>",
    "<figure class=\"chart\"><figcaption>Observed usage by percentile in AI credits</figcaption><div aria-hidden=\"true\">",
    ([$usage | to_entries[]
        | .key as $index | .value as $row
        | (if ($palette | length) > 0 then $palette[$index % ($palette | length)] else "var(--brand, #0969da)" end) as $fill
        | "<div class=\"chart-row\"><span>\($row[0] | esc)</span><span class=\"chart-track\"><span class=\"chart-bar\" style=\"width:\(($row[1] | tonumber) / $max * 100)%;background:\($fill)\"></span></span><span>\($row[1] | esc)</span></div>"
    ] | join("\n")),
    "</div></figure>",
    table("Usage thresholds"; ["Percentile", "AI credits", "USD", "Licensed users above threshold"];
        [$usage[] | .[0:3] + ["\(.[3]) of \($users)"]]),
    "</section>",
    (if $verified then
        "<section><h2>Existing user budgets</h2>"
        + (if ($user_budgets | length) == 0 then "<p>No active user budgets found.</p>"
           else table("Active AI credit budgets by user"; ["Login", "Budget (USD)"]; [$user_budgets[] | [.[0], "$\(.[1]).00"]]) end)
        + "</section><section><h2>Individual user budget suggestions</h2>"
        + (if ($suggestions | length) == 0 then "<p>No users exceeded their current user budget or, where one is not configured, the suggested Universal budget.</p>"
           else "<p>Usage exceeds the existing user budget or, if none exists, the suggested Universal budget. Suggested amounts round usage up to the nearest $10.</p>"
                + table("Recommended budget changes"; ["Login", "AI credits", "Usage (USD)", "Current user budget", "Suggested budget", "Action"]; $suggestions) end)
        + "</section>"
      else "" end),
    "</main><footer><p>Read-only advisory report. One AI credit is approximately $0.01 USD. Code completions are not billed in AI credits.</p>",
    (if $footer == "" then "" else "<p>\($footer | esc)</p>" end),
    "</footer></body></html>"
] | join("\n")
'

mkdir -p -- "$REPORT_DIR" || err "Could not create report directory: ${REPORT_DIR}"
_generated_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
_report_path="${REPORT_DIR}/copilot-budget-advisor-${GITHUB_ENTERPRISE}-${_generated_at//[-:]/}.html"
_report_tmp=$(mktemp "${REPORT_DIR}/.copilot-budget-advisor.XXXXXX") || err "Could not create a temporary report in ${REPORT_DIR}"
trap 'rm -f -- "$_report_tmp"' EXIT

jq -nr \
    --arg enterprise "$GITHUB_ENTERPRISE" --arg generated "$_generated_at" \
    --arg days "$LOOKBACK_DAYS" --arg window "$_WINDOW_START_LABEL" \
    --arg users "$_count" --arg total "$_sum" --arg mean "$_mean" \
    --arg suggested "$_suggested_usd" --arg p75 "$_p75_usd" --arg p95 "$_p95_usd" \
    --arg current "${_universal_amount:-}" --arg advice "$_universal_advice" \
    --argjson verified "$_budgets_verified" --arg usage_errors "$_billing_errors" \
    --rawfile distribution <(printf '%s' "$_distribution") \
    --rawfile budgets <(printf '%s' "${_user_budgets:-}") \
    --rawfile recommendations <(printf '%s' "$_recommendations") \
    --arg name "$BRAND_NAME" --arg title "${BRAND_TITLE:-Copilot Budget Advisor}" \
    --arg logo "$LOGO_URI" --arg color "$BRAND_COLOR" --arg footer "$BRAND_FOOTER" \
    --argjson palette "$PALETTE_JSON" --arg theme "$REPORT_THEME_CSS" \
    --rawfile css <(printf '%s' "$CSS_TEXT") \
    "$JQ_HTML" > "$_report_tmp" || err "Could not render the HTML budget report"
mv -f -- "$_report_tmp" "$_report_path" || err "Could not save HTML report: ${_report_path}"
trap - EXIT
print_success "Suggested Universal budget: \$${_suggested_usd} per user  (${_suggested} credits)"
print_success "HTML report written: ${_report_path}"
