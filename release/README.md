# Releases of this fork

This fork publishes checksummed archives of the `computer-use` driver for Linux,
macOS and Windows, with installers. A release is a tag `v<upstream patch>-clio.<n>`,
for example `v1.0.2-clio.1`. The release workflow (`.github/workflows/release.yml`)
builds it from the fork's `main`, which holds upstream's commits and the files added
for releases. Nothing upstream is edited, so taking upstream's later commits stays a
fast-forward. The release notes name the upstream commit a release was built from.

## Archives

| Archive | Holds |
| --- | --- |
| `computer-use-<version>-linux-amd64.tar.gz` | `computer-use` |
| `computer-use-<version>-darwin-arm64.tar.gz` | `computer-use`, `ComputerUseProvider.app` |
| `computer-use-<version>-darwin-amd64.tar.gz` | the same, for Intel |
| `computer-use-<version>-windows-amd64.zip` | `computer-use.exe`, `computer-use-windows-provider.exe`, `computer-use-input-ack.dll` |

Each also holds `LICENSE`, `THIRD_PARTY_NOTICES.md`, `licenses/` and `sdk/python/`.
`<version>` is the tag without its `v`. The binaries and the macOS bundle report it
(`computer-use version`).

`SHA256SUMS` covers every archive and installer, and the same sums are in the release notes.

- **macOS** archives are signed with a Developer ID identity (hardened runtime, secure
  timestamp), notarized by Apple, and the ticket is stapled to `ComputerUseProvider.app`.
  They are built only when the repository has the six secrets `APPLE_CERTIFICATE`,
  `APPLE_CERTIFICATE_PASSWORD`, `APPLE_SIGNING_IDENTITY`, `APPLE_ID`, `APPLE_PASSWORD` and
  `APPLE_TEAM_ID`. Without them the workflow still builds and tests the macOS archives
  signed ad hoc, attaches only the Linux and Windows archives, and publishes the release as a
  prerelease whose notes say macOS is not in it. `install.sh` on a Mac then stops with that
  sentence.
- **Windows** binaries are not signed. They run on most machines. A machine with Smart App
  Control or an App Control policy refuses them.

## Install

The installers need no administrator rights and write nothing to `PATH` or a shell
profile. Download the installer from the release you want. It carries that release's tag.

```sh
# Linux and macOS
curl -fsSL -o install.sh https://github.com/JaimeCernuda/Hybrid-Computer-Use/releases/download/v1.0.2-clio.1/install.sh
bash install.sh
```

```powershell
# Windows PowerShell 5.1 or PowerShell 7
Invoke-WebRequest -UseBasicParsing -OutFile install.ps1 https://github.com/JaimeCernuda/Hybrid-Computer-Use/releases/download/v1.0.2-clio.1/install.ps1
.\install.ps1
```

The installer

1. downloads the archive for this machine and `SHA256SUMS` from its own release,
2. stops if the archive's SHA-256 is not the one `SHA256SUMS` lists, installing nothing
   (the check cannot be turned off),
3. unpacks into a per-user folder for that version,
4. runs `computer-use doctor` and prints what it reports (a missing runtime requirement is
   reported and does not fail the install),
5. prints `computer-use=<absolute path>` as its last line.

Running it again for an installed version changes nothing and prints the same last line.

| System | Folder |
| --- | --- |
| Linux | `~/.local/share/computer-use/<version>/` |
| macOS | `~/Library/Application Support/computer-use/<version>/` |
| Windows | `%LOCALAPPDATA%\Programs\computer-use\<version>\` |

On macOS the person grants Accessibility and Screen Recording to
`ComputerUseProvider.app` (bundle identifier `org.computer-use.provider.v2`, unchanged
between releases). Runtime requirements per system are in `docs/PLATFORMS.md` and
`docs/MCP.md`; `computer-use doctor` checks them.

### Options

| | `install.sh` | `install.ps1` | Environment |
| --- | --- | --- | --- |
| Release tag | `--tag vX.Y.Z-clio.N` | `-Tag vX.Y.Z-clio.N` | `COMPUTER_USE_TAG` |
| Take the files from a folder or another base URL | `--source DIR_OR_URL` | `-Source DIR_OR_URL` | `COMPUTER_USE_SOURCE` |
| Archive architecture (`amd64` or `arm64`) | `--arch ARCH` | | `COMPUTER_USE_ARCH` |
| Replace the per-user folder | | `-InstallRoot DIR` | `COMPUTER_USE_INSTALL_ROOT` |

A file in the release workflow's output has its tag stamped in where `__RELEASE_TAG__`
stands in this folder's copy. An unstamped installer, as in the repository, needs the tag
passed. `--source` takes a folder, a `file://` URL or an `http(s)` base URL that holds
`computer-use-<version>-<os>-<arch>.<ext>` and `SHA256SUMS`. The checksum is checked
against that `SHA256SUMS` all the same. The workflow uses it to test the installers
before a release exists, and to feed them an archive with a changed byte.

`install.sh` works with the bash 3.2 that macOS ships, and with `sha256sum` or
`shasum -a 256`. The PowerShell installers work in Windows PowerShell 5.1 and PowerShell 7.

## Uninstall

```sh
bash uninstall.sh --version 1.0.2-clio.1    # one version (a leading v is accepted)
bash uninstall.sh --all                     # every installed version
```

```powershell
.\uninstall.ps1 -Version 1.0.2-clio.1
.\uninstall.ps1 -All
```

They remove version folders under the per-user folder and nothing else. Stop a running
daemon first (`computer-use daemon stop`); Windows will not delete a running program.

## Cutting a release

1. Fast-forward the fork's `main` to upstream's `main`, then add the files in this change.
2. Push the tag `v<next upstream patch>-clio.<n>` (the first is `v1.0.2-clio.1`).
3. The workflow stamps the tag into `VERSION` in its own workspace (the committed file stays
   upstream's), builds and tests each archive as shipped, tests the installers on each
   runner, and only then publishes.

A manual run of the workflow, or a pull request that changes the workflow or this folder,
builds and tests everything with the version `<VERSION's next patch>-clio.0` and publishes
nothing.
