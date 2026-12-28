#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TINYASR_DIR="${ROOT_DIR}/third_party"
JNILIBS_DIR="${ROOT_DIR}/android/app/src/main/jniLibs"

NDK_HOME="${ANDROID_NDK_HOME:-/opt/android-sdk/ndk/28.2.13676358}"
if [[ ! -d "${NDK_HOME}" ]]; then
  NDK_HOME="$(ls -d /opt/android-sdk/ndk/* | sort -V | tail -n1)"
fi
TOOLCHAIN="${NDK_HOME}/toolchains/llvm/prebuilt/linux-x86_64/bin"
API=24

build_abi() {
  local RUST_TARGET="$1"
  local ABI="$2"
  local CLANG_PREFIX="$3"

  echo "==> Building tinyasr for ${ABI} (${RUST_TARGET})"
  local LINKER="${TOOLCHAIN}/${CLANG_PREFIX}${API}-clang"
  local AR="${TOOLCHAIN}/llvm-ar"

  local TARGET_UPPER
  TARGET_UPPER="$(echo "${RUST_TARGET}" | tr '[:lower:]-' '[:upper:]_')"

  local RUSTFLAGS="-C link-arg=-Wl,-z,max-page-size=16384"
  if [[ "${RUST_TARGET}" == "armv7-linux-androideabi" ]]; then
    RUSTFLAGS="${RUSTFLAGS} -C target-feature=+neon"
  fi

  env \
    "CC_${RUST_TARGET//-/_}=${LINKER}" \
    "AR_${RUST_TARGET//-/_}=${AR}" \
    "CARGO_TARGET_${TARGET_UPPER}_LINKER=${LINKER}" \
    "CARGO_TARGET_${TARGET_UPPER}_RUSTFLAGS=${RUSTFLAGS}" \
    cargo build --release --features c-api \
      --manifest-path "${TINYASR_DIR}/Cargo.toml" \
      --target "${RUST_TARGET}"

  mkdir -p "${JNILIBS_DIR}/${ABI}"
  cp "${TINYASR_DIR}/target/${RUST_TARGET}/release/libtinyasr.so" "${JNILIBS_DIR}/${ABI}/libtinyasr.so"
  "${TOOLCHAIN}/llvm-strip" "${JNILIBS_DIR}/${ABI}/libtinyasr.so"
  ls -lh "${JNILIBS_DIR}/${ABI}/libtinyasr.so"
}

build_abi "aarch64-linux-android" "arm64-v8a" "aarch64-linux-android"
build_abi "armv7-linux-androideabi" "armeabi-v7a" "armv7a-linux-androideabi"
build_abi "x86_64-linux-android" "x86_64" "x86_64-linux-android"

echo "All Android libtinyasr.so libraries built successfully!"
