# blood-port

A local stdio MCP server written in Blood 0.0.24 for checking small, manually written ports. An agent or developer writes the implementation. The server surveys text, records the original program, runs the Blood implementation and checks observable answers. It performs no automatic translation. A passing gate covers the submitted cases only.

## Windows setup

Use Git Bash on x64 Windows, Blood 0.0.24 with its bundled MCP packages, Android NDK 28.2.13676358 and MinGW-w64 GCC with UCRT on PATH. Set BLOOD_HOME to the compiler directory and ANDROID_HOME to the SDK root. PORT_LINK selects the external linker cache. BLOOD_CACHE_DIR selects the compiler cache. Both default to the external build volume. The defaults are in scripts/env.sh and scripts/windows-link.sh. Use a cache path without spaces. The CRT files and Windows linker script are adapted from the same owner's MPL-2.0 engine.

```bash
bash scripts/build.sh
mkdir -p work
bash scripts/start.sh work ../claude-phone-master
```

The first argument is an existing writable workspace. The second is a disjoint read-only source directory. Pass both to the launcher from the repository root. The launcher sets up the compiler, NDK and linker environment. It then runs build/blood-port.exe with the two absolute paths. Use stdin and stdout for MCP JSON-RPC only. No registration is performed.

For the examples, set CLAVENT if the checkout is elsewhere. Set JAVA_HOME to a JDK 21 installation. The proof uses the existing debug Kotlin classes from futures and tools, Gson 2.11.0 and Kotlin stdlib 2.3.21 from the Gradle cache, plus Node with ES modules. It copies these inputs to ignored examples/local, compiles the Java adapter there and never invokes Gradle. Ensure the compiled classes match your source checkout. If rustc is present, install the GNU Windows toolchain or set RUST_TOOLCHAIN to a working rustup toolchain name.

```bash
bash scripts/check.sh
bash scripts/full-gate.sh
bash scripts/start.sh examples "${CLAVENT:-../claude-phone-master}"
```

The check script builds the server, runs blood check and blood lint in each package, tests the server and all three examples with blood test --engine vm, then calls every tool over stdio. It uses quick mutation samples and exercises 27 named regression faults with compare or fuzz. The last 16 are in scripts/faults.tsv. The full-gate script separately records and gates all three examples. Both scripts write logs under build/check.*. Rerunning the check refreshes example recordings. A changed source file requires review and a deliberate change to its SHA-256 in the manifest first.

## Workflow

1. Call guide and survey, for example `{"path":"engine/packages/plugin-guard"}`. Paths are relative to the source root, with forward slashes. A dot selects the root. The text heuristic looks for Kotlin, Rust, JS, MJS, CJS and TS declarations and risk markers. It can match comments and miss multiline declarations or methods. Hidden and common build/dependency directories are skipped. Choose small folders.
2. Call new_port with `{"unit":"discount","source":"pricing.rs","functions":["total"],"types":"rows -> f64"}`. Use plain identifiers. The server writes a package, JSONL dispatcher, marked Blood stubs, a case file and a manifest. Edit the original command array locally. Its first item is the executable. Other items are individual arguments. The working directory is the unit directory. Leave the pinned compiler and port command arrays intact.
3. Put one JSON object per line in cases.jsonl, with a declared function and any payload. For instance `{"function":"total","rows":[{"price":2.5,"note":"İş 😀"},{"price":null,"tags":[]}]}`. No SQL or database access is needed. The runner reads UTF-8 stdin until EOF and writes one JSON value per line in order. Diagnostics belong on stderr. Call record with `{"unit":"discount"}`. All remaining tools take that same shape. A valid run atomically replaces recording.json, binding exact answers to the source SHA-256, input digest and original command.
4. Implement the Blood functions and remove each PORT_STUB marker as its implementation lands. Call compare to rebuild and see the first three mismatches and total count. Arrays are ordered. Object key order is ignored. Use unique keys. Integer tokens are compared exactly within 64-bit ranges. Floating values default to f64 bit equality including signed zero. A positive manifest tolerance permits absolute error for floating comparisons and is printed on results. Use decimal strings for wide IDs. JSON has no native nonfinite values. Reserve `{"$float":"NaN"}`, `{"$float":"Infinity"}`, `{"$float":"-Infinity"}` and `{"$float":"-0"}` on both sides. Use explicit raw-bit strings if NaN payloads matter. The Node adapter also reserves `{"$undefined":true}` for undefined answers and top-level arguments. Normal null stays null.
5. Supply exactly one typed generator per function in manifest.json. Run fuzz to compare both implementations with the same deterministic inputs. Reports include the seed, number of cases per function and shortest failing input by UTF-8 byte count.
6. Run mutation to exercise small edits against recorded and generated answers. Run bench for two separate timings. Gate checks the compiler, source, recording, inputs, function coverage, generated stub markers and a fresh comparison, then runs all generators and the mutation check itself. Any refusal is an MCP tool error. Marker scanning is limited to top-level Blood files. Coverage uses declared function labels.
7. To use android_build, add a small @export wrapper, list its C symbol in package.blood and set the manifest jni hint to a matching JNI and Kotlin example. The examples expose a scalar calculation each. The tool builds libunit.so and unit.h for arm64 API 29. Compile the JNI glue separately in an Android host. No APK or device test is part of this proof. See [compiler notes](docs/COMPILER-NOTES.md).

## Generator format

The following fragment exercises a row calculation. Full examples live in each unit's manifest.

