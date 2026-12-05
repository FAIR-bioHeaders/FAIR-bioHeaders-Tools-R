//! Engine digest vs `openssl dgst -sha512-256` (an independent C
//! implementation), including exact bytes (NUL, high bytes) and 1 MB+.
use std::io::Write;

fn openssl_hex(data: &[u8]) -> String {
    let mut child = std::process::Command::new("openssl")
        .args(["dgst", "-sha512-256", "-r"])
        .stdin(std::process::Stdio::piped())
        .stdout(std::process::Stdio::piped())
        .spawn()
        .expect("openssl");
    child.stdin.as_mut().unwrap().write_all(data).unwrap();
    let out = child.wait_with_output().unwrap();
    String::from_utf8_lossy(&out.stdout)[..64].to_string()
}

fn engine_hex(data: &[u8]) -> String {
    let b64 = fair_bioheaders_tools::checksum::sha512_256_base64(data);
    data_encoding::HEXLOWER.encode(&data_encoding::BASE64.decode(b64.as_bytes()).unwrap())
}

#[test]
fn matches_openssl() {
    let mut big = Vec::with_capacity(1_000_003);
    for i in 0..1_000_003 {
        big.push((i % 256) as u8);
    }
    let samples: Vec<&[u8]> = vec![
        b"",
        b"abc",
        b"\x00",
        b"the quick brown fox jumps over the lazy dog",
        &[0x80u8, 0x81, 0xff, 0x00, 0x41],
        &big,
    ];
    for sample in samples {
        assert_eq!(engine_hex(sample), openssl_hex(sample), "len {}", sample.len());
    }
}
