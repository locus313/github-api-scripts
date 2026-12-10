#!/usr/bin/env bash
set -euo pipefail

URL="${*: -1}"
QUERY=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --data-urlencode) QUERY+="$2"; shift 2 ;;
    *) shift ;;
  esac
done
CODE=200
case "${URL}" in
  https://login.microsoftonline.com/*)
    printf '%s' '{"issuer":"https://sts.windows.net/11111111-2222-3333-4444-555555555555/"}'
    exit 0
    ;;
  https://graph.microsoft.com/*|https://console.jumpcloud.com/*)
    [[ "${MOCK_DIRECTORY_FAIL:-false}" != true ]] || exit 22
    DEPARTMENT=""
    case "${QUERY}" in
      *alice@example.com*) DEPARTMENT=Engineering ;;
      *bob@example.com*) DEPARTMENT=Finance ;;
    esac
    if [[ -n "${MOCK_DIRECTORY_BODY:-}" ]]; then
      printf '%s' "${MOCK_DIRECTORY_BODY}"
    elif [[ "${URL}" == https://graph.microsoft.com/* ]]; then
      jq -cn --arg department "${DEPARTMENT}" \
        '{value:(if $department == "" then [] else [{department:$department,displayName:"Example User",jobTitle:"Developer",mail:"example@example.com"}] end)}'
    else
      jq -cn --arg department "${DEPARTMENT}" \
        '{results:(if $department == "" then [] else [{department:$department,firstname:"Example",lastname:"User",jobTitle:"Developer",email:"example@example.com"}] end)}'
    fi
    exit 0
    ;;
  */user) printf '200'; exit 0 ;;
  */consumed-licenses*page=2)
    CODE=${MOCK_LICENSE_PAGE2_CODE:-200}
    BODY=${MOCK_LICENSE_PAGE2_BODY:-'{"total_seats_consumed":123,"users":[]}'}
    ;;
  */consumed-licenses*)
    CODE=${MOCK_LICENSE_CODE:-200}
    BODY=${MOCK_LICENSE_BODY:-'{"total_seats_consumed":123,"total_seats_purchased":150,"users":[{"github_com_login":"alice_example","github_com_verified_domain_emails":["alice@example.com"]},{"github_com_login":"bob_example","github_com_verified_domain_emails":[]}]}'}
    ;;
  */advanced-security*page=2)
    CODE=${MOCK_SECURITY_PAGE2_CODE:-200}
    BODY=${MOCK_SECURITY_PAGE2_BODY:-'{"total_advanced_security_committers":10,"repositories":[]}'}
    ;;
  *advanced_security_product=code_security*)
    CODE=${MOCK_CODE_CODE:-200}
    BODY='{"total_advanced_security_committers":8,"purchased_advanced_security_committers":10,"repositories":[{"advanced_security_committers_breakdown":[{"user_login":"alice_example"}]}]}'
    ;;
  *advanced_security_product=secret_protection*)
    CODE=${MOCK_SECRET_CODE:-200}
    BODY='{"total_advanced_security_committers":9,"purchased_advanced_security_committers":12,"repositories":[{"advanced_security_committers_breakdown":[{"user_login":"bob_example"}]}]}'
    ;;
  */advanced-security*)
    CODE=${MOCK_SECURITY_CODE:-200}
    BODY=${MOCK_SECURITY_BODY:-'{"total_advanced_security_committers":10,"purchased_advanced_security_committers":20,"repositories":[{"advanced_security_committers_breakdown":[{"user_login":"alice_example"},{"user_login":"bob_example"}]},{"advanced_security_committers_breakdown":[{"user_login":"ALICE_EXAMPLE"}]}]}'}
    ;;
  */usage/summary*)
    CODE=${MOCK_BILLING_CODE:-200}
    BODY=${MOCK_BILLING_BODY:-'{"usageItems":[{"product":"ghec","sku":"ghec_licenses","unitType":"user-months","pricePerUnit":21,"netQuantity":100.5,"grossAmount":2110.5,"discountAmount":110.5,"netAmount":2000},{"product":"ghas","sku":"ghas_licenses","unitType":"user-months","pricePerUnit":45,"netQuantity":9.5,"grossAmount":427.5,"discountAmount":0,"netAmount":427.5}]}'}
    ;;
  *) printf 'Unexpected URL: %s\n' "${URL}" >&2; exit 1 ;;
esac
printf '%s\n%s' "${BODY}" "${CODE}"
