# Dual-Clock FIFO Design and Verification

A parameterized asynchronous FIFO in SystemVerilog, verified with independent
clocks, a self-checking scoreboard, repeatable random traffic, assertions, and
fault injection.

## Architecture

```mermaid
flowchart TB
    RESET["Shared reset"]
    WRESET["Write reset synchronizer"]
    RRESET["Read reset synchronizer"]
    WRITE["Write domain: binary and Gray pointers, full"]
    READ["Read domain: binary and Gray pointers, empty"]
    MEMORY["FIFO memory"]
    WSYNC["Write Gray → two-flop sync → reader"]
    RSYNC["Read Gray → two-flop sync → writer"]

    RESET --> WRESET --> WRITE
    RESET --> RRESET --> READ
    WRITE --> MEMORY --> READ
    WRITE --> WSYNC --> READ
    READ --> RSYNC --> WRITE
```

| Parameter | Default | Description |
|---|---:|---|
| `DATA_WIDTH` | 8 | Bits per FIFO word |
| `FIFO_DEPTH` | 16 | Number of words; power of two and at least 2 |

### Design decisions

- **Binary pointers** address memory. Each pointer has `AW + 1` bits, where
  `AW = $clog2(FIFO_DEPTH)`. The extra bit records a wrap around the memory.
- **Gray-coded pointers** cross clock domains. Consecutive Gray values differ
  in only one bit.
- **Two-flop synchronizers** let each clock domain receive the other domain's
  Gray pointer.
- **Empty** is detected when the local Gray read pointer equals the
  synchronized Gray write pointer.
- **Full** is detected when the local Gray write pointer equals the
  synchronized Gray read pointer with its top two bits inverted. The RTL
  performs this inversion using `FULL_MASK`.
- **Pessimistic flags:** a write can occur before the read side sees the new
  write pointer, so `empty` may remain asserted briefly. Similarly, `full`
  may remain asserted briefly after a read. This delay prevents a side from
  acting on information it has not yet received.
- **Reset** asserts asynchronously and releases separately on `wr_clk` and
  `rd_clk`. Memory is not reset. `rd_data` is meaningful after an accepted
  read.

## Verification environment

The SystemVerilog testbench contains separate write/read stimulus generators,
drivers, and monitors. A reference queue records accepted writes and checks
the value and order of accepted reads. Immediate assertions check that each
binary pointer advances exactly when its operation is accepted.

The generators use bounded random requests with reproducible seeds.
Icarus Verilog does not provide the `randomize()` constraint solving needed
for class-based constrained-random stimulus.

### Test plan

| Test | What it checks | Status |
|---|---|---|
| Single write/read | Pointer synchronization, read visibility, and returned data | Passed |
| Fill and drain | Depth, FIFO order, full/empty boundaries, and wraparound | Passed |
| Write while full | Rejected write does not corrupt stored data | Passed |
| Read while empty | Rejected read does not change `rd_data` | Passed |
| Concurrent traffic | Independent write/read request streams and scoreboard ordering | Passed |
| Reset during traffic | Reset with a write request active, followed by continued traffic | Passed |
| Clock ratios | Write faster, read faster, and widely different clock periods | Passed |
| Random seeds | Repeatable traffic across five seeds | Passed |

Coverage counters track full, empty, attempted overflow, attempted underflow,
write pointer wrap, read pointer wrap, and reset during active traffic. These
are explicit counters, not SystemVerilog covergroups.

## Results

The regression ran seeds `1`, `17`, `42`, `99`, and `2026` at each of these
write/read clock half-period pairs:

| Write half-period | Read half-period |
|---:|---:|
| 5 ns | 7 ns |
| 7 ns | 5 ns |
| 3 ns | 11 ns |

**All 15 runs passed.** Example output for seed `2026` at `3/11 ns`:

```text
CONFIG seed=2026 wr_half=3 rd_half=11
COVERAGE full=403 empty=393 overflow=151 underflow=158 wr_wrap=6 rd_wrap=6 reset_traffic=1
TRANSFERS writes=122 reads=117
PASS: async FIFO regression
```

The regression ends with:

```text
PASS: all 15 regression runs
```

Write and read totals can differ because reset discards queued data while the
transfer counters continue accumulating.

### Waveforms

These GTKWave captures use the VCD from seed `2026` at write/read clock
half-periods of `3/11 ns`.

**Full boundary:** `full` asserts around 453 ns. It clears around 507 ns after
the updated read pointer reaches the write domain.

![Full boundary](docs/waveforms/full.png)

**Empty boundary:** the synchronized write pointer clears `empty` around
209 ns. The accepted read returns `A5` around 253 ns.

![Empty boundary](docs/waveforms/empty.png)

**Write pointer wraparound:** `wr_bin` moves from hex `0F` to `10` around
441 ns. The lower address bits return to slot 0 while the extra bit changes;
`wr_gray` moves from `08` to `18`.

![Write pointer wraparound](docs/waveforms/wrap.png)

## Fault injection

A one-bit read-data fault was introduced into a **copy** of the RTL. The
original `rtl/async_fifo.sv` was left unchanged.

| Mutant | Expected effect | Observed testbench result |
|---|---|---|
| XOR bit 0 of registered `rd_data` | Returned value differs from reference queue | Caught on first read: expected `A5`, got `A4` |

The recorded mutant result was obtained with an earlier testbench revision.
Re-run it against the latest testbench to confirm the current revision catches
the same fault.

## How to run

Install Icarus Verilog. From the repository root, run the complete regression
with one PowerShell command:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\testbench\run_regression.ps1
```

The script compiles the RTL and testbench, then runs all 15 seed and clock
combinations. It should create `sim/` before compiling:

```powershell
New-Item -ItemType Directory -Force sim | Out-Null
```

Generated `.vvp` and `.vcd` files are ignored by Git.

## Limitations

- The testbench uses bounded random generation, not SystemVerilog `constraint`
  blocks or UVM.
- Coverage is counted manually; it is not a covergroup-based coverage report.
- Assertions are immediate simulation checks, not concurrent SVA properties
  or formal proofs.
- Zero-delay RTL simulation cannot model physical metastability or prove
  clock-domain crossing safety. Hardware deployment needs separate CDC
  analysis, Gray-bus timing constraints, and target-specific memory review.
- Five seeds and three clock ratios provide useful evidence, but do not
  exhaust every timing relationship or parameter combination.
