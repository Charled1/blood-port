// Rust original for the JSONL protocol. Compile with rustc square.rs.
use std::io::{self, BufRead};
fn square(n: i32) -> i64 { i64::from(n).pow(2) }
fn main() {
    for line in io::stdin().lock().lines() {
        let line = line.unwrap();
        let n = line.strip_prefix(r#"{"function":"square","n":"#).unwrap()
            .strip_suffix('}').unwrap().parse().unwrap();
        println!("{}", square(n));
    }
}
