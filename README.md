# Codex App Show All Threads

Codex skill for reapplying a macOS Codex App frontend patch that makes the recent-session list request all providers and all known source kinds.

The patch is intentionally version-aware: it extracts the currently installed `app.asar`, edits only the matching `thread-context-inputs-*.js` request, repacks the bundle, and verifies the installed result.

Use dry-run first:

```bash
"${HOME}/.codex/skills/codex-app-show-all-threads/scripts/patch-codex-app-show-all-threads.sh" --dry-run
```

Apply and restart Codex App:

```bash
"${HOME}/.codex/skills/codex-app-show-all-threads/scripts/patch-codex-app-show-all-threads.sh" --apply --restart
```
