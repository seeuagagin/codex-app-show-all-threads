#!/usr/bin/env bash
set -euo pipefail

APP_ASAR="/Applications/Codex.app/Contents/Resources/app.asar"
WORK_ROOT="/tmp"
APPLY=0
RESTART=0
KEEP_WORKDIR=0

usage() {
  cat <<'EOF'
Usage:
  patch-codex-app-show-all-threads.sh [--dry-run] [--apply] [--restart] [--app-asar PATH] [--work-root DIR] [--keep-workdir]

Options:
  --dry-run       Extract and verify only. This is the default.
  --apply         Replace the live app.asar after creating a timestamped backup.
  --restart       Quit and reopen Codex App after --apply.
  --app-asar PATH Path to app.asar. Defaults to /Applications/Codex.app/Contents/Resources/app.asar.
  --work-root DIR Directory for temporary extraction and repack files. Defaults to /tmp.
  --keep-workdir  Keep temporary extraction directories for inspection.
  --help          Show this help.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run)
      APPLY=0
      shift
      ;;
    --apply)
      APPLY=1
      shift
      ;;
    --restart)
      RESTART=1
      shift
      ;;
    --app-asar)
      APP_ASAR="${2:?missing value for --app-asar}"
      shift 2
      ;;
    --work-root)
      WORK_ROOT="${2:?missing value for --work-root}"
      shift 2
      ;;
    --keep-workdir)
      KEEP_WORKDIR=1
      shift
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$APP_ASAR" ]; then
  echo "app.asar not found: $APP_ASAR" >&2
  exit 1
fi

APP_RESOURCES_DIR="$(cd "$(dirname "$APP_ASAR")" && pwd)"
APP_BUNDLE_DIR="$(cd "$APP_RESOURCES_DIR/../.." && pwd)"
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"
WORK_DIR="$WORK_ROOT/codex-app-show-all-threads-$TIMESTAMP"
PACKED_ASAR="$WORK_ROOT/app-show-all-threads-$TIMESTAMP.asar"
BACKUP_ASAR="$APP_ASAR.bak-show-all-threads-$TIMESTAMP"
STAGE_DIR=""
EXTRACT_ASAR="$APP_ASAR"

if [ -d "$APP_RESOURCES_DIR/cua_node/bin" ]; then
  export PATH="$APP_RESOURCES_DIR/cua_node/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
fi

if [ -x "$APP_RESOURCES_DIR/cua_node/bin/node" ]; then
  NODE="$APP_RESOURCES_DIR/cua_node/bin/node"
elif command -v node >/dev/null 2>&1; then
  NODE="$(command -v node)"
else
  echo "node is required" >&2
  exit 1
fi

if [ -x "$APP_RESOURCES_DIR/cua_node/bin/npx" ]; then
  NPX="$APP_RESOURCES_DIR/cua_node/bin/npx"
elif command -v npx >/dev/null 2>&1; then
  NPX="$(command -v npx)"
else
  echo "npx is required to run the asar package tool" >&2
  exit 1
fi

cleanup() {
  if [ "$KEEP_WORKDIR" -eq 0 ]; then
    rm -rf "$WORK_DIR" "$WORK_ROOT/codex-app-show-all-threads-verify-$TIMESTAMP" "$STAGE_DIR"
  fi
}
trap cleanup EXIT

echo "source: $APP_ASAR"
echo "source_sha256: $(shasum -a 256 "$APP_ASAR" | awk '{print $1}')"
echo "work_dir: $WORK_DIR"

if [ ! -d "$APP_ASAR.unpacked" ] && [ -d "$APP_RESOURCES_DIR/app.asar.unpacked" ]; then
  STAGE_DIR="$WORK_ROOT/codex-app-show-all-threads-source-$TIMESTAMP"
  mkdir -p "$STAGE_DIR"
  cp -p "$APP_ASAR" "$STAGE_DIR/app.asar"
  ln -s "$APP_RESOURCES_DIR/app.asar.unpacked" "$STAGE_DIR/app.asar.unpacked"
  EXTRACT_ASAR="$STAGE_DIR/app.asar"
  echo "sidecar_staging: using $APP_RESOURCES_DIR/app.asar.unpacked for extraction"
fi

rm -rf "$WORK_DIR" "$PACKED_ASAR"
"$NPX" --yes asar extract "$EXTRACT_ASAR" "$WORK_DIR"

PATCH_RESULT="$(
  WORK_DIR="$WORK_DIR" "$NODE" <<'NODE'
const fs = require('fs');
const path = require('path');

const dir = path.join(process.env.WORK_DIR, 'webview', 'assets');
const file = fs.readdirSync(dir).find((name) => /^thread-context-inputs-.*\.js$/.test(name));
if (!file) {
  throw new Error('thread-context-inputs chunk not found');
}

const p = path.join(dir, file);
let s = fs.readFileSync(p, 'utf8');

