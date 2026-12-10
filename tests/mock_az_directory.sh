#!/usr/bin/env bash
# =============================================================================
# mock_az_directory.sh
#
# Azure CLI mock for directory tests. MOCK_AZ_LOGGED_IN optionally enables a
# session; MOCK_AZ_TOKEN_FAIL optionally fails access-token acquisition.
#
# Usage:
#   Copy to a mock PATH directory as az.
#
# Requirements:
#   - bash
# =============================================================================

set -euo pipefail

case "$*" in
  "account show") [[ "${MOCK_AZ_LOGGED_IN:-false}" == true ]] ;;
  "account get-access-token"*)
    [[ "${MOCK_AZ_TOKEN_FAIL:-false}" != true ]] || exit 1
    printf '%s\n' 'fake-graph-token'
    ;;
  *) exit 1 ;;
esac
