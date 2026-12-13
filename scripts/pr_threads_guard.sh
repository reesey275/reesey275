#!/usr/bin/env bash
# Read-only review thread guard. Human owners resolve threads in GitHub UI.
set -euo pipefail

PR="${1:-}"
STRICT=false

print_usage() {
  printf '%s\n' \
    'Usage: pr_threads_guard.sh <PR_NUMBER|PR_URL> [--check] [--strict]' \
    '  --check   Read-only inspection (default).' \
    '  --strict  Fail on every unresolved thread, including outdated threads.' \
    'Exit codes: 0 clear, 1 blocking threads, 2 usage error, 3 API error.' \
    'Thread resolution is performed only by the human owner in GitHub UI.'
}

if [[ "${PR}" == "-h" || "${PR}" == "--help" ]]; then
  print_usage
  exit 0
fi
if [[ "${PR}" =~ /pull/([0-9]+) ]]; then
  PR="${BASH_REMATCH[1]}"
fi
if ! [[ "${PR}" =~ ^[1-9][0-9]*$ ]]; then
  print_usage
  exit 2
fi
shift
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) shift ;;
    --strict) STRICT=true; shift ;;
    -h|--help) print_usage; exit 0 ;;
    *) printf 'Error: unsupported option: %s\n' "$1" >&2
       print_usage
       exit 2 ;;
  esac
done

# ─────────────────────────────────────────────────────────────
# Prerequisites
# ─────────────────────────────────────────────────────────────

command -v gh >/dev/null || { echo "❌ gh CLI not found"; exit 3; }
command -v jq >/dev/null || { echo "❌ jq not found"; exit 3; }

# Get repo info from current directory
REPO_INFO="$(gh repo view --json owner,name 2>/dev/null)" || {
  echo "❌ Not in a GitHub repository or gh not authenticated"
  exit 3
}
OWNER="$(jq -r '.owner.login' <<<"${REPO_INFO}")"
REPO="$(jq -r '.name' <<<"${REPO_INFO}")"

# ─────────────────────────────────────────────────────────────
# GraphQL Queries
# ─────────────────────────────────────────────────────────────

# shellcheck disable=SC2016  # GraphQL queries intentionally use single quotes
QUERY_THREADS='
query($owner: String!, $name: String!, $number: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) {
      title
      reviewThreads(first: 100, after: $after) {
        pageInfo {
          hasNextPage
          endCursor
        }
        nodes {
          id
          isResolved
          isOutdated
          path
          line
          comments(first: 1) {
            nodes {
              author { login }
              body
            }
          }
        }
      }
    }
  }
}
'

# ─────────────────────────────────────────────────────────────
# Diagnostics (stderr only, credentials redacted)
# ─────────────────────────────────────────────────────────────

redact_diagnostic() {
  sed -E \
    -e 's/(gh[pousr]_)[A-Za-z0-9_]+/\1[REDACTED]/g' \
    -e 's/github_pat_[A-Za-z0-9_]+/github_pat_[REDACTED]/g' \
    -e 's/([Aa]uthorization:[[:space:]]*).*/\1[REDACTED]/' \
    -e 's/([Bb]earer[[:space:]]+)[^[:space:]]+/\1[REDACTED]/g'
}

emit_error() {
  printf '%s\n' "$@" | redact_diagnostic >&2
}

report_graphql_errors() {
  jq -r '.errors[]? | "   - " + ((.message // "(no message)") | tostring)' \
    <<<"$1" 2>/dev/null | redact_diagnostic >&2 || true
}

# ─────────────────────────────────────────────────────────────
# Fetch all threads (paginated)
# stdout: structured JSON result only. Failures: stderr, exit 3.
# ─────────────────────────────────────────────────────────────

