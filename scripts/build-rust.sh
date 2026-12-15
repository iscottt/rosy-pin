#!/usr/bin/env bash
# 把 Rust 解析核心编译成 iOS 可链接的 XCFramework。
# 用法：./scripts/build-rust.sh [--debug]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CRATE="$ROOT/rust/PickupCore"
OUT="$ROOT/ios/Frameworks"
PROFILE="release"
CARGO_FLAGS=(--release)

if [[ "${1:-}" == "--debug" ]]; then
  PROFILE="debug"
  CARGO_FLAGS=()
fi

echo "==> 检查 Rust 目标"
if ! command -v cargo >/dev/null; then
  echo "找不到 cargo，先安装：curl https://sh.rustup.rs -sSf | sh" >&2
  exit 1
fi
for target in aarch64-apple-ios aarch64-apple-ios-sim; do
  if ! rustup target list --installed | grep -qx "$target"; then
    echo "缺少 target $target，正在安装…"
    rustup target add "$target"
  fi
done

echo "==> 编译 PickupCore ($PROFILE)"
(cd "$CRATE" && cargo build "${CARGO_FLAGS[@]}" --target aarch64-apple-ios)
(cd "$CRATE" && cargo build "${CARGO_FLAGS[@]}" --target aarch64-apple-ios-sim)

DEVICE_LIB="$CRATE/target/aarch64-apple-ios/$PROFILE/libpickup_core.a"
SIM_LIB="$CRATE/target/aarch64-apple-ios-sim/$PROFILE/libpickup_core.a"

echo "==> 生成 XCFramework"
mkdir -p "$OUT"
rm -rf "$OUT/PickupCore.xcframework"
xcodebuild -create-xcframework \
  -library "$DEVICE_LIB" -headers "$CRATE/include" \
  -library "$SIM_LIB" -headers "$CRATE/include" \
  -output "$OUT/PickupCore.xcframework" >/dev/null

echo "==> 完成：$OUT/PickupCore.xcframework"
du -sh "$OUT/PickupCore.xcframework"
