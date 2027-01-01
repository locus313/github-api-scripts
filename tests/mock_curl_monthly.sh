#!/usr/bin/env bash
# Focused curl mock for functional tests of github-monthly-issues-report.
set -euo pipefail

body_file=""
header_file=""
write_format=""
url=""
while (($#)); do
  case "$1" in
    -o) body_file="$2"; shift 2 ;;
    -D) header_file="$2"; shift 2 ;;
    -w) write_format="$2"; shift 2 ;;
    -H|-X|-d) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done

printf '%s\n' "$url" >> "${MOCK_CURL_LOG:-/dev/null}"
code=200
body='[]'
next_url=""

if [[ "$url" == */user ]]; then
  body='{"login":"test-user"}'
elif [[ "$url" =~ /issues/([0-9]+)/timeline ]]; then
  issue_number="${BASH_REMATCH[1]}"
  page=1
  [[ "$url" =~ [\?\&]page=([0-9]+) ]] && page="${BASH_REMATCH[1]}"
  case "${issue_number}:${page}" in
    1:1) body="${MOCK_TIMELINE_1_PAGE1:-[]}"; next_url="${MOCK_TIMELINE_1_NEXT:-}" ;;
    1:2) body="${MOCK_TIMELINE_1_PAGE2:-[]}" ;;
    2:1) body="${MOCK_TIMELINE_2_PAGE1:-[]}" ;;
    *) body='[]' ;;
  esac
elif [[ "$url" == *"/issues?"* ]]; then
  page=1
  [[ "$url" =~ [\?\&]page=([0-9]+) ]] && page="${BASH_REMATCH[1]}"
  case "$page" in
    1) body="${MOCK_ISSUES_PAGE1:-[]}"; next_url="${MOCK_ISSUES_NEXT:-}" ;;
    2) body="${MOCK_ISSUES_PAGE2:-[]}" ;;
    *) body='[]' ;;
  esac
else
  code=404
  body='{"message":"not found"}'
fi

if [[ -n "$body_file" ]]; then
  printf '%s' "$body" > "$body_file"
fi
if [[ -n "$header_file" ]]; then
  printf 'HTTP/2 %s\r\n' "$code" > "$header_file"
  if [[ -n "$next_url" ]]; then
    printf 'Link: <%s>; rel="next"\r\n' "$next_url" >> "$header_file"
  fi
  printf '\r\n' >> "$header_file"
fi
if [[ -n "$write_format" ]]; then
  printf '%s' "$code"
elif [[ -z "$body_file" ]]; then
  printf '%s\n%s' "$body" "$code"
fi
