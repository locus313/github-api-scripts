#!/usr/bin/env bash
# =============================================================================
# mock_curl_deploy_keys.sh
#
# Endpoint-aware deploy-key inventory fixtures. MOCK_DEPLOY_SCENARIO selects
# pagination, permission failures, malformed responses, or GraphQL discovery.
# =============================================================================

set -euo pipefail

url=""
output_file=""
payload=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) output_file="$2"; shift 2 ;;
    -d) payload="$2"; shift 2 ;;
    -H|-w|-X) shift 2 ;;
    https://*) url="$1"; shift ;;
    *) shift ;;
  esac
done

scenario=${MOCK_DEPLOY_SCENARIO:-normal}
code=200
body='[]'
case "${url}" in
  */user) body='{"login":"admin"}' ;;
  */enterprises/my-enterprise/organizations*)
    case "${scenario}" in
      graphql*|denied) code=404; body='{}' ;;
      pagination)
        if [[ "${url}" == *'page=1' ]]; then
          body=$(jq -nc '{organizations: [range(1;101) | {login: ("org-" + tostring)}]}')
        else
          body='{"organizations":[{"login":"my-org"}]}'
        fi
        ;;
      *) body='{"organizations":[{"login":"my-org"}]}' ;;
    esac
    ;;
  */graphql)
    if [[ "${scenario}" == denied ]]; then
      body='{"errors":[{"message":"Forbidden"}]}'
    elif [[ "${scenario}" == graphql-malformed ]]; then
      body='{"data":{"enterprise":{"organizations":{"nodes":[]}}}}'
    elif [[ "${scenario}" == graphql-pagination || "${scenario}" == graphql-partial ]]; then
      if [[ "${payload}" != *'cursor-token'* ]]; then
        body='{"data":{"enterprise":{"organizations":{"nodes":[{"login":"my-org"}],"pageInfo":{"hasNextPage":true,"endCursor":"cursor-token"}}}}}'
      elif [[ "${scenario}" == graphql-partial ]]; then
        body='{"errors":[{"message":"Forbidden on second page"}]}'
      else
        body='{"data":{"enterprise":{"organizations":{"nodes":[{"login":"org-1"}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}'
      fi
    else
      body='{"data":{"enterprise":{"organizations":{"nodes":[{"login":"my-org"}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}'
    fi
    ;;
  */orgs/my-org/repos*)
    case "${scenario}" in
      org-error) code=404 ;;
      pagination)
        if [[ "${url}" == *'page=1' ]]; then
          body=$(jq -nc '[range(1;101) | {full_name: ("my-org/empty-" + tostring)}]')
        else
          body='[{"full_name":"my-org/app","archived":true}]'
        fi
        ;;
      *) body='[{"full_name":"my-org/app"},{"full_name":"my-org/no-keys"}]' ;;
    esac
    ;;
  */repos/my-org/app/keys*)
    case "${scenario}" in
      forbidden) code=403 ;;
      missing) code=404 ;;
      invalid-status) code=422 ;;
      malformed) body='not-json' ;;
      wrong-shape) body='{"message":"Not a list"}' ;;
      pagination)
        if [[ "${url}" == *'page=1' ]]; then
          body=$(jq -nc '[range(1;101) | {id: ., title: "build", key: "ssh-ed25519 AAAA", created_at: "2026-01-01T00:00:00Z", read_only: true, verified: true}]')
        else
          body='[{"id":101,"title":"CI, \"primary\"","key":"ssh-ed25519 BBBB","added_by":"jane-doe","created_at":"2026-01-02T00:00:00Z","last_used":"2026-12-01T12:00:00Z","read_only":false,"verified":false,"enabled":false},{"id":102,"title":"line\nbreak","key":"ssh-ed25519 CCCC","created_at":"2026-01-03T00:00:00Z","added_by":null,"last_used":null,"enabled":null,"read_only":true,"verified":true}]'
        fi
        ;;
      *)
        body='[{"id":1,"title":"CI, \"primary\"","key":"ssh-ed25519 BBBB","added_by":"jane-doe","created_at":"2026-01-02T00:00:00Z","last_used":"2026-12-01T12:00:00Z","read_only":false,"verified":false,"enabled":false}]'
        ;;
    esac
    ;;
  */repos/my-org/no-keys/keys*|*/repos/my-org/empty-*/keys*|*/orgs/org-*/repos*) ;;
  *) printf 'Unexpected mock URL: %s\n' "${url}" >&2; exit 1 ;;
esac

if [[ -n "${output_file}" ]]; then
  printf '%s' "${body}" > "${output_file}"
  printf '%s' "${code}"
else
  printf '%s\n%s' "${body}" "${code}"
fi
