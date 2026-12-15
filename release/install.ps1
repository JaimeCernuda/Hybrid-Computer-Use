<#
.SYNOPSIS
Install the computer-use driver from this fork's release (Windows).

.DESCRIPTION
Needs no administrator rights and writes nothing to PATH. Downloads the archive
for this machine from its own release, checks it against that release's
SHA256SUMS, stops on a mismatch, and unpacks it into
%LOCALAPPDATA%\Programs\computer-use\<version>\. Then runs `computer-use doctor`
and prints what it reports; a missing runtime requirement does not fail the
install. The last line of output is `computer-use=<absolute path>`. Running it
again for an installed version changes nothing and prints the same last line.

Runs under Windows PowerShell 5.1 and PowerShell 7.

.PARAMETER Tag
Release tag, for example v1.0.2-clio.1. Needed only when this file has not been
stamped by a release. Also read from COMPUTER_USE_TAG.

.PARAMETER Source
A folder, a file:// URL or an http(s) base URL holding the archive and
SHA256SUMS, instead of the release. Also read from COMPUTER_USE_SOURCE.

.PARAMETER InstallRoot
Replaces %LOCALAPPDATA%\Programs\computer-use. Also read from
COMPUTER_USE_INSTALL_ROOT.
#>
[CmdletBinding()]
param(
    [string]$Tag = '',
    [string]$Source = '',
    [string]$InstallRoot = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Repo = 'JaimeCernuda/Hybrid-Computer-Use'
# The release workflow replaces the placeholder with the release's tag when it
# builds the release assets.
$ReleaseTag = '__RELEASE_TAG__'

function Stop-Install([string]$Message) {
    [Console]::Error.WriteLine("install.ps1: $Message")
    exit 1
}

try {
    if (-not $Tag) { $Tag = [string]$env:COMPUTER_USE_TAG }
    if (-not $Source) { $Source = [string]$env:COMPUTER_USE_SOURCE }
    if (-not $InstallRoot) { $InstallRoot = [string]$env:COMPUTER_USE_INSTALL_ROOT }

    if (-not $Tag) {
        if ($ReleaseTag.StartsWith('__RELEASE')) {
            Stop-Install 'this installer has not been stamped with a release tag; pass -Tag vX.Y.Z-clio.N or download install.ps1 from a release'
        }
        $Tag = $ReleaseTag
    }
    if ($Tag -notmatch '^v[0-9][0-9A-Za-z.+-]*$') {
        Stop-Install "release tag must look like v1.0.2-clio.1, got: $Tag"
    }
    $Version = $Tag.Substring(1)

    $machine = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    if ($machine -ne 'AMD64') {
        Stop-Install "this release has a Windows archive for amd64 only, not $machine"
    }
    $Archive = "computer-use-$Version-windows-amd64.zip"

    if ($InstallRoot) {
        [void](New-Item -ItemType Directory -Force -Path $InstallRoot)
        $Root = (Resolve-Path -LiteralPath $InstallRoot).ProviderPath
    } else {
        if (-not $env:LOCALAPPDATA) { Stop-Install 'LOCALAPPDATA is not set' }
        $Root = Join-Path $env:LOCALAPPDATA 'Programs\computer-use'
    }
    $Dest = Join-Path $Root $Version
    $Binary = Join-Path $Dest 'computer-use.exe'

    function Show-Doctor {
        Write-Output 'computer-use doctor:'
        $info = New-Object System.Diagnostics.ProcessStartInfo
        $info.FileName = $Binary
        $info.Arguments = 'doctor'
        $info.UseShellExecute = $false
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.CreateNoWindow = $true
        $process = [System.Diagnostics.Process]::Start($info)
        $stderrTask = $process.StandardError.ReadToEndAsync()
        $stdout = $process.StandardOutput.ReadToEnd()
        if (-not $process.WaitForExit(120000)) {
            $process.Kill()
            Write-Output 'computer-use doctor did not finish in 120 seconds and was stopped.'
        }
        $text = ($stdout + $stderrTask.Result).TrimEnd()
        if ($text) { Write-Output $text }
        if ($process.HasExited -and $process.ExitCode -ne 0) {
            Write-Output "computer-use doctor exited with status $($process.ExitCode); the install is complete, but a runtime requirement may be missing."
        }
    }

    if (Test-Path -LiteralPath $Binary -PathType Leaf) {
        Write-Output "computer-use $Version is already installed in $Dest"
        Show-Doctor
        Write-Output "computer-use=$Binary"
        exit 0
    }

    $work = Join-Path ([System.IO.Path]::GetTempPath()) ('computer-use-install-' + [guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $work)
    $stage = ''
    try {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        } catch {
            # PowerShell 7 on a platform without this setting needs no change.
            $null = $_
        }

        function Get-ReleaseFile([string]$Name) {
            $base = if ($Source) { $Source } else { "https://github.com/$Repo/releases/download/$Tag" }
            $target = Join-Path $work $Name
            if ($base -match '^https?://') {
                try {
                    Invoke-WebRequest -UseBasicParsing -Uri ($base.TrimEnd('/') + '/' + $Name) -OutFile $target
                } catch {
                    Stop-Install "could not download $($base.TrimEnd('/'))/${Name}: $($_.Exception.Message)"
                }
            } else {
                $dir = $base
                if ($base -match '^file://') { $dir = ([Uri]$base).LocalPath }
                $path = Join-Path $dir $Name
                if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Stop-Install "$path does not exist" }
                Copy-Item -LiteralPath $path -Destination $target
            }
            return $target
        }

        $sums = Get-ReleaseFile 'SHA256SUMS'
        $expected = @()
        foreach ($line in (Get-Content -LiteralPath $sums)) {
            if ($line -match '^([0-9A-Fa-f]{64}) [ *](.+?)\s*$' -and $Matches[2] -eq $Archive) {
                $expected += $Matches[1].ToLowerInvariant()
            }
        }
        if ($expected.Count -eq 0) { Stop-Install "release $Tag has no archive named $Archive" }
        if ($expected.Count -ne 1) { Stop-Install "SHA256SUMS lists $Archive $($expected.Count) times" }

        $zip = Get-ReleaseFile $Archive
        $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash.ToLowerInvariant()
        if ($actual -ne $expected[0]) {
            Stop-Install "checksum mismatch for ${Archive}: SHA256SUMS says $($expected[0]), the download is $actual. Nothing was installed."
        }
        Write-Output "checksum ok: $Archive $actual"

        [void](New-Item -ItemType Directory -Force -Path $Root)
        $stage = Join-Path $Root ".partial-$Version-$PID"
        if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
        Expand-Archive -LiteralPath $zip -DestinationPath $stage -Force
        if (-not (Test-Path -LiteralPath (Join-Path $stage 'computer-use.exe') -PathType Leaf)) {
            Stop-Install "$Archive does not hold computer-use.exe"
        }
        if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
        Move-Item -LiteralPath $stage -Destination $Dest
        $stage = ''
        Write-Output "installed computer-use $Version in $Dest"
    } finally {
        if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }

    Show-Doctor
    Write-Output "computer-use=$Binary"
    exit 0
} catch {
    Stop-Install $_.Exception.Message
}
