$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Solution = Join-Path $RepoRoot "src\Local\ProjectEye\ProjectEye.Local.sln"
$Output = Join-Path $RepoRoot "src\Local\ProjectEye\bin\Release"
$Stage = Join-Path $RepoRoot "dist\ProjectEye-windows-x64"
$Archive = Join-Path $RepoRoot "dist\ProjectEye-windows-x64.zip"
$ReferenceRoot = Join-Path $env:RUNNER_TEMP "projecteye-reference-assemblies"

New-Item -ItemType Directory -Force (Join-Path $RepoRoot "dist") | Out-Null
if (Test-Path $Stage) { Remove-Item -Recurse -Force $Stage }
if (Test-Path $Archive) { Remove-Item -Force $Archive }

nuget install Microsoft.NETFramework.ReferenceAssemblies.net45 -Version 1.0.3 -OutputDirectory $ReferenceRoot -NonInteractive
if ($LASTEXITCODE -ne 0) { throw "Failed to install .NET Framework 4.5 reference assemblies" }
$ReferencePackage = Get-ChildItem $ReferenceRoot -Directory | Select-Object -First 1
$FrameworkPath = Join-Path $ReferencePackage.FullName "build\.NETFramework\v4.5"

nuget restore $Solution -NonInteractive
if ($LASTEXITCODE -ne 0) { throw "NuGet restore failed" }
msbuild $Solution /m /t:Rebuild /p:Configuration=Release /p:Platform="Any CPU" /p:PlatformTarget=x64 "/p:FrameworkPathOverride=$FrameworkPath"
if ($LASTEXITCODE -ne 0) { throw "MSBuild failed" }

if (-not (Test-Path (Join-Path $Output "ProjectEye.exe"))) {
    throw "ProjectEye.exe was not produced at $Output"
}

New-Item -ItemType Directory -Force $Stage | Out-Null
Copy-Item (Join-Path $Output "*") $Stage -Recurse
Compress-Archive -Path (Join-Path $Stage "*") -DestinationPath $Archive
