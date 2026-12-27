# Blood 0.0.24 on Windows

## Android target normalization

With a configured NDK, a minimal package can reproduce the API mismatch.

```blood
Package { name: "unit", caps: [], ffi: Ffi { symbols: ["probe"] } }
```

```blood
namespace unit;
@export("probe")
pub fn probe(x: i32) -> i32 { x }
```

```bash
unset BLOOD_CC LIB
blood build unit --emit cdylib --target aarch64-unknown-linux-android29 -o libunit.so
"$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-readelf" -n libunit.so
```

The build succeeds but the Android identification note begins with 1c 00 00 00 (28).
The target profile in this release normalizes arm64 Android to API 28. Even a
versioned triple is insufficient. For android_build the server supplies a
different BLOOD_CC to Blood. The small Blood driver in driver/main.blood
passes the argument vector to the NDK Clang after adjusting linux-android28
to linux-android29. This selects the API 29 link inputs. It leaves Blood's
own target profile at 28. The server checks the note and the proof script
independently inspects the ELF header, note (1d 00 00 00) and dynamic symbols.
The ordinary Windows linker path cannot serve as the Android compiler.

## Calling an export

Blood rejects a call from a normal helper to a service-free @export function
with a service_wiring diagnostic. This is an enforced language rule. Keep
the algorithm in a plain function and call it from both the CLI and a thin
export. List every symbol in the package's Ffi declaration.

## Numbers and borrowed JSON

Value.get_view returns a view. Use to_owned() to return a standalone value.
A clone of the view is still a view. Avoid arithmetic on JSON-encoded 64-bit
hashes through Number in JavaScript. Send decimal strings and decode as u64.
The limits example initially treated the reserved negative-zero tag as a
missing setting, which selected 60 instead of 10. Decode that tag before
applying fallback logic.
