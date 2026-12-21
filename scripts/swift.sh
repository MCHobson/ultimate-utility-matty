#!/usr/bin/env bash
# Run a Swift command against Packages/UtilityKit inside the official Swift
# Docker image, for Linux machines without a local Swift toolchain.
# Usage: scripts/swift.sh test   |   scripts/swift.sh build
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${SWIFT_IMAGE:-swift:6.2-noble}"
exec docker run --rm -v "$ROOT":/work -w /work/Packages/UtilityKit "$IMAGE" swift "$@"
