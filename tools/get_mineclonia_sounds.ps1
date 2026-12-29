# Copies every .ogg sound out of a Mineclonia download (a folder or a .zip) into this game,
# as the mod mods/mcl_sounds_found. Run it again after updating Mineclonia.
# Easiest: drag the Mineclonia folder or zip onto get_mineclonia_sounds.bat.
param([string]$Source)
$ErrorActionPreference = "Stop"

if (-not $Source) { $Source = Read-Host "Drag the Mineclonia folder or .zip here, then press Enter" }
$Source = $Source.Trim().Trim('"').Trim("'")
if (-not (Test-Path -LiteralPath $Source)) { Write-Host "Not found: $Source"; exit 1 }
$Source = (Resolve-Path -LiteralPath $Source).Path

$game = Split-Path -Parent $PSScriptRoot
$mod = Join-Path (Join-Path $game "mods") "mcl_sounds_found"
$ours = Join-Path (Join-Path (Join-Path $game "mods") "mcl_sounds") "sounds"

$temp = $null
try {
    $root = $Source
    if ((Get-Item -LiteralPath $Source).PSIsContainer -eq $false) {
        if ([IO.Path]::GetExtension($Source) -ne ".zip") { Write-Host "Give me a folder or a .zip file."; exit 1 }
        $temp = Join-Path ([IO.Path]::GetTempPath()) ("mcl" + [Guid]::NewGuid().ToString("N").Substring(0, 8))
        Write-Host "Unpacking..."
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($Source, $temp)
        $root = $temp
    }

    $found = @(Get-ChildItem -LiteralPath $root -Recurse -File -Filter *.ogg | Sort-Object FullName)
    if ($found.Count -eq 0) { Write-Host "No .ogg files in there. Is it really Mineclonia?"; exit 1 }

    # start clean, so sounds Mineclonia has dropped don't linger
    if (Test-Path -LiteralPath $mod) { Remove-Item -LiteralPath $mod -Recurse -Force }
    $sounds = New-Item -ItemType Directory -Force -Path (Join-Path $mod "sounds")
    $licences = New-Item -ItemType Directory -Force -Path (Join-Path $mod "LICENSES")

    $names = @{}; $modDirs = @{}; $copied = 0; $had = 0; $twice = 0; $odd = 0
    foreach ($f in $found) {
        if ($f.Name -notmatch '^[A-Za-z0-9_.\-]+$') { $odd++; continue }
        # the mod it came from, for its licence text
        $d = $f.Directory
        if ($d.Name -eq "sounds" -and $d.Parent) { $d = $d.Parent }
        $modDirs[$d.FullName] = $d.Name
        if (Test-Path -LiteralPath (Join-Path $ours $f.Name)) { $had++; continue }
        $to = Join-Path $sounds.FullName $f.Name
        if (Test-Path -LiteralPath $to) { $twice++; continue }
        Copy-Item -LiteralPath $f.FullName -Destination $to
        $names[($f.BaseName -replace '\.\d+$', '')] = $true
        $copied++
    }

    # licence and credit files: from every mod that had sounds, and from the top of the download
    $folders = @{}
    foreach ($k in $modDirs.Keys) { $folders[$k] = $modDirs[$k] }
    $folders[$root] = "mineclonia"
    Get-ChildItem -LiteralPath $root -Directory | ForEach-Object { $folders[$_.FullName] = $_.Name }
    foreach ($k in $folders.Keys) {
        Get-ChildItem -LiteralPath $k -File | Where-Object { $_.Name -match '^(README|LICEN[CS]E|COPYING|CREDITS)' } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $licences.FullName ($folders[$k] + "_" + $_.Name)) -Force
        }
    }

    $conf = "title = Mineclonia Sounds (extracted)`nauthor = Mineclonia contributors`ndescription = Made by tools/get_mineclonia_sounds.ps1. Licences: LICENSES/`ndepends = mcl_core`nversion = 0.1`n"
    $lua = New-Object Text.StringBuilder
    [void]$lua.Append("-- written by tools/get_mineclonia_sounds.ps1: the sounds it copied`nmcl = mcl or {}`nmcl.found_sounds = {`n")
    foreach ($n in ($names.Keys | Sort-Object)) { [void]$lua.Append("    `"$n`",`n") }
    [void]$lua.Append("}`n")
    $plain = New-Object Text.UTF8Encoding $false      # no byte-order mark: Lua would trip on it
    [IO.File]::WriteAllText((Join-Path $mod "mod.conf"), $conf, $plain)
    [IO.File]::WriteAllText((Join-Path $mod "init.lua"), $lua.ToString(), $plain)

    Write-Host ""
    Write-Host "Copied $copied sound files ($($names.Count) sounds) to mods\mcl_sounds_found"
    Write-Host "Skipped: $had already in the game, $twice with a repeated name, $odd with unusual names"
    Write-Host "Licence and credit files are in mods\mcl_sounds_found\LICENSES - keep them with the sounds."
}
finally {
    if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
