$ErrorActionPreference = "Stop"

iverilog -g2012 -gassertions -s tb_async_fifo `
    -o sim\async_fifo_tb.vvp `
    rtl\async_fifo.sv testbench\tb_async_fifo.sv

if ($LASTEXITCODE -ne 0) {
    throw "Compilation failed"
}

$clockPairs = @(
    @{ Write = 5; Read = 7 },
    @{ Write = 7; Read = 5 },
    @{ Write = 3; Read = 11 }
)

$seeds = @(1, 17, 42, 99, 2026)

foreach ($pair in $clockPairs) {
    foreach ($seed in $seeds) {
        Write-Host "Running seed=$seed WR_HALF=$($pair.Write) RD_HALF=$($pair.Read)"

        $output = & vvp sim\async_fifo_tb.vvp `
            "+SEED=$seed" `
            "+WR_HALF=$($pair.Write)" `
            "+RD_HALF=$($pair.Read)" 2>&1

        $output | Out-Host

        if ($LASTEXITCODE -ne 0 -or
            -not ($output -match "PASS: async FIFO regression")) {
            throw "Regression failed: seed=$seed WR_HALF=$($pair.Write) RD_HALF=$($pair.Read)"
        }
    }
}

Write-Host "PASS: all 15 regression runs" 
