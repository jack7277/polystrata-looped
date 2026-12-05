# Looped Qwen4-35B-A3B for strata-poly

Recurrent-depth ("Looped") inference for **Qwen4-35B-A3B** in the PolyStrata `strata-poly` engine:
the model's core layers run **T passes per token** with a trained loop adapter, trading decode speed
for stronger reasoning with much shorter thinking.

This branch (`feat/qwen4-loop`) adds `--loop-adapter` / `--loop-passes` to `strata-poly`, including
full compatibility with the embedded **MTP** draft block and per-request conversation state
save/restore.

---

## What it does

A Looped adapter (format `alesha-v3`, `gated_workspace` mode) makes layers **12..27** of
Qwen4-35B-A3B recurrent:

```
pass 0:  layers 0..11  →  core 12..27  →  (anchor, message saved)
pass 1:  WorkspaceEntry(anchor, message)  →  core 12..27 with fresh state  →  message
pass 2:  WorkspaceEntry(anchor, message)  →  core 12..27 with fresh state  →  message
coda:    layers 28..39  →  output
```

- **HCWorkspaceEntry** at the core entry of every extra pass: grouped RMSNorm over the 4
  hyper-connection streams, RMS-matched anchor interpolation and a rank-128 gated delta
  (`tanh`-folded per-pass gates).
- **HCCrossPassMixer** before the trained mixer layers (15 / 19 / 23 / 27): rank-128 cross-pass
  delta with per-pass `gamma` / `delta_kappa`.
- **Every extra pass keeps its own state**: GDN conv/recurrent state per pass, QSA KV cache and
  indexer pools per pass. The MTP draft block runs once per token outside the loop and reads the
  coda's residual, so speculative decoding works unchanged.
- Pure-recurrence checkpoints (all LoRA B matrices zero, e.g. `ckpt_best_alesha_v3`) are detected
  at load and their dead LoRA weights are not uploaded.

Adapter used for the benchmarks:
[`sliderforthewin/Looped-Qwen4-35B-A3B`](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B)
→ `ckpt_best_alesha_v3.safetensors` + sidecar `.json` (core 12..28, T_max 3, rank 128).
The loader also accepts the Flash-Next-style flat sidecar json; mixers are optional per core step.

## Quick start

Build (Windows, RTX 50-series):

```bat
build-poly.bat          rem VS 18 BuildTools + CUDA 13 + Ninja, sm_120
```

Run:

```bat
strata-poly.exe --serve --model Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf ^
  --max-context 131072 --kv q8_0 ^
  --loop-adapter ckpt_best_alesha_v3.safetensors --loop-passes 3
```

The embedded MTP block is used automatically (add `--no-draft` to disable it).
`--loop-passes` accepts 2..8; the adapter above is trained for 2..3.

## Benchmarks

**Hardware:** NVIDIA RTX 5080 16 GB VRAM, 64 GB RAM, NVMe SSD.
**Model:** Unsloth `Qwen4-35B-A3B-UD-Q4_K_XL` (split GGUF, PLE shard mmap'd), KV cache `q8_0`,
context 131072, expert profile loaded, ~9.6–9.9 GiB expert cache in VRAM.

| Mode | Decode speed | MTP acceptance | Notes |
|---|---|---|---|
| **Looped T=3 + MTP** | **89.2 tok/s** (2255 tok / 25.3 s) | **66%** (1170/1762) | long generation, expert cache 94% hit |
| Looped T=3 + MTP | 85.5 tok/s (364 tok / 4.3 s) | 60% (178/298) | short answer |
| Looped T=3, no MTP | ~75 tok/s (1886 tok / 25.0 s) | — | `--no-draft` |
| Stock (no loop) + MTP | ~127–140 tok/s | — | reference, same hardware |

- **Prefill:** ~730 tok/s sustained on a 68k-token prompt (30,720 tokens read in 42 s);
  short prompts report 63–107 tok/s (small-batch overhead dominates).
- **Load time:** ~5 s warm (GGUF mmap + expert cache fill).
- The loop costs ~35% decode speed vs the stock engine at T=3 — the price of three core passes.
- MTP under the loop recovers ~19% (75 → 89 tok/s) at 60–66% draft acceptance.

Quality spot-checks (all correct): the "17 sheep, all but 9 ran away" riddle, a multi-turn
follow-up with state restore between requests, and a typed, docstring'd sieve of Eratosthenes.
The adapter's published benchmarks (T=3 vs base): macro-average **+5.71 pp**, LiveCodeBench
**+18.33 pp**, with substantially shorter thinking traces.

## Limits (v1)

The engine validates these at load and refuses incompatible combinations:

- CUDA only (Metal/HIP not yet).
- No DFlash2 / external drafters (`--draft-model`); the **embedded MTP block works**.
- No BasinKV, no `--kv-resident`, no `--batch`, no layer split; one card.
- KV formats: `fp16` and `q8_0` only.
- Conversation **parking** (`--conversation-cache-mib`) must be off; per-request state
  save/restore (including all loop passes) is fully implemented.
- The chunked GDN MMA prefill path is disabled under the loop (plain per-pass steps).

## Implementation notes

| File | Change |
|---|---|
| `engine/src/poly/loop_adapter.cu`, `engine/include/strata/kernels/loop_adapter.hpp` | adapter loader + FP32-exact CUDA kernels (ported from the alesha-pro Flash-Next fork; sidecar `loop_config` nesting, optional mixers, zero-LoRA skip) |
| `engine/src/poly/qwen4.hpp/.cpp` | `next_layer()` core wrap, per-pass GDN/QSA state arenas, workspace entry / mixer hooks in `layer_head`, pass-aware recording keys, `reads_by_layer()=false` under the loop, full per-pass serialization (`save_layer`/`save_run`/card rows/`load_extra`), MTP allowed |
| `engine/src/poly/engine.hpp`, `main.cpp` | `--loop-adapter` / `--loop-passes` options |
| `engine/cmake/strata_poly.cmake` | adapter source in the CUDA build |

Credits: loop math and adapter format — [alesha-pro](https://github.com/alesha-pro/Strata)
(`feat/looped-qwen4exp`); trained adapter — [sliderforthewin](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B);
engine — [PolyStrata](https://github.com/simplexai-labs/PolyStrata) by VecSzn.
