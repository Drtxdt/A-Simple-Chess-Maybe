# Run as an ordinary Windows user. A parent AppContainer cannot create profiles.
# No administrator privileges, UAC automation, firewall edits, or .env access.
param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot),[string]$Executable = '',[string]$ExpectedSha256 = '')
$ErrorActionPreference = 'Stop'
$project = [IO.Path]::GetFullPath($ProjectRoot)
$output = Join-Path $project 'tests/runtime/offline_probe/launcher'
New-Item -ItemType Directory -Force -Path $output | Out-Null
$source = Join-Path $project 'tools/offline_appcontainer.cs'
$binary = Join-Path $output 'offline_appcontainer.exe'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
& $compiler /nologo /target:exe /platform:x64 /reference:System.Web.Extensions.dll "/out:$binary" $source
if ($LASTEXITCODE -ne 0) { throw 'Offline harness compilation failed' }
if ($Executable -or $ExpectedSha256) {
    if (-not $Executable -or -not $ExpectedSha256) { throw 'Supply both Executable and ExpectedSha256' }
    & $binary $project $Executable $ExpectedSha256
} else { & $binary $project }
exit $LASTEXITCODE
