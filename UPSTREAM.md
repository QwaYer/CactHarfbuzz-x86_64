# Vendored HarfBuzz — provenance and the CactOS additions

This repository is the CactOS port of **HarfBuzz** (the OpenType text-shaping
engine, `libharfbuzz`): upstream's sources are carried in place and the
CactOS-specific work is a stack of commits on the `cact` branch.

HarfBuzz is a lever of the **sway** port: pango needs `harfbuzz >= 2.6.0` to
shape runs of text.  Like the pixman, Mesa and wlroots ports, HarfBuzz **keeps
upstream's Meson build** — its table/ID code generation (`src/gen-*.py`) is not
worth re-implementing — so the port answers Meson's probes for CactOS instead of
replacing the build.  HarfBuzz is C++ (the public API is C), so the port answers
the C++ probe too: libc++ comes from the CactLibcxx port (the same arrangement
as Mesa).

| | |
|---|---|
| Upstream | <https://github.com/harfbuzz/harfbuzz> |
| Ref | tag `11.5.1` — commit `7497c41015913dd3c46b3a65e4c2d9942e4b93a3` |
| Vendored from | `git clone --depth 1 --branch 11.5.1` (shallow) |
| Branch | `cact` (the vendored tree + the Cact commits) |
| Sync tool | `./sync.sh` (cactsync, rebase onto a newer `11.*` tag) |

## Files CactOS adds

| Path | Role |
|---|---|
| `configure.sh` | Generates the files below and runs `meson setup` with the port's pinned options |
| `cross/x86_64-cact-clang.ini.in` | Cross-file template (a machine file cannot compute the sibling paths, so `configure.sh` substitutes them); answers both the C and the C++ probe and sets `pkg_config_libdir` |
| `build-support/cact-ld.in` | Linker wrapper: fixed bases `0x72000000`/`0x72800000`, unversioned sonames, `__dso_handle`, host `-L`/`-lm` dropped |
| `cact/dso_handle.S` | crtbegin's `__dso_handle` for each C++ `.so` (same file as the Mesa/LLVM ports) |
| `cact/library.ld.in` | Link-script template (the base is substituted by `cact-ld`); names the TLS sections |
| `pkg/harfbuzz/manifest` | The `.cpkg` package manifest |

`cross/x86_64-cact-clang.ini`, `build-support/bin/`, `build-meson/`,
`pkg/*/payload/` and `repo/` are build output and ignored.

## Edited upstream files

| File | Change |
|---|---|
| `meson.build` | A CactOS section is appended with the `stage`/`pkg` targets; nothing above it is touched |
| `.gitignore` | Added (upstream ships none); a CactOS section |

## Deliberate deviations from upstream

1. **The build system is upstream's.**  Upstream's `meson.build` /
   `meson_options.txt` are kept; the port supplies the environment and a pinned
   option set (shared, no tests/utilities/docs/introspection, every optional
   backend off, `--prefix=/usr`).
2. **`host_machine.system` is `linux`.**  HarfBuzz's POSIX probes are the Linux
   answers, and CactOS's surface is Linux's.  The host libc and libc++ stay out
   through `-nostdlibinc`/`-nostdinc++` and the explicit `-isystem` paths.
3. **libc++ comes from the CactLibcxx port.**  HarfBuzz links with the *C*
   driver (upstream's `chosen_linker = 'c'`, to keep libstdc++ out), but its
   objects are C++, so `libc++.so`/`libc++abi.so` are named in the C link args
   as well.  RTTI is left on (HarfBuzz's options ask for it); only exceptions
   are off (`cpp_eh=none`).
4. **`pkg_config_libdir` is pinned to the port's `build-support/pc`.**  HarfBuzz
   probes glib/cairo/icu/freetype/graphite2 with `auto` semantics, so an
   unpinned pkg-config could pull a *host* library in.
5. **`__dso_handle` per image.**  `cact-ld` links `cact/dso_handle.S` into each
   shared object (HarfBuzz registers static objects); the definition has to be
   in the same image and a `.so` links no crt.
6. **Fixed bases `0x72000000`/`0x72800000`.**  The loader maps every image at its
   link-time address (see CactLibc `ldso/ldso.h`).  The wrapper forces the
   unversioned sonames `libharfbuzz.so`/`libharfbuzz-subset.so`.
7. **Shared libraries only** (`-Ddefault_library=shared`).
8. **Honest link probes.**  Probes and the real link go through `cact-ld` with
   clibc.so/libc++ passed by path, so a host glibc cannot answer a probe.

No upstream source file is edited; only the build and gitignore gain a section.
