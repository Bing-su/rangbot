use std::ops::Range;

use bytes::Bytes;
use iced_x86::{Code, Decoder, DecoderOptions, Instruction, Register};
use miette::{Context, IntoDiagnostic, bail, miette};
use pelite::pe64::{Pe, PeFile};

use crate::host_names::{self, HostNames};
use crate::opcode_output::{Client, Inventory, InventoryPacket};

// Locate the packet dispatcher, not an arbitrary switch elsewhere in the executable.
// Reference: gamous/FFXIVNetworkOpcodes signatures.json, ProcessZonePacketDown Global/CN.
const DISPATCHER: &str = "48 89 5C 24 ? 55 56 57 41 ? 41 ? 41 ? 41 ? 48 ? ? ? ? ? ? ? B8 ? ? ? ? E8 ? ? ? ? 48 ? ? 48 ? ? ? ? ? ? 48 ? ? 48 89 85 ? ? ? ? 45 0F B7 68 02";

#[derive(Debug, PartialEq, Eq)]
pub(crate) struct OpcodeCase {
    pub(crate) opcode: u16,
    pub(crate) case_rva: u32,
}

pub(crate) struct Report {
    pub(crate) client_sha256: String,
    pub(crate) dispatcher_rva: u32,
    pub(crate) dispatcher_end: u32,
    table_rva: u32,
    pub(crate) cases: Vec<OpcodeCase>,
    pub(crate) names: Option<HostNames>,
}

impl Report {
    pub(crate) fn inventory(&self) -> Inventory {
        Inventory {
            format_version: 1,
            kind: "opcode_inventory",
            client: Client::from(self),
            direction: "server_to_client",
            channel: "zone",
            dispatcher_rva: self.dispatcher_rva,
            table_rva: self.table_rva,
            packets: self
                .cases
                .iter()
                .map(|case| InventoryPacket {
                    opcode: case.opcode,
                    case_rva: case.case_rva,
                    name: self
                        .names
                        .as_ref()
                        .and_then(|names| names.packets.get(&case.opcode))
                        .cloned(),
                })
                .collect(),
        }
    }
}

pub(crate) fn extract(bytes: &Bytes) -> miette::Result<Report> {
    let pe = PeFile::from_bytes(bytes)
        .into_diagnostic()
        .wrap_err("Expected a valid PE32+ client executable")?;
    if pe.file_header().Machine != pelite::image::IMAGE_FILE_MACHINE_AMD64 {
        bail!("Expected an x86-64 client executable");
    }
    let pattern = pelite::pattern::parse(DISPATCHER).into_diagnostic()?;
    let mut matches = pe.scanner().matches_code(&pattern);
    let mut saved = [0];
    if !matches.next(&mut saved) {
        bail!("Zone packet dispatcher signature not found; this client layout is unsupported");
    }
    let dispatcher_rva = saved[0];
    if matches.next(&mut saved) {
        bail!("Zone packet dispatcher signature is ambiguous; refusing to choose a match");
    }
    let exceptions = pe
        .exception()
        .into_diagnostic()
        .wrap_err("Missing function bounds")?;
    let function = exceptions
        .functions()
        .find(|function| function.image().BeginAddress == dispatcher_rva)
        .ok_or_else(|| miette!("Dispatcher does not start at a recorded function boundary"))?;
    let bounds = dispatcher_rva..function.image().EndAddress;
    let code = function
        .bytes()
        .into_diagnostic()
        .wrap_err("Invalid dispatcher bounds")?;
    let instructions: Vec<_> =
        Decoder::with_ip(64, code, u64::from(bounds.start), DecoderOptions::NONE)
            .into_iter()
            .collect();
    let table = find_table(&instructions, &bounds)?;
    let entries = pe
        .derva_slice::<u32>(table.rva, table.count)
        .into_diagnostic()
        .wrap_err("Opcode jump table is truncated or unmapped")?;
    let cases = decode_cases(&table, entries, &bounds, &instructions)?;
    let client_sha256 = host_names::sha256(bytes);
    let names = host_names::for_client(&client_sha256)?;
    if let Some(names) = &names {
        for (opcode, name) in &names.packets {
            if !cases.iter().any(|case| case.opcode == *opcode) {
                bail!(
                    "Host packet {name} (0x{opcode:04X}) has no extracted case in the known client"
                );
            }
        }
    }
    Ok(Report {
        client_sha256,
        dispatcher_rva,
        dispatcher_end: bounds.end,
        table_rva: table.rva,
        cases,
        names,
    })
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "The optional real-client test returns setup errors and asserts all named correspondences."
)]
mod real_client_tests {
    use std::collections::BTreeMap;

