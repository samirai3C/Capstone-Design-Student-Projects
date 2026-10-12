#!/usr/bin/env bash
# Runs the end-to-end test on a device/simulator against local Supabase.
#   tool/e2e.sh                 # first connected device
#   tool/e2e.sh emulator-5554   # Android emulator
#   tool/e2e.sh <iOS-sim-id>    # see `flutter devices`
set -euo pipefail
cd "$(dirname "$0")/.."
echo "Resetting demo data..."
supabase db reset >/dev/null
echo "Waiting for local services to restart..."
sleep 25
flutter test integration_test/app_test.dart --dart-define-from-file=env.json ${1:+-d "$1"}
