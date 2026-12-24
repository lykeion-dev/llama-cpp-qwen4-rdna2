#!/bin/bash
set -euo pipefail

PROFILE="${1:-}"
ENV_DIR="/etc/llama-qwen4"
BIN="/opt/llm/llama.cpp/build/bin/llama-server"

if [ -z "$PROFILE" ]; then
  echo "usage: $0 <profile>" >&2
  exit 2
fi
case "$PROFILE" in
  *[!A-Za-z0-9_-]*|'') echo "invalid profile name: $PROFILE" >&2; exit 2 ;;
esac
ENV_FILE="${ENV_DIR}/${PROFILE}.env"
if [ ! -r "$ENV_FILE" ]; then
  echo "profile env not found or unreadable: $ENV_FILE" >&2
  exit 2
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

: "${MODEL_PATH:?MODEL_PATH is required in $ENV_FILE}"
: "${CTX_SIZE:?CTX_SIZE is required in $ENV_FILE}"

# Arch's vulkan-radeon currently ships radeon_icd.json (x86_64 name kept as fallback)
ICD="/usr/share/vulkan/icd.d/radeon_icd.x86_64.json"
if [ ! -f "$ICD" ]; then
  ICD="/usr/share/vulkan/icd.d/radeon_icd.json"
fi
if [ ! -f "$ICD" ]; then
  echo "Mesa RADV Vulkan ICD not found" >&2
  exit 3
fi
export VK_ICD_FILENAMES="$ICD"
export VK_DRIVER_FILES="$ICD"

read -r -a EXTRA <<< "${EXTRA_ARGS:-}"

API_KEY_FILE="${ENV_DIR}/api.key"
API_KEY_ARGS=()
if [ -s "$API_KEY_FILE" ]; then
  API_KEY_ARGS=(--api-key-file "$API_KEY_FILE")
fi

echo "run-qwen4: profile=${PROFILE} model=${MODEL_PATH} ctx=${CTX_SIZE} ctk=${CTK:-q8_0} ctv=${CTV:-q8_0} icd=${ICD}"
exec "$BIN" \
  --model "$MODEL_PATH" \
  --host 0.0.0.0 --port 8080 \
  --device Vulkan0 -ngl 999 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU \
  -fa on -ctk "${CTK:-q8_0}" -ctv "${CTV:-q8_0}" -np 1 -c "${CTX_SIZE}" \
  --jinja --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0 \
  "${API_KEY_ARGS[@]}" \
  "${EXTRA[@]}"
