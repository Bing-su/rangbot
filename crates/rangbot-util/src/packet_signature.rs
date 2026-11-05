use std::collections::{BTreeMap, BTreeSet};

use bytes::{BufMut, Bytes, BytesMut};
use iced_x86::{
    Decoder, DecoderOptions, FlowControl, Instruction, InstructionInfoFactory, MemorySize,
    Mnemonic, OpAccess, OpKind, Register,
};
use miette::{IntoDiagnostic, bail, miette};
use pelite::pe64::{Pe, PeFile};
use serde::{Deserialize, Serialize};

use crate::host_names::sha256;

#[derive(Clone, Debug, Deserialize, PartialEq, Eq, Serialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Signature {
    pub(crate) call_rvas: Vec<u32>,
    pub(crate) route_sha256: String,
    pub(crate) forwarded_bytes: Option<u32>,
    pub(crate) wrapper_sha256: Option<String>,
    pub(crate) processing_sha256: Vec<String>,
}

impl Signature {
    pub(crate) fn corresponds_to(&self, other: &Self) -> bool {
        self.route_sha256 == other.route_sha256
            && self.forwarded_bytes == other.forwarded_bytes
            && self.wrapper_sha256 == other.wrapper_sha256
            && self.processing_sha256 == other.processing_sha256
    }
}

pub(crate) struct CodeImage<'a> {
    image: &'a Bytes,
    pe: PeFile<'a>,
    functions: BTreeMap<u32, u32>,
    fingerprints: BTreeMap<(u32, u8), String>,
}

#[derive(Clone, Copy)]
enum PacketArgument {
    Unknown,
    Opcode,
}

impl PacketArgument {
    fn after(self, instruction: &Instruction) -> Self {
        let mut factory = InstructionInfoFactory::new();
        if !factory
            .info(instruction)
            .used_registers()
            .iter()
            .any(|register| {
                register.register().full_register() == Register::R8 && is_write(register.access())
            })
        {
            return self;
        }
        if instruction.mnemonic() == Mnemonic::Movzx
            && instruction.op1_kind() == OpKind::Memory
            && instruction.memory_base() == Register::RDI
            && instruction.memory_index() == Register::None
            && instruction.memory_displacement64() == 2
            && instruction.memory_size() == MemorySize::UInt16
        {
            return Self::Opcode;
        }
        Self::Unknown
    }
}

impl<'a> CodeImage<'a> {
    pub(crate) fn new(bytes: &'a Bytes) -> miette::Result<Self> {
        let pe = PeFile::from_bytes(bytes).into_diagnostic()?;
        let functions = pe
            .exception()
            .into_diagnostic()?
            .image()
            .iter()
            .map(|function| (function.BeginAddress, function.EndAddress))
            .collect();
        Ok(Self {
            image: bytes,
            pe,
            functions,
            fingerprints: BTreeMap::new(),
        })
    }

    fn bytes(&self, start: u32, end: u32) -> miette::Result<Bytes> {
        let length = end
            .checked_sub(start)
            .ok_or_else(|| miette!("Reversed code bounds"))?;
        let bytes = self
            .pe
            .derva_slice::<u8>(start, length as usize)
            .into_diagnostic()?;
        // PE views borrow this exact image, so sharing their storage needs no copy.
        Ok(self.image.slice_ref(bytes))
    }

    fn function_bytes(&self, rva: u32) -> miette::Result<Bytes> {
        let end = if let Some(end) = self.functions.get(&rva) {
            *end
        } else {
            // Leaf functions need no Windows unwind entry. Retain the entire region up to
            // the next recorded function, including padding/data, to avoid inventing a boundary.
            self.functions
                .range(rva..)
                .next()
                .map(|(&start, _)| start)
                .filter(|end| end.checked_sub(rva).is_some_and(|length| length <= 65536))
                .ok_or_else(|| miette!("No bounded leaf region at 0x{rva:08X}"))?
        };
        self.bytes(rva, end)
    }

