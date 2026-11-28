#!/usr/bin/env sh
# Builds the studio if needed, captures the UI to a PNG, prints the absolute path.
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(dirname "$here")
studio="$repo/tools/dingscare-studio"
exe="$studio/target/release/dingscare_studio"

if [ -z "${QMAKE:-}" ]; then
    for candidate in /c/Qt/*/*/bin/qmake.exe "$HOME"/Qt/*/*/bin/qmake; do
        if [ -x "$candidate" ]; then
            QMAKE="$candidate"
            export QMAKE
            break
        fi
    done
fi
if [ -z "${QMAKE:-}" ]; then
    echo "qmake not found; set QMAKE to your Qt installation's qmake" >&2
    exit 2
fi

out="${1:-$studio/target/screenshot.png}"
size="${2:-900x700}"
scale="${3:-1.0}"
tab="${4:-}"

if [ ! -x "$exe" ]; then
    (cd "$studio" && cargo build --release)
fi

if [ -z "${QT_QPA_PLATFORM:-}" ]; then
    QT_QPA_PLATFORM=offscreen
    export QT_QPA_PLATFORM
fi

if [ -n "$tab" ]; then
    "$exe" --screenshot "$out" --screenshot-size "$size" --screenshot-scale "$scale" --screenshot-tab "$tab"
else
    "$exe" --screenshot "$out" --screenshot-size "$size" --screenshot-scale "$scale"
fi
printf '%s\n' "$out"
