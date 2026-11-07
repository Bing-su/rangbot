use std::collections::BTreeSet;

use bytes::Bytes;
use miette::{IntoDiagnostic, bail, miette};
use serde::{Deserialize, Serialize};

use crate::opcode_output::Client;
use crate::opcodes;
use crate::packet_signature::{CodeImage, Signature};

const NORMALIZATION: &str = "x86-64-case-callees-forwarded-size-v1";

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Snapshot {
    format_version: u32,
    kind: SnapshotKind,
    normalization: String,
    client: Client,
    packets: Vec<Packet>,
}

#[derive(Clone, Deserialize, Serialize)]
enum SnapshotKind {
    #[serde(rename = "opcode_snapshot")]
    Snapshot,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Packet {
    opcode: u16,
    case_rva: u32,
    name: Option<String>,
    signature: Option<Signature>,
    unavailable: Option<String>,
}

#[derive(Serialize)]
pub(crate) struct Inspection {
    format_version: u32,
    kind: &'static str,
    normalization: String,
    client: Client,
    packet: Packet,
}

impl Snapshot {
    pub(crate) fn inspect(self, opcode: u16) -> miette::Result<Inspection> {
        let packet = self
            .packets
            .into_iter()
            .find(|packet| packet.opcode == opcode)
            .ok_or_else(|| miette!("Opcode {opcode} has no extracted case"))?;
        Ok(Inspection {
            format_version: 1,
            kind: "opcode_inspection",
            normalization: self.normalization,
            client: self.client,
            packet,
        })
    }

    pub(crate) fn bundled_reference() -> miette::Result<Self> {
        Self::parse(include_str!("../data/opcode-reference.json"))?.into_reference()
    }

    pub(crate) fn into_reference(mut self) -> miette::Result<Self> {
        self.packets.retain(|packet| packet.name.is_some());
        if self.packets.is_empty() {
            bail!("No verified packet names are available for a reference export");
        }
        if self.packets.iter().any(|packet| packet.signature.is_none()) {
            bail!(
                "A named packet is missing its code signature; cannot export an incomplete reference"
            );
        }
        self.validate()?;
        Ok(self)
    }

    pub(crate) fn extract(bytes: &Bytes) -> miette::Result<Self> {
        let inventory = opcodes::extract(bytes)?;
        let mut image = CodeImage::new(bytes)?;
        let starts: BTreeSet<_> = inventory.cases.iter().map(|case| case.case_rva).collect();
        let mut packets = Vec::new();
        for case in &inventory.cases {
            let end = starts
                .range((
                    std::ops::Bound::Excluded(case.case_rva),
                    std::ops::Bound::Unbounded,
                ))
                .next()
                .copied()
                .unwrap_or(inventory.dispatcher_end);
            let result = image.signature(case.case_rva, end, case.opcode);
            let (signature, unavailable) = match result {
                Ok(signature) => (Some(signature), None),
                Err(error) => (None, Some(error.to_string())),
            };
            packets.push(Packet {
                opcode: case.opcode,
                case_rva: case.case_rva,
                name: inventory
                    .names
                    .as_ref()
                    .and_then(|names| names.packets.get(&case.opcode))
                    .cloned(),
                signature,
                unavailable,
            });
        }
        Ok(Self {
            format_version: 1,
            kind: SnapshotKind::Snapshot,
            normalization: NORMALIZATION.into(),
            client: Client::from(&inventory),
            packets,
        })
    }

    pub(crate) fn to_json(&self) -> miette::Result<String> {
        serde_json::to_string_pretty(self).into_diagnostic()
    }

    pub(crate) fn parse(source: &str) -> miette::Result<Self> {
        let snapshot: Self = serde_json::from_str(source).into_diagnostic()?;
        snapshot.validate()?;
        Ok(snapshot)
    }

