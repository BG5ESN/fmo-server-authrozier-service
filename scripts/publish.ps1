# SAS 多平台编译打包脚本
# 产出目录: bin/win-x64.zip, bin/linux-x64.tar.gz, bin/linux-arm64.tar.gz,
#           bin/osx-arm64.tar.gz, bin/osx-x64.tar.gz

param(
    [string]$Configuration = "Release"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$src = Join-Path $root "src"
$bin = Join-Path $root "bin"

# Windows tar (bsdtar) cannot store the POSIX execute bit, so the published
# tarballs end up with 0666 and "./sas" fails with "Permission denied" after
# extraction. Rewrite the mode field of the regular-file headers and recompute
# the header checksum (which covers the mode bytes).
function Set-TarExecutableMode {
    param(
        [Parameter(Mandatory = $true)][string]$TarPath,
        [string[]]$Names = @("sas")
    )

    $bytes = [System.IO.File]::ReadAllBytes($TarPath)
    $ascii = [System.Text.Encoding]::ASCII
    $offset = 0
    $patched = 0

    while ($offset + 512 -le $bytes.Length) {
        $name = $ascii.GetString($bytes, $offset, 100).TrimEnd([char]0)
        if ([string]::IsNullOrEmpty($name)) { break }

        $typeChar = [int]$bytes[$offset + 156]
        $isRegular = ($typeChar -eq 0 -or $typeChar -eq 48)
        $isTarget = $false
        if ($isRegular) {
            foreach ($n in $Names) {
                if ($name -eq $n -or $name -eq "./$n") { $isTarget = $true; break }
            }
        }

        if ($isTarget) {
            $mode = $ascii.GetBytes("0000755`0")
            [Array]::Copy($mode, 0, $bytes, $offset + 100, 8)

            for ($i = 0; $i -lt 8; $i++) { $bytes[$offset + 148 + $i] = 32 }
            $sum = 0
            for ($i = 0; $i -lt 512; $i++) { $sum += [int]$bytes[$offset + $i] }
            $octal = [Convert]::ToString($sum, 8).PadLeft(6, "0")
            $checksum = $ascii.GetBytes($octal + [char]0 + " ")
            [Array]::Copy($checksum, 0, $bytes, $offset + 148, 8)
            $patched++
        }

        $sizeField = $ascii.GetString($bytes, $offset + 124, 12).TrimEnd([char]0).Trim()
        $size = 0
        if ($sizeField.Length -gt 0) { $size = [Convert]::ToInt64($sizeField, 8) }
        $blocks = [int][Math]::Ceiling($size / 512.0)
        $offset = $offset + 512 + ($blocks * 512)
    }

    [System.IO.File]::WriteAllBytes($TarPath, $bytes)
    return $patched
}

Write-Host "=== Publishing SAS ===" -ForegroundColor Cyan

$targets = @(
    @{ Rid = "win-x64";       Name = "Windows x64";          Ext = "zip" }
    @{ Rid = "linux-x64";     Name = "Linux x64";            Ext = "tar.gz" }
    @{ Rid = "linux-arm64";   Name = "Linux ARM64";          Ext = "tar.gz" }
    @{ Rid = "osx-arm64";     Name = "macOS Apple Silicon";  Ext = "tar.gz" }
    @{ Rid = "osx-x64";       Name = "macOS Intel";          Ext = "tar.gz" }
)

foreach ($t in $targets) {
    $outDir = Join-Path $bin $t.Rid
    Write-Host "  Publishing $($t.Name)..." -ForegroundColor Yellow

    dotnet publish "$src\Sas.csproj" `
        -c $Configuration `
        -r $t.Rid `
        --self-contained `
        -p:PublishSingleFile=true `
        -o $outDir

    if ($LASTEXITCODE -ne 0) { throw "Publish failed for $($t.Rid)" }

    if ($t.Ext -eq "tar.gz") {
        # tar.gz for Linux platforms
        $archive = "$bin\$($t.Rid).tar.gz"
        $tar = "$bin\$($t.Rid).tar"
        Push-Location $outDir
        & tar -cf $tar *
        Pop-Location
        $fixed = Set-TarExecutableMode -TarPath $tar
        if ($fixed -lt 1) { throw "publish failed: no executable header found in $tar" }
        & gzip -f $tar
        if (Test-Path "$tar.gz") { Move-Item "$tar.gz" $archive -Force }
        Write-Host "    -> $archive" -ForegroundColor Green
    }
    else {
        # zip for Windows
        $archive = "$bin\$($t.Rid).zip"
        Compress-Archive -Path "$outDir\*" -DestinationPath $archive -Force
        Write-Host "    -> $archive" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "=== Done ===" -ForegroundColor Cyan
Get-ChildItem $bin -File | ForEach-Object {
    $sizeKB = [math]::Round($_.Length / 1KB, 1)
    Write-Host "  $($_.Name) ($sizeKB KB)"
}
