# blood-port

A local stdio MCP server written in Blood 0.0.24 for checking small, manually written ports. An agent or developer writes the implementation. The server surveys text, records the original program, runs the Blood implementation and checks observable answers. It performs no automatic translation. A passing gate covers the submitted cases only.

## Windows setup

Use Git Bash on x64 Windows, Blood 0.0.24 with its bundled MCP packages, Android NDK 28.2.13676358 and MinGW-w64 GCC with UCRT on PATH. Set BLOOD_HOME to the compiler directory and ANDROID_HOME to the SDK root. PORT_LINK selects the external linker cache. The defaults are in scripts/env.sh and scripts/windows-link.sh. Use a cache path without spaces. The CRT files and Windows linker script are adapted from the same owner's MPL-2.0 engine.

```bash
bash scripts/build.sh
mkdir -p work
bash scripts/start.sh work ../claude-phone-master
```

The first argument is an existing writable workspace. The second is a disjoint read-only source directory. Pass both to the launcher from the repository root. The launcher sets up the compiler, NDK and linker environment. It then runs build/blood-port.exe with the two absolute paths. Use stdin and stdout for MCP JSON-RPC only. No registration is performed.

For the examples, set CLAVENT if the checkout is elsewhere. Set JAVA_HOME to a JDK 21 installation. The proof uses the existing debug Kotlin classes from futures and tools, Gson 2.11.0 and Kotlin stdlib 2.3.21 from the Gradle cache, plus Node with ES modules. It copies these inputs to ignored examples/local, compiles the Java adapter there and never invokes Gradle. Ensure the compiled classes match your source checkout. If rustc is present, install the GNU Windows toolchain or set RUST_TOOLCHAIN to a working rustup toolchain name.

```bash
bash scripts/check.sh
bash scripts/start.sh examples "${CLAVENT:-../claude-phone-master}"
```

The check script builds the server, runs blood check and blood lint in each package, tests the server and all three examples with blood test --engine vm, then calls every tool over stdio. It writes logs, temporary mutants and ELF inspections under build/check.*. Rerunning the check refreshes example recordings. A changed source file requires review and a deliberate change to its SHA-256 in the manifest first.

## Workflow

1. Call guide and survey, for example `{"path":"engine/packages/plugin-guard"}`. Paths are relative to the source root, with forward slashes. A dot selects the root. The text heuristic looks for Kotlin, Rust, JS, MJS, CJS and TS declarations and risk markers. It can match comments and miss multiline declarations or methods. Hidden and common build/dependency directories are skipped. Choose small folders.
2. Call new_port with `{"unit":"discount","source":"pricing.rs","functions":["total"],"types":"rows -> f64"}`. Use plain identifiers. The server writes a package, JSONL dispatcher, marked Blood stubs, two case files and a manifest. Edit the original command array locally. Its first item is the executable. Other items are individual arguments. The working directory is the unit directory. Leave the pinned compiler and port command arrays intact.
3. Put one JSON object per line in cases.jsonl, with a declared function and any payload. For instance `{"function":"total","rows":[{"price":2.5,"note":"İş 😀"},{"price":null,"tags":[]}]}`. No SQL or database access is needed. The runner reads UTF-8 stdin until EOF and writes one JSON value per line in order. Diagnostics belong on stderr. Call record with `{"unit":"discount"}`. All remaining tools take that same shape. A valid run atomically replaces recording.json, binding exact answers to the source SHA-256, input digest and original command.
4. Implement the Blood functions and remove each PORT_STUB marker as its implementation lands. Call compare to rebuild and see the first three mismatches and total count. Arrays are ordered. Object key order is ignored. Use unique keys. Integer tokens are compared exactly within 64-bit ranges. Floating values default to f64 bit equality including signed zero. A positive manifest tolerance permits absolute error for floating comparisons and is printed on results. Use decimal strings for wide IDs. JSON has no native nonfinite values. Reserve `{"$float":"NaN"}`, `{"$float":"Infinity"}`, `{"$float":"-Infinity"}` and `{"$float":"-0"}` on both sides. Use explicit raw-bit strings if NaN payloads matter. The Node adapter also reserves `{"$undefined":true}` for undefined answers and top-level arguments. Normal null stays null.
5. Add one template per line to fuzz.jsonl, such as `{"function":"total","rows":[{"price":@int}]}`. Each template produces 20 cases using 0, 1, 8, 255 and a fixed sequence seeded with 1729. All occurrences in a case share one value. Use explicit recorded cases for domain-specific edges. fuzz runs both sides afresh. bench measures wall time for whole fresh processes including startup and JSON, one discarded run and five samples per side. Median and minimum/maximum are in microseconds. This is PC timing and cannot predict device performance or isolated function speed.
6. gate checks the compiler, source, recording, input, per-function coverage, generated stub markers and a fresh build and comparison. It reruns nonempty fuzz templates. Any refusal gives an MCP tool error. The marker check scans top-level Blood files. Coverage uses the declared function labels. A gate cannot establish completeness or detect a deliberately misleading runner.
7. To use android_build, add a small @export wrapper, list its C symbol in package.blood and set the manifest jni hint to a matching JNI and Kotlin example. The examples expose a scalar calculation each. The tool builds libunit.so and unit.h for arm64 API 29. Compile the JNI glue separately in an Android host. No APK or device test is part of this proof. See [compiler notes](docs/COMPILER-NOTES.md).

## Examples and limits

- indicators covers EMA, Wilder RSI, MACD, ATR, extreme wick and four-hour trend. Use finite series and positive periods. Optional high and low arrays default to close plus or minus one. Wick input must be nonempty. The C export computes RSI from gain and loss.
- hash covers pixel blocks, Hamming distance and similarity, excluding Bitmap scaling. Hash bits are unsigned decimal strings. The export computes distance.
- limits covers only sanitizeGuardLimits from repeat-guard.js, including default groups, floors, caps and warnings. The C export clamps the step limit. This experiment does not replace the app's guard.
- runner/Oracle.java calls the compiled Kotlin classes. runner/node.mjs invokes an exported JS function with an args array. runner/square.rs accepts exactly the compact shape `{"function":"square","n":-7}` and prints 49. Adapt these runners to each original's types.

Use only trusted, offline workspaces, tools and originals. The server has Env, Fs, Process, Clock and Stdio capabilities and no Net capability. It rejects traversal, alternate streams and links in tool paths. It never accepts a command in an MCP call. Manifest programs, native code, the compiler and descendants execute with your OS privileges. Blood capabilities do not sandbox them or enforce network or filesystem isolation on external executables. Use OS isolation for untrusted code. Avoid concurrent edits and filesystem aliases. Source hashing covers the named file, not dependencies or compiled bytecode. Review and refresh those separately.

The per-command timeout is 60 seconds, with a 45-second inner Clang limit. Windows process groups use kill-on-close jobs. Compiler capture is capped at 256 KiB. Runners discard stderr and reject stdout over 4 MiB. Input files and serialized recordings are limited to 4 MiB each, generated input to 1 MiB. The server handles calls sequentially. Blood is pre-alpha. Only the Windows host and cross-build path above have been exercised.