    fn function_fingerprint(&mut self, rva: u32, depth: u8) -> miette::Result<String> {
        if let Some(fingerprint) = self.fingerprints.get(&(rva, depth)) {
            return Ok(fingerprint.clone());
        }
        let bytes = self.function_bytes(rva)?;
        let mut material = normalize(&bytes, rva)?;
        if depth > 0 {
            let tails: Vec<_> = Decoder::with_ip(64, &bytes, u64::from(rva), DecoderOptions::NONE)
                .into_iter()
                .filter(|instruction| {
                    instruction.flow_control() == FlowControl::UnconditionalBranch
                })
                .filter_map(|instruction| u32::try_from(instruction.near_branch_target()).ok())
                .filter(|target| {
                    *target < rva || u64::from(*target) >= u64::from(rva) + bytes.len() as u64
                })
                .collect();
            for tail in tails {
                material.push_str(&self.function_fingerprint(tail, depth - 1)?);
            }
        }
        let fingerprint = sha256(material.as_bytes());
        self.fingerprints.insert((rva, depth), fingerprint.clone());
        Ok(fingerprint)
    }

    pub(crate) fn signature(
        &mut self,
        start: u32,
        end: u32,
        opcode: u16,
    ) -> miette::Result<Signature> {
        let bytes = self.bytes(start, end)?;
        let mut decoder = Decoder::with_ip(64, &bytes, u64::from(start), DecoderOptions::NONE);
        let mut calls = Vec::new();
        let mut argument = PacketArgument::Unknown;
        let mut wrapper_argument = PacketArgument::Unknown;
        let mut route_end = start;
        while decoder.can_decode() {
            let instruction = decoder.decode();
            if instruction.is_invalid() {
                bail!("Invalid instruction in packet case");
            }
            route_end = u32::try_from(instruction.next_ip()).into_diagnostic()?;
            argument = argument.after(&instruction);
            if calls.is_empty() && instruction.flow_control() == FlowControl::Call {
                wrapper_argument = argument;
            }
            match instruction.flow_control() {
                FlowControl::Call => {
                    calls.push(u32::try_from(instruction.near_branch_target()).into_diagnostic()?)
                }
                FlowControl::UnconditionalBranch | FlowControl::Return => break,
                FlowControl::IndirectBranch
                | FlowControl::IndirectCall
                | FlowControl::Exception
                | FlowControl::Interrupt => {
                    bail!("Unsupported indirect or exceptional packet case flow");
                }
                _ => {}
            }
        }
        let (wrapper, processing) = calls
            .split_first()
            .ok_or_else(|| miette!("Packet case has no direct calls"))?;
        // Some packets, such as RSVData, call processing directly. When a wrapper
        // cannot be proven, retain its entire code instead of silently discarding it.
        let forwarded_bytes = self
            .function_bytes(*wrapper)
            .ok()
            .and_then(|bytes| forwarded_size(&bytes, *wrapper, opcode, wrapper_argument).ok());
        let wrapper_sha256 = forwarded_bytes
            .map(|_| wrapper_fingerprint(&self.function_bytes(*wrapper)?, *wrapper, opcode))
            .transpose()?;
        let processing = if forwarded_bytes.is_some() && !processing.is_empty() {
            processing
        } else {
            &calls
        };
        let processing_sha256 = processing
            .iter()
            .map(|&rva| self.function_fingerprint(rva, 4))
            .collect::<miette::Result<_>>()?;
        Ok(Signature {
            call_rvas: calls,
            route_sha256: normalize(&self.bytes(start, route_end)?, start)?,
            forwarded_bytes,
            wrapper_sha256,
            processing_sha256,
        })
    }
}

