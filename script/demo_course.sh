#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export CLICKY_REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
exec /usr/bin/swift "$SCRIPT_DIR/create_demo_course.swift" "$@"
