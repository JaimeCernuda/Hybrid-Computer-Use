#!/usr/bin/env bash
# Remove computer-use versions installed by install.sh (Linux and macOS).
#
#   uninstall.sh --version VERSION    remove that one version
#   uninstall.sh --all                remove every installed version
#
# It removes the version folders under the per-user folder and nothing else:
# no other file of the user's, no PATH or profile entry (the installer wrote
# none). VERSION may be written with or without the leading v. Stop a running
# computer-use daemon first (`computer-use daemon stop`).
#
#   COMPUTER_USE_INSTALL_ROOT   replaces the per-user folder, as for install.sh
set -eu

die() {
  echo "uninstall.sh: $*" >&2
  exit 1
}

version=""
all=0
while [ $# -gt 0 ]; do
  case "$1" in
    --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift 2 ;;
    --all) all=1; shift ;;
    -h|--help) sed -n '2,/^set -eu/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//' >&2; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done
if [ "$all" -eq 1 ] && [ -n "$version" ]; then die "use --version or --all, not both"; fi
if [ "$all" -eq 0 ] && [ -z "$version" ]; then die "say which to remove: --version VERSION or --all"; fi

if [ -n "${COMPUTER_USE_INSTALL_ROOT:-}" ]; then
  root="$COMPUTER_USE_INSTALL_ROOT"
elif [ "$(uname -s)" = Darwin ]; then
  [ -n "${HOME:-}" ] || die "HOME is not set"
  root="$HOME/Library/Application Support/computer-use"
else
  [ -n "${HOME:-}" ] || die "HOME is not set"
  root="$HOME/.local/share/computer-use"
fi

# A version folder is named like 1.0.2-clio.1.
is_version() {
  case "$1" in
    ""|*[!0-9A-Za-z.+-]*|[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

if [ "$all" -eq 1 ]; then
  if [ ! -d "$root" ]; then
    echo "nothing to remove: $root does not exist"
    exit 0
  fi
  removed=0
  for entry in "$root"/*; do
    [ -d "$entry" ] || continue
    name="$(basename "$entry")"
    if is_version "$name"; then
      rm -rf "$entry"
      echo "removed $entry"
      removed=$((removed + 1))
    fi
  done
  for entry in "$root"/.partial-*; do
    [ -d "$entry" ] || continue
    rm -rf "$entry"
    echo "removed $entry"
  done
  rmdir "$root" 2>/dev/null || true
  echo "removed $removed version(s)"
else
  version="${version#v}"
  is_version "$version" || die "not a version: $version"
  if [ ! -d "$root/$version" ]; then
    echo "nothing to remove: $root/$version does not exist"
    exit 0
  fi
  rm -rf "$root/$version"
  echo "removed $root/$version"
  rmdir "$root" 2>/dev/null || true
fi
