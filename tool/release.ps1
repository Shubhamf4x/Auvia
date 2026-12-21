# Builds Auvia and publishes it as the latest GitHub release.
#   ./tool/release.ps1 -Notes "What changed"   publish the APKs to GitHub
#   ./tool/release.ps1 -BuildOnly              build the APKs without publishing
#   ./tool/release.ps1 -Play                   build the Google Play bundle
param(
    [string]$Notes = '',
    [switch]$BuildOnly,
    [switch]$Play
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

function Invoke-Checked([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "$Exe $($Arguments[0]) failed." }
}

$versionLine = Get-Content pubspec.yaml | Where-Object { $_ -match '^version:' }
if ($versionLine -notmatch '^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$') {
    throw 'pubspec.yaml needs a version such as 1.2.0+5001.'
}
$version = $Matches[1]
$tag = "v$version"

if (-not (Test-Path 'android/key.properties') -and
    -not (Test-Path "$HOME/.auvia-signing/key.properties")) {
    throw 'No release signing key. See "Publish an update" in README.md.'
}

$common = @('--release', '--obfuscate', '--split-debug-info=build/symbols')

if ($Play) {
    Invoke-Checked flutter (@('build', 'appbundle', '--dart-define=AUVIA_PLAY=true') + $common)
    Write-Host 'Bundle: build/app/outputs/bundle/release/app-release.aab'
    return
}

if (-not $BuildOnly) {
    if (-not $Notes.Trim()) { throw 'Describe the update with -Notes "...".' }
    if (git status --porcelain) { throw 'Commit your changes first.' }
    Invoke-Checked git @('fetch', 'origin', '--tags')
    if ((git rev-parse HEAD) -ne (git rev-parse origin/main)) {
        throw 'HEAD does not match origin/main. Push main first.'
    }
    if (git tag --list $tag) {
        throw "$tag already exists. Raise the version in pubspec.yaml."
    }
}

$apkDir = 'build/app/outputs/flutter-apk'
$out = "build/release/$tag"
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force $out | Out-Null

Invoke-Checked flutter (@('build', 'apk') + $common)
Copy-Item "$apkDir/app-release.apk" "$out/Auvia-$tag-universal.apk"
Invoke-Checked flutter (@('build', 'apk', '--split-per-abi') + $common)
foreach ($abi in 'arm64-v8a', 'armeabi-v7a', 'x86_64') {
    Copy-Item "$apkDir/app-$abi-release.apk" "$out/Auvia-$tag-$abi.apk"
}
Write-Host "APKs: $out"
if ($BuildOnly) { return }

$notesFile = "$out/notes.md"
[IO.File]::WriteAllText((Join-Path (Get-Location) $notesFile), $Notes)
$apks = Get-ChildItem "$out/*.apk" | ForEach-Object { $_.FullName }
Invoke-Checked gh (@('release', 'create', $tag) + $apks +
    @('--target', (git rev-parse HEAD), '--title', "Auvia $version",
      '--notes-file', $notesFile, '--latest'))
