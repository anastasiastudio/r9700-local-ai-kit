#!/usr/bin/env bash
# Read-only diagnostics for Ollama on Radeon AI PRO R9700 (Vulkan). No sudo, writes nothing.
set -euo pipefail

fail=0
ok()   { echo "OK    $*"; }
bad()  { echo "FAIL  $*"; fail=1; }

# 1. GPU visible
pci=$(lspci -nn 2>/dev/null || true)
if grep -iE 'vga|display' <<<"$pci" | grep -i 'R9700\|1002:7551' >/dev/null; then
  ok "R9700 visible in lspci"
else
  bad "R9700 not found in lspci"
fi

# 2. Vulkan tooling present
if command -v vulkaninfo >/dev/null 2>&1; then
  ok "vulkaninfo installed (not executed here)"
else
  echo "INFO  vulkaninfo not installed"
fi

# 3. Ollama uses Vulkan (service env + recent log)
env_line=$(systemctl show ollama -p Environment 2>/dev/null || true)
if grep -q 'OLLAMA_VULKAN=true' <<<"$env_line"; then ok "OLLAMA_VULKAN=true"; else bad "OLLAMA_VULKAN not true"; fi
log=$(journalctl -u ollama --since "7 days ago" --no-pager 2>/dev/null || true)
if grep -qi 'using device Vulkan' <<<"$log"; then
  ok "log shows a Vulkan device in use"
else
  bad "no 'using device Vulkan' in the last 7 days of ollama log (or log unreadable)"
fi

# 4. Drop-ins present
d=/etc/systemd/system/ollama.service.d
if [ -d "$d" ] && ls "$d"/*.conf >/dev/null 2>&1; then
  ok "drop-ins: $(find "$d" -maxdepth 1 -name '*.conf' -printf '%f ' )"
else
  bad "no drop-in .conf files in $d"
fi
if grep -q 'OLLAMA_MAX_LOADED_MODELS=1' <<<"$env_line"; then ok "OLLAMA_MAX_LOADED_MODELS=1"; else bad "OLLAMA_MAX_LOADED_MODELS is not 1"; fi

# 5. Models on ext4
models=$(grep -o 'OLLAMA_MODELS=[^ ]*' <<<"$env_line" | head -n1 | cut -d= -f2 || true)
if [ -n "$models" ] && [ -d "$models" ]; then
  fs=$(findmnt -n -o FSTYPE --target "$models" 2>/dev/null || true)
  if [ "$fs" = "ext4" ]; then ok "models directory is on ext4"; else bad "models directory filesystem: '${fs:-unknown}' (expected ext4)"; fi
else
  bad "OLLAMA_MODELS not set or directory missing"
fi

exit "$fail"
