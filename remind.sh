#!/bin/bash
# remind.sh <result of the build>: keeps one open issue while the build is broken. It mentions the
# owner when it opens and every REMIND_DAYS after that, and closes by itself on the next good build.
set -euo pipefail
result=$1 days=${REMIND_DAYS:-3} title="The image is no longer keeping up with Proxmox"
run="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
export GH_REPO=$GITHUB_REPOSITORY

issue=$(gh issue list --state open --limit 200 --json number,title,author,createdAt,comments \
  --jq "map(select(.title == \"$title\" and .author.login == \"app/github-actions\"))[0] // empty | \"\(.number) \([.createdAt, .comments[].createdAt] | max | fromdateiso8601)\"")
read -r number last <<<"$issue" || true

if [[ $result == success ]]; then
  [[ -z $number ]] || gh issue close "$number" --comment "Fixed: $run"
elif [[ -z $number ]]; then
  gh issue create --title "$title" --assignee "$GITHUB_REPOSITORY_OWNER" --body "@$GITHUB_REPOSITORY_OWNER the build ended with \`$result\`: $run

The last good image stays published, but it won't get new PDM releases or security fixes until this is fixed. The build is retried every day. This issue reminds you every $days days, and closes by itself."
elif (( $(date +%s) - last >= days * 86400 )); then
  gh issue comment "$number" --body "@$GITHUB_REPOSITORY_OWNER still broken: $run"
fi
