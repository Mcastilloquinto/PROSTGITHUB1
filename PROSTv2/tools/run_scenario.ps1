# Compile a scenario and run it in Stata (batch mode). The Stata log is saved next to the outputs.
#   powershell -File tools\run_scenario.ps1 scenarios\MOZ\baseline.yaml
# Exit code 0 = the run finished without a Stata error.
param([Parameter(Mandatory = $true)][string]$Scenario,
      [string]$Stata = 'C:\Program Files\StataNow19\StataMP-64.exe',
      [string]$Python = 'python')
$root = Split-Path -Parent $PSScriptRoot
$scen = (Resolve-Path $Scenario).Path
& $Python "$root\tools\prost_rules.py" compile $scen
if ($LASTEXITCODE -ne 0) { Write-Output "Scenario did not compile; nothing was run."; exit 1 }
$name = (Select-String -Path $scen -Pattern '^name:\s*(\S+)').Matches[0].Groups[1].Value
$work = Join-Path $root "build\work\$name"
New-Item -ItemType Directory -Force $work | Out-Null
Set-Content -Path (Join-Path $work 'run.do') -Value "do `"$root\run_model.do`" `"$root`" `"$name`"" -Encoding ascii
Remove-Item (Join-Path $work 'run.log') -ErrorAction SilentlyContinue
$p = Start-Process $Stata -ArgumentList '/e', 'do', 'run.do' -WorkingDirectory $work -PassThru
$p.WaitForExit()
$log = Join-Path $work 'run.log'
$err = Select-String -Path $log -Pattern '^r\([0-9]+\);' | Select-Object -First 1
if ($err) { Write-Output "STATA ERROR $($err.Line) - see $log"; Get-Content $log -Tail 15; exit 1 }
Write-Output "Run $name finished. Log: $log"
exit 0
