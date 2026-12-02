#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
export FOSS_TEST_DATA="$scratch"
export GITHUB_REPOSITORY="fixtures/Hisab"
export PATH="$scratch:$PATH"

cat > "$scratch/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
case "$1 $2" in
  'release view') cat "$FOSS_TEST_DATA/release.json" ;;
  'api --paginate') cat "$FOSS_TEST_DATA/assets.json" ;;
  'release download') cp "$FOSS_TEST_DATA/existing" "${@: -1}" ;;
  'release upload')
    printf '%s\n' "$@" > "$FOSS_TEST_DATA/upload_args"
    cp "${@: -1}" "$FOSS_TEST_DATA/published"
    ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$scratch/gh"

printf '{"isDraft":true,"databaseId":42}\n' > "$scratch/release.json"
: > "$scratch/expected"
for abi in armeabi-v7a arm64-v8a x86_64; do
  name="app-$abi-foss-release.apk"
  hash=$(printf '%s' "retained $abi" | sha256sum | cut -d' ' -f1)
  jq -n --arg name "$name" --arg digest "sha256:$hash" \
    '{name: $name, state: "uploaded", digest: $digest}' >> "$scratch/assets"
  printf '%s  %s\n' "$hash" "$name" >> "$scratch/expected"
done
jq -s '[.]' "$scratch/assets" > "$scratch/assets.json"

# An earlier attempt uploaded part of the draft. The runner now has different
# local binaries, but the manifest must hash assets GitHub actually retained.
cd "$scratch"
printf 'rebuilt APK\n' > app-arm64-v8a-foss-release.apk
bash "$script_dir/record_foss_apk_checksums.sh" v1.2.3
cmp expected published

jq -n '{name:"SHA256SUMS",state:"uploaded"}' >> "$scratch/assets"
jq -s '[.]' "$scratch/assets" > "$scratch/assets.json"
printf 'bad hash  app-arm64-v8a-foss-release.apk\n' > existing
bash "$script_dir/record_foss_apk_checksums.sh" v1.2.3
cmp expected published
grep -qx -- '--clobber' upload_args

rm published
cp expected existing
printf '%064d  cloud-arm64-v8a-release.apk\n' 0 >> existing
bash "$script_dir/record_foss_apk_checksums.sh" v1.2.3
[[ ! -e published ]]

printf '{"isDraft":false,"databaseId":42}\n' > release.json
bash "$script_dir/record_foss_apk_checksums.sh" v1.2.3
[[ ! -e published ]]
echo "FOSS release checksum retry regression passed"
