#!/usr/bin/env bash
# =============================================================================
# github-get-audit-log-by-ip.sh
#
# Extracts every GitHub Enterprise audit log event (web, API and Git) whose
# actor_ip matches the given IP address and prints them as a JSON array.
# Source IP disclosure must be enabled in the enterprise audit log settings,
# otherwise no events carry an actor_ip.
#
# Usage:
#   export GITHUB_TOKEN=ghp_yourtoken
#   export ENTERPRISE=my-enterprise
#   export ACTOR_IP=203.0.113.10
#   ./github-get-audit-log-by-ip.sh > audit-log.json
#
# Environment variables:
#   GITHUB_TOKEN    Required. Enterprise owner PAT with read:audit_log scope
#   ENTERPRISE      Required. GitHub Enterprise slug
#   ACTOR_IP        Required. IPv4 or IPv6 address to search for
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
ENTERPRISE=${ENTERPRISE:-''}
ACTOR_IP=${ACTOR_IP:-''}
API_URL_PREFIX=${API_URL_PREFIX:-'https://api.github.com'}

require_env_var GITHUB_TOKEN "GitHub token"
require_env_var ENTERPRISE "GitHub enterprise"
require_env_var ACTOR_IP "Actor IP address"
validate_slug "${ENTERPRISE}" "enterprise"
# Hex digits, dots and colons only: covers IPv4/IPv6 and keeps the query string safe
[[ "${ACTOR_IP}" =~ ^[0-9a-fA-F.:]+$ ]] || err "Invalid ACTOR_IP '${ACTOR_IP}': expected an IPv4 or IPv6 address"
require_command jq
validate_github_token bearer

# include=all adds Git events, which the endpoint omits by default.
# The 404/422 sentinel cases yield [] (gh_api_paginate prints nothing).
gh_api_paginate "/enterprises/${ENTERPRISE}/audit-log?phrase=actor_ip:${ACTOR_IP}&include=all&per_page=100" \
  | jq -s '.'