fetch_all_threads() {
  local all_threads="[]"
  local cursor=""
  local pr_title=""
  local page=1

  while true; do
    local query_args=(-f query="${QUERY_THREADS}" -F owner="${OWNER}" -F name="${REPO}" -F number="${PR}")
    if [[ -n "${cursor}" ]]; then
      query_args+=(-F after="${cursor}")
    fi

    local result="" gh_stderr="" gh_line="" stderr_file gh_status=0
    stderr_file="$(mktemp)"
    result="$(gh api graphql "${query_args[@]}" 2>"${stderr_file}")" || gh_status=$?
    gh_stderr="$(cat "${stderr_file}")"
    rm -f "${stderr_file}"

    if [[ ${gh_status} -ne 0 ]]; then
      emit_error "❌ GitHub CLI GraphQL request failed (page ${page}, exit ${gh_status})."
      if [[ -n "${gh_stderr}" ]]; then
        while IFS= read -r gh_line; do
          emit_error "   ${gh_line}"
        done <<<"${gh_stderr}"
      fi
      report_graphql_errors "${result}"
      exit 3
    fi

    if ! jq -e 'type == "object"' >/dev/null 2>&1 <<<"${result}"; then
      emit_error "❌ Invalid GitHub API response (page ${page}): expected a JSON object."
      exit 3
    fi

    if jq -e '(.errors // []) | length > 0' >/dev/null 2>&1 <<<"${result}"; then
      emit_error "❌ GitHub GraphQL API returned errors (page ${page}):"
      report_graphql_errors "${result}"
      exit 3
    fi

    if ! jq -e '.data | type == "object"' >/dev/null 2>&1 <<<"${result}"; then
      emit_error "❌ Invalid GitHub API response (page ${page}): missing data object."
      exit 3
    fi

    if jq -e '.data.repository.pullRequest == null' >/dev/null 2>&1 <<<"${result}"; then
      emit_error \
        "❌ Pull request #${PR} not found in ${OWNER}/${REPO}" \
        "   Possible causes: wrong PR number, wrong repository, or insufficient permissions"
      exit 3
    fi

    if ! jq -e '.data.repository.pullRequest.reviewThreads
        | (.nodes | type == "array")
          and (.pageInfo.hasNextPage | type == "boolean")
          and (.pageInfo.hasNextPage == false or (.pageInfo.endCursor | type == "string"))' \
        >/dev/null 2>&1 <<<"${result}"; then
      emit_error "❌ Invalid GitHub API response (page ${page}): malformed reviewThreads structure."
      exit 3
    fi

    # Extract title (only on first page)
    if [[ -z "${pr_title}" ]]; then
      pr_title="$(jq -r '.data.repository.pullRequest.title // "(unknown)" | tostring' <<<"${result}")"
    fi

    local page_threads
    page_threads="$(jq '.data.repository.pullRequest.reviewThreads.nodes' <<<"${result}")"
    all_threads="$(echo "${all_threads}" "${page_threads}" | jq -s 'add')"

    # Check for next page
    local has_next
    has_next="$(echo "${result}" | jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage')"
    if [[ "${has_next}" != "true" ]]; then
      break
    fi

    cursor="$(echo "${result}" | jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.endCursor')"
    page=$((page + 1))

    # Safety limit
    if [[ ${page} -gt 50 ]]; then
      echo "Error: Review thread pagination exceeded the safety limit." >&2
      exit 3
    fi
  done

  jq -n --arg title "${pr_title}" --argjson threads "${all_threads}" \
    '{title: $title, threads: $threads}'
}

# ─────────────────────────────────────────────────────────────
# Filter for active threads
# ─────────────────────────────────────────────────────────────

filter_active_threads() {
  local threads="$1"
  local strict="$2"

  if [[ "${strict}" == "true" ]]; then
    # Strict: any unresolved thread counts
    echo "${threads}" | jq '[.[] | select(.isResolved == false)]'
  else
    # Standard: only unresolved AND not outdated
    echo "${threads}" | jq '[.[] | select(.isResolved == false and .isOutdated == false)]'
  fi
}

# ─────────────────────────────────────────────────────────────
# Display thread info
# ─────────────────────────────────────────────────────────────

display_threads() {
  local threads="$1"
  local count
  count="$(echo "${threads}" | jq 'length')"

  if [[ "${count}" -eq 0 ]]; then
    return 0
  fi

  echo ""
  echo "─────────────────────────────────────────────────────────────"
  while read -r thread; do
    local path_file
    path_file="$(echo "${thread}" | jq -r '.path // "(no path)"')"
    local line
    line="$(echo "${thread}" | jq -r '.line // "(no line)"')"
    local author
    author="$(echo "${thread}" | jq -r '.comments.nodes[0].author.login // "(unknown)"')"
    local body
    body="$(echo "${thread}" | jq -r '.comments.nodes[0].body // "(no body)"' | head -c 200)"
    local is_outdated
    is_outdated="$(echo "${thread}" | jq -r '.isOutdated')"
    local thread_id
    thread_id="$(echo "${thread}" | jq -r '.id')"

    echo ""
    echo "📍 ${path_file}:${line}"
    echo "   ID: ${thread_id}"
    echo "   Author: ${author}"
    echo "   Outdated: ${is_outdated}"
    echo "   Comment: ${body}..."
  done < <(echo "${threads}" | jq -c '.[]')
  echo ""
  echo "─────────────────────────────────────────────────────────────"
}

