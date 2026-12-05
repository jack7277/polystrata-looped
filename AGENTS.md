# AGENTS.md — polystrata-looped (краткая карта)

PolyStrata + порт **Looped-Qwen4-35B-A3B**. Это git worktree основного клона PolyStrata,
ветка **`feat/qwen4-loop`** — ветку не переключать. `origin` = upstream
`simplexai-labs/PolyStrata`; свой репозиторий — `jack7277/polystrata-looped`.

- Обновление: **[WIKI.md](WIKI.md)** (fetch → merge → build, подводные камни).
- Описание, запуск, скорости: [README.md](README.md) (RU+EN), подробно — [README.looped.md](README.looped.md).
- Upstream-документация: `docs/AI_REFERENCE.md` (модели/лимиты), `docs/DETAILS.md` (движок),
  `docs/BACKENDS.md`. Правила вкладов: `.github/CONTRIBUTING.md` (заголовки `[Engine]`/`[Docs]`/…).

## Что где в этом каталоге

| Путь | Что это |
|---|---|
| `engine/src/poly/` | движок strata-poly (C++/CUDA) |
| `engine/src/poly/loop_adapter.cu` | загрузка loop-адаптера (alesha-v3, gated_workspace) |
| `engine/include/strata/kernels/loop_adapter.hpp` | структуры адаптера (HCWorkspaceEntry, HCCrossPassMixer) |
| `engine/src/poly/qwen4.hpp` / `qwen4.cpp` | ядро Qwen4 + луп: itinerary проходов, per-pass состояние, сериализация диалога |
| `engine/src/poly/engine.hpp` / `main.cpp` | флаги `--loop-adapter` / `--loop-passes` |
| `engine/cmake/strata_poly.cmake` | подключение `loop_adapter.cu` к сборке (CUDA, не HIP) |
| `build-poly.bat` | сборка: VS18 BuildTools + CUDA 13.4, sm_120, Ninja Release → `engine\build\strata-poly.exe` |
| `terminal/serve/` | Python-сервер (OpenAI/Anthropic API). **Батник запускает serve из основного клона** — см. ниже |
| `terminal/tests/`, `tests/`, `engine/src/poly/*_test.*` | тесты |
| `docs/` | документация upstream |
| `UPDATE.bat`, `START-HERE.bat` | пакетный путь upstream — **здесь не использовать** (см. WIKI.md) |

## Внешние компоненты (вне репо, локальные пути не фиксируются)

- Батник-лаунчер на рабочем столе (`Qwen4-35B-A3B-Looped-PolyStrata.bat`): конфиг внутри,
  после маркера `:::CONFIG:::`; порт **8097** (общий для всех батников).
- Serve для батника: основной клон PolyStrata, `terminal/serve/server.py`, ветка
  `feat/console-prefill-speed` (показ tok/s в консоли) — **ветку не переключать**.
- Модель: Qwen4-35B-A3B UD-Q4_K_XL GGUF (локальный файл).
- Адаптер: `ckpt_best_alesha_v3.safetensors` (+ `.json`); официальные dual_coda-адаптеры
  портом не поддерживаются.
- Expert-profile: `expert-profile.txt` из пака `qwen4-qwen4-35b-a3b-ud-q4_k_xl`.

## Правила

- Перед сборкой закрыть сервер (порт 8097 свободен); на 16 ГБ VRAM одновременно только один движок.
- Тестовые запросы — имя модели строго `qwen4-35b-a3b-looped`: другое имя переключает движок
  (`switch_on_request`), и луп не задействуется.
- GDN MMA под лупом не отключать: `gdn_mma_.enabled() && !recording_` в `qwen4.cpp`.
- Луп: ядро 12..27, T проходов (`--loop-passes`, по умолчанию 2; в батнике 3), MTP (blk.40) вне лупа.
- Итоги пользователю — простым языком, кратко, без хешей и жаргона.
