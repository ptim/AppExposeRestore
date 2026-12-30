#!/bin/zsh
set -euo pipefail

root_dir="${0:A:h}"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/app-expose-restore-tests.XXXXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
export CLANG_MODULE_CACHE_PATH="$test_dir/modulecache"

# run_test <test name> <source names…>: compile the test with only those sources.
run_test() {
  local name="$1"; shift
  local mode=(-parse-as-library) arguments=()
  if [[ "$name" == LocalizationTests ]]; then mode=(); arguments=("$root_dir/Resources"); fi
  xcrun swiftc -import-objc-header "$root_dir/Sources/WindowID.h" $mode -module-cache-path "$test_dir/modulecache" \
    "${@/#/$root_dir/Sources/}" "$root_dir/Tests/$name.swift" -o "$test_dir/$name"
  "$test_dir/$name" $arguments
}

# Tests are independent, so run them four at a time. Any failure fails the script.
pids=()
start_test() {
  while (( ${#${(f)"$(jobs -pr)"}} >= 4 )); do sleep 0.05; done
  run_test "$@" &
  pids+=($!)
}

start_test StripNavigatorTests StripNavigator.swift
start_test AppSwitcherTests AppSwitcher.swift
start_test DockListTests DockList.swift
start_test ExposeSurfaceTests ExposeSurface.swift ExposeTarget.swift ExposeMotion.swift
start_test ExposeTargetTests ExposeTarget.swift ExposeMotion.swift
start_test ExposeMotionTests ExposeMotion.swift ExposeTarget.swift
start_test WindowPreviewMatcherTests WindowPreviewMatcher.swift
start_test AccessibilityWindowsTests AccessibilityWindows.swift Localization.swift RestoreTrace.swift
start_test AppPreferencesTests AppPreferences.swift
start_test PreviewViewportTests PreviewViewport.swift
start_test StripAppearanceTests StripAppearance.swift
start_test LocalizationTests

failed=0
for pid in $pids; do wait "$pid" || failed=1; done
(( failed == 0 )) || { echo "error: tests failed" >&2; exit 1; }
echo "All ${#pids} tests passed"
