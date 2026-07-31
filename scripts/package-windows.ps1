$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Solution = Join-Path $RepoRoot "src\Local\ProjectEye\ProjectEye.Local.sln"
$Output = Join-Path $RepoRoot "src\Local\ProjectEye\bin\Release"
$Stage = Join-Path $RepoRoot "dist\ProjectEye-windows-x64"
$Archive = Join-Path $RepoRoot "dist\ProjectEye-windows-x64.zip"

New-Item -ItemType Directory -Force (Join-Path $RepoRoot "dist") | Out-Null
if (Test-Path $Stage) { Remove-Item -Recurse -Force $Stage }
if (Test-Path $Archive) { Remove-Item -Force $Archive }

nuget restore $Solution -NonInteractive
msbuild $Solution /m /t:Rebuild /p:Configuration=Release /p:Platform="Any CPU" /p:PlatformTarget=x64

if (-not (Test-Path (Join-Path $Output "ProjectEye.exe"))) {
    throw "ProjectEye.exe was not produced at $Output"
}

New-Item -ItemType Directory -Force $Stage | Out-Null
Copy-Item (Join-Path $Output "*") $Stage -Recurse
Compress-Archive -Path (Join-Path $Stage "*") -DestinationPath $Archive
