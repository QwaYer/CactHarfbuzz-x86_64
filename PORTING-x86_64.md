# План работ: CactHarfbuzz x86_64 (порт HarfBuzz — ступень к sway)

Форк upstream **HarfBuzz 11.5.1** (`libharfbuzz`). Нужен **pango** (шейпинг
текста): жёсткая зависимость `pango >= 1.50` (`harfbuzz >= 2.6.0`). Третий
кирпич «слабы текста/шрифтов» после `CactFribidi` и `CactFreetype`.

Это **первый C++-порт графического стека** (после Mesa): публичный API — C,
реализация — C++, поэтому нужен `clang++` и libc++ из `CactLibcxx-x86_64`.

Сборка — **апстримный Meson**; CactOS-часть: cross-файл (C/C++), обёртка
линкера (`cact-ld` с `__dso_handle`), `cact/dso_handle.S`, цели `stage`/`pkg`.

Состояние: **собирается, стейджится и упаковывается**
(`libharfbuzz.so`, `libharfbuzz-subset.so`, заголовки `harfbuzz/`,
`repo/harfbuzz-11.5.1.cpkg`).

## Решения

1. **Версия — `11.5.1`** (`pango` требует `harfbuzz >= 2.6.0`).
2. **Апстримный Meson**, языки `c`+`cpp`. Апстрим генерирует `harfbuzz.cc`
   (амальгама), `hb-version.h`, `hb-subset*.h` нативными `src/gen-*.py`.
3. **Базы `0x72000000` (libharfbuzz) / `0x72800000` (libharfbuzz-subset)** —
   «слаба текста/шрифтов». HarfBuzz всегда собирает и subset-спутник, поэтому
   слотов два.
4. **Все опциональные бэкенды выключены** (`glib`, `gobject`, `cairo`, `icu`,
   `graphite2`, `freetype`, `chafa`, `fontations`): pango нужен шейпер, а не
   интеграции, и `icu`/`graphite2` у CactOS нет.
5. **Линкует C-драйвер** (апстримный `chosen_linker = 'c'`, чтобы не тянуть
   libstdc++). Объекты C++, поэтому `libc++.so`/`libc++abi.so` названы **и в
   `c_link_args`** (иначе C-драйвер не разрешит `operator new`/`__cxa_*`).
6. **RTTI оставлен включённым** (в отличие от Mesa): опции HarfBuzz прямо
   просят не выключать `cpp_rtti` (наследуют C++-обёртки); передаём только
   `-fno-exceptions` (`cpp_eh=none` и так его ставит).
7. **`__dso_handle`** — `cact-ld` добавляет `cact/dso_handle.S` в каждый
   shared-объект (у HarfBuzz есть статические объекты с деструкторами).
8. **`ragel` не нужен**: сгенерированные `.hh` лежат в репозитории.

## Что сделано

- **Кросс-конфигурация:** `./configure.sh` проходит; summary — все бэкенды NO,
  `Utilities/Documentation/Tests` — NO.
- **Сборка:** `build-meson/src/libharfbuzz.so.0.61151.0`, `…-subset…` —
  ELF64/DYN, `SONAME=libharfbuzz.so`/`libharfbuzz-subset.so`, базы
  `0x72000000`/`0x72800000`, `NEEDED` — `clibc.so` (+ `libharfbuzz.so` у
  subset).
- **Стейдж:** `LocalRepoCactOS-x86_64/lib/{libharfbuzz.so,libharfbuzz-subset.so}`
  и `include/harfbuzz/`.
- **Пакет:** `repo/harfbuzz-11.5.1.cpkg`.

## Проверки

```
cd CactHarfbuzz-x86_64 && ./configure.sh
ninja -C build-meson                              # libharfbuzz.so (+ subset)
ninja -C build-meson stage                        # .so + заголовки
ninja -C build-meson pkg                          # repo/harfbuzz-11.5.1.cpkg
readelf -h/-l/-d build-meson/src/libharfbuzz.so.0.61151.0
```

## Открытые вопросы

- **Реестр баз** в `CactLibc ldso/ldso.h` не обновлён (там незакоммиченный WIP
  пользователя) — строки-заявки `0x72000000 libharfbuzz.so` и
  `0x72800000 libharfbuzz-subset.so` вписать, когда WIP уедет.
- **`harfbuzz.pc` не стейджится:** pango берёт `.pc`-шим из своего
  `build-support/pc/`.
