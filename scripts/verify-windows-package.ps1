$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Temporary = Join-Path $env:RUNNER_TEMP ("projecteye-test-" + [Guid]::NewGuid())
$Process = $null
try {
    Expand-Archive (Join-Path $RepoRoot "dist\ProjectEye-windows-x64.zip") $Temporary
    $Data = Join-Path $Temporary "Data"
    New-Item -ItemType Directory -Force $Data | Out-Null
    # Simulate a crash with the most recent checkpoint one hour ago.
    @([TimeSpan]::FromMinutes(30).Ticks.ToString(), "0", "", "", [DateTime]::UtcNow.AddHours(-1).ToString("o")) |
        Set-Content (Join-Path $Data "work-state.txt")
    $env:PROJECT_EYE_TEST_RESULT = Join-Path $Temporary "test-result.txt"
    $Process = Start-Process (Join-Path $Temporary "ProjectEye.exe") -ArgumentList "--self-test" -WorkingDirectory $Temporary -PassThru
    if (-not $Process.WaitForExit(45000)) { throw "Windows self-test timed out" }
    $Process.Refresh()
    $Result = if (Test-Path $env:PROJECT_EYE_TEST_RESULT) { Get-Content $env:PROJECT_EYE_TEST_RESULT -Raw } else { "No test result produced" }
    if ($Process.ExitCode -ne 0 -or $Result -ne "passed") { throw "Windows self-test failed: $Result" }
    Write-Host "Windows reminder state and crash recovery tests passed"
}
finally {
    if ($Process -and -not $Process.HasExited) { Stop-Process -Id $Process.Id -Force }
    Remove-Item Env:PROJECT_EYE_TEST_RESULT -ErrorAction SilentlyContinue
    Remove-Item $Temporary -Recurse -Force -ErrorAction SilentlyContinue
}
