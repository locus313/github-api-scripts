#!/usr/bin/env bash
# =============================================================================
# github-report-branding.sh
#
# Shared branding preparation for HTML reports. Source github-common.sh first,
# then call prepare_report_branding before fetching report data.
#
# Environment variables:
#   BRAND_LOGO     Optional. Path to a PNG, JPEG, GIF, or SVG logo
#   BRAND_NAME     Optional. Wordmark text
#   BRAND_TITLE    Optional. Report title
#   BRAND_COLOR    Optional. Hex heading and first chart color
#   BRAND_FOOTER   Optional. Extra footer text
#   BRAND_PALETTE  Optional. Comma-separated hex chart colors
#   BRAND_CSS      Optional. Path to a stylesheet without HTML markup
#
# Requirements:
#   - bash 4+
#   - jq (when BRAND_PALETTE is set)
#   - cat, dirname
#   - base64, tr (when BRAND_LOGO is set)
# =============================================================================

set -euo pipefail

prepare_report_branding() {
  local theme_file
  theme_file="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/github-report-theme.css"
  [[ -r "${theme_file}" ]] || err "Shared report theme not readable: ${theme_file}"
  REPORT_THEME_CSS="$(cat "${theme_file}")"
  BRAND_LOGO=${BRAND_LOGO:-''}
  BRAND_NAME=${BRAND_NAME:-''}
  BRAND_TITLE=${BRAND_TITLE:-''}
  BRAND_COLOR=${BRAND_COLOR:-''}
  BRAND_FOOTER=${BRAND_FOOTER:-''}
  BRAND_PALETTE=${BRAND_PALETTE:-''}
  BRAND_CSS=${BRAND_CSS:-''}

  if [[ -n "${BRAND_COLOR}" && ! "${BRAND_COLOR}" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    err "BRAND_COLOR must be a hex color such as #0969da"
  fi
  PALETTE_JSON='[]'
  if [[ -n "${BRAND_PALETTE}" ]]; then
    [[ "${BRAND_PALETTE}" =~ ^#[0-9a-fA-F]{6}(,#[0-9a-fA-F]{6})*$ ]] \
      || err "BRAND_PALETTE must be comma-separated hex colors such as #0969da,#1a7f37"
    require_command jq
    PALETTE_JSON="$(jq -cn --arg p "${BRAND_PALETTE}" '$p | split(",")')"
  fi
  CSS_TEXT=''
  if [[ -n "${BRAND_CSS}" ]]; then
    [[ -f "${BRAND_CSS}" ]] || err "BRAND_CSS file not found: ${BRAND_CSS}"
    CSS_TEXT="$(cat "${BRAND_CSS}")"
    # Prevents the stylesheet from closing the style element.
    [[ "${CSS_TEXT}" != *"</"* ]] || err "BRAND_CSS must not contain markup"
  fi
  LOGO_URI=''
  if [[ -n "${BRAND_LOGO}" ]]; then
    [[ -f "${BRAND_LOGO}" ]] || err "BRAND_LOGO file not found: ${BRAND_LOGO}"
    local logo_mime
    case "$(printf '%s' "${BRAND_LOGO}" | tr '[:upper:]' '[:lower:]')" in
      *.png) logo_mime=image/png ;;
      *.jpg|*.jpeg) logo_mime=image/jpeg ;;
      *.gif) logo_mime=image/gif ;;
      *.svg) logo_mime=image/svg+xml ;;
      *) err "BRAND_LOGO must be a .png, .jpg, .gif or .svg file" ;;
    esac
    require_command base64
    LOGO_URI="data:${logo_mime};base64,$(base64 < "${BRAND_LOGO}" | tr -d '\n')"
  fi
}
