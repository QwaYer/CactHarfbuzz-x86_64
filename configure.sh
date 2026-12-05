#!/usr/bin/env bash
#
# CactHarfbuzz-x86_64 — configure the HarfBuzz build for CactOS.
#
# HarfBuzz keeps upstream's Meson build (the same choice the pixman, Mesa and
# wlroots ports made), so "configuring the port" means answering Meson's
# environment and dependency probes for CactOS and then running meson setup with
# the port's pinned option set.  Everything upstream has no concept of is
# generated here:
#
#   cross/x86_64-cact-clang.ini   the machine file (absolute sibling paths)
#   build-support/bin/cact-ld     the linker wrapper (fixed bases, soname, __dso_handle)
#
#   ./configure.sh                # configure into build-meson/
#   ./configure.sh --reconfigure  # re-run over the existing build dir
#
# HarfBuzz is C++ (the public API is C, the implementation is C++), so the port
# answers the C++ probe too: libc++ comes from the CactLibcxx port.
#
# Sibling repositories are found next to this one; override any of them with the
# environment (see the *_DIR variables below).
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ws=$(cd "$root/.." && pwd)

cactlib=${CACTLIBC_DIR:-$ws/CactLibc-x86_64}
cactlibxx=${CACTLIBCXX_DIR:-$ws/CactLibcxx-x86_64}
localrepo=${LOCALREPO_DIR:-$ws/LocalRepoCactOS-x86_64}

libdir=$localrepo/lib
clibc_so=$cactlib/build-meson/clibc.so
libcxx_so=$cactlibxx/build-meson/libc++.so
libcxxabi_so=$cactlibxx/build-meson/libc++abi.so

# ── sanity ───────────────────────────────────────────────────────────────────
for d in "$cactlib/include" "$cactlibxx/libcxx/include" "$cactlibxx/build-meson" \
         "$clibc_so" "$libcxx_so" "$libcxxabi_so" "$libdir/libfreetype.so"; do
  [ -e "$d" ] || { echo "configure.sh: missing $d" >&2
                   echo "  build the sibling port first (see PORTING-x86_64.md)" >&2
                   exit 1; }
done

# ── generated files ──────────────────────────────────────────────────────────
subst() { # subst <template> <output> <placeholder=value>...
  local tpl=$1 out=$2; shift 2
  local sedargs=()
  for kv in "$@"; do sedargs+=(-e "s|${kv%%=*}|${kv#*=}|g"); done
  sed "${sedargs[@]}" "$tpl" > "$out"
  chmod --reference="$tpl" "$out" 2>/dev/null || true
}

echo "configure.sh: writing cross/x86_64-cact-clang.ini, build-support/bin/, build-support/pc/"
mkdir -p "$root/build-support/bin" "$root/build-support/pc"

subst "$root/cross/x86_64-cact-clang.ini.in" "$root/cross/x86_64-cact-clang.ini" \
  "@CACTLIBC_INC@=$cactlib/include" \
  "@CACTLIBCXX_INC@=$cactlibxx/libcxx/include" \
  "@CACTLIBCXX_BUILD@=$cactlibxx/build-meson" \
  "@LOCALREPO_INC@=$libdir/include" \
  "@CACT_LD@=$root/build-support/bin/cact-ld" \
  "@CACTLIBC_SO@=$clibc_so" \
  "@CACTLIBCXX_SO@=$libcxx_so" \
  "@CACTLIBCXXABI_SO@=$libcxxabi_so" \
  "@PC_DIR@=$root/build-support/pc"

# __dso_handle for every C++ shared object: a .so links no C runtime crt, and
# clang puts a hidden reference to it in every object with a namespace-scope
# destructor (cact/dso_handle.S, as in the Mesa/LLVM ports).
echo "configure.sh: compiling cact/dso_handle.S"
clang -m64 -ffreestanding -nostdlibinc -D__CACT__ \
  -c "$root/cact/dso_handle.S" -o "$root/build-support/dso_handle.o"

subst "$root/build-support/cact-ld.in" "$root/build-support/bin/cact-ld" \
  "@LD@=/usr/bin/ld" \
  "@SCRIPT_IN@=$root/cact/library.ld.in" \
  "@DSO@=$root/build-support/dso_handle.o"
chmod +x "$root/build-support/bin/cact-ld"

# pkg-config shim for the FreeType pin (the FreeType integration hb-ft.c needs).
for tpl in "$root"/build-support/pc/*.pc.in; do
  base=$(basename "$tpl" .in)
  subst "$tpl" "$root/build-support/pc/$base" "@LOCALREPO_LIB@=$libdir"
done

# ── meson setup ──────────────────────────────────────────────────────────────
# The pinned option set: the core `libharfbuzz` (+ the always-built
# `libharfbuzz-subset`), shared only.  The FreeType integration is ON — pango
# builds `hb-ft` (`#include <hb-ft.h>`) and links `hb_ft_font_create`; without it
# the header and those symbols are absent.  GLib/Cairo/ICU/Graphite2 stay off
# (CactOS has no ICU/Graphite2).  `--prefix=/usr` makes the DESTDIR install tree
# (the stage target) land under $root/usr, matching LocalRepo.
options=(
  --wrap-mode=nodownload
  -Ddefault_library=shared
  -Dtests=disabled
  -Dutilities=disabled
  -Dintrospection=disabled
  -Ddocs=disabled
  -Dglib=disabled
  -Dgobject=disabled
  -Dcairo=disabled
  -Dicu=disabled
  -Dgraphite2=disabled
  -Dfreetype=enabled
  -Dchafa=disabled
  -Dfontations=disabled
  --prefix=/usr
)

setup_mode=""
[ -f "$root/build-meson/meson-private/coredata.dat" ] && setup_mode="--reconfigure"

echo "configure.sh: meson setup $setup_mode build-meson ${options[*]}"
meson setup ${setup_mode:+"$setup_mode"} "$root/build-meson" \
  --cross-file "$root/cross/x86_64-cact-clang.ini" "${options[@]}" "$@"

cat <<'EOF'

configure.sh: done.
  ninja -C build-meson            # build-meson/src/libharfbuzz.so
  ninja -C build-meson stage      # libharfbuzz[-subset].so + headers into LocalRepo
  ninja -C build-meson pkg        # repo/harfbuzz-<ver>.cpkg
EOF
