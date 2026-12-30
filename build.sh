#!/bin/zsh
set -euo pipefail

root_dir="${0:A:h}"
app_dir="$root_dir/build/AppExposeRestore.app"
binary="$app_dir/Contents/MacOS/AppExposeRestore"
cache_dir="$(mktemp -d "${TMPDIR:-/tmp}/app-expose-restore-build.XXXXXXXX")"
trap 'rm -rf "$cache_dir"' EXIT
signing_identity="${APP_EXPOSE_SIGNING_IDENTITY:--}"

rm -rf "$app_dir"
mkdir -p "$app_dir/Contents/MacOS"
cp "$root_dir/Info.plist" "$app_dir/Contents/Info.plist"
ditto --norsrc --noextattr "$root_dir/Resources" "$app_dir/Contents/Resources"
CLANG_MODULE_CACHE_PATH="$cache_dir" xcrun swiftc -import-objc-header "$root_dir/Sources/WindowID.h" -O -module-cache-path "$cache_dir" \
  -target "$(uname -m)-apple-macosx14.0" "$root_dir"/Sources/*.swift -o "$binary"

# The app can read windows and keys, so refuse to build one that could talk to
# the network or start other programs. This checks direct references only.
if nm -u "$binary" | grep -E 'NSURLSession|URLSession|NSURLConnection|_nw_|CFSocket|CFStreamCreatePair|CFHTTP|_(socket|connect|getaddrinfo|system|popen|execve|posix_spawnp?|fork)$|NSTask|dlopen|dlsym'; then
  echo "error: unexpected network, process or dynamic-loading symbol (above)" >&2
  exit 1
fi

# Hardened runtime with no entitlements: other processes cannot inject code and
# borrow this app's Accessibility or Screen Recording access.
codesign --force --options runtime --sign "$signing_identity" "$app_dir"
codesign --verify --deep --strict "$app_dir"
echo "$app_dir"