const target = 'listRecentThreads({cursor:e,limit:t,useStateDbOnly:n=!1}){return this.params.requestClient.sendRequest(`thread/list`,{limit:t,cursor:e,sortKey:this.recentConversationSortKey,modelProviders:null,archived:!1,sourceKinds:Ot,useStateDbOnly:n})}';
const replacement = 'listRecentThreads({cursor:e,limit:t,useStateDbOnly:n=!1}){return this.params.requestClient.sendRequest(`thread/list`,{limit:t,cursor:e,sortKey:this.recentConversationSortKey,modelProviders:[],archived:!1,sourceKinds:[`cli`,`vscode`,`exec`,`appServer`,`subAgent`,`subAgentReview`,`subAgentCompact`,`subAgentThreadSpawn`,`subAgentOther`,`unknown`],useStateDbOnly:n})}';
const oldNeedle = 'modelProviders:null,archived:!1,sourceKinds:Ot';
const patchedNeedle = 'modelProviders:[],archived:!1,sourceKinds:[`cli`,`vscode`,`exec`,`appServer`,`subAgent`,`subAgentReview`,`subAgentCompact`,`subAgentThreadSpawn`,`subAgentOther`,`unknown`]';

const targetCount = s.split(target).length - 1;
const patchedCount = s.split(replacement).length - 1;
let status;

if (targetCount === 1) {
  s = s.replace(target, replacement);
  fs.writeFileSync(p, s);
  status = 'patched';
} else if (targetCount === 0 && patchedCount === 1) {
  status = 'already_patched';
} else {
  throw new Error(`unexpected target counts: target=${targetCount}, patched=${patchedCount}, oldNeedle=${s.includes(oldNeedle)}, patchedNeedle=${s.includes(patchedNeedle)}`);
}

const after = fs.readFileSync(p, 'utf8');
const result = {
  file,
  status,
  oldPresent: after.includes(oldNeedle),
  patchedPresent: after.includes(patchedNeedle),
};
console.log(JSON.stringify(result));
NODE
)"

echo "patch_result: $PATCH_RESULT"

if ! printf '%s\n' "$PATCH_RESULT" | "$NODE" -e 'const fs=require("fs"); const r=JSON.parse(fs.readFileSync(0,"utf8")); process.exit(!r.oldPresent && r.patchedPresent ? 0 : 1);'; then
  echo "patch verification failed in extracted package" >&2
  exit 1
fi

if [ "$APPLY" -eq 0 ]; then
  echo "mode: dry-run"
  echo "not replacing app.asar; pass --apply to install the patch"
  exit 0
fi

PATCH_STATUS="$(printf '%s\n' "$PATCH_RESULT" | "$NODE" -e 'const fs=require("fs"); const r=JSON.parse(fs.readFileSync(0,"utf8")); process.stdout.write(r.status || "unknown");')"
if [ "$PATCH_STATUS" = "already_patched" ]; then
  echo "mode: apply"
  echo "already patched; not replacing app.asar"
  exit 0
fi

"$NPX" --yes asar pack "$WORK_DIR" "$PACKED_ASAR"
echo "packed: $PACKED_ASAR"
echo "packed_sha256: $(shasum -a 256 "$PACKED_ASAR" | awk '{print $1}')"

cp -p "$APP_ASAR" "$BACKUP_ASAR"
echo "backup: $BACKUP_ASAR"

if [ "$RESTART" -eq 1 ]; then
  osascript -e 'tell application "Codex" to quit' >/dev/null 2>&1 || true
  pkill -f '^/Applications/Codex.app/Contents/MacOS/Codex$' >/dev/null 2>&1 || true
  pkill -f '/Applications/Codex.app/Contents/Frameworks/Codex Framework.framework/.*/Helpers/Codex' >/dev/null 2>&1 || true
  pkill -f '^/Applications/Codex.app/Contents/Resources/codex app-server' >/dev/null 2>&1 || true
  sleep 2
fi

cp -p "$PACKED_ASAR" "$APP_ASAR"
echo "installed_sha256: $(shasum -a 256 "$APP_ASAR" | awk '{print $1}')"

VERIFY_DIR="$WORK_ROOT/codex-app-show-all-threads-verify-$TIMESTAMP"
rm -rf "$VERIFY_DIR"
"$NPX" --yes asar extract "$APP_ASAR" "$VERIFY_DIR"
VERIFY_RESULT="$(
  WORK_DIR="$VERIFY_DIR" "$NODE" <<'NODE'
const fs = require('fs');
const path = require('path');
const dir = path.join(process.env.WORK_DIR, 'webview', 'assets');
const file = fs.readdirSync(dir).find((name) => /^thread-context-inputs-.*\.js$/.test(name));
const s = fs.readFileSync(path.join(dir, file), 'utf8');
const oldNeedle = 'modelProviders:null,archived:!1,sourceKinds:Ot';
const patchedNeedle = 'modelProviders:[],archived:!1,sourceKinds:[`cli`,`vscode`,`exec`,`appServer`,`subAgent`,`subAgentReview`,`subAgentCompact`,`subAgentThreadSpawn`,`subAgentOther`,`unknown`]';
console.log(JSON.stringify({ file, oldPresent: s.includes(oldNeedle), patchedPresent: s.includes(patchedNeedle) }));
NODE
)"
echo "installed_verify: $VERIFY_RESULT"

if ! printf '%s\n' "$VERIFY_RESULT" | "$NODE" -e 'const fs=require("fs"); const r=JSON.parse(fs.readFileSync(0,"utf8")); process.exit(!r.oldPresent && r.patchedPresent ? 0 : 1);'; then
  echo "installed package verification failed; restore backup: $BACKUP_ASAR" >&2
  exit 1
fi

if [ "$RESTART" -eq 1 ]; then
  open -a "$APP_BUNDLE_DIR"
  sleep 5
  pgrep -fl '^/Applications/Codex.app/Contents/MacOS/Codex$|/Applications/Codex.app/Contents/Resources/codex app-server|Codex \(Renderer\)' || true
fi

echo "done"
