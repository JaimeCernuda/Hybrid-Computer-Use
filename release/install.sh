#!/usr/bin/env bash
# Install the computer-use driver from this fork's release (Linux and macOS).
#
#   install.sh [--tag TAG] [--source DIR_OR_URL]
#
# It needs no administrator rights and writes nothing to PATH or a shell
# profile. It downloads the archive for this machine from its own release,
# checks it against that release's SHA256SUMS, stops on a mismatch, and unpacks
# it into a per-user folder for that version:
#
#   Linux  ~/.local/share/computer-use/<version>/
#   macOS  ~/Library/Application Support/computer-use/<version>/
#
# It then runs `computer-use doctor` and prints what it reports. A missing
# runtime requirement is reported and does not fail the install. The last line
# of output is `computer-use=<absolute path>`. Running it again for an
# installed version changes nothing and prints the same last line.
#
# Options and environment (see release/README.md):
#   --tag TAG, COMPUTER_USE_TAG          release tag; needed only when this
#                                        file has not been stamped by a release
#   --source S, COMPUTER_USE_SOURCE      a folder, a file:// URL or an http(s)
#                                        base URL holding the archive and
#                                        SHA256SUMS, instead of the release
#   --arch ARCH, COMPUTER_USE_ARCH       amd64 or arm64, instead of this
#                                        machine's (an Intel Mac build on
#                                        Apple silicon, or a test)
#   COMPUTER_USE_INSTALL_ROOT            replaces the per-user folder above
#
# Works with the bash 3.2 that macOS ships, and with sha256sum or shasum.
set -eu

REPO="JaimeCernuda/Hybrid-Computer-Use"
# The release workflow replaces the placeholder with the release's tag when it
# builds the release assets.
RELEASE_TAG="__RELEASE_TAG__"

die() {
  echo "install.sh: $*" >&2
  exit 1
}

usage() {
  sed -n '2,/^set -eu/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//' >&2
}

tag="${COMPUTER_USE_TAG:-}"
source_arg="${COMPUTER_USE_SOURCE:-}"
arch="${COMPUTER_USE_ARCH:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --tag) [ $# -ge 2 ] || die "--tag needs a value"; tag="$2"; shift 2 ;;
    --source) [ $# -ge 2 ] || die "--source needs a value"; source_arg="$2"; shift 2 ;;
    --arch) [ $# -ge 2 ] || die "--arch needs a value"; arch="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

if [ -z "$tag" ]; then
  case "$RELEASE_TAG" in
    __RELEASE*) die "this installer has not been stamped with a release tag; pass --tag vX.Y.Z-clio.N or download install.sh from a release" ;;
    *) tag="$RELEASE_TAG" ;;
  esac
fi
case "$tag" in
  v[0-9]*) ;;
  *) die "release tag must look like v1.0.2-clio.1, got: $tag" ;;
esac
case "$tag" in
  *[!0-9A-Za-z.+-]*) die "release tag has unexpected characters: $tag" ;;
esac
version="${tag#v}"

# Which archive is for this machine.
case "$(uname -s)" in
  Linux) os=linux ;;
  Darwin) os=darwin ;;
  *) die "unsupported operating system: $(uname -s); Windows uses install.ps1" ;;
esac
if [ -z "$arch" ]; then
  machine="$(uname -m)"
  case "$machine" in
    x86_64|amd64) arch=amd64 ;;
    arm64|aarch64) arch=arm64 ;;
    *) die "unsupported architecture: $machine" ;;
  esac
  if [ "$os" = darwin ] && [ "$arch" = amd64 ] \
    && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then
    arch=arm64 # a shell running under Rosetta on Apple silicon
  fi
fi
case "$arch" in
  amd64|arm64) ;;
  *) die "unsupported architecture: $arch (expected amd64 or arm64)" ;;
esac
if [ "$os" = linux ] && [ "$arch" != amd64 ]; then
  die "this release has a Linux archive for amd64 only, not $arch"