    fn validate(&self) -> miette::Result<()> {
        if self.format_version != 1 || self.normalization != NORMALIZATION {
            bail!("Unsupported opcode snapshot version or normalization");
        }
        validate_hash(&self.client.client_sha256)?;
        if let Some(hash) = &self.client.profile_sha256 {
            validate_hash(hash)?;
        }
        if self.client.region.is_some() != self.client.build.is_some() {
            bail!("Snapshot region and build must be supplied together");
        }
        if let Some(region) = &self.client.region
            && !matches!(region.as_str(), "Korean" | "Global" | "Chinese" | "TC")
        {
            bail!("Unknown snapshot region");
        }
        if let Some(build) = &self.client.build {
            let parts: Vec<_> = build.split('.').collect();
            if parts.len() != 5
                || !parts.iter().zip([4, 2, 2, 4, 4]).all(|(part, length)| {
                    part.len() == length && part.bytes().all(|byte| byte.is_ascii_digit())
                })
            {
                bail!("Invalid snapshot game build");
            }
        }
        if self.packets.is_empty() || self.packets.len() > usize::from(u16::MAX) {
            bail!("Snapshot requires a nonempty 16-bit opcode inventory");
        }
        let mut opcodes = BTreeSet::new();
        let mut names = BTreeSet::new();
        for packet in &self.packets {
            if packet.opcode == 0 || !opcodes.insert(packet.opcode) {
                bail!("Snapshot contains a zero or duplicate opcode");
            }
            if let Some(name) = &packet.name
                && (name.is_empty()
                    || !name
                        .bytes()
                        .all(|byte| byte.is_ascii_alphanumeric() || byte == b'_')
                    || !names.insert(name)
                    || self.client.region.is_none()
                    || self.client.profile_sha256.is_none())
            {
                bail!("Snapshot packet name is invalid, duplicated or lacks profile provenance");
            }
            if packet.signature.is_some() == packet.unavailable.is_some() {
                bail!("Snapshot packet needs either a signature or an unavailable reason");
            }
            if let Some(signature) = &packet.signature {
                validate_signature(signature)?;
            }
        }
        Ok(())
    }
}

fn validate_signature(signature: &Signature) -> miette::Result<()> {
    validate_hash(&signature.route_sha256)?;
    if signature.forwarded_bytes == Some(0)
        || signature.processing_sha256.is_empty()
        || signature.processing_sha256.len() > 128
        || signature.call_rvas.is_empty()
        || signature.call_rvas.len() > 128
        || signature.forwarded_bytes.is_some() != signature.wrapper_sha256.is_some()
    {
        bail!("Snapshot has an invalid forwarding or processing signature");
    }
    if let Some(hash) = &signature.wrapper_sha256 {
        validate_hash(hash)?;
    }
    for hash in &signature.processing_sha256 {
        validate_hash(hash)?;
    }
    Ok(())
}

fn validate_hash(hash: &str) -> miette::Result<()> {
    if hash.len() != 64
        || !hash
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
    {
        bail!("Snapshot requires lowercase SHA-256 fingerprints");
    }
    Ok(())
}

#[derive(Serialize)]
pub(crate) struct Comparison {
    format_version: u32,
    kind: &'static str,
    baseline: Client,
    candidate: Client,
    evidence: &'static str,
    payload_validation: &'static str,
    pub(crate) unresolved_count: usize,
    packets: Vec<Correspondence>,
}

#[derive(Serialize)]
struct Correspondence {
    name: String,
    previous_opcode: u16,
    status: MatchStatus,
    candidates: Vec<Candidate>,
}

#[derive(Serialize)]
struct Candidate {
    opcode: u16,
    case_rva: u32,
}

#[derive(PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
enum MatchStatus {
    Matched,
    Missing,
    Ambiguous,
    Unsupported,
}

pub(crate) fn compare(baseline: &Snapshot, candidate: &Snapshot) -> miette::Result<Comparison> {
    if baseline.client.region.is_some()
        && candidate.client.region.is_some()
        && baseline.client.region != candidate.client.region
    {
        bail!("Cannot compare opcode snapshots from different known regions");
    }
    let named: Vec<_> = baseline
        .packets
        .iter()
        .filter(|packet| packet.name.is_some())
        .collect();
    if named.is_empty() {
        bail!("Baseline snapshot has no named host packets");
    }
    let mut packets = Vec::new();
    for packet in &named {
        let name = packet
            .name
            .clone()
            .ok_or_else(|| miette!("Missing baseline name"))?;
        let matches: Vec<_> = candidate
            .packets
            .iter()
            .filter(|other| {
                packet
                    .signature
                    .as_ref()
                    .zip(other.signature.as_ref())
                    .is_some_and(|(left, right)| left.corresponds_to(right))
            })
            .collect();
        let reused = packet.signature.is_some()
            && named
                .iter()
                .filter(|other| {
                    packet
                        .signature
                        .as_ref()
                        .zip(other.signature.as_ref())
                        .is_some_and(|(left, right)| left.corresponds_to(right))
                })
                .count()
                > 1;
        let status = if packet.signature.is_none() {
            MatchStatus::Unsupported
        } else if matches.is_empty() {
            MatchStatus::Missing
        } else if matches.len() > 1 || reused {
            MatchStatus::Ambiguous
        } else {
            MatchStatus::Matched
        };
        packets.push(Correspondence {
            name,
            previous_opcode: packet.opcode,
            status,
            candidates: matches
                .iter()
                .map(|packet| Candidate {
                    opcode: packet.opcode,
                    case_rva: packet.case_rva,
                })
                .collect(),
        });
    }
    Ok(Comparison {
        format_version: 1,
        kind: "opcode_comparison",
        baseline: baseline.client.clone(),
        candidate: candidate.client.clone(),
        evidence: "normalized_code_and_forwarding_contract",
        payload_validation: "not_performed",
        unresolved_count: packets
            .iter()
            .filter(|packet| packet.status != MatchStatus::Matched)
            .count(),
        packets,
    })
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "Tests return setup errors and assert snapshot and correspondence contracts."
)]
mod tests {
    use miette::{IntoDiagnostic, miette};
    use rstest::rstest;

