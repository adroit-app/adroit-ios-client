#!/usr/bin/env bash
# Builds adroit-link-ffi at the revision in LINK_REVISION into
# AdroitKit/Frameworks/AdroitLinkFFI.xcframework, and writes its Swift
# bindings into AdroitKit/Sources/AdroitLink/.
#
# The whole build runs on a Mac. An argument runs one stage of it, so CI
# spends a Mac on the last one only:
#
#   source      fetch the pinned revision; any system
#   libraries   compile it for each Apple target into build/link; any system,
#               since the link is Rust alone and a static library is not
#               linked, so neither a C compiler nor Apple's SDK is needed
#   framework   make the framework from build/link, which needs Xcode
#
# ADROIT_LINK_SOURCE names a local adroit-link checkout to build instead of
# the pinned revision, for working on both at once.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
revision="$(tr -d '[:space:]' < "$root/LINK_REVISION")"
build="$root/build"
pinned="$build/adroit-link-$revision"
libraries="$build/link"
framework="$root/AdroitKit/Frameworks/AdroitLinkFFI.xcframework"
bindings="$root/AdroitKit/Sources/AdroitLink/adroit_link_ffi.swift"
targets=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)

export IPHONEOS_DEPLOYMENT_TARGET=17.0
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR="$build/target"

if [[ -n "${ADROIT_LINK_SOURCE:-}" ]]; then
  source="$(cd "$ADROIT_LINK_SOURCE" && pwd)"
  stamp=""
else
  source="$pinned"
  stamp="$build/link-$revision.built"
fi

fetch_source() {
  if [[ ! -d "$pinned" ]]; then
    mkdir -p "$build"
    archive="$build/adroit-link-$revision.tar.gz"
    curl -fsSL -o "$archive" "https://github.com/adroit-app/adroit-link/archive/$revision.tar.gz"
    tar -xzf "$archive" -C "$build"
    rm "$archive"
  fi
}

build_libraries() {
  rm -rf "$libraries"
  for target in "${targets[@]}"; do
    cargo rustc --locked --release --manifest-path "$source/Cargo.toml" -p adroit-link-ffi --lib \
      --crate-type staticlib --target "$target"
    mkdir -p "$libraries/$target"
    cp "$CARGO_TARGET_DIR/$target/release/libadroit_link_ffi.a" "$libraries/$target/"
  done

  generated="$build/swift"
  rm -rf "$generated"
  # Library mode reads the crate graph with `cargo metadata`, from the
  # working directory.
  (cd "$source" && cargo run --locked --release -p adroit-link-ffi --bin uniffi-bindgen -- \
    generate --library "$libraries/aarch64-apple-darwin/libadroit_link_ffi.a" \
    --language swift --out-dir "$generated")
  cp "$generated/adroit_link_ffi.swift" "$libraries/"

  # An XCFramework of static libraries finds its Clang module by the name
  # module.modulemap in each slice's headers.
  mkdir -p "$libraries/headers"
  cp "$generated/adroit_link_ffiFFI.h" "$libraries/headers/"
  cp "$generated/adroit_link_ffiFFI.modulemap" "$libraries/headers/module.modulemap"
}

make_framework() {
  rm -rf "$framework"
  mkdir -p "$(dirname "$framework")"
  arguments=()
  for target in "${targets[@]}"; do
    arguments+=(-library "$libraries/$target/libadroit_link_ffi.a" -headers "$libraries/headers")
  done
  xcodebuild -create-xcframework "${arguments[@]}" -output "$framework"

  mkdir -p "$(dirname "$bindings")"
  cp "$libraries/adroit_link_ffi.swift" "$bindings"

  if [[ -n "$stamp" ]]; then
    touch "$stamp"
  fi
}

case "${1:-}" in
source)
  fetch_source
  ;;
libraries)
  [[ -n "${ADROIT_LINK_SOURCE:-}" ]] || fetch_source
  build_libraries
  ;;
framework)
  make_framework
  ;;
"")
  if [[ -n "$stamp" && -f "$stamp" && -d "$framework" && -f "$bindings" ]]; then
    exit 0
  fi
  [[ -n "${ADROIT_LINK_SOURCE:-}" ]] || fetch_source
  build_libraries
  make_framework
  ;;
*)
  echo "error: unknown stage $1: source, libraries or framework" >&2
  exit 2
  ;;
esac