fn wrapper_fingerprint(bytes: &[u8], start: u32, opcode: u16) -> miette::Result<String> {
    let mut encoded = BytesMut::from(bytes);
    let mut decoder = Decoder::with_ip(64, bytes, u64::from(start), DecoderOptions::NONE);
    let mut instructions = Vec::new();
    while decoder.can_decode() {
        let position = decoder.position();
        let instruction = decoder.decode();
        instructions.push((
            position,
            instruction,
            decoder.get_constant_offsets(&instruction),
        ));
    }
    for (index, (position, instruction, constants)) in instructions.iter().enumerate() {
        let is_packet_argument = instruction.mnemonic() == Mnemonic::Mov
            && instruction.op0_register() == Register::R8D
            && instruction.op1_kind() == OpKind::Immediate32
            && instruction.immediate32() == u32::from(opcode);
        let compared_with_opcode = instructions.get(index + 1).is_some_and(|(_, next, _)| {
            next.mnemonic() == Mnemonic::Cmp
                && next.op0_register() == Register::R8W
                && next.op1_kind() == OpKind::Register
                && instruction.op0_kind() == OpKind::Register
                && next.op1_register().full_register() == instruction.op0_register().full_register()
        });
        // In the shared BattleTalk wrapper, mov eax,<opcode>; cmp r8w,ax selects
        // a byte count. Mask those selector constants, retaining its other behavior.
        if is_packet_argument
            || (compared_with_opcode
                && instruction.mnemonic() == Mnemonic::Mov
                && instruction.op1_kind() == OpKind::Immediate32)
        {
            clear(
                &mut encoded,
                position + constants.immediate_offset(),
                constants.immediate_size(),
            )?;
        }
    }
    normalize(&encoded, start)
}

fn normalize(bytes: &[u8], start: u32) -> miette::Result<String> {
    let mut normalized = BytesMut::new();
    let mut decoder = Decoder::with_ip(64, bytes, u64::from(start), DecoderOptions::NONE);
    while decoder.can_decode() {
        let offset = decoder.position();
        let instruction = decoder.decode();
        let mut encoded = BytesMut::from(
            bytes
                .get(offset..decoder.position())
                .ok_or_else(|| miette!("Invalid instruction bounds"))?,
        );
        let constants = decoder.get_constant_offsets(&instruction);
        if instruction.is_ip_rel_memory_operand() {
            clear(
                &mut encoded,
                constants.displacement_offset(),
                constants.displacement_size(),
            )?;
        }
        if matches!(
            instruction.op0_kind(),
            OpKind::NearBranch16 | OpKind::NearBranch32 | OpKind::NearBranch64
        ) {
            clear(
                &mut encoded,
                constants.immediate_offset(),
                constants.immediate_size(),
            )?;
            if instruction.flow_control() != FlowControl::Call {
                // Retain local branch topology; relocating a function does not change these offsets.
                let target = instruction.near_branch_target();
                let relative = target
                    .checked_sub(u64::from(start))
                    .filter(|offset| *offset < bytes.len() as u64);
                normalized.extend_from_slice(&relative.unwrap_or(u64::MAX).to_le_bytes());
            }
        }
        normalized.put_u8(u8::try_from(encoded.len()).into_diagnostic()?);
        normalized.extend_from_slice(&encoded);
    }
    Ok(sha256(&normalized))
}

fn clear(bytes: &mut [u8], offset: usize, size: usize) -> miette::Result<()> {
    bytes
        .get_mut(offset..offset + size)
        .ok_or_else(|| miette!("Invalid encoded operand bounds"))?
        .fill(0);
    Ok(())
}

#[derive(Clone, Default)]
struct SelectorState {
    registers: BTreeMap<Register, u64>,
    comparison: Option<(u64, u64)>,
    size: Option<u32>,
}

impl SelectorState {
    fn register(&self, register: Register) -> Option<u64> {
        let value = *self.registers.get(&register.full_register())?;
        Some((value >> register_shift(register)) & register_mask(register)?)
    }

    fn value(&self, instruction: &Instruction, operand: u32) -> Option<u64> {
        match instruction.op_kind(operand) {
            OpKind::Register => self.register(instruction.op_register(operand)),
            OpKind::Immediate8
            | OpKind::Immediate16
            | OpKind::Immediate32
            | OpKind::Immediate64
            | OpKind::Immediate8to16
            | OpKind::Immediate8to32
            | OpKind::Immediate8to64
            | OpKind::Immediate32to64 => Some(
                instruction.immediate(operand)
                    & register_mask(instruction.op0_register()).unwrap_or(u64::MAX),
            ),
            _ => None,
        }
    }
}

