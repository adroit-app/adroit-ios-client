# Run `nix develop` (or use direnv) first so Rust and just are on PATH. Xcode
# comes from the machine.

set shell := ["bash", "-euo", "pipefail", "-c"]

swift_sources := "Adroit AdroitKit/Package.swift AdroitKit/Sources/AdroitKit AdroitKit/Sources/AdroitProtocol AdroitKit/Tests"
simulator := "generic/platform=iOS Simulator"

# List the recipes.
default:
    @just --list

# Build adroit-link at LINK_REVISION into the XCFramework and its Swift bindings.
link:
    ./scripts/build-link.sh

# Check that the protocol vectors the tests read are those of LINK_REVISION.
vectors:
    ./scripts/build-link.sh source
    diff -u "build/adroit-link-$(tr -d '[:space:]' < LINK_REVISION)/crates/protocol/tests/vectors/protocol.json" AdroitKit/Tests/AdroitProtocolTests/Resources/protocol.json

# Format every source.
fmt:
    swift format --in-place --recursive {{swift_sources}}
    nix fmt flake.nix

# Check formatting without changing files.
fmt-check:
    swift format lint --strict --recursive {{swift_sources}}

# Run AdroitKit's tests on this Mac.
test: link
    swift test --package-path AdroitKit

# Build the app for the iOS simulator.
build: link
    xcodebuild -project Adroit.xcodeproj -scheme Adroit -destination '{{simulator}}' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build

# Build the app and run it in the simulator named `device`.
run device="iPhone 17": link
    xcodebuild -project Adroit.xcodeproj -scheme Adroit -destination 'platform=iOS Simulator,name={{device}}' -derivedDataPath build/DerivedData build
    xcrun simctl boot '{{device}}' 2>/dev/null || true
    open -a Simulator
    xcrun simctl install '{{device}}' build/DerivedData/Build/Products/Debug-iphonesimulator/Adroit.app
    xcrun simctl launch '{{device}}' app.adroit.ios

# The checks that need Xcode, which CI runs on a Mac.
app: fmt-check test build

# Everything CI runs.
ci: vectors app