    use super::{NORMALIZATION, Packet, Snapshot, SnapshotKind, compare};
    use crate::host_names::sha256;
    use crate::opcode_output::Client;
    use crate::packet_signature::Signature;

    fn baseline() -> Snapshot {
        let names = [
            "ActorCast",
            "Countdown",
            "CountdownCancel",
            "NpcYell",
            "BattleTalk2",
            "RSVData",
            "MapEffect4",
            "MapEffect8",
            "MapEffect12",
            "ActorControl",
            "ActorControlSelf",
            "CEDirector",
            "ActorMove",
            "ActorSetPos",
            "Ability1",
            "Ability8",
            "Ability16",
            "Ability24",
            "Ability32",
            "MapEffect",
            "NpcSpawn",
        ];
        let packets = names
            .iter()
            .zip(101u16..)
            .map(|(name, opcode)| Packet {
                opcode,
                case_rva: u32::from(opcode) * 64,
                name: Some((*name).into()),
                unavailable: None,
                signature: Some(Signature {
                    call_rvas: vec![u32::from(opcode) * 128],
                    route_sha256: sha256(name.as_bytes()),
                    forwarded_bytes: Some(32),
                    wrapper_sha256: Some(sha256(b"wrapper")),
                    processing_sha256: vec![sha256(name.as_bytes())],
                }),
            })
            .collect();
        Snapshot {
            format_version: 1,
            kind: SnapshotKind::Snapshot,
            normalization: NORMALIZATION.into(),
            client: Client {
                client_sha256: sha256(b"baseline"),
                region: Some("Korean".into()),
                build: Some("2026.10.06.0000.0000".into()),
                profile_sha256: Some(sha256(b"profile")),
            },
            packets,
        }
    }

    #[test]
    fn inspection_retains_unnamed_evidence_and_reports_absent_cases() -> miette::Result<()> {
        let snapshot = candidate(&baseline());
        let packet = snapshot
            .packets
            .first()
            .ok_or_else(|| miette!("Missing test packet"))?
            .clone();
        let inspected = snapshot.clone().inspect(packet.opcode)?;
        assert!(inspected.packet.name.is_none());
        assert_eq!(inspected.packet.signature, packet.signature);
        assert_eq!(inspected.packet.case_rva, packet.case_rva);
        assert!(snapshot.inspect(0).is_err());
        Ok(())
    }

