# Reference

How to start is in the [README](../README.md). This page has the details.

## The three larger examples

These scripts run on Windows only. `scripts/quick-check.sh` covers the rest without Clavent.

They check Blood versions of code from the open-source Android app [Clavent](https://github.com/Charled1/Clavent), and need a checkout of it that has been built once (`./gradlew :futures:compileDebugKotlin :tools:compileDebugKotlin`), JDK 21 and Node. Its source is not copied into this repository. Set CLAVENT to the checkout and JAVA_HOME to the JDK. Gson 2.11.0 and Kotlin stdlib 2.3.21 are taken from the Gradle cache. If the source file has changed since the ports were made, the gate refuses, as it should. If rustc is present, set RUST_TOOLCHAIN to a toolchain that works on your machine.

```bash
export CLAVENT=/c/path/to/Clavent
bash scripts/check.sh       # every tool, bad input, 27 planted faults
bash scripts/full-gate.sh   # the complete gate for all three
```

## Workflow

1. Call guide and survey, for example `{"path":"engine/packages/plugin-guard"}`. Paths are relative to the source root, with forward slashes. A dot selects the root. A text search finds functions in Kotlin, Rust, JS, MJS, CJS and TS files and what may make a file hard to move. It can miss multiline declarations or methods. A folder gets one line per file with the functions that others can call. Name a file instead to see all of its functions with their lines. Hidden and common build/dependency directories are skipped. Choose small folders.
2. Call new_port with `{"unit":"discount","source":"pricing.rs","functions":["total"],"types":"rows -> f64"}`. Use plain identifiers. The server writes a package, JSONL dispatcher, marked Blood stubs, a case file and a manifest. Edit the original command array locally. Its first item is the executable. Other items are individual arguments. The working directory is the unit directory. Leave the pinned compiler and port command arrays intact.
3. Put one JSON object per line in cases.jsonl, with a declared function and any payload. For instance `{"function":"total","rows":[{"price":2.5,"note":"İş 😀"},{"price":null,"tags":[]}]}`. No SQL or database access is needed. The runner reads UTF-8 stdin until EOF and writes one JSON value per line in order. Diagnostics belong on stderr. Call record with `{"unit":"discount"}`. All remaining tools take that same shape. A valid run atomically replaces recording.json, binding exact answers to the source SHA-256, input digest, original command and the content of the files it names, along with runner_files. If one of these changes, record again. A JavaScript original (.js, .mjs, .cjs) must name the source file, or an exact copy, in its command, normally as `["node","<runner>","<source>"]`. Otherwise every comparison is refused. If a runner of your own loads the source, add the source as one more argument. The gate then reminds you to check that runner. For other languages the server cannot tell which source a class or executable was built from, and the gate says so. List those files in runner_files, so that a rebuilt one is noticed.
4. Implement the Blood functions and remove each PORT_STUB marker as its implementation lands. Call compare to rebuild and see every compiler error, or else the total count and the three shortest inputs that differ, each with the place in the answer, such as `at $.hist[3] expected 1.5 actual 1.6`. Long inputs are cut in the report and kept whole in the unit's differences.jsonl, which goes away once nothing differs. Arrays are ordered. Object key order is ignored. Use unique keys. Integer tokens are compared exactly within 64-bit ranges. Floating values default to f64 bit equality including signed zero. A positive manifest tolerance permits absolute error for floating comparisons and is printed on results. Use decimal strings for wide IDs. JSON has no native nonfinite values. Reserve `{"$float":"NaN"}`, `{"$float":"Infinity"}`, `{"$float":"-Infinity"}` and `{"$float":"-0"}` on both sides. Use explicit raw-bit strings if NaN payloads matter. The Node adapter also reserves `{"$undefined":true}` for undefined answers and top-level arguments, `{"$map":[[key,value]]}` and `{"$set":[value]}` in their own order, and `{"$bigint":"12"}`. Typed arrays become arrays. A function or an object without readable fields, such as a RegExp, stops the run, because JSON would quietly turn it into nothing. Normal null stays null.
5. Supply exactly one typed generator per function in manifest.json. Run fuzz to compare both implementations with the same deterministic inputs. Reports include the seed, number of cases per function and shortest failing input by UTF-8 byte count.
6. Run mutation to exercise small edits against recorded and generated answers. Run bench for two separate timings. Gate checks the compiler, source, recording, inputs, function coverage, generated stub markers and a fresh comparison, then runs all generators and the mutation check itself. Any refusal is an MCP tool error. Marker scanning is limited to top-level Blood files. Coverage uses declared function labels.
7. To use android_build, add a small @export wrapper, list its C symbol in package.blood and set the manifest jni hint to a matching JNI and Kotlin example. The examples expose a scalar calculation each. The tool builds libunit.so and unit.h for arm64 API 29. Compile the JNI glue separately in an Android host. No APK or device test is part of this proof. See [compiler notes](COMPILER-NOTES.md).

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
          "note": {"type": "string", "parts": ["a", "İ", " ", "#", "\n"], "maxLength": 10}
        }}
      },
      "weights": {"type": "list", "like": "rows", "item": {"type": "int", "min": 1, "max": 9}}
    }
  }]
}
```

Unknown or misspelt settings are refused, here and in the rest of the manifest. The seed range is 1 through 2147483646. The sample count is per function, from 300 through 3000. Fewer than 30 different inputs are refused when a setting can give one value only, such as equal min and max. The report names such settings in any case. Each draw advances one shared deterministic stream. About a quarter of int and f64 draws take an end of the range, a neighbour of it, zero, one, or a value at or next to an entry of the optional `thresholds` list. Some f64 draws are whole numbers or halves. A limit on a calculated value, such as a product, still needs a recorded case of its own. The order of generators, fields and functions matters. A list cycles through its minimum length, the next length, threshold neighbours and random lengths. Defaults are 0 and 64, with a maximum of 8192. A like reference must point to an earlier sibling array. The high and low types use like to generate candle bounds. The walk type uses the f64 range for the starting value, then mixes flat series, tiny changes and larger steps. A string is put together from up to maxLength `parts`, 24 by default, at most 1024. Three texts in four use at most three of the parts that are signs, with ordinary letters and spaces between them, so name both kinds. A function with a string anywhere in its fields always gets 3000 cases. Without `parts` these are letters, digits, punctuation, quotes, spaces, line breaks, Turkish letters, an emoji and a combining mark. Name the pieces your code looks for, such as quotes, brackets or keywords, because a slip in handling them shows only when they meet. A string that can make fewer than 30 different texts is refused. A choice selects from a values array. Use explicit recordings for additional domain-specific edges.

## Mutation policy

The implementation file is unit.blood. The server enumerates single-line edits everywhere outside tests, comments, quoted text, `main` and `@export` functions, at each place where a rule fits. Text rules include comparison, arithmetic, bit and assignment operators, index offsets, true/false, min/max swaps and dropping each term in a simple conjunction or disjunction. Each line that is a whole statement is also taken out once, apart from `let` lines. If no case notices, the line is either not needed or not tested. A line the code cannot be built without is not counted. A number moves by one in its last digit. Next to a comparison it moves only to the side that the comparison edit leaves open, so a limit passes only with a case on each side of it. For `sum >= 5000` these are 5000 and 4999. This heuristic can miss operations or match text outside expressions. A full score covers all candidates generated by these rules.

The mutation tool reports a quick sample across rule families. Its mutation_limit defaults to 4. The gate always examines the complete list regardless of that setting. The mutation_seconds budget defaults to 600 seconds. An incomplete pass returns an error with the number of outstanding changes. Individual processes remain bounded and a running comparison may finish after the deadline. Only compiled mutants count in the score denominator. The report shows at most ten lines of code with surviving edits and gives the lines of the others and of noncompiling edits separately and refuses a run with no compiled mutants. A full run also names the lines where no fault could be tried and the other Blood files in the unit, which are never edited. They do not block the gate. Check them by hand.

Four edits are built and run at the same time, each in its own disposable package directory that the next edit reuses. Mutants see the hand cases first. A difference or crash ends that mutant's check. So does a run of more than five seconds plus ten times the port's own time, or 60 seconds, since an edit can make a loop endless. The server runs the original once on the generated corpus and reuses the reference answers.

Completed results are saved atomically in the workspace's ignored .mutation-cache directory. A later gate rechecks the baseline and reuses results that still hold. The cache key includes the source digest, port files, edit, version output, build and runner argument arrays and tolerance. A caught edit remembers the case that caught it, by its input and answer, and is tried again only if that case is gone or its answer changed. A crash is run once more to be sure. After it, or after a run without end, the edit remembers the whole suite instead, which still holds when cases are added at the end, so add new cases there. An edit that got through is tried again after any change to the cases. Files named in the original command are hashed. List your adapter, original artifacts and any relevant dependencies that the command does not name in the manifest runner_files array, using workspace-relative paths. A change in any other file, such as a module that the source imports, is not noticed unless it changes version output or answers. Keep the workspace and cache trusted. The gate re-evaluates equivalent explanations even for cached survivors.

Every surviving change blocks completion unless its reported ID, or the full digest it starts, appears in the manifest equivalent array with a reason beginning with `same behaviour because ` and at least six different words after it. The report repeats each reason, since only a person can judge it. The ID covers the edit and the text of the whole function around it, without comments. Lines added elsewhere keep an explanation. A change in the function itself asks for it again, with a new ID. IDs from earlier versions, made from the line number, still count. Review the explanation manually. In the hash example an initializer is always overwritten before use. The score still includes this survivor. No score guarantees that a different defect would be caught.

## Errors, batching and timing

Return exceptions as a JSON object such as `{"error":"IllegalArgumentException"}`. When a runner crashes or loses lines, the server bisects the request and retries smaller segments, up to 128 failed segments. If too many cases fail, the error includes an isolated crashing input when available. If nothing works on the first cases, it stops there. The failing case is run once more to show the start of what the program wrote to stderr. An isolated crash produces `{"error":"RunnerCrash"}`. It can be recorded beside answers that worked but cannot serve as a passing reference. Runners must be deterministic, restartable and free of external effects. Timeouts are hard failures.

Process timings include startup, transport and JSON. One discarded pass precedes five measured runs. For inner timings, both adapters must recognize a leading `{"$bench":1000}` control line, parse the subsequent ordinary cases once, warm up for 1000 passes, then return five lines of elapsed nanoseconds for 1000 passes each. This protocol is implemented for the three examples. It assumes synchronous calculations and includes dispatch, result construction and consumption, including expected exceptions. It excludes parsing, serialization and process startup. The server reports median and range per call over the recorded mix. PC results do not predict device performance.

## Kotlin and Java originals

runner/Jvm.java needs JDK 17 or later and no build step. Compile the original first, for example with Gradle or `kotlinc -include-runtime -d prices.jar Prices.kt`. Then name the classes to search:

```json
"original": ["java", "-cp", "../prices.jar", "C:/path/to/blood-port/runner/Jvm.java", "shop.Prices", "shop.TextKt"],
"runner_files": ["prices.jar"]
```

Separate several class path entries with `;` on Windows and `:` on Linux. Functions outside a class in Text.kt are in TextKt. If a class mentions Android types, add android.jar of the SDK. Only the names are needed, so the function itself must not call Android.

- A case is `{"function":"total","args":[...]}`. Arguments left out at the end take their Kotlin defaults. An extension function takes its receiver first. Private and internal functions work, too.
- Top-level functions, objects and companions need nothing else. For a function of a class, add its constructor properties as `"self":{"start":10}`. Every case starts from a new instance.
- Numbers must fit their type. Enums are their names, characters are texts, lists and arrays are arrays. A data class is an object with its properties. For a sealed or abstract type add the kind: `{"$type":"Circle","r":1.5}`. Answers carry `$type` in the same places.
- Maps and sets come back as `$map` and `$set` in their own order. A HashMap or HashSet has no order to rely on, so its entries are sorted as text. Maps and sets may also be given as an object and an array.
- ULong properties are decimal strings. An unsigned or value class argument, and an unsigned result outside a class, is refused, because Java sees only a plain number there.
- Nonfinite numbers, negative zero, BigInteger and undefined are written as for Node. An exception becomes `{"error":"IllegalArgumentException"}`. What the original prints goes to stderr.
- Suspend functions, lambdas and type parameters as arguments, and overloads that accept the same case are refused. Call them through a small function of your own.
- If an argument without a default follows one with a default, give both. A missing number there would be 0.
- Inner timings include the reflective call.

## Examples and limits

- indicators covers EMA, Wilder RSI, MACD, ATR, extreme wick and four-hour trend. Use finite series and positive periods. Optional high and low arrays default to close plus or minus one. Empty wick windows produce a structured error. The C export computes RSI from gain and loss.
- hash covers pixel blocks, Hamming distance and similarity, excluding Bitmap scaling. Hash bits are unsigned decimal strings. The export computes distance.
- limits covers only sanitizeGuardLimits from repeat-guard.js, including default groups, floors, caps and warnings. The C export clamps the step limit. This experiment does not replace the app's guard.
- runner/Jvm.java calls compiled Kotlin or Java functions by name. See below. runner/Oracle.java is the older adapter of the examples, written for these functions only. runner/node.mjs invokes an exported JS function with an args array. runner/square.rs accepts exactly the compact shape `{"function":"square","n":-7}` and prints 49. Adapt these runners to each original's types.

Use only trusted, offline workspaces, tools and originals. The server has Env, Fs, Process, Clock and Stdio capabilities and no Net capability. It rejects traversal, alternate streams and links in tool paths. It never accepts a command in an MCP call. Manifest programs, native code, the compiler and descendants execute with your OS privileges. Blood capabilities do not sandbox them or enforce network or filesystem isolation on external executables. Use OS isolation for untrusted code. Avoid concurrent edits and filesystem aliases. Source hashing covers the named file, not dependencies or compiled bytecode. Review and refresh those separately.

The per-command timeout is 60 seconds, with a 45-second inner Clang limit. Windows process groups use kill-on-close jobs. Compiler capture is capped at 256 KiB. Runners discard stderr, except when a failing case is run again, and reject stdout over 4 MiB. Input files, generated corpora and serialized recordings have a 64 MiB limit each. The server splits runner input on line boundaries at 3 MiB, allowing an individual case up to 4 MiB including its newline. Benchmark headers also occupy space. The server handles calls sequentially. Blood is pre-alpha. The server runs on Windows and x86-64 Linux. Only the Windows host has built Android libraries.
