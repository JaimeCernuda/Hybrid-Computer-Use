<#
.SYNOPSIS
Remove computer-use versions installed by install.ps1 (Windows).

.DESCRIPTION
Removes the version folders under %LOCALAPPDATA%\Programs\computer-use and
nothing else: no other file of the user's, no PATH entry (the installer wrote
none). Stop a running computer-use daemon first (`computer-use daemon stop`);
Windows will not delete a program that is running.

Runs under Windows PowerShell 5.1 and PowerShell 7.

.PARAMETER Version
Remove that one version, with or without the leading v.

.PARAMETER All
Remove every installed version.

.PARAMETER InstallRoot
Replaces %LOCALAPPDATA%\Programs\computer-use. Also read from
COMPUTER_USE_INSTALL_ROOT.
#>
[CmdletBinding()]
param(
    [string]$Version = '',
    [switch]$All,
    [string]$InstallRoot = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Stop-Uninstall([string]$Message) {
    [Console]::Error.WriteLine("uninstall.ps1: $Message")
    exit 1
}

try {
    if (-not $InstallRoot) { $InstallRoot = [string]$env:COMPUTER_USE_INSTALL_ROOT }
    if ($All -and $Version) { Stop-Uninstall 'use -Version or -All, not both' }
    if ((-not $All) -and (-not $Version)) { Stop-Uninstall 'say which to remove: -Version VERSION or -All' }

    if ($InstallRoot) {
        $Root = $InstallRoot
    } else {
        if (-not $env:LOCALAPPDATA) { Stop-Uninstall 'LOCALAPPDATA is not set' }
        $Root = Join-Path $env:LOCALAPPDATA 'Programs\computer-use'
    }

    if ($All) {
        if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
            Write-Output "nothing to remove: $Root does not exist"
            exit 0
        }
        $removed = 0
        foreach ($entry in @(Get-ChildItem -LiteralPath $Root -Directory -Force)) {
            if ($entry.Name -match '^[0-9][0-9A-Za-z.+-]*$' -or $entry.Name -like '.partial-*') {
                Remove-Item -LiteralPath $entry.FullName -Recurse -Force
                Write-Output "removed $($entry.FullName)"
                if ($entry.Name -notlike '.partial-*') { $removed++ }
            }
        }
        if (@(Get-ChildItem -LiteralPath $Root -Force).Count -eq 0) {
            Remove-Item -LiteralPath $Root -Force
        }
        Write-Output "removed $removed version(s)"
    } else {
        if ($Version.StartsWith('v')) { $Version = $Version.Substring(1) }
        if ($Version -notmatch '^[0-9][0-9A-Za-z.+-]*$') { Stop-Uninstall "not a version: $Version" }
        $folder = Join-Path $Root $Version
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            Write-Output "nothing to remove: $folder does not exist"
            exit 0
        }
        Remove-Item -LiteralPath $folder -Recurse -Force
        Write-Output "removed $folder"
        if (@(Get-ChildItem -LiteralPath $Root -Force).Count -eq 0) {
            Remove-Item -LiteralPath $Root -Force
        }
    }
    exit 0
} catch {
    Stop-Uninstall $_.Exception.Message
}
