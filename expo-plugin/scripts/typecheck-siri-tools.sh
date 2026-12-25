#!/bin/sh
# Type-checks generated Siri tool Swift against the real SyrupAIKit sources and the iOS 27.3 SDK, the way the app
# target compiles it: with SIRI_AI_PREVIEW on, in Swift 5 and Swift 6 language modes, once as an evaluation build
# (SIRI_AI_EVAL_SWITCHES on), and once with the preview off.
#
# Usage: expo-plugin/scripts/typecheck-siri-tools.sh [swift files...]
# With no files, checks the two approved samples in plugin/src/__tests__/fixtures: siri-tools, and
# siri-tools-interface with the SiriToolAnswers.swift a developer writes. It then shows, twice, that the check can
# fail. With one function taken out of SiriToolAnswers, every mode with the preview on must stop at an error that
# names the function. With no SiriToolAnswers.swift at all, every mode with the preview on must stop at
# "cannot find 'SiriToolAnswers' in scope". Both times the mode with the preview off must still pass.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
TARGET=arm64-apple-ios27.3
OUT="$ROOT/.build/siri-tools-typecheck"
FIXTURES="$HERE/../plugin/src/__tests__/fixtures"
ANSWERS=SiriToolAnswers.swift
CONTROL_FUNCTION=getUnreadNotifications

# typecheck <swift version> <compiler flags, separated by spaces> <swift files...>
typecheck() {
  version=$1
  flags=$2
  shift 2
  # shellcheck disable=SC2086 # $flags holds several flags, so it is split on purpose
  xcrun -sdk iphoneos swiftc -typecheck -parse-as-library -target "$TARGET" -swift-version "$version" \
    $flags -I "$OUT" "$@"
}

# check <swift files...>: the four ways the app target compiles them.
check() {
  for mode in 5 6; do
    echo "Swift $mode, SIRI_AI_PREVIEW on: $*"
    typecheck "$mode" "-D SIRI_AI_PREVIEW" "$@"
  done

  echo "Swift 6, SIRI_AI_PREVIEW and SIRI_AI_EVAL_SWITCHES on"
  typecheck 6 "-D SIRI_AI_PREVIEW -D SIRI_AI_EVAL_SWITCHES" "$@"

  echo "Swift 6, SIRI_AI_PREVIEW off"
  typecheck 6 "" "$@"
}

# must_fail <label> <what is missing> <error> <swift version> <compiler flags> <swift files...>: swiftc stops, and
# prints <error>.
must_fail() {
  label=$1
  missing=$2
  expected=$3
  shift 3
  if output=$(typecheck "$@" 2>&1); then
    echo "$label: compiled without $missing, so this check cannot fail" >&2
    exit 1
  fi
  error=$(printf '%s\n' "$output" | grep -F "$expected" | head -n 1)
  if [ -z "$error" ]; then
    echo "$label: failed, but not because $missing is missing:" >&2
    printf '%s\n' "$output" >&2
    exit 1
  fi
  echo "$label: fails as it must"
  echo "  $error"
}

# fails_only_with_the_preview_on <what is missing> <error> <swift files...>: every mode with the preview on stops at
# <error>, and the mode with the preview off, which compiles no tool, passes.
fails_only_with_the_preview_on() {
  missing=$1
  expected=$2
  shift 2
  must_fail "Swift 5, SIRI_AI_PREVIEW on" "$missing" "$expected" 5 "-D SIRI_AI_PREVIEW" "$@"
  must_fail "Swift 6, SIRI_AI_PREVIEW on" "$missing" "$expected" 6 "-D SIRI_AI_PREVIEW" "$@"
  must_fail "Swift 6, SIRI_AI_PREVIEW and SIRI_AI_EVAL_SWITCHES on" "$missing" "$expected" 6 \
    "-D SIRI_AI_PREVIEW -D SIRI_AI_EVAL_SWITCHES" "$@"
  if ! output=$(typecheck 6 "" "$@" 2>&1); then
    echo "Swift 6, SIRI_AI_PREVIEW off: must pass, because no tool is compiled, and failed:" >&2
    printf '%s\n' "$output" >&2
    exit 1
  fi
  echo "Swift 6, SIRI_AI_PREVIEW off: passes as it must"
}

# negative_controls <sample folder>: the sample's tools, first with a copy of SiriToolAnswers.swift that keeps the
# enum and lacks $CONTROL_FUNCTION, then with no SiriToolAnswers.swift at all.
negative_controls() {
  sample=$1
  without="$OUT/negative-control/$ANSWERS"
  mkdir -p "$OUT/negative-control"
  awk -v name="$CONTROL_FUNCTION" '
    index($0, "static func " name "(") { skipping = 1; depth = 0 }
    skipping {
      depth += gsub(/[{]/, "{") - gsub(/[}]/, "}")
      if (depth == 0) skipping = 0
      next
    }
    { print }
  ' "$sample/$ANSWERS" > "$without"

  set --
  for file in "$sample"/*.swift; do
    [ "$(basename "$file")" = "$ANSWERS" ] || set -- "$@" "$file"
  done

  echo "Negative control: $ANSWERS without $CONTROL_FUNCTION"
  fails_only_with_the_preview_on "SiriToolAnswers.$CONTROL_FUNCTION" \
    "type 'SiriToolAnswers' has no member '$CONTROL_FUNCTION'" "$@" "$without"

  echo "Negative control: no $ANSWERS"
  fails_only_with_the_preview_on "SiriToolAnswers" "cannot find 'SiriToolAnswers' in scope" "$@"
}

mkdir -p "$OUT"
xcrun -sdk iphoneos swiftc -emit-module -parse-as-library -module-name SyrupAIKit -target "$TARGET" -swift-version 6 \
  -emit-module-path "$OUT/SyrupAIKit.swiftmodule" "$ROOT"/Sources/SyrupAIKit/*.swift

if [ "$#" -gt 0 ]; then
  check "$@"
else
  check "$FIXTURES"/siri-tools/*.swift
  check "$FIXTURES"/siri-tools-interface/*.swift
  negative_controls "$FIXTURES/siri-tools-interface"
fi

echo "OK"
