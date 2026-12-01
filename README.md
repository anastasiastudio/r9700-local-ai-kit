# Local AI on Radeon AI PRO R9700 (RDNA4) with Ollama — setup notes

Notes from a working single-GPU Linux box: Ollama 0.34.4 served by systemd,
running on the **Vulkan** backend on a Radeon AI PRO R9700 (Navi 48, PCI ID `1002:7551`).
Every statement below was observed on our machine unless it is listed under
"Not verified on our machine".

## What we observed

- GPU: `Radeon AI PRO R9700 [1002:7551]` is visible to `lspci`. The machine also has an
  integrated AMD GPU (`1002:150e`), so check which device the backend picks: on our machine
  the log shows `Vulkan0` = the R9700 (GFX1201).
- Ollama log shows the model loaded on Vulkan, e.g.
  `using device Vulkan0 (AMD Radeon Graphics (RADV GFX1201)) ... 31865 MiB free`.
- The effective service environment contains:
  `OLLAMA_VULKAN=true`, `OLLAMA_LLM_LIBRARY=vulkan`, `OLLAMA_MAX_LOADED_MODELS=1`,
  `OLLAMA_KEEP_ALIVE=30m`, `OLLAMA_HOST=127.0.0.1:11434`, `ROCR_VISIBLE_DEVICES=0`,
  and `OLLAMA_MODELS` pointing at a separate ext4 volume.

## systemd drop-ins

Keep settings in small drop-ins under `/etc/systemd/system/ollama.service.d/`
instead of editing the packaged unit. Files are read in lexical order, so a later
file overrides an earlier one. Example:

```ini
# override.conf
[Unit]
RequiresMountsFor=/mnt/models

[Service]
Environment="OLLAMA_MODELS=/mnt/models/OllamaModels"
Environment="OLLAMA_VULKAN=true"
Environment="OLLAMA_LLM_LIBRARY=vulkan"
Environment="OLLAMA_HOST=127.0.0.1:11434"
Environment="OLLAMA_KEEP_ALIVE=30m"

# rocm.conf
[Service]
Environment="ROCR_VISIBLE_DEVICES=0"

# zz-max-loaded-1.conf
[Service]
Environment="OLLAMA_MAX_LOADED_MODELS=1"
```

Then `sudo systemctl daemon-reload && sudo systemctl restart ollama`.
Adjust `/mnt/models` and the GPU index to your system.

## OLLAMA_MAX_LOADED_MODELS=1

On our machine an earlier drop-in set `OLLAMA_MAX_LOADED_MODELS=3`; a later
`zz-max-loaded-1.conf` overrides it to `1`, and `systemctl show ollama -p Environment`
confirms the value `1` is effective. The `zz-` prefix guarantees it is read last.
Reason: one model stays resident in VRAM for all clients. For scale, one loaded model
showed a ~15.3 GiB weight buffer on a GPU reporting ~31.1 GiB free, so several
large models can compete for the same VRAM.

## OLLAMA_KEEP_ALIVE

We use `30m`: a model stays loaded for 30 minutes after the last request, avoiding
reload cost between bursts of work. Lower it if you need VRAM back sooner.

## Models on a dedicated ext4 volume

`OLLAMA_MODELS` points to a directory on a separate partition formatted ext4
(confirmed with `findmnt -o SOURCE,TARGET,FSTYPE,LABEL`). The unit has
`RequiresMountsFor=` for that mount, so Ollama does not start before the volume is there.
Recommended: mount by `LABEL=` or `UUID=` in `/etc/fstab`, not by `/dev/nvme*` names,
which can change between boots.

## How to verify

Run `./check_r9700.sh` (read-only, no sudo, writes nothing). It checks that the GPU is
visible, Ollama's log shows Vulkan, the drop-ins are present, and the models directory is ext4.
Manually: `systemctl show ollama -p Environment`, `journalctl -u ollama | grep -i vulkan`.

## Not verified on our machine

- That the bundled ROCm build lacks gfx1201 support (the reason we use Vulkan). We only
  observed Vulkan working; we did not capture a ROCm failure.
- Whether `ROCR_VISIBLE_DEVICES=0` has any effect on the Vulkan backend. It is a ROCm
  variable; we keep it set, but we did not test Vulkan device selection with it removed.
- `vulkaninfo` output (not collected).
- eGPU / OCuLink: not tested; no measurements, so no advice beyond "test it yourself".
- Performance comparisons between Vulkan and ROCm.

---
ANASTASIA STUDIO · by TOT
