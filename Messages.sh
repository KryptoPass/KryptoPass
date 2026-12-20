#!/usr/bin/env bash
# Extracts the user-visible strings into $podir/<app id>.pot, the KDE way: KDE's
# translation tooling (scripty) runs this file with $XGETTEXT and $podir set, and
# `just i18n-extract` sets them the same way locally (tools/i18n.py).
#
# Only explicit KI18n calls are extracted: i18n(), i18nc(), i18np(), i18ncp() and
# their k/x variants, in C++, QML (also KI18n.i18n()) and Rust.
set -euo pipefail

domain=$(python3 -c 'import sys; sys.path.insert(0, "packaging"); from metadata import load_metadata; print(load_metadata()["app-id"])')

# --force-po writes the template even before any string is marked.
# shellcheck disable=SC2046 # one argument per source file
$XGETTEXT --force-po $(find "src/native" "ui/qml" "plasmoids" \( -name '*.cpp' -o -name '*.h' -o -name '*.qml' \) | sort) \
    -o "$podir/$domain.pot"

# The application description lives in Cargo.toml; extract it with the context that
# desktop_integration.cpp translates it with.
snippet=$(mktemp --suffix=.cpp)
trap 'rm -f "$snippet"' EXIT
python3 -c 'import json, sys; sys.path.insert(0, "packaging"); from metadata import load_metadata; print("i18nc(\"@info application description\", " + json.dumps(load_metadata()["description"]) + ");")' > "$snippet"
$XGETTEXT --join-existing --no-location "$snippet" -o "$podir/$domain.pot"

# Same keywords; -L Rust overrides the C++ language that $XGETTEXT selects.
# KI18n placeholders (%1) are the same in Rust, so msgfmt checks them too.
# Rust crates mark texts with KDE's macro names (i18n!, i18nc!, i18np!, i18ncp!),
# and with the ki18n forms for messages translated later; xgettext reads the
# trailing `!` as part of the keyword name.
core=../kryptopass-core/crates
# shellcheck disable=SC2046
$XGETTEXT --join-existing -L Rust \
    --flag=i18n:1:kde-format --flag=i18nc:2:kde-format \
    --flag=i18np:1:kde-format --flag=i18np:2:kde-format \
    --flag=i18ncp:2:kde-format --flag=i18ncp:3:kde-format \
    '-ki18n!:1' '-ki18nc!:1c,2' '-ki18np!:1,2' '-ki18ncp!:1c,2,3' \
    '-kki18n!:1' '-kki18nc!:1c,2' '-kki18np!:1,2' '-kki18ncp!:1c,2,3' \
    '--flag=i18n!:1:kde-format' '--flag=i18nc!:2:kde-format' \
    '--flag=i18np!:1:kde-format' '--flag=i18np!:2:kde-format' \
    '--flag=i18ncp!:2:kde-format' '--flag=i18ncp!:3:kde-format' \
    '--flag=ki18n!:1:kde-format' '--flag=ki18nc!:2:kde-format' \
    '--flag=ki18np!:1:kde-format' '--flag=ki18np!:2:kde-format' \
    '--flag=ki18ncp!:2:kde-format' '--flag=ki18ncp!:3:kde-format' \
    $(find "src" "$core"/*/src -name '*.rs' -not -name '*_tests.rs' | sort) \
    -o "$podir/$domain.pot"
