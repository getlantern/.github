#!/usr/bin/env bash

set -euo pipefail

# Push the rendered GitLab READMEs and their images to
# gitlab.com/getlantern/lantern in one commit, skipping unchanged files.
# Usage: run from the repository root.
#
# Environment variables:
#   GITLAB_TOKEN:    project access token with api scope (required unless DRY_RUN)
#   DRY_RUN:         if set, print the planned changes and commit nothing

# Fixed so the token can only ever go to this project.
PROJECT_URL="https://gitlab.com/api/v4/projects/getlantern%2Flantern"

if [[ -z "${DRY_RUN:-}" && -z "${GITLAB_TOKEN:-}" ]]; then
  echo "::error::GITLAB_TOKEN environment variable required"
  exit 1
fi

auth=()
[[ -n "${GITLAB_TOKEN:-}" ]] && auth=(--header "PRIVATE-TOKEN: ${GITLAB_TOKEN}")

branch="$(curl -sS --fail-with-body ${auth[@]+"${auth[@]}"} "$PROJECT_URL" | jq -r .default_branch)"
# Content goes through files: one argument is capped near 128 KiB on Linux,
# and all the images together are larger.
work="$(mktemp -d "${TMPDIR:-/tmp}/push-gitlab.XXXXXX")"
trap 'rm -rf "$work"' EXIT
remote="${work}/remote"
actions="${work}/actions.jsonl"
: >"$actions"

# local:remote pairs; READMEs move to the project root.
pairs=()
for file in gitlab/README*.md; do
  pairs+=("${file}:${file#gitlab/}")
done
for file in resources/*; do
  pairs+=("${file}:${file}")
done

for pair in "${pairs[@]}"; do
  local_path="${pair%%:*}"
  remote_path="${pair#*:}"
  encoded="$(jq -rn --arg path "$remote_path" '$path | @uri')"
  status="$(curl -sS -o "$remote" -w '%{http_code}' ${auth[@]+"${auth[@]}"} \
    "${PROJECT_URL}/repository/files/${encoded}/raw?ref=${branch}")"
  case "$status" in
    200)
      cmp -s "$local_path" "$remote" && continue
      action="update"
      ;;
    404)
      action="create"
      ;;
    *)
      echo "::error::Reading ${remote_path} from GitLab failed with ${status}"
      exit 1
      ;;
  esac
  echo "${action} ${remote_path}"
  base64 <"$local_path" | tr -d '\n' >"${work}/content"
  jq -nc --arg action "$action" --arg path "$remote_path" --rawfile content "${work}/content" \
    '{action: $action, file_path: $path, content: $content, encoding: "base64"}' >>"$actions"
done

if [[ ! -s "$actions" ]]; then
  echo "GitLab READMEs are up to date"
  exit 0
fi
jq -s --arg branch "$branch" --arg message "Update READMEs from getlantern/.github" \
  '{branch: $branch, commit_message: $message, actions: .}' "$actions" >"${work}/payload"
if [[ -n "${DRY_RUN:-}" ]]; then
  echo "DRY_RUN set; not committing $(wc -c <"${work}/payload") bytes"
  exit 0
fi
curl -sS --fail-with-body ${auth[@]+"${auth[@]}"} --header "Content-Type: application/json" \
  --data "@${work}/payload" "${PROJECT_URL}/repository/commits" | jq -r '"committed \(.short_id)"'