fn register_shift(register: Register) -> u32 {
    if matches!(
        register,
        Register::AH | Register::BH | Register::CH | Register::DH
    ) {
        8
    } else {
        0
    }
}

fn register_mask(register: Register) -> Option<u64> {
    match register.size() {
        1 => Some(0xff),
        2 => Some(0xffff),
        4 => Some(0xffff_ffff),
        8 => Some(u64::MAX),
        _ => None,
    }
}

fn is_write(access: OpAccess) -> bool {
    matches!(
        access,
        OpAccess::Write | OpAccess::CondWrite | OpAccess::ReadWrite | OpAccess::ReadCondWrite
    )
}

fn sign_extend_32(value: u64) -> Option<u64> {
    let lower = u32::try_from(value).ok()?;
    let signed = i32::from_le_bytes(lower.to_le_bytes());
    Some(u64::from_le_bytes(i64::from(signed).to_le_bytes()))
}

fn forwarded_size(
    bytes: &[u8],
    start: u32,
    opcode: u16,
    argument: PacketArgument,
) -> miette::Result<u32> {
    let instructions: BTreeMap<_, _> =
        Decoder::with_ip(64, bytes, u64::from(start), DecoderOptions::NONE)
            .into_iter()
            .map(|instruction| (instruction.ip(), instruction))
            .collect();
    let mut initial = SelectorState::default();
    if matches!(argument, PacketArgument::Opcode) {
        initial.registers.insert(Register::R8, u64::from(opcode));
    }
    let mut pending = vec![(u64::from(start), initial)];
    let mut sizes = BTreeSet::new();
    let mut work = 0;
    while let Some((address, mut state)) = pending.pop() {
        work += 1;
        if work > 4096 {
            bail!("Forwarding selector exceeds the bounded analysis budget");
        }
        let instruction = instructions
            .get(&address)
            .ok_or_else(|| miette!("Forwarding selector leaves its function"))?;
        match selector_step(instruction, &mut state, opcode)? {
            SelectorStep::Next(target) if instructions.contains_key(&target) => {
                pending.push((target, state))
            }
            SelectorStep::Next(_) | SelectorStep::Stop => {}
            SelectorStep::Fork(first, second) => {
                pending.push((first, state.clone()));
                pending.push((second, state));
            }
            SelectorStep::Forward(size) => {
                sizes.insert(size);
            }
        }
    }
    if sizes.len() != 1 {
        bail!("Forwarded size is missing or ambiguous for opcode 0x{opcode:04X}");
    }
    sizes
        .first()
        .copied()
        .ok_or_else(|| miette!("Missing forwarding size"))
}

enum SelectorStep {
    Next(u64),
    Fork(u64, u64),
    Forward(u32),
    Stop,
}

fn selector_step(
    instruction: &Instruction,
    state: &mut SelectorState,
    opcode: u16,
) -> miette::Result<SelectorStep> {
    if instruction.is_invalid() {
        bail!("Invalid forwarding selector instruction");
    }
    let next = instruction.next_ip();
    match instruction.flow_control() {
        FlowControl::Call | FlowControl::IndirectCall => {
            if let Some(size) = state.size.filter(|size| *size > 0)
                && instruction.flow_control() == FlowControl::Call
                && state.register(Register::R8) == Some(u64::from(opcode))
            {
                return Ok(SelectorStep::Forward(size));
            }
            // Windows x64 calls invalidate volatile values; do not reuse a stale argument slot.
            state.registers.retain(|register, _| {
                !matches!(
                    register,
                    Register::RAX
                        | Register::RCX
                        | Register::RDX
                        | Register::R8
                        | Register::R9
                        | Register::R10
                        | Register::R11
                )
            });
            state.comparison = None;
            state.size = None;
            Ok(SelectorStep::Next(next))
        }
        FlowControl::ConditionalBranch => {
            let target = instruction.near_branch_target();
            Ok(
                match branch_taken(instruction.mnemonic(), state.comparison) {
                    Some(true) => SelectorStep::Next(target),
                    Some(false) => SelectorStep::Next(next),
                    None => SelectorStep::Fork(target, next),
                },
            )
        }
        FlowControl::Return => Ok(SelectorStep::Stop),
        FlowControl::UnconditionalBranch => {
            Ok(SelectorStep::Next(instruction.near_branch_target()))
        }
        FlowControl::Next => {
            update_selector(state, instruction);
            Ok(SelectorStep::Next(next))
        }
        _ => {
            bail!("Unsupported forwarding selector control flow");
        }
    }
}

