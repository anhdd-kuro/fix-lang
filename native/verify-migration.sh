#!/bin/sh
set -eu
cd "$(dirname "$0")"
python3 embed-prompts.py --check
python3 themes.py --check
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
work=$(cd "$work" && pwd -P)
clang -fobjc-arc -Wall -Werror -framework Foundation legacy-preferences.m tests/legacy-preferences.m -o "$work/preferences"
"$work/preferences"
clang -fobjc-arc -Wall -Werror -framework Cocoa -framework Security -lsqlite3 \
    migration.m legacy-secrets.m legacy-preferences.m tests/migration.m -o "$work/migration"
clang -fobjc-arc -Wall -Werror -framework Cocoa -framework Security -lsqlite3 \
    migration.m legacy-secrets.m legacy-preferences.m tests/history-migration.m -o "$work/history-migration"
"$work/history-migration"
python3 tests/migration-fixture.py "$work"
"$work/migration" "$work"
echo "Verified migration, interrupted writes, retry, and clean install."