fi
archive="computer-use-${version}-${os}-${arch}.tar.gz"

# The per-user folder.
if [ -n "${COMPUTER_USE_INSTALL_ROOT:-}" ]; then
  root="$COMPUTER_USE_INSTALL_ROOT"
  mkdir -p "$root"
  root="$(cd "$root" && pwd)"
elif [ "$os" = darwin ]; then
  [ -n "${HOME:-}" ] || die "HOME is not set"
  root="$HOME/Library/Application Support/computer-use"
else
  [ -n "${HOME:-}" ] || die "HOME is not set"
  root="$HOME/.local/share/computer-use"
fi
dest="$root/$version"
binary="$dest/computer-use"

run_doctor() {
  echo "computer-use doctor:"
  rc=0
  "$binary" doctor || rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "computer-use doctor exited with status $rc; the install is complete, but a runtime requirement may be missing."
  fi
}

if [ -x "$binary" ]; then
  echo "computer-use $version is already installed in $dest"
  run_doctor
  echo "computer-use=$binary"
  exit 0
fi

if command -v sha256sum >/dev/null 2>&1; then
  sha256_of() { sha256sum "$1" | awk '{print $1}'; }
elif command -v shasum >/dev/null 2>&1; then
  sha256_of() { shasum -a 256 "$1" | awk '{print $1}'; }
else
  die "neither sha256sum nor shasum is installed, so the download cannot be checked"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/computer-use-install.XXXXXX")"
stage=""
cleanup() {
  rm -rf "$work"
  if [ -n "$stage" ]; then rm -rf "$stage"; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

# Fetch one release file into $work.
fetch() {
  name="$1"
  base="${source_arg:-https://github.com/$REPO/releases/download/$tag}"
  case "$base" in
    http://*|https://*)
      if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 -o "$work/$name" "${base%/}/$name" \
          || die "could not download ${base%/}/$name"
      elif command -v wget >/dev/null 2>&1; then
        wget -q -O "$work/$name" "${base%/}/$name" \
          || die "could not download ${base%/}/$name"
      else
        die "neither curl nor wget is installed"
      fi
      ;;
    *)
      dir="${base#file://}"
      [ -f "$dir/$name" ] || die "$dir/$name does not exist"
      cp "$dir/$name" "$work/$name"
      ;;
  esac
}

fetch SHA256SUMS
expected="$(awk -v n="$archive" '($2 == n || $2 == "*" n) { print $1 }' "$work/SHA256SUMS" | tr 'A-F' 'a-f')"
count="$(printf '%s' "$expected" | grep -c . || true)"
if [ "$count" -eq 0 ]; then
  if [ "$os" = darwin ]; then
    die "macOS is not in release $tag: it was built without the Apple signing secrets, so it has no macOS archive. Use a later release with --tag."
  fi
  die "release $tag has no archive named $archive"
fi
[ "$count" -eq 1 ] || die "SHA256SUMS lists $archive $count times"
case "$expected" in
  *[!0-9a-f]*) die "SHA256SUMS has a malformed sum for $archive" ;;
esac
[ "${#expected}" -eq 64 ] || die "SHA256SUMS has a malformed sum for $archive"

fetch "$archive"
actual="$(sha256_of "$work/$archive")"
if [ "$actual" != "$expected" ]; then
  die "checksum mismatch for $archive: SHA256SUMS says $expected, the download is $actual. Nothing was installed."
fi
echo "checksum ok: $archive $actual"

mkdir -p "$root"
stage="$root/.partial-$version-$$"
rm -rf "$stage"
mkdir -p "$stage"
tar -xzf "$work/$archive" -C "$stage"
[ -f "$stage/computer-use" ] || die "$archive does not hold computer-use"
chmod +x "$stage/computer-use"
if [ -e "$dest" ]; then
  rm -rf "$dest"
fi
mv "$stage" "$dest"
stage=""
echo "installed computer-use $version in $dest"

run_doctor
echo "computer-use=$binary"
