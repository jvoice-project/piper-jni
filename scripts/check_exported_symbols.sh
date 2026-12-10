#!/bin/bash
# Checks that the piper-jni native libraries below the given directories only export the JNI entry points
# (JNI_OnLoad, JNI_OnUnload and Java_io_github_jvoiceproject_piperjni_*), so that the bundled third-party code
# (piper, eSpeak NG, the C++ runtime, ...) cannot clash with other native libraries loaded into the same process.
#
# Requires llvm-nm and llvm-objdump, which read ELF, Mach-O and PE files on any platform.
# Override them with the LLVM_NM and LLVM_OBJDUMP environment variables.
#
# Usage: check_exported_symbols.sh <directory>...
set -euo pipefail

NM=${LLVM_NM:-llvm-nm}
OBJDUMP=${LLVM_OBJDUMP:-llvm-objdump}
ALLOWED='^(JNI_OnLoad|JNI_OnUnload|Java_io_github_jvoiceproject_piperjni_.+)$'

if [ $# -eq 0 ]; then
  echo "Usage: $0 <directory>..." >&2
  exit 2
fi

mapfile -t libs < <(find "$@" -type f \( -name 'libpiper-jni.so' -o -name 'libpiper-jni.dylib' -o -name 'piper-jni.dll' \) | sort)
if [ ${#libs[@]} -eq 0 ]; then
  echo "error: no native libraries found in $*" >&2
  exit 1
fi

failed=0
for lib in "${libs[@]}"; do
  case "$lib" in
    *.dll)
      # Export table entries: "<ordinal> <RVA> <name>"
      symbols=$("$OBJDUMP" -p "$lib" | sed -nE 's/^[[:space:]]+[0-9]+[[:space:]]+0x[0-9a-fA-F]+[[:space:]]+([^[:space:]]+)$/\1/p')
      ;;
    *.dylib)
      # Mach-O prefixes C symbols with an underscore
      symbols=$("$NM" --extern-only --defined-only --format=just-symbols "$lib" | sed 's/^_//')
      ;;
    *)
      symbols=$("$NM" --dynamic --extern-only --defined-only --format=just-symbols "$lib")
      ;;
  esac

  jni_count=$(grep -cE "$ALLOWED" <<< "$symbols" || true)
  leaked=$(grep -vE "$ALLOWED" <<< "$symbols" | grep -v '^$' || true)
  leaked_count=$(grep -c . <<< "$leaked" || true)

  if ! grep -qx 'JNI_OnLoad' <<< "$symbols"; then
    echo "FAIL $lib: does not export JNI_OnLoad"
    failed=1
  elif [ "$leaked_count" -gt 0 ]; then
    echo "FAIL $lib: exports $leaked_count symbols besides the $jni_count JNI entry points, e.g.:"
    head -n 20 <<< "$leaked" | sed 's/^/    /'
    failed=1
  else
    echo "OK   $lib: exports only the $jni_count JNI entry points"
  fi
done

exit $failed
