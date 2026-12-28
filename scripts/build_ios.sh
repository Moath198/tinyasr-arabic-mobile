#!/usr/bin/env bash
set -euo pipefail

# Builds libtinyasr.a for iOS (device + simulator) on macOS with Xcode installed.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TINYASR_DIR="${ROOT_DIR}/third_party"
OUT_DIR="${ROOT_DIR}/ios/Frameworks"

rustup target add aarch64-apple-ios aarch64-apple-ios-sim

cargo build --release --features c-api \
  --manifest-path "${TINYASR_DIR}/Cargo.toml" \
  --target aarch64-apple-ios

cargo build --release --features c-api \
  --manifest-path "${TINYASR_DIR}/Cargo.toml" \
  --target aarch64-apple-ios-sim

rm -rf "${OUT_DIR}/tinyasr.xcframework"
mkdir -p "${OUT_DIR}"

xcodebuild -create-xcframework \
  -library "${TINYASR_DIR}/target/aarch64-apple-ios/release/libtinyasr.a" \
  -headers "${TINYASR_DIR}/include" \
  -library "${TINYASR_DIR}/target/aarch64-apple-ios-sim/release/libtinyasr.a" \
  -headers "${TINYASR_DIR}/include" \
  -output "${OUT_DIR}/tinyasr.xcframework"

echo "Built ${OUT_DIR}/tinyasr.xcframework"