echo "== Fetching review threads for PR #${PR} =="
THREAD_RESULT="$(fetch_all_threads)" || exit 3
THREADS="$(jq -e '.threads | if type == "array" then . else error("invalid threads") end' <<<"${THREAD_RESULT}" 2>/dev/null)" || {
  emit_error "❌ Internal error: review thread result was not valid structured JSON."
  exit 3
}
PR_TITLE="$(jq -r '.title' <<<"${THREAD_RESULT}")"

# shellcheck disable=SC2034  # TOTAL used for context/debugging
TOTAL="$(echo "${THREADS}" | jq 'length')"

# Calculate all three thread states for visibility
# THREADS contains ALL threads - filter for unresolved ones
UNRESOLVED_TOTAL="$(echo "${THREADS}" | jq '[.[] | select(.isResolved == false)] | length')"
UNRESOLVED_ACTIVE="$(echo "${THREADS}" | jq '[.[] | select(.isResolved == false and .isOutdated == false)] | length')"
UNRESOLVED_OUTDATED="$(echo "${THREADS}" | jq '[.[] | select(.isResolved == false and .isOutdated == true)] | length')"

# Get threads that are blocking based on mode
ACTIVE_THREADS="$(filter_active_threads "${THREADS}" "${STRICT}")"
ACTIVE_COUNT="$(echo "${ACTIVE_THREADS}" | jq 'length')"

if [[ "${STRICT}" == "true" ]]; then
  MODE_DESC="STRICT (ALL unresolved threads block)"
else
  MODE_DESC="STANDARD (only active threads block)"
fi

echo ""
echo "== PR #${PR}: ${PR_TITLE} =="
echo "Mode: ${MODE_DESC}"
echo "Operation: check"
echo ""
echo "Thread States:"
echo "  📊 Unresolved Total:    ${UNRESOLVED_TOTAL}"
echo "  🔴 Unresolved Active:   ${UNRESOLVED_ACTIVE} (not outdated)"
echo "  🟡 Unresolved Outdated: ${UNRESOLVED_OUTDATED} (code changed under them)"
echo "  🚫 Blocking Count:      ${ACTIVE_COUNT} (based on mode)"


if [[ "${ACTIVE_COUNT}" -eq 0 ]]; then
  echo ""
  if [[ "${UNRESOLVED_OUTDATED}" -gt 0 ]]; then
    echo "⚠️  HUMAN HANDOFF PENDING: ${UNRESOLVED_OUTDATED} outdated thread(s)"
    echo "   are non-blocking in STANDARD mode, but remain unresolved."
    echo "   Required human action: inspect each audit reply and resolve"
    echo "   the thread in GitHub UI before merge when strict governance applies."
  else
    echo "✅ No unresolved review threads. Safe to proceed."
  fi
  exit 0
fi

echo ""
if [[ "${STRICT}" == "true" && "${UNRESOLVED_ACTIVE}" -eq 0 && "${UNRESOLVED_OUTDATED}" -gt 0 ]]; then
  echo "❌ HUMAN HANDOFF REQUIRED: ${ACTIVE_COUNT} addressed/outdated thread(s)"
  echo "   remain unresolved. Technical checks may be green; this is a"
  echo "   human-governance gate, not a code or test failure."
  echo ""
  echo "Required human action: inspect the corrective commits and audit reply,"
  echo "then resolve each thread in the GitHub UI."
else
  echo "❌ ACTIONABLE REVIEW FEEDBACK: ${ACTIVE_COUNT} blocking thread(s)"
  echo "   remain current or unresolved."
  echo ""
  echo "For each current thread:"
  echo "  1. Push a corrective change and add an audit reply, or"
  echo "  2. Reply with rationale, or"
  echo "  3. Create a follow-up issue and reply with 'Tracked in #XXX'."
  echo ""
  echo "After the technical disposition, a human owner must resolve the thread"
  echo "in GitHub UI before merge under strict governance."
fi

echo ""
echo "Thread resolution is a human-only operation in GitHub UI."

display_threads "${ACTIVE_THREADS}"

echo ""
if [[ "${STRICT}" == "true" ]]; then
  echo "Action required: complete the technical disposition and human resolution"
  echo "before rerunning strict governance checks."
else
  echo "Action required: complete the technical disposition before rerunning checks."
  echo "Human thread resolution remains required before merge."
fi
exit 1
