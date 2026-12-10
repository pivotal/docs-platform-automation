#!/usr/bin/env bash

set -euo pipefail

WORKING_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"

TARGET=${1:-platform-automation}

# Only for an exception release, i.e. one that has to bypass the release train:
# `EXCEPTION=vulnerability ci/scripts/update-ci.sh` makes publish-release-* pass
# `--exception vulnerability` to `rmt release-create`. The type is required by
# gormt: `vulnerability`, or `other` (needs director approval beforehand).
# Agree it with your TPM first, and re-run this script without EXCEPTION
# afterwards so the next release goes out on its normal train.
# See https://github.gwd.broadcom.net/TNZ/gormt?tab=readme-ov-file#--exception-flag
EXCEPTION=${EXCEPTION:-false}

# Validate before touching any pipeline, so a stale command (e.g. the old
# EXCEPTION=true) or a typo leaves the stored configuration intact.
EXCEPTION=$(echo "$EXCEPTION" | tr '[:upper:]' '[:lower:]')
case "$EXCEPTION" in
  false|vulnerability|other) ;;
  *)
    echo "EXCEPTION must be false, vulnerability or other (got '$EXCEPTION')" >&2
    exit 1
    ;;
esac

which ytt || (
  echo "This requires ytt to be installed"
  exit 1
)
which fly || (
  echo "This requires fly to be installed"
  exit 1
)

echo "Setting CI pipeline..."

# No --check-creds: ((.:version-number)) refs are load_var build-time locals, which credential validation rejects (TNZ-185686).
fly -t $TARGET sp -p platform-automation-ci -c <(ytt -f $WORKING_DIR/../ci/) \
  -v exception="$EXCEPTION"

echo "Setting support pipeline..."

fly -t $TARGET sp -p support-pipeline -c <(ytt -f $WORKING_DIR/../opsman-support) \
  --check-creds

# echo "Setting Docs CI pipeline on TPE CI..."
# 
# fly -t $TARGET sp -p platform-automation-docs -c <(ytt -f "$WORKING_DIR/../docs/") \
#   --check-creds

echo "Setting OSSPI pipeline on TPE CI..."

fly -t $TARGET sp -p osspi-platform-automation -c <(ytt -f "$WORKING_DIR/../osspi-tpe-ci/") \
  --check-creds
