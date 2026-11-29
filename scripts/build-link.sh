#!/usr/bin/env bash
# Builds adroit-link-ffi at the revision in LINK_REVISION into
# AdroitKit/Frameworks/AdroitLinkFFI.xcframework, and writes its Swift
# bindings into AdroitKit/Sources/AdroitLink/.
#
# ADROIT_LINK_SOURCE names a local adroit-link checkout to build instead of
# the pinned revision, for working on both at once.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
revision="$(tr -d '[:space:]' < "$root/LINK_REVISION")"
build="$root/build"
framework="$root/AdroitKit/Frameworks/AdroitLinkFFI.xcframework"
bindings="$root/AdroitKit/Sources/AdroitLink/adroit_link_ffi.swift"
targets=(aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin)

export IPHONEOS_DEPLOYMENT_TARGET=17.0
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR="$build/target"

if [[ -n "${ADROIT_LINK_SOURCE:-}" ]]; then
  source="$ADROIT_LINK_SOURCE"
  stamp=""
else
  source="$build/adroit-link-$revision"
  stamp="$build/link-$revision.built"
  if [[ -f "$stamp" && -d "$framework" && -f "$bindings" ]]; then
    exit 0
  fi
  if [[ ! -d "$source" ]]; then
    mkdir -p "$build"
    archive="$build/adroit-link-$revision.tar.gz"
    curl -fsSL -o "$archive" "https://github.com/adroit-app/adroit-link/archive/$revision.tar.gz"
    tar -xzf "$archive" -C "$build"
    rm "$archive"
  fi
fi

manifest="$source/Cargo.toml"
for target in "${targets[@]}"; do
  cargo build --locked --release --manifest-path "$manifest" -p adroit-link-ffi --target "$target"
done

generated="$build/swift"
rm -rf "$generated"
# Library mode reads the crate graph with `cargo metadata`, from the
# working directory.
(cd "$source" && cargo run --locked --release -p adroit-link-ffi --bin uniffi-bindgen -- \
  generate --library "$CARGO_TARGET_DIR/aarch64-apple-darwin/release/libadroit_link_ffi.dylib" \
  --language swift --out-dir "$generated")

# An XCFramework of static libraries finds its Clang module by the name
# module.modulemap in each slice's headers.
headers="$build/headers"
rm -rf "$headers"
mkdir -p "$headers"
cp "$generated/adroit_link_ffiFFI.h" "$headers/"
cp "$generated/adroit_link_ffiFFI.modulemap" "$headers/module.modulemap"

rm -rf "$framework"
mkdir -p "$(dirname "$framework")"
arguments=()
for target in "${targets[@]}"; do
  arguments+=(-library "$CARGO_TARGET_DIR/$target/release/libadroit_link_ffi.a" -headers "$headers")
done
xcodebuild -create-xcframework "${arguments[@]}" -output "$framework"

mkdir -p "$(dirname "$bindings")"
cp "$generated/adroit_link_ffi.swift" "$bindings"

if [[ -n "$stamp" ]]; then
  touch "$stamp"
fi
