#!/usr/bin/env bash
# Run static security + client infra checks (CI + local pre-release).
# This checks only the public local application.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash ./scripts/verify_security.sh
bash ./scripts/verify_infra.sh
bash ./scripts/ci/assert_update_manifests.sh
bash ./scripts/ci/record_foss_apk_checksums_test.sh

echo "✅ All static release checks passed"