fn branch_taken(mnemonic: Mnemonic, comparison: Option<(u64, u64)>) -> Option<bool> {
    let (left, right) = comparison?;
    match mnemonic {
        Mnemonic::Je => Some(left == right),
        Mnemonic::Jne => Some(left != right),
        Mnemonic::Ja => Some(left > right),
        Mnemonic::Jae => Some(left >= right),
        Mnemonic::Jb => Some(left < right),
        Mnemonic::Jbe => Some(left <= right),
        _ => None,
    }
}

fn update_selector(state: &mut SelectorState, instruction: &Instruction) {
    let left = state.value(instruction, 0);
    let right = state.value(instruction, 1);
    let previous = state
        .registers
        .get(&instruction.op0_register().full_register())
        .copied();
    let result = match instruction.mnemonic() {
        Mnemonic::Mov | Mnemonic::Movzx => right,
        Mnemonic::Movsxd => right.and_then(sign_extend_32),
        Mnemonic::Add => left
            .zip(right)
            .map(|(left, right)| left.wrapping_add(right)),
        Mnemonic::Sub => left
            .zip(right)
            .map(|(left, right)| left.wrapping_sub(right)),
        _ => None,
    };
    if matches!(instruction.mnemonic(), Mnemonic::Cmp | Mnemonic::Sub) {
        state.comparison = left.zip(right);
    } else if instruction.rflags_modified() != 0 {
        state.comparison = None;
    }
    let mut factory = InstructionInfoFactory::new();
    let info = factory.info(instruction);
    // Stack movement and unmodelled memory writes invalidate the saved fifth argument.
    if info
        .used_memory()
        .iter()
        .any(|memory| is_write(memory.access()))
        || info.used_registers().iter().any(|register| {
            register.register().full_register() == Register::RSP && is_write(register.access())
        })
    {
        state.size = None;
    }
    for register in info.used_registers() {
        if is_write(register.access()) {
            state.registers.remove(&register.register().full_register());
        }
    }
    let result = result.and_then(|value| match instruction.op0_register().size() {
        8 => Some(value),
        4 => Some(value & 0xffff_ffff),
        1 | 2 => previous
            .zip(register_mask(instruction.op0_register()))
            .map(|(previous, mask)| {
                let shift = register_shift(instruction.op0_register());
                (previous & !(mask << shift)) | ((value & mask) << shift)
            }),
        _ => None,
    });
    if instruction.op0_kind() == OpKind::Register
        && let Some(value) = result
    {
        state
            .registers
            .insert(instruction.op0_register().full_register(), value);
    }
    // The observed Windows x64 forwarding wrapper passes byte count as its fifth argument.
    // For example, mov qword ptr [rsp+20h],40h forwards 64 bytes, not a decoded layout claim.
    if instruction.mnemonic() == Mnemonic::Mov
        && instruction.op0_kind() == OpKind::Memory
        && instruction.memory_base() == Register::RSP
        && instruction.memory_index() == Register::None
        && instruction.memory_displacement64() == 0x20
        && matches!(instruction.memory_size().size(), 4 | 8)
        && instruction.segment_prefix() == Register::None
    {
        state.size = right.and_then(|value| u32::try_from(value).ok());
    }
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "Tests return setup errors and assert code normalization behavior."
)]
mod tests {
    use bytes::Bytes;
    use miette::IntoDiagnostic;
    use rstest::rstest;

    use iced_x86::{Decoder, DecoderOptions, Mnemonic, Register};

    use super::{
        PacketArgument, SelectorState, branch_taken, forwarded_size, normalize, update_selector,
        wrapper_fingerprint,
    };

