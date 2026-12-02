#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$RunDirectory)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'CadTest.Common.ps1')
$root = (Resolve-Path -LiteralPath $RunDirectory).Path
$run = Read-CadJson (Join-Path $root 'run.json')
if ($run.Host -ne 'Desktop') { [pscustomobject]@{Status='ConsoleHost';Windows=@()}; return }
$process = Get-CadRunProcess $run
$reporters = @(Get-CadCrashReportProcess $run)
if (-not $process -and $reporters.Count -eq 0) { [pscustomobject]@{Status='ProcessNotRunning';Windows=@()}; return }
$windows = @(
    foreach ($reporter in $reporters) { Get-CadDialogElements $reporter.Id -CrashReporter }
    if ($process) { Get-CadDialogElements $process.Id }
)
$observation = [pscustomobject]@{Status='Observed';ProcessId=$run.ProcessId;ObservedUtc=[DateTime]::UtcNow.ToString('o');Windows=$windows}
Write-CadJson (Join-Path $root 'dialogs.latest.json') $observation
$observation
