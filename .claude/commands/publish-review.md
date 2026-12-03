---
description: Review what is about to become public for business data, real client data and disguised infrastructure identifiers
argument-hint: "[full]"
---

Run the `publish-reviewer` agent on this repository. Scope: $ARGUMENTS (empty
means the diff against `main` plus untracked files; `full` means all public
docs, seeds and fixtures). Relay its findings as it reports them and do not fix
anything unless asked.