    fn hex(source: &str) -> miette::Result<Bytes> {
        source
            .split_whitespace()
            .map(|byte| u8::from_str_radix(byte, 16))
            .collect::<Result<_, _>>()
            .into_diagnostic()
    }

    #[rstest]
    #[case("44 0F B7 47 02", true)]
    #[case("44 0F B6 47 02", false)]
    #[case("44 0F B7 47 02 41 83 F8 01", true)]
    #[case("44 0F B7 47 02 41 B0 01", false)]
    fn opcode_arguments_require_a_word_load_and_survive_only_reads(
        #[case] code: &str,
        #[case] expected: bool,
    ) -> miette::Result<()> {
        let bytes = hex(code)?;
        let mut argument = PacketArgument::Unknown;
        for instruction in Decoder::new(64, &bytes, DecoderOptions::NONE) {
            argument = argument.after(&instruction);
        }
        assert_eq!(matches!(argument, PacketArgument::Opcode), expected);
        Ok(())
    }

    #[rstest]
    #[case("B8 FF FF FF FF 83 F8 FF")]
    #[case("B8 FF FF 00 00 66 83 F8 FF")]
    #[case("B8 00 12 00 00 80 FC 12")]
    fn comparisons_use_the_operand_width_and_correct_byte_register(
        #[case] code: &str,
    ) -> miette::Result<()> {
        let bytes = hex(code)?;
        let mut state = SelectorState::default();
        for instruction in Decoder::new(64, &bytes, DecoderOptions::NONE) {
            update_selector(&mut state, &instruction);
        }
        assert_eq!(branch_taken(Mnemonic::Je, state.comparison), Some(true));
        Ok(())
    }

    #[rstest]
    #[case("B8 FF FF FF FF 48 63 C8", Register::RCX, u64::MAX)]
    #[case("B8 34 12 00 00 B4 56", Register::RAX, 0x5634)]
    fn register_updates_follow_x86_sign_extension_and_high_byte_writes(
        #[case] code: &str,
        #[case] register: Register,
        #[case] expected: u64,
    ) -> miette::Result<()> {
        let bytes = hex(code)?;
        let mut state = SelectorState::default();
        for instruction in Decoder::new(64, &bytes, DecoderOptions::NONE) {
            update_selector(&mut state, &instruction);
        }
        assert_eq!(state.register(register), Some(expected));
        Ok(())
    }

    #[rstest]
    #[case("48 83 C4 08")]
    #[case("C6 44 24 20 01")]
    #[case("C6 44 24 21 01")]
    fn changed_or_partially_overwritten_stack_arguments_are_not_reused(
        #[case] change: &str,
    ) -> miette::Result<()> {
        let bytes = hex(&format!(
            "41 B8 65 00 00 00 48 C7 44 24 20 00 01 00 00 {change} E8 00 00 00 00 C3"
        ))?;
        let error = forwarded_size(&bytes, 0x1000, 101, PacketArgument::Unknown)
            .err()
            .ok_or_else(|| miette::miette!("A stale or partial stack argument was accepted"))?;
        assert!(error.to_string().contains("missing or ambiguous"));
        Ok(())
    }

    #[test]
    fn relocation_does_not_change_code_but_fields_and_constants_do() -> miette::Result<()> {
        let original = hex("48 8D 0D 11 22 33 44 E8 01 02 03 04 83 7A 10 05 C3")?;
        let relocated = hex("48 8D 0D 55 66 77 88 E8 05 06 07 08 83 7A 10 05 C3")?;
        let changed_offset = hex("48 8D 0D 55 66 77 88 E8 05 06 07 08 83 7A 14 05 C3")?;
        let changed_value = hex("48 8D 0D 55 66 77 88 E8 05 06 07 08 83 7A 10 06 C3")?;
        assert_eq!(
            normalize(&original, 0x1000)?,
            normalize(&relocated, 0x9000)?
        );
        assert_ne!(
            normalize(&original, 0x1000)?,
            normalize(&changed_offset, 0x9000)?
        );
        assert_ne!(
            normalize(&original, 0x1000)?,
            normalize(&changed_value, 0x9000)?
        );
        Ok(())
    }

