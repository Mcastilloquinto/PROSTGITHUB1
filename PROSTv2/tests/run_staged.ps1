# Run a scenario from a frozen copy of the engine, in the background, so that the code can be
# edited while the run is going. Outputs go to build\stage\<tag>\runs, or to <OutDir>\<tag> when
# -OutDir is given (Mexico runs: ..\Mexico\Outputs, user decision G1 of 18 Nov 2026).
#   powershell -File tests\run_staged.ps1 scenarios\MOZ\baseline.yaml <tag> [-Python <python.exe>] [-OutDir <folder>]
# Prints the process id; the log is build\stage\<tag>\work\<scenario>\run.log.
param([Parameter(Mandatory = $true)][string]$Scenario, [Parameter(Mandatory = $true)][string]$Tag,
      [string]$Stata = 'C:\Program Files\StataNow19\StataMP-64.exe', [string]$Python = 'python',
      [string]$OutDir = '')
$root = Split-Path -Parent $PSScriptRoot
$scen = (Resolve-Path $Scenario).Path
& $Python "$root\tools\prost_rules.py" compile $scen | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Output "Scenario did not compile; nothing was run."; exit 1 }
$name  = (Select-String -Path $scen -Pattern '^name:\s*(\S+)').Matches[0].Groups[1].Value
$stage = Join-Path $root "build\stage\$Tag"
$work  = Join-Path $stage "work\$name"
$par   = Join-Path $stage "build\params\$name"
if ($OutDir -ne '') { $out = Join-Path ([IO.Path]::GetFullPath((Join-Path $root $OutDir))) $Tag } else { $out = Join-Path $stage 'runs' }
New-Item -ItemType Directory -Force $work, $out, $par | Out-Null
Copy-Item (Join-Path $root 'run_model.do') $stage -Force
robocopy (Join-Path $root 'engine') (Join-Path $stage 'engine') /MIR /NFL /NDL /NJH /NJS | Out-Null
robocopy (Join-Path $root "build\params\$name") $par /MIR /NFL /NDL /NJH /NJS | Out-Null
$set = Join-Path $par 'settings.csv'
$lines = Get-Content $set -Encoding UTF8 | ForEach-Object { if ($_ -like 'outdir,*') { "outdir,$out,str" } elseif ($_ -like 'charts_dir,*') { "charts_dir,$out\Charts,str" } else { $_ } }
[IO.File]::WriteAllLines($set, $lines, (New-Object Text.UTF8Encoding $false))
Set-Content -Path (Join-Path $work 'run.do') -Value "do `"$stage\run_model.do`" `"$stage`" `"$name`"" -Encoding ascii
$log = Join-Path $work 'run.log'
if (Test-Path $log) { Clear-Content $log }
$p = Start-Process $Stata -ArgumentList '/e', 'do', 'run.do' -WorkingDirectory $work -PassThru
Write-Output "started $name ($Tag): PID $($p.Id); log $log; outputs $out"