```json
{
  "seed": 1729,
  "samples": 300,
  "generators": [{
    "function": "total",
    "fields": {
      "rows": {
        "type": "list", "maxLength": 50, "thresholds": [12, 20],
        "item": {"type": "object", "fields": {
          "price": {"type": "nullable", "item": {"type": "f64", "min": 0.01, "max": 10000, "log": true}},
          "taxable": {"type": "bool"},
          "note": {"type": "string"}
        }}
      },
      "weights": {"type": "list", "like": "rows", "item": {"type": "int", "min": 1, "max": 9}}
    }
  }]
}
```

The seed range is 1 through 2147483646. The sample count is per function, from 300 through 3000. Each draw advances one shared deterministic stream. The order of generators, fields and functions matters. A list cycles through its minimum length, the next length, threshold neighbours and random lengths. Defaults are 0 and 64, with a maximum of 8192. A like reference must point to an earlier sibling array. The high and low types use like to generate candle bounds. The walk type uses the f64 range for the starting value, then mixes flat series, tiny changes and larger steps. A string draws from empty, Turkish, emoji, multiline and combining-mark examples. A choice selects from a values array. Use explicit recordings for additional domain-specific edges.

## Mutation policy

The implementation file is unit.blood. The server enumerates single-line edits up to the first test declaration. Text rules include comparison and arithmetic changes, integer and index offsets, changed constants, min/max swaps and dropping each term in a simple conjunction or disjunction. This heuristic can miss operations or match text outside expressions. A full score covers all candidates generated by these rules.

The mutation tool reports a quick sample across rule families. Its mutation_limit defaults to 4. The gate always examines the complete list regardless of that setting. The mutation_seconds budget defaults to 600 seconds. An incomplete pass returns an error with the number of outstanding changes. Individual processes remain bounded and a running comparison may finish after the deadline. Only compiled mutants count in the score denominator. The report lists noncompiling edits separately and refuses a run with no compiled mutants.

Each run reuses up to four disposable package directories for incremental builds. Mutants see the hand cases first. A difference or crash ends that mutant's check. The server runs the original once on the generated corpus and reuses the reference answers. Timings separate reference preparation, parallel builds and mutant runs including comparison.

Completed results are saved atomically in the workspace's ignored .mutation-cache directory. A later gate rechecks the baseline and reuses results whose inputs still match. The cache key includes the source digest, port files, compound edit ID, version output, build and runner argument arrays, generator definitions, seed, sample count, tolerance and actual input and answer bytes. List your adapter, original artifacts and any relevant dependencies in the manifest runner_files array using workspace-relative paths. Only listed runner files are hashed. An unlisted change to an external executable will not invalidate cached results unless it changes version output or answers. Keep the workspace and cache trusted. The gate re-evaluates equivalent explanations even for cached survivors.

Every surviving change blocks completion unless its exact reported ID appears in the manifest equivalent array with a reason beginning with `same behaviour because `. The ID is a digest of the line number and trimmed before/after text. Review the explanation manually. In the hash example an initializer is always overwritten before use. The score still includes this survivor. No score guarantees that a different defect would be caught.

## Errors, batching and timing

Return exceptions as a JSON object such as `{"error":"IllegalArgumentException"}`. When a runner crashes or loses lines, the server bisects the request and retries smaller segments, up to 128 failed segments. If too many cases fail, the error includes an isolated crashing input when available. An isolated crash produces `{"error":"RunnerCrash"}`. It can be recorded but cannot serve as a passing reference. Runners must be deterministic, restartable and free of external effects. Timeouts are hard failures.

Process timings include startup, transport and JSON. One discarded pass precedes five measured runs. For inner timings, both adapters must recognize a leading `{"$bench":1000}` control line, parse the subsequent ordinary cases once, warm up for 1000 passes, then return five lines of elapsed nanoseconds for 1000 passes each. This protocol is implemented for the three examples. It assumes synchronous calculations and includes dispatch, result construction and consumption, including expected exceptions. It excludes parsing, serialization and process startup. The server reports median and range per call over the recorded mix. PC results do not predict device performance.

## Examples and limits

- indicators covers EMA, Wilder RSI, MACD, ATR, extreme wick and four-hour trend. Use finite series and positive periods. Optional high and low arrays default to close plus or minus one. Empty wick windows produce a structured error. The C export computes RSI from gain and loss.
- hash covers pixel blocks, Hamming distance and similarity, excluding Bitmap scaling. Hash bits are unsigned decimal strings. The export computes distance.
- limits covers only sanitizeGuardLimits from repeat-guard.js, including default groups, floors, caps and warnings. The C export clamps the step limit. This experiment does not replace the app's guard.
- runner/Oracle.java calls the compiled Kotlin classes. runner/node.mjs invokes an exported JS function with an args array. runner/square.rs accepts exactly the compact shape `{"function":"square","n":-7}` and prints 49. Adapt these runners to each original's types.

Use only trusted, offline workspaces, tools and originals. The server has Env, Fs, Process, Clock and Stdio capabilities and no Net capability. It rejects traversal, alternate streams and links in tool paths. It never accepts a command in an MCP call. Manifest programs, native code, the compiler and descendants execute with your OS privileges. Blood capabilities do not sandbox them or enforce network or filesystem isolation on external executables. Use OS isolation for untrusted code. Avoid concurrent edits and filesystem aliases. Source hashing covers the named file, not dependencies or compiled bytecode. Review and refresh those separately.

The per-command timeout is 60 seconds, with a 45-second inner Clang limit. Windows process groups use kill-on-close jobs. Compiler capture is capped at 256 KiB. Runners discard stderr and reject stdout over 4 MiB. Input files, generated corpora and serialized recordings have a 64 MiB limit each. The server splits runner input on line boundaries at 3 MiB, allowing an individual case up to 4 MiB including its newline. Benchmark headers also occupy space. The server handles calls sequentially. Blood is pre-alpha. Only the Windows host and cross-build path above have been exercised.