    #[test]
    fn local_branch_topology_is_preserved() -> miette::Result<()> {
        assert_ne!(
            normalize(&hex("75 02 90 90 C3")?, 0x1000)?,
            normalize(&hex("75 01 90 90 C3")?, 0x1000)?
        );
        Ok(())
    }

    #[test]
    fn wrapper_opcode_changes_are_distinct_from_byte_count_changes() -> miette::Result<()> {
        let old = hex(
            "48 83 EC 38 4D 8B C8 48 C7 44 24 20 40 00 00 00 41 B8 A4 01 00 00 E8 00 00 00 00 48 83 C4 38 C3",
        )?;
        let new = hex(
            "48 83 EC 38 4D 8B C8 48 C7 44 24 20 40 00 00 00 41 B8 80 00 00 00 E8 01 02 03 04 48 83 C4 38 C3",
        )?;
        let changed = hex(
            "48 83 EC 38 4D 8B C8 48 C7 44 24 20 44 00 00 00 41 B8 80 00 00 00 E8 01 02 03 04 48 83 C4 38 C3",
        )?;
        assert_eq!(
            forwarded_size(&old, 0x1000, 0x1a4, PacketArgument::Unknown)?,
            64
        );
        assert_eq!(
            forwarded_size(&new, 0x9000, 0x80, PacketArgument::Unknown)?,
            64
        );
        assert_eq!(
            wrapper_fingerprint(&old, 0x1000, 0x1a4)?,
            wrapper_fingerprint(&new, 0x9000, 0x80)?
        );
        assert_ne!(
            wrapper_fingerprint(&old, 0x1000, 0x1a4)?,
            wrapper_fingerprint(&changed, 0x9000, 0x80)?
        );
        Ok(())
    }

    #[test]
    fn shared_wrapper_selects_a_different_byte_count_for_each_opcode() -> miette::Result<()> {
        let wrapper = hex(
            "48 83 EC 38 B8 A2 00 00 00 66 44 3B C0 74 1A B8 94 01 00 00 66 44 3B C0 75 1D
            48 C7 44 24 20 40 00 00 00 E8 00 00 00 00 C3
            48 C7 44 24 20 28 00 00 00 E8 00 00 00 00 C3",
        )?;
        assert_eq!(
            forwarded_size(&wrapper, 0x1000, 0xa2, PacketArgument::Opcode)?,
            40
        );
        assert_eq!(
            forwarded_size(&wrapper, 0x1000, 0x194, PacketArgument::Opcode)?,
            64
        );
        let error = forwarded_size(&wrapper, 0x1000, 0x381, PacketArgument::Opcode)
            .err()
            .ok_or_else(|| miette::miette!("Unexpected forwarding size"))?;
        assert!(error.to_string().contains("missing or ambiguous"));
        Ok(())
    }

    #[test]
    fn unknown_payload_pointer_is_not_assumed_to_be_an_opcode() -> miette::Result<()> {
        let code = hex("48 C7 44 24 20 40 00 00 00 E8 00 00 00 00 C3")?;
        let error = forwarded_size(&code, 0x1000, 101, PacketArgument::Unknown)
            .err()
            .ok_or_else(|| miette::miette!("A payload pointer was treated as an opcode"))?;
        assert!(error.to_string().contains("missing or ambiguous"));
        assert_eq!(
            forwarded_size(&code, 0x1000, 101, PacketArgument::Opcode)?,
            64
        );
        Ok(())
    }

    #[rstest]
    #[case("EB FE", "budget")]
    #[case("FF E0", "Unsupported")]
    #[case("C3", "missing or ambiguous")]
    fn unsupported_or_looping_selectors_do_not_invent_a_size(
        #[case] code: &str,
        #[case] expected: &str,
    ) -> miette::Result<()> {
        let error = forwarded_size(&hex(code)?, 0x1000, 101, PacketArgument::Unknown)
            .err()
            .ok_or_else(|| miette::miette!("Unexpected forwarding size"))?;
        assert!(error.to_string().contains(expected), "{error}");
        Ok(())
    }
}