    use bytes::{Bytes, BytesMut};
    use iced_x86::{Decoder, DecoderOptions, FlowControl, Mnemonic, OpKind, Register};
    use miette::{IntoDiagnostic, miette};
    use pelite::pe64::{Pe, PeFile};

    use super::{Report, extract, find_table};
    use crate::opcode_snapshot::{Snapshot, compare};

    fn patch_u32(pe: PeFile<'_>, bytes: &mut [u8], rva: u32, value: u32) -> miette::Result<()> {
        let offset = pe.rva_to_file_offset(rva).into_diagnostic()?;
        bytes
            .get_mut(offset..offset + 4)
            .ok_or_else(|| miette!("Patch is outside the synthetic client"))?
            .copy_from_slice(&value.to_le_bytes());
        Ok(())
    }

    fn rename_wrapper_opcode(
        pe: PeFile<'_>,
        patched: &mut [u8],
        case_rva: u32,
        old: u16,
        new: u16,
    ) -> miette::Result<()> {
        let case = pe.slice_bytes(case_rva).into_diagnostic()?;
        let call = Decoder::with_ip(64, case, u64::from(case_rva), DecoderOptions::NONE)
            .into_iter()
            .take(64)
            .find(|instruction| instruction.flow_control() == FlowControl::Call)
            .ok_or_else(|| miette!("Missing packet call"))?;
        let rva = u32::try_from(call.near_branch_target()).into_diagnostic()?;
        let exceptions = pe.exception().into_diagnostic()?;
        let Some(function) = exceptions
            .functions()
            .find(|function| function.image().BeginAddress == rva)
        else {
            return Ok(()); // RSVData calls a leaf processor directly and has no opcode argument wrapper.
        };
        let mut decoder = Decoder::with_ip(
            64,
            function.bytes().into_diagnostic()?,
            u64::from(rva),
            DecoderOptions::NONE,
        );
        let mut instructions = Vec::new();
        while decoder.can_decode() {
            let instruction = decoder.decode();
            instructions.push((instruction, decoder.get_constant_offsets(&instruction)));
        }
        for (index, (instruction, constants)) in instructions.iter().enumerate() {
            let selector = instructions.get(index + 1).is_some_and(|(next, _)| {
                next.mnemonic() == Mnemonic::Cmp && next.op0_register() == Register::R8W
            });
            if instruction.mnemonic() == Mnemonic::Mov
                && instruction.op1_kind() == OpKind::Immediate32
                && instruction.immediate32() == u32::from(old)
                && (instruction.op0_register() == Register::R8D || selector)
            {
                let immediate =
                    u32::try_from(instruction.ip() + constants.immediate_offset() as u64)
                        .into_diagnostic()?;
                patch_u32(pe, patched, immediate, u32::from(new))?;
            }
        }
        Ok(())
    }

    fn remap_host_packets(
        bytes: &Bytes,
        inventory: &Report,
    ) -> miette::Result<(Bytes, BTreeMap<String, u16>)> {
        let pe = PeFile::from_bytes(bytes).into_diagnostic()?;
        let body = pe
            .derva_slice::<u8>(
                inventory.dispatcher_rva,
                (inventory.dispatcher_end - inventory.dispatcher_rva) as usize,
            )
            .into_diagnostic()?;
        let instructions: Vec<_> = Decoder::with_ip(
            64,
            body,
            u64::from(inventory.dispatcher_rva),
            DecoderOptions::NONE,
        )
        .into_iter()
        .collect();
        let table = find_table(
            &instructions,
            &(inventory.dispatcher_rva..inventory.dispatcher_end),
        )?;
        let entries = pe
            .derva_slice::<u32>(table.rva, table.count)
            .into_diagnostic()?;
        let mut free = entries
            .iter()
            .zip(table.first_opcode..)
            .filter_map(|(&target, opcode)| (target == table.default_rva).then_some(opcode));
        let names = &inventory
            .names
            .as_ref()
            .ok_or_else(|| miette!("The real-client test requires a registered named baseline"))?
            .packets;
        let mut patched = BytesMut::from(bytes.as_ref());
        let mut expected = BTreeMap::new();
        for case in &inventory.cases {
            let Some(name) = names.get(&case.opcode) else {
                continue;
            };
            let new = free
                .next()
                .ok_or_else(|| miette!("Not enough unused opcode slots"))?;
            let old_entry = table.rva + u32::from(case.opcode - table.first_opcode) * 4;
            let new_entry = table.rva + u32::from(new - table.first_opcode) * 4;
            patch_u32(pe, &mut patched, old_entry, table.default_rva)?;
            patch_u32(pe, &mut patched, new_entry, case.case_rva)?;
            rename_wrapper_opcode(pe, &mut patched, case.case_rva, case.opcode, new)?;
            expected.insert(name.clone(), new);
        }
        Ok((patched.freeze(), expected))
    }

