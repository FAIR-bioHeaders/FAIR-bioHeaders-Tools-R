fn main() {
    // Capture rustc version at compile time for receipt evidence.
    let out = std::process::Command::new("rustc")
        .arg("--version")
        .output()
        .ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .unwrap_or_else(|| "unknown".to_string());
    println!("cargo:rustc-env=PROBE_RUSTC_VERSION={}", out.trim());
    let host = std::process::Command::new("rustc")
        .args(["-vV"])
        .output()
        .ok()
        .and_then(|o| String::from_utf8(o.stdout).ok())
        .unwrap_or_default();
    for line in host.lines() {
        if let Some(triple) = line.strip_prefix("host: ") {
            println!("cargo:rustc-env=PROBE_RUSTC_HOST={}", triple.trim());
        }
    }
}
