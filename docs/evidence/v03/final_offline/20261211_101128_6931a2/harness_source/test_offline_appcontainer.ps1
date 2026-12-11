# Run as an ordinary Windows user. A parent AppContainer cannot create profiles.
# No administrator privileges, UAC automation, firewall edits, or .env access.
param([string]$ProjectRoot = (Split-Path -Parent $PSScriptRoot))
$ErrorActionPreference = 'Stop'
$project = [IO.Path]::GetFullPath($ProjectRoot)
$output = Join-Path $project 'tests/runtime/offline_probe/launcher'
New-Item -ItemType Directory -Force -Path $output | Out-Null
$source = Join-Path $project 'tools/offline_appcontainer.cs'
$binary = Join-Path $output 'offline_appcontainer.exe'
$compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
& $compiler /nologo /target:exe /platform:x64 /reference:System.Web.Extensions.dll "/out:$binary" $source
if ($LASTEXITCODE -ne 0) { throw 'Offline harness compilation failed' }
& $binary $project
exit $LASTEXITCODE