    #[test]
    #[ignore = "Set RANGBOT_TEST_CLIENT to a registered client; only an in-memory copy is patched, never executed."]
    fn all_named_packets_match_after_real_opcode_and_wrapper_constants_are_remapped()
    -> miette::Result<()> {
        let path = std::env::var_os("RANGBOT_TEST_CLIENT")
            .ok_or_else(|| miette!("Set RANGBOT_TEST_CLIENT"))?;
        let bytes = Bytes::from(std::fs::read(path).into_diagnostic()?);
        let baseline = Snapshot::bundled_reference()?;
        let (patched, expected) = remap_host_packets(&bytes, &extract(&bytes)?)?;
        assert_eq!(expected.len(), 21);
        let candidate = Snapshot::extract(&patched)?;
        let report = compare(&baseline, &candidate)?;
        assert_eq!(report.unresolved_count, 0);
        let report = serde_json::to_value(report).into_diagnostic()?;
        let packets = report["packets"]
            .as_array()
            .ok_or_else(|| miette!("Missing packets"))?;
        assert_eq!(packets.len(), 21);
        for (name, opcode) in expected {
            let row = packets
                .iter()
                .find(|packet| packet["name"] == name)
                .ok_or_else(|| miette!("Missing {name}"))?;
            assert_eq!(row["status"], "matched");
            assert_eq!(row["candidates"][0]["opcode"], opcode);
        }
        println!("{report}");
        Ok(())
    }
}

#[derive(Debug)]
struct JumpTable {
    rva: u32,
    first_opcode: u16,
    count: usize,
    default_rva: u32,
}

fn find_table(instructions: &[Instruction], bounds: &Range<u32>) -> miette::Result<JumpTable> {
    let mut tables = instructions
        .windows(9)
        .filter_map(|window| table_from_instructions(window, bounds));
    let table = tables
        .next()
        .ok_or_else(|| miette!("Unsupported opcode dispatch; expected a guarded RVA jump table"))?;
    if tables.next().is_some() {
        bail!("Multiple opcode jump tables found; refusing ambiguous extraction");
    }
    Ok(table)
}

fn table_from_instructions(instructions: &[Instruction], bounds: &Range<u32>) -> Option<JumpTable> {
    let [
        normalize,
        preserve,
        limit,
        guard,
        base,
        index,
        load,
        relocate,
        jump,
    ] = instructions
    else {
        return None;
    };
    // shortcut: support this verified register allocation only; add other forms with client evidence.
    // For example, add r13d,-101 makes table index zero represent opcode 101.
    if normalize.code() != Code::Add_rm32_imm8
        || normalize.op0_register() != Register::R13D
        || preserve.code() != Code::Mov_r64_rm64
        || preserve.op0_register() != Register::RDI
        || preserve.op1_register() != Register::R12
        || limit.code() != Code::Cmp_rm32_imm32
        || limit.op0_register() != Register::R13D
        || guard.code() != Code::Ja_rel32_64
        || base.code() != Code::Lea_r64_m
        || base.op0_register() != Register::RDX
        || !base.is_ip_rel_memory_operand()
        || base.ip_rel_memory_address() != 0
        || index.code() != Code::Movsxd_r64_rm32
        || index.op0_register() != Register::RAX
        || index.op1_register() != Register::R13D
        || load.code() != Code::Mov_r32_rm32
        || load.op0_register() != Register::ECX
        || load.memory_base() != Register::RDX
        || load.memory_index() != Register::RAX
        || load.memory_index_scale() != 4
        || relocate.code() != Code::Add_r64_rm64
        || relocate.op0_register() != Register::RCX
        || relocate.op1_register() != Register::RDX
        || jump.code() != Code::Jmp_rm64
        || jump.op0_register() != Register::RCX
    {
        return None;
    }
    let first_opcode = u16::try_from(-normalize.immediate8to32()).ok()?;
    let last_index = u16::try_from(limit.immediate32()).ok()?;
    first_opcode.checked_add(last_index)?;
    let default_rva = u32::try_from(guard.near_branch_target()).ok()?;
    if !bounds.contains(&default_rva) {
        return None;
    }
    Some(JumpTable {
        rva: u32::try_from(load.memory_displacement64()).ok()?,
        first_opcode,
        count: usize::from(last_index) + 1,
        default_rva,
    })
}

