#!/usr/bin/env bash
set -euo pipefail

tag=${1:?Pass a release tag}
repository=${GITHUB_REPOSITORY:?Set GITHUB_REPOSITORY}
git_release=$(gh release view "$tag" --repo "$repository" --json isDraft,databaseId)
# A rerun against an already-published release leaves its assets intact.
[[ "$(jq -r .isDraft <<< "$git_release")" == true ]] || exit 0
release_id=$(jq -er '.databaseId | select(type == "number")' <<< "$git_release")
assets=$(gh api --paginate --slurp "repos/$repository/releases/$release_id/assets?per_page=100")
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT

for abi in armeabi-v7a arm64-v8a x86_64; do
  name="app-$abi-foss-release.apk"
  digest=$(jq -er --arg name "$name" '
    [.[][] | select(.name == $name and .state == "uploaded") | .digest]
    | if length == 1 then .[0] else empty end
    | select(type == "string" and test("^sha256:[0-9a-f]{64}$"))
  ' <<< "$assets")
  printf '%s  %s\n' "${digest#sha256:}" "$name"
done > "$scratch/SHA256SUMS"

if jq -e 'any(.[][]; .name == "SHA256SUMS" and .state == "uploaded")' <<< "$assets" >/dev/null; then
  gh release download "$tag" --repo "$repository" --pattern SHA256SUMS --output "$scratch/existing"
  awk '$2 ~ /^app-(armeabi-v7a|arm64-v8a|x86_64)-foss-release[.]apk$/' "$scratch/existing" \
    | LC_ALL=C sort > "$scratch/existing-foss"
  LC_ALL=C sort "$scratch/SHA256SUMS" > "$scratch/current-foss"
  if cmp -s "$scratch/existing-foss" "$scratch/current-foss"; then
    # Cloud may already have added its hashes to this manifest.
    exit 0
  fi
  if awk '$2 ~ /^cloud-.*-release[.]apk$/ { found = 1 } END { exit !found }' "$scratch/existing"; then
    echo "Combined manifest has unexpected FOSS digests; refusing to replace Cloud's manifest" >&2
    exit 1
  fi
  gh release upload "$tag" --repo "$repository" --clobber "$scratch/SHA256SUMS"
else
  gh release upload "$tag" --repo "$repository" "$scratch/SHA256SUMS"
fi
