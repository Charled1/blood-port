# blood-port

An MCP server that checks code you move to [Blood](https://github.com/anomalyco/blood) against the original, and is itself written in Blood.

**It does not translate code.** You or your coding agent write the Blood version. blood-port runs the original and the port on the same inputs, compares the answers bit for bit, and refuses to say "finished" while anything differs.

It works with any original that can read JSON lines and answer in JSON lines. `runner/` has one for JavaScript and one for Kotlin and Java that call your functions by name, and a small sample for Rust.

## Why the gate can say no

A few passing cases prove little: the first version of this tool called five of six wrong ports finished. So the gate now also

- generates at least 300 cases for every function from a fixed seed, with both ends of each number range and short lists among them, and 3000 when the code takes text, built from the pieces you name;
- plants small faults in the port (`<` for `<=`, a number one higher or lower, another operator, a dropped condition, a missing line) and checks that the cases catch each one. A fault that survives blocks the gate until you add a better case, or write down why it changes nothing;
- names the lines and files where it had no fault to try, so you can check those by hand.

It is still testing, not proof. It knows the inputs it tried and the faults it can think of.

## Try it

It runs on **64-bit Windows, in Git Bash**, and on **x86-64 Linux**. Android libraries can be built on Windows only.

On Linux you need Clang 16 or later and Node. Then:

```bash
bash scripts/install-blood.sh   # Blood 0.0.24, into build/blood
bash scripts/build.sh
bash scripts/demo.sh
```

On Windows you need:

- [Blood 0.0.24](https://github.com/anomalyco/blood/releases), exactly this version
- Android NDK 28.2.13676358 (its Clang links the Windows programs, too): `sdkmanager "ndk;28.2.13676358"`
- MinGW-w64 with UCRT, for its import libraries: `winget install BrechtSanders.WinLibs.POSIX.UCRT`
- Node, for the demo

```bash
export BLOOD_HOME=/c/path/to/blood-0.0.24   # the folder with bin/blood.exe
export ANDROID_HOME=/c/path/to/Android/Sdk
bash scripts/build.sh
bash scripts/demo.sh
```

The demo checks the Blood version of [a small JavaScript function](demo/source/shipping.mjs). Change a number in `demo/work/shipping/unit.blood` and run it again to see it refused.

After changing blood-port itself, run `bash scripts/quick-check.sh`. GitHub runs the same checks on Linux and Windows for every pull request.

## Use it with your agent

Register a stdio server that runs this command. Both folders must exist, and neither may lie inside the other:

```json
{
  "mcpServers": {
    "blood-port": {
      "command": "C:/Program Files/Git/bin/bash.exe",
      "args": ["C:/path/to/blood-port/scripts/start.sh", "C:/path/to/ports", "C:/path/to/original/source"]
    }
  }
}
```

The server needs `BLOOD_HOME` and `ANDROID_HOME` in its environment. The source folder is only read.

| Tool | What it does |
|---|---|
| `survey` | Lists Kotlin, Rust and JavaScript files, their functions and what may make them hard to move. A text search, not a parser |
| `new_port` | Makes a folder for one unit, with stubs |
| `record` | Runs the original and keeps its answers |
| `compare` | Builds the port and shows where it differs |
| `fuzz` | Compares both on generated cases |
| `mutation` | A quick sample of planted faults |
| `gate` | All of the above, complete. Finished, or what is missing |
| `bench` | Times both, with and without process start |
| `android_build` | Builds an arm64 `.so` for Android 10 and later |
| `guide` | Short advice for the agent |

[Reference](docs/REFERENCE.md): manifest, generators, runner protocol, limits. [Compiler notes](docs/COMPILER-NOTES.md): what we ran into with Blood 0.0.24.

## Is Blood faster?

Not always. Calculation time only, per call, on one Windows PC:

| Unit | Original | Blood |
|---|---:|---:|
| Trading indicators, from Kotlin | 1,144 ns | 293 ns |
| Image hash, from Kotlin | 620 ns | 105 ns |
| Settings clean-up, from JavaScript | 2,728 ns | 3,597 ns |

Phones were not measured, and the Android libraries were built but not run on a device.

## Before you rely on it

- **Run it only on code you trust.** It starts the original, the compiler and the port with your rights. There is no sandbox.
- Blood is pre-alpha and changes often. Another compiler version is refused on purpose.

## Licence

[MPL-2.0](LICENSE). The Windows linking scripts come from [Marrow](https://github.com/Charled1/marrow), under the same licence.
