#!/usr/bin/env bash

set -euo pipefail

# Push the rendered GitLab READMEs and their images to
# gitlab.com/getlantern/lantern in one commit, skipping unchanged files.
# Usage: run from the repository root.
#
# Environment variables:
#   GITLAB_TOKEN:    project access token with api scope (required unless DRY_RUN)
#   GITLAB_PROJECT:  URL-encoded project path (default: getlantern%2Flantern)
#   GITLAB_API:      API base URL (default: https://gitlab.com/api/v4)
#   DRY_RUN:         if set, print the planned changes and commit nothing

GITLAB_PROJECT="${GITLAB_PROJECT:-getlantern%2Flantern}"
GITLAB_API="${GITLAB_API:-https://gitlab.com/api/v4}"
PROJECT_URL="${GITLAB_API}/projects/${GITLAB_PROJECT}"

if [[ -z "${DRY_RUN:-}" && -z "${GITLAB_TOKEN:-}" ]]; then
  echo "::error::GITLAB_TOKEN environment variable required"
  exit 1
fi

auth=()
[[ -n "${GITLAB_TOKEN:-}" ]] && auth=(--header "PRIVATE-TOKEN: ${GITLAB_TOKEN}")

branch="$(curl -sS --fail-with-body ${auth[@]+"${auth[@]}"} "$PROJECT_URL" | jq -r .default_branch)"
remote="$(mktemp "${TMPDIR:-/tmp}/gitlab-file.XXXXXX")"
trap 'rm -f "$remote"' EXIT

# local:remote pairs; READMEs move to the project root.
pairs=()
for file in gitlab/README*.md; do
  pairs+=("${file}:${file#gitlab/}")
done
for file in resources/*; do
  pairs+=("${file}:${file}")
done

actions="[]"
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
  actions="$(jq --arg action "$action" --arg path "$remote_path" \
    --arg content "$(base64 < "$local_path" | tr -d '\n')" \
    '. + [{action: $action, file_path: $path, content: $content, encoding: "base64"}]' \
    <<<"$actions")"
done

if [[ "$(jq length <<<"$actions")" -eq 0 ]]; then
  echo "GitLab READMEs are up to date"
  exit 0
fi
if [[ -n "${DRY_RUN:-}" ]]; then
  echo "DRY_RUN set; not committing"
  exit 0
fi

payload="$(jq -n --arg branch "$branch" --argjson actions "$actions" \
  --arg message "Update READMEs from getlantern/.github" \
  '{branch: $branch, commit_message: $message, actions: $actions}')"
curl -sS --fail-with-body ${auth[@]+"${auth[@]}"} --header "Content-Type: application/json" \
  --data "$payload" "${PROJECT_URL}/repository/commits" | jq -r '"committed \(.short_id)"'
