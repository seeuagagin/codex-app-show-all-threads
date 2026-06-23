---
name: codex-app-show-all-threads
description: Patch the macOS Codex App frontend so the recent-session list shows all active threads instead of filtering by the current model provider or narrow source kinds. Use when Codex App cannot see prior sessions, shows only a small subset of conversations, loses CLI or subagent history after an app update, or needs the previous "show all threads" app.asar patch reapplied safely.
---

# Codex App Show All Threads

## Workflow

Use `scripts/patch-codex-app-show-all-threads.sh` to apply the patch. The script:

- backs up `/Applications/Codex.app/Contents/Resources/app.asar`;
- extracts the current app package to `/tmp`;
- finds `webview/assets/thread-context-inputs-*.js`;
- replaces the recent-thread request from `modelProviders:null` and `sourceKinds:Ot` to `modelProviders:[]` and the full source-kind list;
- repacks `app.asar`;
- optionally restarts Codex App;
- verifies the installed package contains the patched request.

Default behavior is dry-run. It extracts and checks the package without replacing the live App.

```bash
"${HOME}/.codex/skills/codex-app-show-all-threads/scripts/patch-codex-app-show-all-threads.sh" --dry-run
```

Apply the patch and restart Codex App:

```bash
"${HOME}/.codex/skills/codex-app-show-all-threads/scripts/patch-codex-app-show-all-threads.sh" --apply --restart
```

## Safety Rules

- Do not edit `state_5.sqlite` for this workflow.
- Do not reuse an old `app.asar` from a previous Codex App version.
- Always patch the currently installed `app.asar`.
- Keep the timestamped backup path printed by the script for rollback.
- If the script reports that the target pattern was not found, inspect the current bundle before attempting a manual patch. The Codex App minified code likely changed.

## Rollback

If the app fails to start after applying the patch, restore the backup printed by the script:

```bash
cp -p /Applications/Codex.app/Contents/Resources/app.asar.bak-show-all-threads-YYYYMMDDTHHMMSSZ /Applications/Codex.app/Contents/Resources/app.asar
open -a Codex
```

Replace the timestamp with the actual backup filename from the script output.
