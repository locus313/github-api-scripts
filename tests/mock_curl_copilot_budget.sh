#!/bin/bash

for url; do :; done

export MOCK_CURL_CODE=200 MOCK_CURL_LINK=""
case "$url" in
  */user) body='{}' ;;
  */copilot/billing/seats)
    body=$(jq -nc '{
      seats: (["covered", "needs-raise", "outlier"] + [range(17) | "user-\(.)"] |
        map({assignee: {login: .}}))
    }')
    ;;
  */ai_credit/usage\?*)
    case "$url" in
      *user=covered\&*) usage=5500 ;;
      *user=needs-raise\&*) usage=1200 ;;
      *user=outlier\&*) usage=6500 ;;
      *user=user-0\&*) usage=3999 ;;
      *) usage=500 ;;
    esac
    body="{\"usageItems\":[{\"grossQuantity\":${usage}}]}"
    ;;
  */settings/billing/budgets\?per_page=100\&page=1)
    if [[ "${MOCK_BUDGETS:-}" == "empty" ]]; then
      body='{"budgets":[],"has_next_page":false}'
    else
      body='{"budgets":[
        {"budget_scope":"multi_user_customer","budget_product_sku":"ai_credits","budget_amount":60},
        {"budget_scope":"multi_user_customer","budget_product_sku":"premium_requests","budget_amount":900}
      ],"has_next_page":true}'
    fi
    ;;
  */settings/billing/budgets\?per_page=100\&page=2)
    if [[ "${MOCK_BUDGETS:-}" == "unavailable" ]]; then
      MOCK_CURL_CODE=404
      body='{"message":"Not Found"}'
    else
      body='{"budgets":[
        {"budget_scope":"user","budget_product_sku":"ai_credits","user":"COVERED","budget_amount":75},
        {"budget_scope":"user","budget_product_sku":"ai_credits","user":"NEEDS-RAISE","budget_amount":10},
        {"budget_scope":"user","budget_product_sku":"ai_credits","user":"outlier","budget_amount":99,"expires_at":"2000-01-01"}
      ],"has_next_page":false}'
    fi
    ;;
  *) printf 'Unexpected mock URL: %s\n' "$url" >&2; exit 1 ;;
esac
export MOCK_CURL_BODY="$body"
exec sh "$MOCK_CURL_BASE" "$@"
