#Requires -Version 5.1
# Shared evidence helpers; dot source from scripts in this directory.
function Write-CadJson($Path, $Value) {
    $temp = $Path + '.tmp'
    [IO.File]::WriteAllText($temp, ($Value | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    if (Test-Path -LiteralPath $Path) {
        $backup = $Path + '.previous'
        [IO.File]::Replace($temp, $Path, $backup)
        [IO.File]::Delete($backup)
    } else { [IO.File]::Move($temp, $Path) }
}
function Read-CadJson($Path) {
    $stream = [IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    try {
        $reader = [IO.StreamReader]::new($stream,[Text.Encoding]::UTF8)
        try { $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}
function Get-CadRunProcess($Run) {
    if ([int]$Run.ProcessId -le 0) { return $null }
    $candidate = Get-Process -Id $Run.ProcessId -ErrorAction SilentlyContinue
    if (-not $candidate) { return $null }
    $stamp = [DateTimeOffset]$Run.ProcessStartedUtc
    if ($candidate.StartTime.ToUniversalTime().Ticks -ne $stamp.UtcDateTime.Ticks) { return $null }
    $expected = if ($Run.Host -eq 'CoreConsole') { 'accoreconsole' } else { 'acad' }
    if ($candidate.ProcessName -ine $expected) { throw 'Recorded process is not the expected CAD host.' }
    $path = $candidate.Path
    if (-not $path) {
        Initialize-CadDialogNative
        $path = [CadTestDialogs]::ProcessImagePath($candidate.Id)
        if (-not $path -and $candidate.HasExited) { return $null }
    }
    if ($path -ine $Run.ExecutablePath) { throw 'Recorded CAD executable path mismatch.' }
    return $candidate
}
function Get-CadCrashReportProcess($Run) {
    if ($Run.Host -ne 'Desktop' -or [int]$Run.ProcessId -le 0) { return }
    $expectedPath = Join-Path ([IO.Path]::GetDirectoryName($Run.ExecutablePath)) 'senddmp.exe'
    $startedUtc = ([DateTimeOffset]$Run.ProcessStartedUtc).UtcDateTime
    foreach ($reporter in Get-Process -Name senddmp -ErrorAction SilentlyContinue) {
        Initialize-CadDialogNative
        try {
            if ([CadTestDialogs]::MatchesChildProcess($reporter.Id,[int]$Run.ProcessId,$expectedPath) -and
                $reporter.StartTime.ToUniversalTime() -ge $startedUtc) { $reporter }
        } catch [InvalidOperationException] {
            # The reporter may have exited between enumeration and opening its handle.
        } catch [System.ComponentModel.Win32Exception] {
            # Only processes whose identity can be queried are eligible.
        }
    }
}
function Get-CadHash($Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Test-CadDialogDll($Text, $AssemblyPath) {
    # Diagnostic parser: never decode a path's \n as newline.
    $lines = [regex]::Split($Text,'(?:\r?\n|\\r\\n)')
    $names = @(); $locations = @()
    foreach ($line in $lines) {
        if ($line -match '^(?:Name|\u540d\u79f0)\s*[:\uFF1A]\s*(.+?)\s*$') { $names += $Matches[1] }
        if ($line -match '^(?:Location|\u4f4d\u7f6e)\s*[:\uFF1A]\s*(.+?)\s*$') { $locations += $Matches[1].Replace('\\','\') }
    }
    return $names.Count -eq 1 -and $locations.Count -eq 1 -and $names[0] -ieq [IO.Path]::GetFileName($AssemblyPath) -and $locations[0].TrimEnd('\') -ieq [IO.Path]::GetDirectoryName($AssemblyPath).TrimEnd('\')
}
. (Join-Path $PSScriptRoot 'CadTest.Dialogs.ps1')
