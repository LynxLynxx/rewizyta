#!/usr/bin/env bash
# Makes a fresh git worktree ready to work in: copies the git-ignored local config
# from the main checkout, then fetches packages and generates code.
# Orca runs it on worktree creation (orca.yaml); elsewhere run it by hand from
# the worktree. Safe to run again: existing files are never overwritten.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')

for file in .env .env.staging .env.production supabase/.env supabase/functions/.env \
  .claude/settings.local.json; do
  if [ -f "$main/$file" ] && [ ! -e "$file" ]; then
    mkdir -p "$(dirname "$file")"
    cp "$main/$file" "$file"
    echo "copied $file"
  fi
done

# The private notes are copied, not symlinked: .gitignore's `docs/private/` matches
# only a real directory, so a symlink would show up as committable. The copy is
# one-way, so edits that should outlive the worktree belong in the main checkout.
if [ -d "$main/docs/private" ] && [ ! -e docs/private ]; then
  # This repo is public: copy only where git ignores the result.
  if git check-ignore -q --no-index docs/private/BUSINESS.md; then
    # Copy aside (inside .git), then rename: an interrupted run leaves no half copy.
    tmp="$(git rev-parse --absolute-git-dir)/private-notes.tmp"
    rm -rf "$tmp"
    cp -Rp "$main/docs/private" "$tmp"
    mkdir -p docs
    mv "$tmp" docs/private
    echo "copied docs/private"
  else
    echo "docs/private not copied: this branch does not git-ignore it" >&2
  fi
fi

# A non-interactive shell may not have pub's global executables on PATH.
export PATH="$PATH:$HOME/.pub-cache/bin"
command -v melos >/dev/null || { echo "melos not found: dart pub global activate melos" >&2; exit 1; }

melos bootstrap
melos run gen
melos run l10n
