# WIKI: как обновлять polystrata-looped

Этот каталог — git worktree основного клона PolyStrata, ветка **`feat/qwen4-loop`**:
upstream PolyStrata + порт Looped-Qwen4-35B-A3B. `origin` смотрит на
`simplexai-labs/PolyStrata`. Свой репозиторий: **jack7277/polystrata-looped**
(главная ветка там тоже `feat/qwen4-loop`).

Все команды ниже выполняются **из корня этого каталога** (кроме шага 2 — он про основной клон).

Краткая карта «что где» — [AGENTS.md](AGENTS.md). Описание и скорости — [README.md](README.md) (RU+EN)
и [README.looped.md](README.looped.md) (подробно, EN).

## Что обновляется, а что нет

| Часть | Откуда | Обновлять? |
|---|---|---|
| Движок `strata-poly` (этот каталог) | upstream `origin/main` | да, merge + пересборка |
| Serve/консоль (основной клон PolyStrata) | upstream `origin/main` | да, merge, без сборки |
| Модель GGUF, loop-адаптер, expert-profile | локальные файлы | нет, от upstream не зависят |
| Батник на рабочем столе | твой собственный | только если меняешь настройки |

## Подготовка

1. **Закрой окно сервера** (батник `Qwen4-35B-A3B-Looped-PolyStrata.bat` с рабочего стола).
   Порт 8097 должен быть свободен, иначе `strata-poly.exe` занят и сборка упадёт на линковке.
2. Для сборки нужны: VS 18 BuildTools (C++ workload), CUDA 13.4, cmake + ninja в PATH.

## Шаг 1. Обновить движок (этот каталог)

```bat
git fetch origin
git merge origin/main
build-poly.bat
```

- `merge` вливает свежий upstream **поверх** порта; ветку не переключаешь, луп остаётся.
- Конфликты возможны только в файлах, которые трогал порт:
  `engine/src/poly/qwen4.cpp`, `qwen4.hpp`, `engine.hpp`, `main.cpp`, `engine/cmake/strata_poly.cmake`.
  Новые файлы (`loop_adapter.cu`, `engine/include/strata/kernels/loop_adapter.hpp`) не конфликтуют.
- При разрешении конфликтов сохраняй loop-логику: обёртку ядра в `next_layer()`, ключи `head_key/tail_key`
  с `loop_pass_*64`, сериализацию всех проходов, `reads_by_layer() == false` под лупом.
- **Не отключай GDN MMA под лупом**: условие `gdn_mma_.enabled() && !recording_` в `qwen4.cpp` —
  безопасное (MMA коммитит состояние внутри своего вызова в per-pass буфер). Отключение роняет
  префилл с ~835 до ~700 tok/s.
- Сборка: `build-poly.bat` → `engine\build\strata-poly.exe` (Release, Ninja, sm_120 = RTX 5080).
- Запуск: обычный батник с рабочего стола.

## Шаг 2. Обновить serve (консоль/сервер)

Батник запускает serve **не из этого каталога**, а из основного клона PolyStrata
(`terminal\serve\server.py`). Тот клон стоит на ветке `feat/console-prefill-speed`
(показ tok/s в консоли) — **ветку не переключать**.

В каталоге основного клона:

```bat
git fetch origin
git merge origin/main
```

Пересборка не нужна — это Python. В этом каталоге `terminal/serve/` тоже есть, но патча показа
скорости в нём нет (он живёт только в ветке `feat/console-prefill-speed` основного клона).

## Почему НЕ надо использовать UPDATE.bat / START-HERE.bat --update здесь

Это путь пакетной установки PolyStrata: `git pull` + скачивание готового движка. В этом worktree он
не работает как надо: ветки `feat/qwen4-loop` в upstream нет, а скачанный готовый движок будет **без
лупа**. Только ручной fetch → merge → `build-poly.bat`.

## Пуш обновления в свой GitHub

`origin` указывает на upstream — пушить туда нельзя. Пуш идёт по явному URL в
`jack7277/polystrata-looped` с токеном OAuth device flow (gh CLI нет, сохранённых credentials нет).
Проще всего попросить агента: он запустит device flow и даст код для github.com/login/device.

- `git fetch`/`push` с github.com работают даже когда api.github.com заблокирован.
- Для API-запросов использовать префикс `https://gh-proxy.com/https://api.github.com/...`.
- Пуш полной истории требует scope `workflow`; токен не сохранять в файлах/конфигах.

## Проверка после обновления

1. Запусти батник, дождись загрузки модели.
2. Smoke-запрос: имя модели **строго `qwen4-35b-a3b-looped`**. Другое имя переключает сервер на
   другой движок/конфиг (ловушка `switch_on_request`) — луп не будет задействован, и скорости будут
   «как без лупа». Готовые тестовые запросы лежат рядом с адаптером: `smoke_poly_req.json`,
   `speed_poly_req.json`, `multiturn_req.json`, `prefill_req.json`.
3. Ориентиры на RTX 5080 (Q4_K_XL, T=3 + MTP): decode ~89 tok/s, префилл ~835 tok/s на длинном
   промпте с прогретым expert-кэшем. Холодный кэш упирается в SSD — префилл медленнее, это нормально.
4. Качество: простая загадка и multi-turn диалог должны отвечать правильно (проверки из README).

## Если что-то пошло не так

| Симптом | Причина / лечение |
|---|---|
| Сборка падает на линковке, «cannot open file strata-poly.exe» | Не закрыт сервер. Закрыть окно, повторить сборку |
| «not enough VRAM to grow the attention cache» | Два движка на одной 16 ГБ карте. Одновременно только один |
| Конфликт merge в qwen4.* | Не угадывать; список loop-файлов выше, позвать агента |
| 400 «without the vision encoder» / context overflow | В батнике потеряны vision-блок и `--max-context 524288`. Конфиг внутри батника после маркера `:::CONFIG:::` |
| Сервер отвечает скоростями без лупа | Запрос назвал другую модель — см. ловушку выше |
| `git fetch` таймаут | github.com обычно доступен даже при блокировке api.github.com; повторить |
