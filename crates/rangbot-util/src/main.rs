mod host_names;
mod opcode_output;
mod opcode_snapshot;
mod opcodes;
mod packet_signature;

use std::io::{self, Write};

use bytes::{BufMut, Bytes, BytesMut};
use camino::{Utf8Path, Utf8PathBuf};
use miette::{Context, IntoDiagnostic};
use usage_rs::{Args, Cli, Subcommands};

/// Maintenance tools for Rangbot.
#[derive(Cli)]
#[usage(bin = "rangbot-util", version, arg_required_else_help)]
struct CommandLine {
    #[usage(subcommand)]
    command: Command,
}

#[derive(Subcommands)]
enum Command {
    Opcodes(OpcodeArgs),
    /// Export a verified client's named packet reference as JSON for maintainers.
    OpcodeSnapshot(OpcodeArgs),
    /// Identify host packet opcodes using the bundled code reference.
    OpcodeCompare(OpcodeArgs),
    /// Inspect one opcode's code evidence, including unnamed capture candidates.
    OpcodeInspect(PacketArgs),
}

#[derive(Args)]
struct PacketArgs {
    /// Path to ffxiv_dx11.exe; the file is read without executing it.
    #[usage(short, value_hint = usage_rs::ValueHint::FilePath)]
    client: Utf8PathBuf,
    /// Decimal opcode, for example 276 for the Korean NpcSpawn candidate.
    #[usage(long)]
    opcode: u16,
}

/// Extract Zone server-to-client opcode case RVAs from a client executable.
#[derive(Args)]
struct OpcodeArgs {
    /// Path to ffxiv_dx11.exe; the file is read without executing it.
    #[usage(short, value_hint = usage_rs::ValueHint::FilePath)]
    client: Utf8PathBuf,
}

fn main() -> miette::Result<()> {
    let mut output = BytesMut::new().writer();
    let mut unresolved = 0;
    match CommandLine::parse().command {
        Command::Opcodes(args) => serde_json::to_writer_pretty(
            &mut output,
            &opcodes::extract(&read_client(&args.client)?)?.inventory(),
        )
        .into_diagnostic()?,
        Command::OpcodeSnapshot(args) => {
            let snapshot = opcode_snapshot::Snapshot::extract(&read_client(&args.client)?)?
                .into_reference()?;
            output
                .write_all(snapshot.to_json()?.as_bytes())
                .into_diagnostic()?;
        }
        Command::OpcodeCompare(args) => {
            let baseline = opcode_snapshot::Snapshot::bundled_reference()?;
            let candidate = opcode_snapshot::Snapshot::extract(&read_client(&args.client)?)?;
            let report = opcode_snapshot::compare(&baseline, &candidate)?;
            unresolved = report.unresolved_count;
            serde_json::to_writer_pretty(&mut output, &report).into_diagnostic()?;
        }
        Command::OpcodeInspect(args) => {
            let snapshot = opcode_snapshot::Snapshot::extract(&read_client(&args.client)?)?;
            serde_json::to_writer_pretty(&mut output, &snapshot.inspect(args.opcode)?)
                .into_diagnostic()?;
        }
    }
    output.write_all(b"\n").into_diagnostic()?;
    let output = output.into_inner().freeze();
    let result = io::stdout().lock().write_all(&output);
    finish_report(result, unresolved)
}

fn finish_report(result: io::Result<()>, unresolved: usize) -> miette::Result<()> {
    match result {
        Err(error) if error.kind() == io::ErrorKind::BrokenPipe => {}
        result => result
            .into_diagnostic()
            .wrap_err("Cannot write opcode report")?,
    }
    // A reader closing the pipe does not turn an unresolved comparison into success.
    if unresolved != 0 {
        miette::bail!("{unresolved} host packet correspondences remain unresolved");
    }
    Ok(())
}

fn read_client(path: &Utf8Path) -> miette::Result<Bytes> {
    std::fs::read(path)
        .map(Bytes::from)
        .into_diagnostic()
        .wrap_err_with(|| format!("Cannot read {path}"))
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "Tests return setup errors and assert process completion policy."
)]
mod tests {
    use std::io;

    use miette::miette;
    use rstest::rstest;

    use super::finish_report;

    #[rstest]
    #[case(false)]
    #[case(true)]
    fn unresolved_packets_fail_even_when_the_reader_closes_stdout(
        #[case] broken_pipe: bool,
    ) -> miette::Result<()> {
        let result = if broken_pipe {
            Err(io::Error::from(io::ErrorKind::BrokenPipe))
        } else {
            Ok(())
        };
        let error = finish_report(result, 1)
            .err()
            .ok_or_else(|| miette!("An unresolved comparison succeeded"))?;
        assert!(error.to_string().contains("remain unresolved"));
        Ok(())
    }

    #[test]
    fn complete_reports_can_ignore_a_closed_stdout_pipe() -> miette::Result<()> {
        finish_report(Err(io::Error::from(io::ErrorKind::BrokenPipe)), 0)
    }

    #[test]
    fn other_output_errors_remain_failures() -> miette::Result<()> {
        let error = finish_report(Err(io::Error::from(io::ErrorKind::PermissionDenied)), 0)
            .err()
            .ok_or_else(|| miette!("An output failure was ignored"))?;
        assert!(error.to_string().contains("Cannot write opcode report"));
        Ok(())
    }
}
