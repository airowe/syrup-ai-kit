#!/bin/bash
# Type-checks the README's first tool, docs/snippets/FirstTool.swift, as an app that targets iOS 17.0, iOS 27.3 or
# macOS 15.0 would compile it, and checks that the README shows that file word for word. Two copies that must not
# compile are checked every time, so that a run in which nothing can fail doesn't pass.
set -euo pipefail
cd "$(dirname "$0")/.."

readme=${1:-README.md}
snippet=docs/snippets/FirstTool.swift
stubs=docs/snippets/FirstToolStubs.swift
availability='@available(iOS 27.3, macOS 27.3, visionOS 27.3, *)'
work=$(mktemp -d "${TMPDIR:-/tmp}/typecheck-readme.XXXXXX")
trap 'rm -r "$work"' EXIT

fail() { echo "FAILED: $*" >&2; exit 1; }

for sdk in iphoneos macosx; do
  version=$(xcrun --sdk "$sdk" --show-sdk-version 2>/dev/null || echo none)
  oldest=$(printf '27.3\n%s\n' "$version" | sort -V | head -1)
  [[ $version != none && $oldest == 27.3 ]] || fail "needs the $sdk SDK 27.3 or later, found: $version"
done

awk -v marker="<!-- $snippet -->" '
  $0 == marker { found = 1; next }
  found && /^```swift$/ { inside = 1; next }
  inside && /^```$/ { exit }
  inside { print }
' "$readme" > "$work/readme.swift"
[[ -s $work/readme.swift ]] || fail "$readme has no Swift block after <!-- $snippet -->"
diff "$snippet" "$work/readme.swift" || fail "the first tool in $readme differs from $snippet"

# module <name> <sdk> <target>: builds SyrupAIKit's module for a target, into a folder of its own.
module() {
  mkdir -p "$work/$1"
  xcrun --sdk "$2" swiftc -emit-module -parse-as-library -swift-version 6 -module-name SyrupAIKit -target "$3" \
    -emit-module-path "$work/$1/SyrupAIKit.swiftmodule" Sources/SyrupAIKit/*.swift
}

# check <name> <sdk> <target> <file>
check() {
  xcrun --sdk "$2" swiftc -typecheck -parse-as-library -swift-version 6 -module-name FirstTool -target "$3" \
    -I "$work/$1" "$4" "$stubs"
}

module ios17 iphoneos arm64-apple-ios17.0 &
module ios27 iphoneos arm64-apple-ios27.3 &
module macos15 macosx arm64-apple-macos15.0 &
for job in $(jobs -p); do wait "$job" || fail "SyrupAIKit doesn't build"; done

check ios17 iphoneos arm64-apple-ios17.0 "$snippet" || fail "the first tool doesn't compile for iOS 17.0"
check ios27 iphoneos arm64-apple-ios27.3 "$snippet" || fail "the first tool doesn't compile for iOS 27.3"
check macos15 macosx arm64-apple-macos15.0 "$snippet" || fail "the first tool doesn't compile for macOS 15.0"

# must_fail <what> <name> <sdk> <target> <file>: the compiler must refuse it, and because of availability.
must_fail() {
  local what=$1; shift
  if check "$@" 2> "$work/errors.txt"; then fail "$what compiles, so this check can't fail"; fi
  grep -q 'is only available in' "$work/errors.txt" || { cat "$work/errors.txt" >&2; fail "$what failed for another reason"; }
}

grep -vxF "$availability" "$snippet" > "$work/NoAvailability.swift"
must_fail "the tool without @available, for iOS 17.0," ios17 iphoneos arm64-apple-ios17.0 "$work/NoAvailability.swift"
sed "s/^@available(.*/@available(iOS 27.3, *)/" "$snippet" > "$work/OnlyIOS.swift"
must_fail "the tool available on iOS alone, for macOS 15.0," macos15 macosx arm64-apple-macos15.0 "$work/OnlyIOS.swift"

echo "OK: the README's first tool compiles for iOS 17.0, iOS 27.3 and macOS 15.0"
