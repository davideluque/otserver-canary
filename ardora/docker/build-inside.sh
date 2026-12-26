#!/bin/bash
# Runs in the build container. /src = this repository (read-only), /build = output.
# build-inside.sh server | tests [gtest arguments]
set -euo pipefail
what=$1; shift
export VCPKG_ROOT=/build/vcpkg VCPKG_MAX_CONCURRENCY="$JOBS" VCPKG_DEFAULT_BINARY_CACHE=/build/vcpkg-cache
export VCPKG_DISABLE_METRICS=1 HOME=/build/home
mkdir -p "$VCPKG_DEFAULT_BINARY_CACHE" "$HOME"
git config --global --replace-all safe.directory '*'
if [ ! -x "$VCPKG_ROOT/vcpkg" ]; then
  git clone -q https://github.com/microsoft/vcpkg.git "$VCPKG_ROOT"
  git -C "$VCPKG_ROOT" checkout -q "$(python3 -I -c 'import json;print(json.load(open("/src/vcpkg.json"))["builtin-baseline"])')"
  "$VCPKG_ROOT/bootstrap-vcpkg.sh" -disableMetrics
fi
arch=$(uname -m); case $arch in aarch64) arch=arm64 ;; x86_64) arch=x64 ;; esac
triplet=$arch-linux-release # release libraries only; the debug ones are never linked
options=(-DTOGGLE_BIN_FOLDER=ON -DOPTIONS_ENABLE_SCCACHE=OFF -DOPTIONS_NATIVE=OFF "-DVCPKG_TARGET_TRIPLET=$triplet" "-DVCPKG_HOST_TRIPLET=$triplet")
case $what in
  server)
    cmake -S /src --preset linux-release -B /build/server "${options[@]}"
    cmake --build /build/server -j "$JOBS"
    ;;
  tests)
    cmake -S /src --preset linux-release-enabled-tests -B /build/tests "${options[@]}"
    cmake --build /build/tests -j "$JOBS" --target canary_ut
    # Some tests look for the repository from the current folder. The excluded one expects a debug line that Canary
    # writes only when its core is built with DEBUG_LOG, and this preset sets that for the tests alone.
    [ $# -gt 0 ] || set -- --gtest_filter=-ConnectionWriteDiagnosticsTest.WriteFailureRetainsPeerAndReportsClosureWithBoundedWarnings
    cd /src && /build/tests/tests/unit/canary_ut "$@"
    ;;
esac
