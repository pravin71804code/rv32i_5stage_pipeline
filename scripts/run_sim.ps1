# powershell -ExecutionPolicy Bypass -File scripts\run_sim.ps1 [-VivadoBin <path>] [-Programs <n>] [-Seeds 1,2,3,4]
param(
    [string]$VivadoBin = "D:\2026.1\Vivado\bin",
    [int]$Programs = 500,
    [int[]]$Seeds = @(1, 2, 3, 4)
)
$root  = Split-Path $PSScriptRoot -Parent
$build = Join-Path $root "build\sim"
New-Item -ItemType Directory -Force $build | Out-Null
Copy-Item "$root\rtl\programs.mem" $build -Force
$files = Get-Content "$PSScriptRoot\files.f" | Where-Object { $_ } | ForEach-Object { Join-Path $root $_ }

Push-Location $build
try {
    & "$VivadoBin\xvlog.bat" --sv $files "$root\tb\pipelined_cpu_tb.sv" "$root\tb\instruction_tests_tb.sv" | Select-String "ERROR"
    if ($LASTEXITCODE) { Write-Host "COMPILE FAILED"; exit 1 }
    foreach ($tb in "instruction_tests_tb", "pipelined_cpu_tb") {
        & "$VivadoBin\xelab.bat" $tb -s $tb --timescale 1ns/1ps | Select-String "ERROR"
        if ($LASTEXITCODE) { Write-Host "ELABORATION FAILED"; exit 1 }
    }
} finally { Pop-Location }

# instruction tests + one random run per seed, in parallel
$runs = @(@{ tb = "instruction_tests_tb"; seed = 1 })
foreach ($s in $Seeds) { $runs += @{ tb = "pipelined_cpu_tb"; seed = $s } }
foreach ($r in $runs) {
    $dir = Join-Path $build "run_$($r.tb)_$($r.seed)"
    New-Item -ItemType Directory -Force "$dir\xsim.dir" | Out-Null
    Copy-Item "$build\xsim.dir\$($r.tb)" "$dir\xsim.dir" -Recurse -Force
    Copy-Item "$root\rtl\programs.mem" $dir -Force
    # options go in a file: the .bat wrapper splits arguments at '='
    "$($r.tb) -R -sv_seed $($r.seed) -testplusarg programs=$Programs" | Out-File "$dir\opts.f" -Encoding ascii
    $r.log  = "$dir\out.txt"
    $r.proc = Start-Process "$VivadoBin\xsim.bat" "-f opts.f" -WorkingDirectory $dir -NoNewWindow -PassThru -RedirectStandardOutput $r.log
}
$ok = $true
foreach ($r in $runs) {
    $r.proc.WaitForExit()
    $out  = Get-Content $r.log
    $pass = @($out -match '^\[PASS\]').Count
    $fail = @($out -match '\[FAIL\]|TESTS FAILED|^ERROR|^FATAL').Count
    Write-Host "--- $($r.tb) seed $($r.seed): $pass passed, $fail failed"
    $out -match '\[FAIL\]|^ERROR|^FATAL|random programs|Events|ALL TESTS|TESTS FAILED' | Select-Object -First 25 | Write-Host
    if ($fail -gt 0 -or $pass -eq 0) { $ok = $false }
    if ($r.tb -eq "pipelined_cpu_tb" -and -not ($out -match 'ALL TESTS PASSED')) { $ok = $false }
}
if (-not $ok) { Write-Host "SIMULATION FAILED"; exit 1 }
Write-Host "SIMULATION PASSED"