    #[test]
    fn inspection_preserves_unavailable_code_instead_of_inventing_a_signature() -> miette::Result<()>
    {
        let mut snapshot = baseline();
        let packet = snapshot
            .packets
            .first_mut()
            .ok_or_else(|| miette!("Missing test packet"))?;
        packet.signature = None;
        packet.unavailable = Some("unsupported case flow".into());
        let opcode = packet.opcode;
        let inspected = snapshot.inspect(opcode)?;
        assert!(inspected.packet.signature.is_none());
        assert_eq!(
            inspected.packet.unavailable.as_deref(),
            Some("unsupported case flow")
        );
        Ok(())
    }

    #[test]
    fn bundled_reference_is_complete_and_contains_only_named_packets() -> miette::Result<()> {
        let reference = Snapshot::bundled_reference()?;
        let actual: std::collections::BTreeSet<_> = reference
            .packets
            .iter()
            .filter_map(|packet| packet.name.as_deref())
            .collect();
        let expected: std::collections::BTreeSet<_> = baseline()
            .packets
            .iter()
            .filter_map(|packet| packet.name.clone())
            .collect();
        assert_eq!(actual.len(), 21);
        assert_eq!(
            actual
                .into_iter()
                .map(str::to_owned)
                .collect::<std::collections::BTreeSet<_>>(),
            expected
        );
        assert!(
            reference
                .packets
                .iter()
                .all(|packet| packet.signature.is_some())
        );
        Ok(())
    }

    #[test]
    fn reference_exports_reject_unnamed_or_incomplete_clients() -> miette::Result<()> {
        let baseline = baseline();
        assert!(candidate(&baseline).into_reference().is_err());
        let mut incomplete = baseline;
        let packet = incomplete
            .packets
            .first_mut()
            .ok_or_else(|| miette!("Missing test packet"))?;
        packet.signature = None;
        packet.unavailable = Some("unsupported code".into());
        assert!(incomplete.into_reference().is_err());
        Ok(())
    }

    #[rstest]
    #[case("kind")]
    #[case("missing-kind")]
    #[case("unknown")]
    #[case("fraction")]
    #[case("string-number")]
    #[case("opcode-range")]
    fn invalid_json_contracts_are_rejected(#[case] mutation: &str) -> miette::Result<()> {
        let mut json = serde_json::to_value(baseline()).into_diagnostic()?;
        match mutation {
            "kind" => json["kind"] = "packet_capture".into(),
            "missing-kind" => {
                json.as_object_mut()
                    .ok_or_else(|| miette!("Missing object"))?
                    .remove("kind");
            }
            "unknown" => json["unexpected"] = true.into(),
            "fraction" => json["packets"][0]["opcode"] = 1.5.into(),
            "string-number" => json["packets"][0]["opcode"] = "101".into(),
            "opcode-range" => json["packets"][0]["opcode"] = 65536.into(),
            _ => return Err(miette!("Unknown JSON mutation")),
        }
        assert!(Snapshot::parse(&json.to_string()).is_err());
        Ok(())
    }

    fn candidate(baseline: &Snapshot) -> Snapshot {
        let mut candidate = baseline.clone();
        candidate.client.client_sha256 = sha256(b"next patch");
        candidate.client.region = None;
        candidate.client.build = None;
        candidate.client.profile_sha256 = None;
        candidate.packets.reverse();
        for packet in &mut candidate.packets {
            packet.name = None;
            packet.opcode += 300;
            packet.case_rva += 0x100000;
            if let Some(signature) = &mut packet.signature {
                signature
                    .call_rvas
                    .iter_mut()
                    .for_each(|rva| *rva += 0x200000);
            }
        }
        candidate
    }

    #[test]
    fn all_names_follow_code_after_opcodes_addresses_and_order_change() -> miette::Result<()> {
        let baseline = baseline();
        let candidate = Snapshot::parse(&candidate(&baseline).to_json()?)?;
        let report = compare(&baseline, &candidate)?;
        assert_eq!(report.unresolved_count, 0);
        let json = serde_json::to_value(&report).into_diagnostic()?;
        assert_eq!(json["packets"].as_array().map(Vec::len), Some(21));
        assert_eq!(json["candidate"]["region"], serde_json::Value::Null);
        assert_eq!(
            json["packets"][0],
            serde_json::json!({
                "name": "ActorCast", "previous_opcode": 101, "status": "matched",
                "candidates": [{"opcode": 401, "case_rva": 0x101940}]
            })
        );
        Ok(())
    }

