#!/bin/bash
# Copyright 2026 The tinseal contributors
# SPDX-License-Identifier: Apache-2.0

# Runs the Bazel of an installed Rattle toolchain in the current folder's module, for what `rack` does not
# build: a program that takes tinseal from this repository.
#
#   tools/bazel.sh COMMAND [ARGUMENTS...]
#
# RATTLE_TOOLCHAIN names the toolchain's folder. The default is where `rack toolchain install 0.27.376` puts it.
#
# The cans that tinseal uses are those of rack.lock, from the cache that `rack lock` fills: each archive is checked against
# the lock's SHA-256 and unpacked in tools/.cans.

set -euo pipefail
toolchain=${RATTLE_TOOLCHAIN:-${XDG_DATA_HOME:-$HOME/.local/share}/rattlerack/toolchains/0.27.376}
[ -x "$toolchain/bin/bazel" ] || { echo "error: $toolchain is no installed toolchain: run \`rack toolchain install 0.27.376\`, or set RATTLE_TOOLCHAIN" >&2; exit 1; }
[ $# -gt 0 ] || { echo "usage: $0 COMMAND [ARGUMENTS...]" >&2; exit 2; }
[ -f MODULE.bazel ] || { echo "error: $PWD has no MODULE.bazel" >&2; exit 1; }

root=$(dirname "$(dirname "$(realpath "$0")")")
[ -f "$root/rack.lock" ] || { echo "error: $root has no rack.lock: run \`rack lock\` there" >&2; exit 1; }
cache=${XDG_CACHE_HOME:-$HOME/.cache}/rattlerack/cas/sha256

command=$1
shift
flags=(
  "--override_module=rattle=$toolchain/rattle"
  "--registry=file://$toolchain/bootstrap-registry"
  "--distdir=$toolchain/distfiles"
  "--lockfile_mode=off"
)

# Each can of the lock, as "SHA256 NAME VERSION".
cans=$(grep -oE '"archiveSha256":"[0-9a-f]{64}","dependencies":\{[^}]*\},"name":"[^"]+","version":"[^"]+"' "$root/rack.lock" |
  sed -E 's/^"archiveSha256":"([^"]+)".*"name":"([^"]+)","version":"([^"]+)"$/\1 \2 \3/') ||
  { echo "error: $root/rack.lock names no can" >&2; exit 1; }
while read -r sha name version; do
  can=$root/tools/.cans/$sha
  if [ ! -d "$can" ]; then
    [ -f "$cache/$sha" ] || { echo "error: $name $version is not in $cache: run \`rack fetch\` in $root" >&2; exit 1; }
    echo "$sha  $cache/$sha" | sha256sum --check --quiet >&2
    mkdir -p "$root/tools/.cans"
    unpacked=$(mktemp -d "$root/tools/.cans/new.XXXXXX")
    tar -xzf "$cache/$sha" -C "$unpacked" --strip-components=1
    mv -T "$unpacked" "$can"
  fi
  flags+=("--override_module=can.$name=$can")
done <<< "$cans"

case $command in
  build | run | test | cquery)
    flags+=(
      "--@rattle//bazel:antt=@rattle//:prebuilt_antt"
      "--define=checked=take"
      "--incompatible_strict_action_env"
      "--sandbox_default_allow_network=false"
    )
    ;;
esac
exec "$toolchain/bin/bazel" --nosystem_rc --nohome_rc "$command" "${flags[@]}" "$@"
