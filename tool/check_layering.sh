#!/usr/bin/env bash
# Fails when a package imports across a layer boundary. pubspec dependencies
# already stop most of it; these greps catch the transitive cases Dart allows.
set -euo pipefail
cd "$(dirname "$0")/.."
status=0

# Sources only: build caches (.dart_tool, build/) hold generated copies that
# import across packages on their own, e.g. drift's *.types.temp.dart.
grep_dart() {
  grep -rn --include='*.dart' --exclude-dir=.dart_tool --exclude-dir=build "$@"
}

check() {
  local label="$1"; shift
  if hits=$(grep_dart "$@" 2>/dev/null) && [ -n "$hits" ]; then
    echo "LAYERING: $label"; echo "$hits"; status=1
  fi
}

# 1. Flutter below the presentation layer (foundation is tolerated).
check "Flutter in models/repositories/services" \
  -E "package:flutter/(material|widgets|cupertino)" \
  packages/rewizyta_models/lib packages/rewizyta_repositories/lib packages/rewizyta_services/lib
# 2. drift above the data layer: services get transactions from TransactionRunner.
check "drift outside repositories" -E "package:drift" \
  packages/rewizyta_services/lib packages/rewizyta_blocs/lib packages/rewizyta_view_models/lib
# 3. Cubits reaching into the data layer.
check "blocs import repositories" -E "package:rewizyta_repositories/" packages/rewizyta_blocs/lib
# 4. View models reaching into state or data.
check "view_models import blocs/services/repositories" \
  -E "package:rewizyta_(blocs|services|repositories)/" packages/rewizyta_view_models/lib
# 5. Pages bypassing services: only the DI container may import repositories.
check "app imports repositories outside dependencies.dart" \
  -E "package:rewizyta_repositories/" apps/mobile/lib --exclude=dependencies.dart
# 6. Shared widgets reaching into state, data or the app.
check "widgets import blocs/services/repositories/app" \
  -E "package:(rewizyta_(blocs|services|repositories)|rewizyta|flutter_bloc|bloc)/" \
  packages/rewizyta_widgets/lib
check "packages below the app import widgets" -E "package:rewizyta_widgets/" \
  packages/rewizyta_{models,repositories,services,blocs,view_models,shared,localization}/lib
# 7. Cross-package private imports.
if hits=$(grep_dart -E "package:rewizyta_[a-z_]+/src/" apps packages 2>/dev/null \
    | awk -F: '{ split($1, p, "/"); pkg = (p[1]=="packages") ? p[2] : "rewizyta"; if ($0 !~ "package:" pkg "/src/") print }') \
   && [ -n "$hits" ]; then
  echo "LAYERING: cross-package src/ import"; echo "$hits"; status=1
fi

# 8. Widget hygiene (CLAUDE.md, "Page pattern" and "Rebuild scope").
check "context.watch or a _buildX() method in pages/common" \
  -E "context\.watch<|Widget _build" apps/mobile/lib/pages apps/mobile/lib/common
if hits=$(find apps/mobile/lib/pages apps/mobile/lib/common -name '*.dart' ! -name '*.g.dart' \
    -exec awk 'END { if (NR > 300) print FILENAME ": " NR " lines" }' {} \;) \
   && [ -n "$hits" ]; then
  echo "LAYERING: file over 300 lines, split it into widgets/"; echo "$hits"; status=1
fi

[ $status -eq 0 ] && echo "layering: ok"
exit $status