fn decode_cases(
    table: &JumpTable,
    entries: &[u32],
    bounds: &Range<u32>,
    instructions: &[Instruction],
) -> miette::Result<Vec<OpcodeCase>> {
    if entries.len() != table.count {
        bail!("Opcode jump table length disagrees with its range guard");
    }
    let mut cases = Vec::new();
    for (index, &case_rva) in entries.iter().enumerate() {
        if !bounds.contains(&case_rva) {
            bail!("Opcode jump table target 0x{case_rva:08X} is outside the dispatcher");
        }
        let target = instructions
            .binary_search_by_key(&u64::from(case_rva), Instruction::ip)
            .ok()
            .and_then(|index| instructions.get(index));
        if !target.is_some_and(|instruction| !instruction.is_invalid()) {
            bail!("Opcode target 0x{case_rva:08X} is not a decoded instruction boundary");
        }
        if case_rva == table.default_rva {
            continue;
        }
        let opcode = u16::try_from(index)
            .ok()
            .and_then(|index| table.first_opcode.checked_add(index))
            .ok_or_else(|| miette!("Opcode exceeds the 16-bit protocol range"))?;
        cases.push(OpcodeCase { opcode, case_rva });
    }
    if cases.is_empty() {
        bail!("Opcode jump table contains no non-default cases");
    }
    Ok(cases)
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "Tests return setup errors and use assertions to describe behavior failures."
)]
mod tests {
    use std::collections::BTreeMap;

    use crate::host_names::HostNames;
    use bytes::{Bytes, BytesMut};
    use miette::{IntoDiagnostic, miette};
    use rstest::rstest;

    use super::extract;

    fn put(bytes: &mut [u8], offset: usize, value: &[u8]) -> miette::Result<()> {
        bytes
            .get_mut(offset..offset + value.len())
            .ok_or_else(|| miette!("Synthetic fixture write is out of bounds"))?
            .copy_from_slice(value);
        Ok(())
    }

    fn hex(value: &str) -> miette::Result<Bytes> {
        value
            .split_whitespace()
            .map(|byte| u8::from_str_radix(byte, 16))
            .collect::<Result<_, _>>()
            .into_diagnostic()
    }

