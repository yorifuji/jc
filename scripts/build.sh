#!/bin/bash
set -euo pipefail

case "${1:-}" in
  test|check|install|build) ;;
  *) echo "Usage: scripts/build.sh {test|check|install|build}" >&2; exit 1 ;;
esac

work=$(mktemp -d "${TMPDIR:-/tmp}/junction-build.XXXXXXXX")
derived="$work/DerivedData"
# The release workflow packages these products in a separate step.
if [[ $1 == build ]]; then derived="$PWD/build/DerivedData"; fi
products="$derived/Build/Products"
cleanup() {
  # Prevent temporary copies with the same bundle ID from remaining in the default browser list.
  local register=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  for app in "$products"/*/Junction*.app; do
    if [[ -d $app ]]; then "$register" -u "$app" || true; fi
  done
  rm -rf "$work"
}
trap cleanup EXIT

project=(-quiet -project Junction.xcodeproj -derivedDataPath "$derived")
schemes=(Junction JunctionMenu)
for scheme in "${schemes[@]}"; do
  echo "$scheme unit tests"
  result="$work/$scheme.xcresult"
  xcodebuild "${project[@]}" -scheme "$scheme" -configuration Debug \
    -destination 'platform=macOS,arch=arm64' -resultBundlePath "$result" test \
    >"$work/test.log" 2>&1 || { cat "$work/test.log" >&2; exit 1; }
  passed=$(xcrun xcresulttool get test-results summary --path "$result" | plutil -extract passedTests raw -)
  if [[ $passed -eq 0 ]]; then echo "$scheme did not run any tests." >&2; exit 1; fi
  echo "$passed tests passed for $scheme."
done
if [[ $1 == test ]]; then exit 0; fi
if [[ $1 == install ]]; then
  # Both schemes already built their Debug apps for the tests.
  xcrun swift -swift-version 6 scripts/install.swift "$products/Debug"
  exit 0
fi

for scheme in "${schemes[@]}"; do
  echo "$scheme Release build"
  xcodebuild "${project[@]}" -scheme "$scheme" -configuration Release -destination 'generic/platform=macOS' build
done
if [[ $1 == check ]]; then scripts/package.sh --check "$products/Release"; fi
