#!/usr/bin/env bash
# Rolling alert issues for the auto-update pipelines
# (docs/auto-update-spec.md §6.4).
#
#   alert.sh failed|ok TITLE BODY [DETAILS]
#
# failed  comments on the open issue titled TITLE, or opens it and sends
#         the email. DETAILS (failure-summary.sh: the failed jobs and their
#         errors) goes into the comment with a hash of it; a repeat sends
#         the email again only when DETAILS differs from the last one on
#         the issue, so the same break mails once and a new break mails too.
# ok      closes that issue, if open, with BODY as the last comment.
#
# Needs GH_TOKEN (issues: write; actions: read with ALERT_JOBS) and
# GH_REPO. The email goes out by neusis-notify, which needs
# POSTMARK_API_KEY, ALERT_FROM and ALERT_TO.
#
# neusis-ci-mail writes the email from the ALERT_* variables its header
# lists: the failed jobs and what their logs say, the hosts, the commit.
# None of that enters the issue or the hash. When it cannot write it, or
# the notifier does not take it, the email is BODY and DETAILS as they are.
set -euo pipefail

usage() { echo "usage: alert.sh failed|ok TITLE BODY [DETAILS]" >&2; exit 2; }
[ $# -eq 3 ] || [ $# -eq 4 ] || usage
state=$1
title=$2
body=$3
details=${4:-}
label=auto-update

tool() { timeout 600 nix run ".#$1" -- "${@:2}"; }

# notify TITLE ISSUE_URL
notify() {
  local mail message=$body${details:+

$details}
  mail=$(mktemp -d)
  if ALERT_ISSUE=$2 tool neusis-ci-mail --title "$1" --message "$body" --details "$details" --out "$mail" &&
    tool neusis-notify --title "$1" --priority high --tags warning --email-subject "$(cat "$mail/subject")" \
      --email-text "$mail/text" --email-html "$mail/html" "$message"; then
    return
  fi
  echo "::warning::the email goes out without its details"
  tool neusis-notify --title "$1" --priority high --tags warning "$message"
}

gh label create "$label" --force --color B60205 \
  --description "auto-update pipeline alerts" >/dev/null
num=$(gh issue list --label "$label" --state open --limit 100 --json number,title |
  jq -r --arg t "$title" 'first(.[] | select(.title == $t) | .number) // empty')

case "$state" in
  failed)
    text=$body
    sig=
    if [ -n "$details" ]; then
      sig=$(printf '%s' "$details" | git hash-object --stdin | cut -c1-12)
      # shellcheck disable=SC2016 # the backticks are a markdown fence
      text=$(printf '%s\n\n```\n%s\n```\n<!-- alert-sig: %s -->' "$body" "$details" "$sig")
    fi
    if [ -n "$num" ]; then
      last=$(gh issue view "$num" --json body,comments \
        --jq '[.body, .comments[].body | capture("<!-- alert-sig: (?<s>[0-9a-f]+) -->").s?] | last // empty')
      gh issue comment "$num" --body "$text"
      if [ -n "$sig" ] && [ "$sig" != "$last" ]; then
        notify "$title: the failure changed" "${GITHUB_SERVER_URL:-https://github.com}/$GH_REPO/issues/$num"
      fi
    else
      url=$(gh issue create --title "$title" --label "$label" --body "$text")
      echo "$url"
      notify "$title" "$url"
    fi
    ;;
  ok)
    if [ -n "$num" ]; then
      gh issue close "$num" --comment "Recovered: $body"
    fi
    ;;
  *) usage ;;
esac
