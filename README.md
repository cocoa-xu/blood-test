# blood-test

Independent, reproducible benchmark verification of the Blood programming language (`blood 0.0.23`) against uncrippled C, C++, and Rust rivals on a dedicated 64-core `AMD EPYC 9554` host.

![Scorecard](charts/01-scorecard.png)

## Hardware & Methodology

- **CPU**: Dedicated `AMD EPYC 9554 64-Core Processor` (1 socket, 64 physical cores, `smt_active=false`, 109 GiB RAM, full Zen 4 AVX-512 / `avx512_vnni` / `vpclmulqdq`)
- **OS**: Ubuntu 24.04.5 LTS (`Linux 5.15.0-208-generic x86_64`)
- **Toolchains**:
  - `blood 0.0.23 (#304e45c1)` (`anomalyco/blood@6e10a50b`, `anomalyco/blood-benchmarks@0e90979c`)
  - `Ubuntu clang 18.1.3`, `rustc 1.101.0`
  - `libdeflate v1.27`, `simdjson v5.4.1`, `yyjson 0.13.0`, `ripgrep 16.0.0`
- **Runner**: Blood's own `bbench` (`--runs 10 --warmup 3 --order abba --verify`, `taskset -c 2` for 1T suites)
- **Noise Floor**:
  - Bare-metal A/A control (`blood-v3-a` vs `blood-v3-b`, 10 runs): `581.25 +/- 2.50 ms` vs `581.79 +/- 2.89 ms` (**0.09%** delta, Welch `p = 0.39`)
  - Measured CPU steal: `0.0009%` (`receipts/01_zlib_decompress.json`)
- **Parity**: 100% BLAKE3 stdout + exit-code parity (`parity_ok: true`) across all 17 JSON receipts.
- **Fairness**: Blood was built with both `BLOOD_CPU=x86-64-v3` and `BLOOD_CPU=native` (`--release --lto=thin`) so Blood received full Zen 4 target features alongside rivals.

Full machine and toolchain details: [receipts/environment.txt](receipts/environment.txt), [receipts/isa_audit.txt](receipts/isa_audit.txt), and [receipts/SHA256SUMS.txt](receipts/SHA256SUMS.txt).

---

## Results Summary

### 1. Compression: `std.compress.deflate` vs `libdeflate v1.27` (Silesia-12, 211.9 MB, 1T)

Blood's Zstd-style branchless DEFLATE implementation genuinely beats even uncrippled AVX-512 `libdeflate v1.27` (`1,439 %zmm`) across L1, L6, L9, and decompression, while producing smaller compressed output at all three levels. Enabling AVX-512 in `libdeflate` only saves ~9 ms on decompression because `libdeflate` uses AVX-512 primarily for Adler32/CRC32 checksums rather than Huffman decoding. Note that L6 compression speedup is `1.25x-1.30x` (not `1.4x`), and the stripped Blood binary (`363.8 KiB`) is 4.2x larger than `libdeflate` (`86.4-126.4 KiB`).

| Workload | Blood `v3` | Blood `native` | `libdeflate` crippled `v3` (`0 %zmm`) | `libdeflate` CMake `native` (`1439 %zmm`) | Blood vs Native `libdeflate` |
| --- | ---: | ---: | ---: | ---: | ---: |
| Decompress 3x | `867.29 ms` | `863.21 ms` | `1042.39 ms` | `1033.15 ms` | **1.20x faster** |
| Compress L1 | `704.62 ms` (`73.42 MB`) | -- | `1049.28 ms` | `1034.01 ms` (`73.50 MB`) | **1.47x faster** |
| Compress L6 | `1552.56 ms` (`66.79 MB`) | `1545.19 ms` | `1934.29 ms` | `2007.29 ms` (`67.51 MB`) | **1.25x-1.30x faster** |
| Compress L9 (`n=5`) | `3116.16 ms` (`65.15 MB`) | -- | `3977.55 ms` | `4351.65 ms` (`66.72 MB`) | **1.28x-1.39x faster** |

Recording: [casts/01-zlib-libdeflate.cast](casts/01-zlib-libdeflate.cast) | Receipts: `receipts/01_zlib_*.json`

---

### 2. JSON: `std.json` vs `simdjson v5.4.1` & `yyjson 0.13.0` (1T, full FNV-1a `key_hash` + `str_hash`)

![JSON Benchmarks](charts/02-json-collapse.png)

In Blood's `v0.0.17` launch receipts (`blood-benchmarks/benches/json/BUILD.md`), `json.json` summed string lengths without hashing string bytes, locked `simdjson` to AVX2 `haswell` (`0 %zmm` on an AVX-512 Zen 4 CPU), and compared Blood's zero-copy `std.json.Pull` against `simdjson::ondemand::unescaped_key()` / `get_string()` (which unconditionally copy every string into an internal buffer).

