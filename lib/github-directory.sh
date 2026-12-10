#!/usr/bin/env bash
# =============================================================================
# github-directory.sh
#
# Shared Entra ID and JumpCloud department lookups. Source after
# github-common.sh. JumpCloud takes priority when its API key is configured.
#
# Environment variables:
#   JUMPCLOUD_API_KEY  Optional. JumpCloud admin API key
#   UPN_DOMAIN         Optional. Fallback email domain and Entra discovery domain
#   ENTRA_TENANT       Optional. Explicit Entra tenant ID
#
# Requirements:
#   - curl
#   - jq
#   - az (optional; authenticated with Microsoft Graph User.Read.All for Entra)
#
# Caller settings:
#   NO_ENTRA / NO_JUMPCLOUD  Optional. Set to true to disable a provider
# =============================================================================

set -euo pipefail

derive_upn() {
    local login="$1" domain="$2"
    if [[ -z "$domain" ]]; then
        echo "$login"
        return
    fi
    # Managed-user logins append an enterprise suffix after the last underscore.
    echo "${login%_*}@${domain}"
}

initialize_directory() {
    GRAPH_TOKEN=""
    ENTRA_ENABLED=false
    JUMPCLOUD_ENABLED=false
    if [[ "${NO_JUMPCLOUD:-false}" != true && -n "${JUMPCLOUD_API_KEY:-}" ]]; then
        JUMPCLOUD_ENABLED=true
        print_status "Using JumpCloud for department enrichment." >&2
    elif [[ "${NO_ENTRA:-false}" == true ]]; then
        print_warning "Directory enrichment disabled." >&2
    elif ! command -v az > /dev/null 2>&1; then
        print_warning "az CLI is not installed; directory enrichment disabled. Configure JumpCloud or install az and run az login." >&2
    elif ! az account show > /dev/null 2>&1; then
        print_warning "az CLI is not logged in; directory enrichment disabled. Run az login." >&2
    else
        if [[ -z "${ENTRA_TENANT:-}" && -n "${UPN_DOMAIN:-}" ]]; then
            local discovery tenant
            if discovery=$(curl -fsS "https://login.microsoftonline.com/${UPN_DOMAIN}/.well-known/openid-configuration") \
                && tenant=$(jq -er '.issuer | capture("/(?<id>[0-9a-fA-F-]{36})/?$").id' <<< "$discovery"); then
                ENTRA_TENANT="$tenant"
            else
                print_warning "Could not discover Entra tenant; using the active az tenant." >&2
            fi
        fi
        local args=()
        [[ -z "${ENTRA_TENANT:-}" ]] || args+=(--tenant "$ENTRA_TENANT")
        if GRAPH_TOKEN=$(az account get-access-token --resource https://graph.microsoft.com \
            "${args[@]}" --query accessToken -o tsv) && [[ -n "$GRAPH_TOKEN" ]]; then
            ENTRA_ENABLED=true
            print_status "Using Entra ID for department enrichment." >&2
        else
            print_warning "Could not get a Graph token; directory enrichment disabled. Check User.Read.All and ENTRA_TENANT." >&2
        fi
    fi
}

directory_unknown() {
    jq -cn --arg status "$1" \
        '{department:"Unknown",jobTitle:"",displayName:"",mail:"",lookup_status:$status}'
}

directory_user_info() {
    local provider="$1" query="$2" response users escaped
    if [[ -z "$query" ]]; then
        directory_unknown no_identity
        return
    fi
    if [[ "$provider" == entra ]]; then
        # OData string literals escape apostrophes by doubling them.
        escaped="${query//\'/\'\'}"
        if ! response=$(curl -fsSG \
            -H "Authorization: Bearer ${GRAPH_TOKEN}" -H "ConsistencyLevel: eventual" \
            --data-urlencode "\$filter=mail eq '${escaped}' or userPrincipalName eq '${escaped}'" \
            --data-urlencode "\$select=displayName,department,jobTitle,mail,userPrincipalName" \
            "https://graph.microsoft.com/v1.0/users"); then
            print_warning "Microsoft Graph lookup failed; user counted as Unknown." >&2
            directory_unknown error
            return
        fi
        users=$(jq -ce '.value | select(type == "array")' <<< "$response") || {
            print_warning "Invalid Microsoft Graph response; user counted as Unknown." >&2
            directory_unknown error
            return
        }
    else
        if ! response=$(curl -fsSG \
            -H "x-api-key: ${JUMPCLOUD_API_KEY}" -H "Accept: application/json" \
            --data-urlencode "filter=email:\$eq:${query}" \
            "https://console.jumpcloud.com/api/systemusers"); then
            print_warning "JumpCloud lookup failed; user counted as Unknown." >&2
            directory_unknown error
            return
        fi
        users=$(jq -ce 'if type == "array" then . else .results end
            | select(type == "array")' <<< "$response") || {
            print_warning "Invalid JumpCloud response; user counted as Unknown." >&2
            directory_unknown error
            return
        }
    fi
    if [[ "$(jq 'length' <<< "$users")" -gt 1 ]]; then
        print_warning "Directory lookup matched multiple users; user counted as Unknown." >&2
        directory_unknown ambiguous
        return
    fi
    jq -c --arg provider "$provider" '
        if length == 0 then
            {department:"Unknown",jobTitle:"",displayName:"",mail:"",lookup_status:"not_found"}
        else .[0] | {
            department: (if (.department | type) == "string" and (.department | test("\\S"))
                then .department else "Unknown" end),
            jobTitle: (.jobTitle // ""),
            displayName: (if $provider == "entra" then .displayName // ""
                else [.firstname, .lastname] | map(select(. != null and . != "")) | join(" ") end),
            mail: (.mail // .email // ""),
            lookup_status: "matched"
        } end' <<< "$users"
}

graph_user_info() {
    if [[ "${ENTRA_ENABLED:-false}" != true ]]; then
        printf '%s\n' '{"department":"N/A","jobTitle":"","displayName":"","mail":"","lookup_status":"disabled"}'
    else
        directory_user_info entra "$1"
    fi
}

jumpcloud_user_info() {
    if [[ "${JUMPCLOUD_ENABLED:-false}" != true ]]; then
        printf '%s\n' '{"department":"N/A","jobTitle":"","displayName":"","mail":"","lookup_status":"disabled"}'
    else
        directory_user_info jumpcloud "$1"
    fi
}

enrich_user_info() {
    local fallback="${2:-}" result lookup_source=primary
    if [[ "${JUMPCLOUD_ENABLED:-false}" == true ]]; then
        result=$(jumpcloud_user_info "$1")
    else
        result=$(graph_user_info "$1")
    fi
    # A missing identity can fall back to UPN; a matched or ambiguous account
    # must not be replaced with another identity.
    if [[ -n "$fallback" && "$fallback" != "$1" ]] \
        && jq -e '.lookup_status == "not_found" or .lookup_status == "no_identity"' <<< "$result" > /dev/null; then
        if [[ "${JUMPCLOUD_ENABLED:-false}" == true ]]; then
            result=$(jumpcloud_user_info "$fallback")
        else
            result=$(graph_user_info "$fallback")
        fi
        lookup_source=upn_fallback
    fi
    jq -c --arg source "$lookup_source" '. + {lookup_source:$source}' <<< "$result"
}
