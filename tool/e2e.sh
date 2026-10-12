#!/usr/bin/env bash
# Runs the end-to-end test on a device/simulator against LOCAL Supabase,
# after loading the optional demo data (tool/reset_demo.sh).
#   tool/e2e.sh                 # first connected device
#   tool/e2e.sh emulator-5554   # Android emulator
#   tool/e2e.sh <iOS-sim-id>    # see `flutter devices`
set -euo pipefail
cd "$(dirname "$0")/.."
# The end-to-end flow needs the optional demo accounts and listings.
tool/reset_demo.sh
flutter test integration_test/app_test.dart --dart-define-from-file=env.json ${1:+-d "$1"}