    #[rstest]
    #[case("missing", "missing")]
    #[case("duplicate", "ambiguous")]
    #[case("changed", "missing")]
    #[case("unsupported", "unsupported")]
    fn uncertainty_is_reported_instead_of_using_old_numbers(
        #[case] mutation: &str,
        #[case] expected: &str,
    ) -> miette::Result<()> {
        let mut baseline = baseline();
        let mut candidate = candidate(&baseline);
        match mutation {
            "missing" => {
                candidate.packets.pop();
            }
            "duplicate" => {
                let mut duplicate = candidate
                    .packets
                    .last()
                    .ok_or_else(|| miette!("Missing test packet"))?
                    .clone();
                duplicate.opcode = 1000;
                candidate.packets.push(duplicate);
            }
            "changed" => {
                let packet = candidate
                    .packets
                    .last_mut()
                    .ok_or_else(|| miette!("Missing test packet"))?;
                if let Some(signature) = &mut packet.signature {
                    signature.forwarded_bytes = Some(64);
                }
            }
            "unsupported" => {
                let packet = baseline
                    .packets
                    .first_mut()
                    .ok_or_else(|| miette!("Missing test packet"))?;
                packet.signature = None;
                packet.unavailable = Some("unsupported selector".into());
            }
            _ => return Err(miette!("Unknown test mutation")),
        }
        let report = compare(&baseline, &candidate)?;
        assert_eq!(report.unresolved_count, 1);
        let json = serde_json::to_value(&report).into_diagnostic()?;
        assert_eq!(json["packets"][0]["name"], "ActorCast");
        assert_eq!(json["packets"][0]["status"], expected);
        let expected_candidates = if mutation == "duplicate" { 2 } else { 0 };
        assert_eq!(
            json["packets"][0]["candidates"].as_array().map(Vec::len),
            Some(expected_candidates)
        );
        Ok(())
    }

    #[rstest]
    #[case("version")]
    #[case("normalization")]
    #[case("duplicate-opcode")]
    #[case("duplicate-name")]
    #[case("missing-provenance")]
    #[case("hash")]
    #[case("inconsistent-evidence")]
    #[case("region")]
    #[case("build")]
    fn invalid_snapshot_contracts_are_rejected(#[case] mutation: &str) -> miette::Result<()> {
        let mut snapshot = baseline();
        let first = snapshot
            .packets
            .first()
            .ok_or_else(|| miette!("Missing test packet"))?
            .clone();
        match mutation {
            "version" => snapshot.format_version = 2,
            "normalization" => snapshot.normalization = "unknown".into(),
            "duplicate-opcode" => snapshot.packets.push(first),
            "duplicate-name" => {
                let mut duplicate = first;
                duplicate.opcode = 1000;
                snapshot.packets.push(duplicate);
            }
            "missing-provenance" => snapshot.client.profile_sha256 = None,
            "hash" => snapshot.client.client_sha256 = "broken".into(),
            "region" => snapshot.client.region = Some("unknown".into()),
            "build" => snapshot.client.build = Some("not a build".into()),
            "inconsistent-evidence" => {
                snapshot
                    .packets
                    .first_mut()
                    .ok_or_else(|| miette!("Missing test packet"))?
                    .unavailable = Some("conflicting".into())
            }
            _ => return Err(miette!("Unknown test mutation")),
        }
        assert!(Snapshot::parse(&snapshot.to_json()?).is_err());
        Ok(())
    }

    #[test]
    fn known_regions_cannot_be_crossed() -> miette::Result<()> {
        let baseline = baseline();
        let mut candidate = candidate(&baseline);
        candidate.client.region = Some("Global".into());
        candidate.client.build = Some("2026.10.16.0000.0000".into());
        let error = compare(&baseline, &candidate)
            .err()
            .ok_or_else(|| miette!("Unexpected cross-region comparison"))?;
        assert!(error.to_string().contains("different known regions"));
        Ok(())
    }
}
