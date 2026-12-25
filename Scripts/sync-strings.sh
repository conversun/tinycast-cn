#!/bin/bash
# Merge the strings the compiler extracted into Localizable.xcstrings, as an Xcode build in the IDE
# does; `xcodebuild` alone never writes them back. Run after changing any UI text.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1

CHECK=false
ARCH="$(uname -m)"
if [[ $# -eq 0 ]]; then
    # Match the test action so Xcode can reuse compiled Swift files.
    DERIVED=build/DerivedData
    settings=(-destination "platform=macOS,arch=$ARCH")
elif [[ $# -eq 1 && $1 == --unsigned ]]; then
    DERIVED=build/strings
    settings=(-destination "platform=macOS,arch=$ARCH" CODE_SIGNING_ALLOWED=NO)
elif [[ $# -eq 1 && $1 == --check ]]; then
    CHECK=true
    scratch="$(mktemp -d "${TMPDIR:-/tmp}/tinycast-localization.XXXXXX")"
    trap 'rm -rf "$scratch"' EXIT
    DERIVED="$scratch/DerivedData"
    settings=(-destination "platform=macOS,arch=$ARCH" CODE_SIGNING_ALLOWED=NO SWIFT_EMIT_LOC_STRINGS=YES)
else
    echo "Usage: $0 [--unsigned|--check]" >&2
    exit 2
fi

xcodebuild build -project Tinycast.xcodeproj -scheme Tinycast -configuration Debug \
    "${settings[@]}" -derivedDataPath "$DERIVED" -quiet

# A cached build can retain stringsdata for files that moved to another target.
sync_catalog() {
    local catalog=$1 sources=$2 owner=$3 directory=${2%/*} source name extracted
    local args=()
    if [[ ! -s "$sources" ]]; then
        echo "Missing Swift source list for $catalog in $DERIVED." >&2
        exit 1
    fi
    while IFS= read -r source; do
        name=${source##*/}
        args+=(--stringsdata "$directory/${name%.swift}.stringsdata")
    done < "$sources"
    if [[ -f "$directory/ExtractedAppShortcutsMetadata.stringsdata" ]]; then
        args+=(--stringsdata "$directory/ExtractedAppShortcutsMetadata.stringsdata")
    fi
    if [[ "$CHECK" == true ]]; then
        mkdir -p "$scratch/$owner"
        extracted="$scratch/$owner/Localizable.xcstrings"
        printf '{"sourceLanguage":"en","strings":{},"version":"1.0"}\n' > "$extracted"
        xcrun xcstringstool sync "$extracted" "${args[@]}"
        node Scripts/check-localization.js --extracted "$extracted" "$owner"
    else
        xcrun xcstringstool sync "$catalog" "${args[@]}"
    fi
}

intermediates="$DERIVED/Build/Intermediates.noindex"
sync_catalog Tinycast/Resources/Localizable.xcstrings \
    "$intermediates/Tinycast.build/Debug/Tinycast.build/Objects-normal/$ARCH/Tinycast Dev.SwiftFileList" app
sync_catalog Packages/CalculatorEngine/Sources/CalculatorEngine/Resources/Localizable.xcstrings \
    "$intermediates/CalculatorEngine.build/Debug/CalculatorEngine-t.build/Objects-normal/$ARCH/CalculatorEngine.SwiftFileList" calculator

if [[ "$CHECK" == false ]]; then node Scripts/check-localizations.js; fi
