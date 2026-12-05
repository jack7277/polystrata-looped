# polystrata-looped

**Русский** · [English](#english)

**PolyStrata + Looped Qwen4-35B-A3B** — движок strata-poly с поддержкой рекуррентного лупа:
ядро модели (слои 12–27) прогоняется **T раз на каждый токен** с обученным адаптером.
Модель думает короче и отвечает точнее; цена — часть скорости.

## Что сделано

- Флаги `--loop-adapter FILE --loop-passes N` (формат адаптера `alesha-v3`, режим `gated_workspace`).
- У каждого прохода **свои состояния** GDN и QSA KV/индексера — проходы не смешиваются.
- Между проходами работают обученные модули адаптера: **HCWorkspaceEntry** (вход ядра,
  якорь + сообщение прошлого прохода) и **HCCrossPassMixer** (слои 15/19/23/27).
- **MTP работает под лупом** (черновой блок читает резидуал коды, acceptance ~66%).
- Полное сохранение/восстановление состояний всех проходов между запросами (multi-turn корректен).
- Быстрый GDN MMA префилл включён и под лупом.
- Vision и контекст 512k — как в обычном PolyStrata.

Адаптер: [`sliderforthewin/Looped-Qwen4-35B-A3B`](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B),
файл `ckpt_best_alesha_v3.safetensors` + `.json` рядом (core 12..28, T_max 3, чистая рекуррентность).

## Запуск

```bat
build-poly.bat                 rem сборка: VS 18 BuildTools + CUDA 13 + Ninja, sm_120
```

Готовый батник (конфиг целиком внутри файла): `Qwen4-35B-A3B-Looped-PolyStrata.bat` —
порт 8097, T=3, MTP, KV q8_0, контекст 524288, vision on. Модель — обычная
Unsloth `Qwen4-35B-A3B-UD-Q4_K_XL` GGUF, ничего перекачивать не нужно.

## Скорость (RTX 5080 16 ГБ, 64 ГБ RAM, Q4_K_XL)

| Режим | Декод | Префилл |
|---|---|---|
| **Луп T=3 + MTP** | **~89–100 tok/s** | ~700–835 tok/s |
| Луп T=3 без MTP | ~75 tok/s | — |
| Без лупа + MTP (обычный PolyStrata) | ~127–140 tok/s | до ~3000 tok/s |

MTP-acceptance под лупом ~60–66%. Луп стоит ~35% скорости декода — это три прохода ядра вместо одного.
На холодном кэше экспертов префилл упирается в SSD; на прогретом заметно быстрее.

## Ограничения

CUDA; без DFlash2/внешних драфтеров (встроенный MTP можно), без BasinKV, `--kv-resident`,
`--batch` и разделения по картам; KV только fp16/q8_0; парковка разговоров выключена
(состояние между запросами сохраняется). Два движка не делят 16 ГБ VRAM — запускайте что-то одно.

Подробности: [README.looped.md](README.looped.md).
Кредиты: математика лупа — alesha-pro, адаптер — sliderforthewin, движок — PolyStrata (VecSzn).

---

<a name="english"></a>
## English

**PolyStrata + Looped Qwen4-35B-A3B** — the strata-poly engine with recurrent-depth ("Looped")
inference: the model's core layers (12–27) run **T passes per token** with a trained adapter.
The model thinks shorter and answers more accurately, at the cost of some speed.

### What was done

- `--loop-adapter FILE --loop-passes N` flags (adapter format `alesha-v3`, `gated_workspace` mode).
- **Every pass keeps its own state**: GDN conv/recurrent state and QSA KV/indexer per pass — passes never mix.
- The adapter's trained modules run between passes: **HCWorkspaceEntry** (core entry, anchor + previous
  pass message) and **HCCrossPassMixer** (layers 15/19/23/27).
- **MTP works under the loop** (the draft block reads the coda residual, ~66% acceptance).
- Full per-pass state save/restore between requests (multi-turn is correct).
- The fast GDN MMA prefill path is enabled under the loop too.
- Vision and 512k context, same as stock PolyStrata.

Adapter: [`sliderforthewin/Looped-Qwen4-35B-A3B`](https://huggingface.co/sliderforthewin/Looped-Qwen4-35B-A3B),
`ckpt_best_alesha_v3.safetensors` + sidecar `.json` (core 12..28, T_max 3, pure recurrence).

### Run

```bat
build-poly.bat                 rem build: VS 18 BuildTools + CUDA 13 + Ninja, sm_120
```

Ready-made launcher (the whole config lives inside the bat): `Qwen4-35B-A3B-Looped-PolyStrata.bat` —
port 8097, T=3, MTP, KV q8_0, context 524288, vision on. The model is the regular
Unsloth `Qwen4-35B-A3B-UD-Q4_K_XL` GGUF — nothing to re-download.

### Speed (RTX 5080 16 GB, 64 GB RAM, Q4_K_XL)

| Mode | Decode | Prefill |
|---|---|---|
| **Loop T=3 + MTP** | **~89–100 tok/s** | ~700–835 tok/s |
| Loop T=3, no MTP | ~75 tok/s | — |
| No loop + MTP (stock PolyStrata) | ~127–140 tok/s | up to ~3000 tok/s |

MTP acceptance under the loop ~60–66%. The loop costs ~35% decode speed — three core passes instead of one.
With a cold expert cache prefill is SSD-bound; warm it is noticeably faster.

### Limits

CUDA only; no DFlash2/external drafters (the embedded MTP works), no BasinKV, `--kv-resident`,
`--batch` or layer splits; KV fp16/q8_0 only; conversation parking off (per-request state
save/restore works). Two engines cannot share 16 GB of VRAM — run one at a time.

Details: [README.looped.md](README.looped.md).
Credits: loop math — alesha-pro, adapter — sliderforthewin, engine — PolyStrata (VecSzn).