    fn client_fixture() -> miette::Result<BytesMut> {
        // A synthetic PE keeps malformed-file tests independent of an installed game.
        let mut bytes = BytesMut::zeroed(0x600);
        put(&mut bytes, 0, b"MZ")?;
        put(&mut bytes, 0x3c, &0x80u32.to_le_bytes())?;
        put(&mut bytes, 0x80, b"PE\0\0")?;
        put(&mut bytes, 0x84, &0x8664u16.to_le_bytes())?;
        put(&mut bytes, 0x86, &1u16.to_le_bytes())?;
        put(&mut bytes, 0x94, &0xf0u16.to_le_bytes())?;
        put(&mut bytes, 0x98, &0x20bu16.to_le_bytes())?;
        put(&mut bytes, 0x9c, &0x400u32.to_le_bytes())?;
        put(&mut bytes, 0xac, &0x1000u32.to_le_bytes())?;
        put(&mut bytes, 0xb0, &0x140000000u64.to_le_bytes())?;
        put(&mut bytes, 0xb8, &0x1000u32.to_le_bytes())?;
        put(&mut bytes, 0xbc, &0x200u32.to_le_bytes())?;
        put(&mut bytes, 0xd0, &0x2000u32.to_le_bytes())?;
        put(&mut bytes, 0xd4, &0x200u32.to_le_bytes())?;
        put(&mut bytes, 0x104, &16u32.to_le_bytes())?;
        put(&mut bytes, 0x120, &0x1200u32.to_le_bytes())?;
        put(&mut bytes, 0x124, &12u32.to_le_bytes())?;
        put(&mut bytes, 0x188, b".text\0\0\0")?;
        put(&mut bytes, 0x190, &0x400u32.to_le_bytes())?;
        put(&mut bytes, 0x194, &0x1000u32.to_le_bytes())?;
        put(&mut bytes, 0x198, &0x400u32.to_le_bytes())?;
        put(&mut bytes, 0x19c, &0x200u32.to_le_bytes())?;
        put(&mut bytes, 0x1ac, &0x60000020u32.to_le_bytes())?;
        put(&mut bytes, 0x200, &[0x90; 0x100])?;
        let prologue = hex("48 89 5C 24 20 55 56 57 41 54 41 55 41 56 41 57
            48 8D AC 24 90 C4 FF FF B8 70 3C 00 00 E8 00 00 00 00
            48 2B E0 48 8B 05 00 00 00 00 48 33 C4 48 89 85 60 3B 00 00
            45 0F B7 68 02")?;
        put(&mut bytes, 0x200, &prologue)?;
        // Three table slots, starting at opcode 101; the middle slot is default.
        put(
            &mut bytes,
            0x240,
            &hex("41 83 C5 9B 49 8B FC 41 81 FD 02 00 00 00
            0F 87 6C 00 00 00 48 8D 15 A5 EF FF FF 49 63 C5
            8B 8C 82 00 11 00 00 48 03 CA FF E1")?,
        )?;
        put(
            &mut bytes,
            0x300,
            &hex("C0 10 00 00 C0 10 00 00 C8 10 00 00")?,
        )?;
        put(&mut bytes, 0x400, &0x1000u32.to_le_bytes())?;
        put(&mut bytes, 0x404, &0x1100u32.to_le_bytes())?;
        Ok(bytes)
    }

    #[test]
    fn extracts_real_opcode_numbers_and_excludes_default_slots() -> miette::Result<()> {
        let report = extract(&client_fixture()?.freeze())?;
        assert_eq!(report.dispatcher_rva, 0x1000);
        assert_eq!(report.table_rva, 0x1100);
        assert_eq!(
            report.cases,
            [super::OpcodeCase {
                opcode: 103,
                case_rva: 0x10c8
            }]
        );
        let output = serde_json::to_value(report.inventory()).into_diagnostic()?;
        assert_eq!(output["format_version"], 1);
        assert_eq!(output["kind"], "opcode_inventory");
        assert!(output["client"]["region"].is_null());
        assert_eq!(
            output["packets"],
            serde_json::json!([{
                "opcode": 103, "case_rva": 0x10c8, "name": null
            }])
        );
        Ok(())
    }

    #[test]
    fn names_are_attached_to_opcodes_not_shared_case_addresses() -> miette::Result<()> {
        let mut report = extract(&client_fixture()?.freeze())?;
        report.cases.push(super::OpcodeCase {
            opcode: 104,
            case_rva: 0x10c8,
        });
        report.names = Some(HostNames {
            region: "Korean".into(),
            build: "test".into(),
            profile_sha256: "fixture".into(),
            packets: BTreeMap::from([(103, "ActorCast".into())]),
        });
        let output = serde_json::to_value(report.inventory()).into_diagnostic()?;
        assert_eq!(output["client"]["region"], "Korean");
        assert_eq!(output["client"]["build"], "test");
        assert_eq!(output["client"]["profile_sha256"], "fixture");
        assert_eq!(
            output["packets"],
            serde_json::json!([
                {"opcode": 103, "case_rva": 0x10c8, "name": "ActorCast"},
                {"opcode": 104, "case_rva": 0x10c8, "name": null}
            ])
        );
        Ok(())
    }

    #[rstest]
    #[case(0x200, 0, "signature not found")]
    #[case(0x24f, 0x85, "Unsupported opcode dispatch")]
    #[case(0x302, 0xff, "outside the dispatcher")]
    #[case(0x300, 0x41, "instruction boundary")]
    #[case(0x263, 0xff, "truncated or unmapped")]
    #[case(0x84, 0xaa, "x86-64")]
    #[case(0x308, 0xc0, "no non-default cases")]
    #[case(0x400, 0x04, "function boundary")]
    fn rejects_unsupported_or_corrupt_clients(
        #[case] offset: usize,
        #[case] replacement: u8,
        #[case] message: &str,
    ) -> miette::Result<()> {
        let mut bytes = client_fixture()?;
        put(&mut bytes, offset, &[replacement])?;
        let error = extract(&bytes.freeze())
            .err()
            .ok_or_else(|| miette!("Expected rejection"))?;
        assert!(format!("{error:?}").contains(message), "{error:?}");
        Ok(())
    }

    #[test]
    fn rejects_ambiguous_dispatchers() -> miette::Result<()> {
        let mut bytes = client_fixture()?;
        let duplicate = Bytes::copy_from_slice(
            bytes
                .get(0x200..0x23b)
                .ok_or_else(|| miette!("Missing prologue"))?,
        );
        put(&mut bytes, 0x480, &duplicate)?;
        let error = extract(&bytes.freeze())
            .err()
            .ok_or_else(|| miette!("Expected rejection"))?;
        assert!(error.to_string().contains("ambiguous"));
        Ok(())
    }

    #[rstest]
    #[case(&[])]
    #[case(b"not an executable")]
    fn rejects_non_pe_input(#[case] bytes: &[u8]) {
        assert!(extract(&Bytes::copy_from_slice(bytes)).is_err());
    }
}
