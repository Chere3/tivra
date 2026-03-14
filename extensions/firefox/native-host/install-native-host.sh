#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_HOST_SCRIPT="$ROOT_DIR/com.tivra.host.py"
TEMPLATE="$ROOT_DIR/com.tivra.host.json.template"

RUNTIME_HOST_DIR="$HOME/Library/Application Support/Tivra/native-host"
RUNTIME_HOST_SCRIPT="$RUNTIME_HOST_DIR/com.tivra.host.py"

MOZILLA_DIR="$HOME/Library/Application Support/Mozilla/NativeMessagingHosts"
ZEN_DIR="$HOME/Library/Application Support/Zen/NativeMessagingHosts"

install_manifest() {
  local target_dir="$1"
  mkdir -p "$target_dir"
  python3 - <<'PY' "$TEMPLATE" "$RUNTIME_HOST_SCRIPT" "$target_dir/com.tivra.host.json"
import json, sys
from pathlib import Path

template_path = Path(sys.argv[1])
host_path = Path(sys.argv[2]).resolve()
out_path = Path(sys.argv[3])

obj = json.loads(template_path.read_text())
obj["path"] = str(host_path)
out_path.write_text(json.dumps(obj, indent=2) + "\n")
print(f"wrote {out_path}")
PY
}

mkdir -p "$RUNTIME_HOST_DIR"
cp "$SOURCE_HOST_SCRIPT" "$RUNTIME_HOST_SCRIPT"
chmod +x "$RUNTIME_HOST_SCRIPT"

install_manifest "$MOZILLA_DIR"
install_manifest "$ZEN_DIR"

echo "✅ Native host installed for Firefox + Zen"
echo "Host script: $RUNTIME_HOST_SCRIPT"
echo "Manifests:"
echo "  - $MOZILLA_DIR/com.tivra.host.json"
echo "  - $ZEN_DIR/com.tivra.host.json"
echo
echo "Now reload the extension in about:debugging and re-test."
