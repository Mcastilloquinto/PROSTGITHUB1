# Run all tests. Exit code 0 = everything passed; 1 = at least one test failed.
#
#   powershell -File tests\run_all.ps1                  all tests (about 20 minutes)
#   powershell -File tests\run_all.ps1 -SkipRegression  without the two model runs (about 1 minute)
#
# Tests, in order:
#   1. schema      tests\test_schema.py                valid specs accepted, broken specs rejected
#   2. migration   tests\test_compiled_vs_workbook.py  compiled golden rules = the original workbooks
#   3. unit        tests\unit\run_unit_tests.do        hand-calculated cases of each pension block
#   4. regression  the Mozambique (10%), Mexico (0.1%) and Albania (1%) golden scenarios are run on the current
#                  code and compared with tests\golden. Tolerance: ZERO (the model is deterministic;
#                  every cell of every output file must be equal; .dta files are compared by content).
#   5. benchmarks  tests\test_benchmarks.py            model against external figures (targets TODO)
# The golden files are never changed here; only tests\golden\update_golden.py does that.
param([switch]$SkipRegression,
      [string]$Stata = 'C:\Program Files\StataNow19\StataMP-64.exe',
      [string]$Python = 'C:\Users\Duncan\AppData\Local\Python\pythoncore-3.14-64\python.exe')
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$results = [ordered]@{}
$out = Join-Path $root 'build\tests'
New-Item -ItemType Directory -Force $out | Out-Null

function Step($name, [scriptblock]$body) {
    Write-Host "`n===== $name ====="
    $t = Get-Date
    $ok = & $body
    $script:results[$name] = [pscustomobject]@{ ok = [bool]$ok; seconds = [int]((Get-Date) - $t).TotalSeconds }
    Write-Host ("----- {0}: {1} ({2} s)" -f $name, $(if ($ok) { 'PASS' } else { 'FAIL' }), $script:results[$name].seconds)
}

Step 'schema' { & $Python tests\test_schema.py | Tee-Object "$out\schema.txt" | Select-Object -Last 1 | Write-Host; $LASTEXITCODE -eq 0 }

Step 'migration' { & $Python tests\test_compiled_vs_workbook.py | Tee-Object "$out\migration.txt" | Select-Object -Last 1 | Write-Host; $LASTEXITCODE -eq 0 }

Step 'unit' {
    $w = Join-Path $root 'build\unit'
    New-Item -ItemType Directory -Force $w | Out-Null
    Set-Content (Join-Path $w 'go.do') -Value "do `"$root\tests\unit\run_unit_tests.do`" `"$root`"" -Encoding ascii
    $res = Join-Path $w 'unit_results.txt'
    if (Test-Path $res) { Remove-Item $res }
    $p = Start-Process $Stata -ArgumentList '/e', 'do', 'go.do' -WorkingDirectory $w -PassThru
    $p.WaitForExit()
    $log = Join-Path $w 'go.log'
    Select-String -Path $log -Pattern '^  FAIL|^UNIT TESTS' | Where-Object { $_.Line -notmatch 'self-test' } | ForEach-Object { Write-Host $_.Line }
    $err = Select-String -Path $log -Pattern '^r\([0-9]+\);' | Select-Object -First 1
    (Test-Path $res) -and -not $err -and ((Get-Content $res)[1] -eq 'failed 0')
}

$benchFolder = $null
if (-not $SkipRegression) {
    Step 'regression' {
        $tag = 'run_all'
        $runs = Join-Path $root "build\stage\$tag\runs"
        if (Test-Path $runs) { Get-ChildItem $runs -File | Remove-Item }
        $jobs = @(@{ scen = 'tests\golden\MOZ_golden.yaml'; name = 'MOZ_golden'; gold = 'tests\golden\MOZ' },
                  @{ scen = 'tests\golden\MEX_golden01.yaml'; name = 'MEX_golden01'; gold = 'tests\golden\MEX' },
                  @{ scen = 'tests\golden\ALB_golden.yaml'; name = 'ALB_golden'; gold = 'tests\golden\ALB' })
        $procs = @()
        foreach ($j in $jobs) {
            $line = & powershell -NoProfile -File tests\run_staged.ps1 $j.scen $tag -Python $Python -Stata $Stata
            Write-Host $line
            if ("$line" -match 'PID (\d+)') { $procs += [int]$Matches[1] } else { Write-Host "could not start $($j.name)"; return $false }
        }
        foreach ($id in $procs) { try { (Get-Process -Id $id -ErrorAction Stop).WaitForExit() } catch { } }
        $all = $true
        foreach ($j in $jobs) {
            $log = Join-Path $root "build\stage\$tag\work\$($j.name)\run.log"
            $err = Select-String -Path $log -Pattern '^r\([0-9]+\);' | Select-Object -First 1
            if ($err) { Write-Host "$($j.name): Stata error $($err.Line) - see $log"; $all = $false; continue }
            & $Python tests\golden\compare_runs.py $j.gold $j.name $runs $j.name --out "$out\regression_$($j.name).md" | Out-Null
            $same = ($LASTEXITCODE -eq 0)
            Write-Host ("{0}: {1} (report: build\tests\regression_{0}.md)" -f $j.name, $(if ($same) { 'identical to the golden' } else { 'DIFFERENT from the golden' }))
            if (-not $same) { $all = $false }
        }
        $all
    }
    $benchFolder = Join-Path $root 'build\stage\run_all\runs'
}

Step 'benchmarks' {
    if ($benchFolder) { & $Python tests\test_benchmarks.py $benchFolder | Tee-Object "$out\benchmarks.txt" | Select-Object -Last 1 | Write-Host }
    else { & $Python tests\test_benchmarks.py | Tee-Object "$out\benchmarks.txt" | Select-Object -Last 1 | Write-Host }
    $LASTEXITCODE -eq 0
}

Write-Host "`n===== SUMMARY ====="
$failed = 0
foreach ($k in $results.Keys) {
    Write-Host ("{0,-12} {1}  ({2} s)" -f $k, $(if ($results[$k].ok) { 'PASS' } else { 'FAIL' }), $results[$k].seconds)
    if (-not $results[$k].ok) { $failed++ }
}
if ($SkipRegression) { Write-Host 'regression   SKIPPED (-SkipRegression): this is not a full test run' }
if ($failed -gt 0) { Write-Host "`n$failed test group(s) FAILED"; exit 1 }
Write-Host "`nALL TESTS PASSED"
exit 0
