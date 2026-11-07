#![expect(
    clippy::panic_in_result_fn,
    reason = "CLI tests return setup errors and assert process behavior, including rstest-generated cases."
)]

use std::process::Command;

use rstest::rstest;

#[rstest]
#[case(&[], false, "Usage")]
#[case(&["--help"], true, "opcodes")]
#[case(&["--version"], true, env!("CARGO_PKG_VERSION"))]
#[case(&["opcodes", "--help"], true, "ffxiv_dx11.exe")]
#[case(&["opcode-snapshot", "--help"], true, "maintainers")]
#[case(&["opcode-compare", "--help"], true, "bundled code reference")]
#[case(&["opcode-inspect", "--help"], true, "unnamed capture candidates")]
#[case(&["opcode-inspect", "-c", "game.exe"], false, "--opcode")]
#[case(&["opcode-inspect", "-c", "game.exe", "--opcode", "65536"], false, "65536")]
#[case(&["opcode-compare"], false, "<CLIENT>")]
#[case(&["opcode-compare", "--baseline", "old.json"], false, "--baseline")]
#[case(&["opcodes"], false, "<CLIENT>")]
#[case(&["--client", "game.exe"], false, "--client")]
#[case(&["unknown-command"], false, "unknown-command")]
fn command_contract(
    #[case] arguments: &[&str],
    #[case] success: bool,
    #[case] expected: &str,
) -> std::io::Result<()> {
    let output = Command::new(env!("CARGO_BIN_EXE_rangbot-util"))
        .args(arguments)
        .output()?;
    assert_eq!(output.status.success(), success);
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(
        stdout.contains(expected) || stderr.contains(expected),
        "stdout: {stdout}\nstderr: {stderr}"
    );
    Ok(())
}

#[rstest]
#[case("opcodes")]
#[case("opcode-compare")]
#[case("opcode-snapshot")]
fn reports_unreadable_and_invalid_client_files(#[case] command: &str) -> std::io::Result<()> {
    let directory = tempfile::tempdir()?;
    let path = directory.path().join("client with spaces.exe");
    let missing = Command::new(env!("CARGO_BIN_EXE_rangbot-util"))
        .args([command, "-c"])
        .arg(&path)
        .output()?;
    assert!(!missing.status.success());
    assert!(missing.stdout.is_empty());
    assert!(String::from_utf8_lossy(&missing.stderr).contains("Cannot read"));

    std::fs::write(&path, b"not a PE executable")?;
    let invalid = Command::new(env!("CARGO_BIN_EXE_rangbot-util"))
        .args([command, "-c"])
        .arg(&path)
        .output()?;
    assert!(!invalid.status.success());
    assert!(invalid.stdout.is_empty());
    assert!(String::from_utf8_lossy(&invalid.stderr).contains("PE32+"));
    Ok(())
}
