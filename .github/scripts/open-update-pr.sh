#!/usr/bin/env bash
set -euo pipefail

branch=$1
manifest=$2
title=$3
body=$4
base=$5
ref="refs/heads/$branch"

# Keep both open and deliberately closed PRs idempotent. Include the repository
# identity because GitHub's head filter uses an owner and branch name.
existing=$(gh api --method GET --paginate --slurp "repos/$GITHUB_REPOSITORY/pulls" \
  -f state=all -f base="$base" -f head="${GITHUB_REPOSITORY%%/*}:$branch" \
  | jq -er --arg repo "$GITHUB_REPOSITORY" --arg branch "$branch" --arg base "$base" '
    if type != "array" or length == 0 or any(.[]; type != "array") then error("Invalid PR pages")
    else any(.[][]; .head.repo.full_name == $repo and .head.ref == $branch
      and .base.repo.full_name == $repo and .base.ref == $base)
    | tostring end
  ')
if [[ "$existing" == true ]]; then
  printf 'A pull request already exists for %s.\n' "$branch"
  exit 0
fi

lookup=0
remote_tip=$(git ls-remote --exit-code --refs origin "$ref") || lookup=$?
case "$lookup" in
  0)
    git fetch --no-tags origin "$ref"
    tip=$(git rev-parse --verify FETCH_HEAD)
    read -r _ parent extra <<< "$(git rev-list --parents -n 1 "$tip")"
    if [[ "$remote_tip" != "$tip"$'\t'"$ref" || -z "$parent" || -n "$extra" ]] ||
      ! git merge-base --is-ancestor "$parent" HEAD; then
      printf 'Existing branch %s does not have the expected history.\n' "$branch" >&2
      exit 1
    fi
    delta=$(git diff --name-status --no-renames "$parent" "$tip" --)
    tree_entry=$(git ls-tree "$tip" -- "$manifest")
    if [[ "$delta" != M$'\t'"$manifest" || "$tree_entry" != '100644 blob '* ]] ||
      ! git show "$tip:$manifest" | cmp -s - "$manifest"; then
      printf 'Existing branch %s does not contain the expected manifest-only update.\n' "$branch" >&2
      exit 1
    fi
    printf 'Recovered verified update branch %s.\n' "$branch"
    ;;
  2)
    git config user.name 'github-actions[bot]'
    git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
    git switch --create "$branch"
    git add -- "$manifest"
    git commit -m "$title"
    git push origin "HEAD:$ref"
    ;;
  *) exit "$lookup" ;;
esac

gh pr create --repo "$GITHUB_REPOSITORY" --base "$base" --head "$branch" \
  --title "$title" --body "$body" --label dependencies
