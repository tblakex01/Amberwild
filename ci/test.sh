#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export GODOT_SILENCE_ROOT_WARNING=1
# All persistence tests are isolated; never touch a user's normal save.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" XDG_DATA_HOME="$tmp/data" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"
run() {
  local log="$tmp/test.log"
  timeout 120 "$@" 2>&1 | tee "$log"
  if grep -Eq '(^|[[:space:]])(SCRIPT ERROR|Parse Error|Assertion failed|ERROR):' "$log"; then
    echo "Test emitted an error: $*" >&2; return 1
  fi
}
run godot --headless --path . --editor --import
for suite in project player world save unsaved_edits day_night build_tools ruins expansion_integration; do
  echo "=== $suite ==="
  run godot --headless --path . --script "tests/test_${suite}.gd"
done
python3 tests/test_write_failure.py
python3 tests/run_quit_tests.py
run godot --headless --path . -- --release-smoke-test
# The process exit code alone isn't sufficient to prove startup reached the game.
grep -Fxq AMBERWILD_RELEASE_SMOKE_PASS "$tmp/test.log"
