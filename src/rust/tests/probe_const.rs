#[test]
fn emit_probe_constant() {
    let probe = b"FAIR-bioHeaders R extendr lane probe \0 (Tools-R #28)";
    println!("ENGINE_B64={}", fair_bioheaders_tools::checksum::sha512_256_base64(probe));
}