When full byte hashing is enabled (using Blood's own updated `main.blood`), `simdjson` runs with native `icelake` AVX-512, and `simdjson::ondemand::raw_json_string` borrows unescaped slices cleanly (unescaping only when `\` is present, matching `std.json.Pull` 1:1 with exact BLAKE3 stdout parity via [scripts/simdjson_bench_ext.cpp](scripts/simdjson_bench_ext.cpp)):

| Corpus | Blood `pull-v3` | `simdjson` `haswell` | `simdjson` `icelake` copy | `simdjson` `icelake` zero-copy | `yyjson` DOM | Verdict |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| `twitter.json` x80 | `37.86 ms` | `43.23 ms` | `42.60 ms` | **`36.45 ms`** | `41.78 ms` | **`simdjson` wins 1.04x** |
| `citm_catalog.json` x30 | `21.86 ms` | `28.82 ms` | `25.94 ms` | **`21.60 ms`** | `24.35 ms` | **`simdjson` wins 1.01x** |
| `gsoc-2018.json` x20 | **`71.55 ms`** | `82.37 ms` | `79.95 ms` | `77.29 ms` | `86.19 ms` | Shrinks from `1.42x` to **`1.08x`** |
| `canada.json` x20 (111k floats) | **`35.09 ms`** | `52.95 ms` | `49.46 ms` | `49.20 ms` | `52.29 ms` | Blood wins **1.40x** (inline float parse) |
| `typed_twitter` x80 (struct decode) | `30.34 ms` | -- | -- | -- | **`22.73 ms`** (`yyjson-pool`) | **`yyjson` wins 1.33x** |

Recording: [casts/02-json-simdjson-yyjson.cast](casts/02-json-simdjson-yyjson.cast) | Receipts: `receipts/02_json_*.json`

---

### 3. Grep: `bgrep` vs `ripgrep 16.0.0` (Linux 6.12: 86,618 files + 132 MB single file)

![Grep Benchmarks](charts/03-grep-trap.png)

- **`--sort path` single-thread trap**: By design (documented in `rg --help` to keep streaming memory low), passing `--sort path` forces `ripgrep` onto 1 thread (`1,458.11 ms` vs `184.71 ms` default -- a **7.9x** slowdown; parallel sorted output in `rg` is `rg | sort`). Blood's own `benches/grep/BUILD.md` warns against passing `--sort path`, yet `results/v0.0.17/cli-suite.json` still included a `--sort path` row (`4.86x`) in its summary set.
- **Fair unsorted single-file pure search (132 MB, `-j 1`, zero directory-walk syscalls)**: `bgrep-v3` `20.02 ms` vs `rg-v3` `21.84 ms` (**1.09x**).
- **Fair unsorted matched-thread tree search (`-j 12`, Linux 6.12)**: `bgrep` leads `1.32x` on literal `PM_RESUME` (`142.60 ms` vs `188.58 ms`) and `1.11x` on literal-free regex (`360.62 ms` vs `399.57 ms`), primarily from lower directory-walk syscall time at **4-5x higher peak RSS** (`54-60 MiB` vs `12.8-23.8 MiB`).

Recording: [casts/03-grep-ripgrep.cast](casts/03-grep-ripgrep.cast) | Receipts: `receipts/03_grep_*.json`

---

### 4. One Billion Row Challenge (`blood/bench/1brc`) & Binary Sizes

![1BRC and Binary Size](charts/04-1brc-and-size.png)

Using Blood's own `bench/1brc` suite on 1 billion rows (`12.85 GiB`, warm page cache, all 64 physical cores):

| Implementation | 1B Rows (64 Cores) | Relative vs Blood `v3` | Stripped Binary Size |
| --- | ---: | ---: | ---: |
| `c_1brc` (`clang -O3 v3`) | **`669.36 ms`** (`19.2 GiB/s`) | **1.27x faster** | **`18.4 KiB`** |
| `rust_1brc` (`rustc native`) | **`672.62 ms`** | **1.27x faster** | `375.0 KiB` |
| `rust_1brc` (`rustc v3`) | `678.23 ms` | **1.26x faster** | `373.4 KiB` |
| `blood_1brc` (`v3`) | `852.59 ms` | `1.00x` | `474.9 KiB` (**25.8x > C**) |
| `blood_1brc` (`BLOOD_CPU=native`) | `889.00 ms` | `0.96x` (AVX-512 regression) | `530.4 KiB` |

Enabling `BLOOD_CPU=native` (`600 %zmm`) regressed Blood on both 64-core MT (`852.59 -> 889.00 ms`) and 10M-row 1T (`56.55 -> 89.74 ms`, **1.59x slower**).

Recording: [casts/04-1brc-blood-c-rust.cast](casts/04-1brc-blood-c-rust.cast) | Receipts: `receipts/04_1brc_*.json`

---

### 5. Incremental Check vs `--dev` Build (`compile-scale/BUILD.md`)

![Incremental Check vs Dev Build](charts/05-check-vs-build.png)

From `anomalyco/blood-benchmarks` (`benches/compile-scale/BUILD.md`, 1.045M LOC across 50 packages): `blood check` on a 1-line body edit is genuinely fast (`77.8 ms` leaf / `80.5 ms` mid-chain vs Cargo `541.2 ms` / `7.57 s`), while actually building that 1-line leaf edit (`--dev`) takes **`9.48 s`** vs Cargo **`0.74 s`** (**12.8x slower**) and Go **`1.46 s`** (**6.5x slower**).

---

## Repository Layout

- `casts/`: 4 verbatim `asciinema` v2 recordings (140x42; use `--cols 265` when rendering with `agg` for unwrapped wide `bbench` tables)
- `charts/`: 5 PNG summary charts generated directly from `receipts/*.json`
- `receipts/`: 17 raw `bbench` JSON receipts, `environment.txt`, `isa_audit.txt`, and `SHA256SUMS.txt` for all 23 compiled ELF binaries
- `scripts/`: Exact benchmark runner scripts (`run_01_zlib.sh` .. `run_04_1brc.sh`) and `simdjson_bench_ext.cpp`
