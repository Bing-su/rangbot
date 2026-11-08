use std::collections::BTreeMap;

use miette::{Context, IntoDiagnostic, bail, miette};
use serde::Deserialize;
use sha2::{Digest, Sha256};

const BASELINES: &str = include_str!("../data/opcode-baselines.toml");
const HOST_PROFILES: &str =
    include_str!("../../../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml");

pub(crate) fn sha256(bytes: &[u8]) -> String {
    Sha256::digest(bytes)
        .iter()
        .map(|byte| format!("{byte:02x}"))
        .collect()
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Baselines {
    clients: BTreeMap<String, ClientIdentity>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct ClientIdentity {
    region: String,
    build: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct HostProfile {
    build: String,
    packets: BTreeMap<String, Packet>,
}

// Read only the naming contract; payload validation remains owned by the host.
#[derive(Deserialize)]
struct Packet {
    opcode: u16,
}

pub(crate) struct HostNames {
    pub(crate) region: String,
    pub(crate) build: String,
    pub(crate) profile_sha256: String,
    pub(crate) packets: BTreeMap<u16, String>,
}

pub(crate) fn for_client(client_sha256: &str) -> miette::Result<Option<HostNames>> {
    let baselines: Baselines = toml::from_str(BASELINES)
        .into_diagnostic()
        .wrap_err("Invalid bundled opcode baselines")?;
    let Some(identity) = baselines.clients.get(client_sha256) else {
        return Ok(None);
    };
    names_for_profile(identity, HOST_PROFILES).map(Some)
}

fn names_for_profile(identity: &ClientIdentity, source: &str) -> miette::Result<HostNames> {
    let mut profiles: BTreeMap<String, HostProfile> = toml::from_str(source)
        .into_diagnostic()
        .wrap_err("Invalid bundled host opcode profiles")?;
    let profile = profiles.remove(&identity.region).ok_or_else(|| {
        miette!(
            "No host opcode profile for baseline region {}",
            identity.region
        )
    })?;
    if profile.build != identity.build {
        bail!(
            "Host profile for {} targets {}, but the known client baseline requires {}",
            identity.region,
            profile.build,
            identity.build
        );
    }
    if profile.packets.is_empty() {
        bail!(
            "Host opcode profile for {} contains no packet names",
            identity.region
        );
    }
    let mut packets = BTreeMap::new();
    for (name, packet) in profile.packets {
        if packet.opcode == 0 || packets.insert(packet.opcode, name).is_some() {
            bail!(
                "Host profile for {} contains a zero or duplicate opcode",
                identity.region
            );
        }
    }
    Ok(HostNames {
        region: identity.region.clone(),
        build: identity.build.clone(),
        profile_sha256: sha256(source.as_bytes()),
        packets,
    })
}

#[cfg(test)]
#[expect(
    clippy::panic_in_result_fn,
    reason = "Tests return setup errors and assert naming behavior."
)]
mod tests {
    use super::{BASELINES, Baselines, ClientIdentity, for_client, names_for_profile};
    use miette::{IntoDiagnostic, miette};
    use rstest::rstest;

    #[test]
    fn known_client_uses_the_exact_regional_host_profile() -> miette::Result<()> {
        let baselines: Baselines = toml::from_str(BASELINES).into_diagnostic()?;
        let hash = baselines
            .clients
            .keys()
            .next()
            .ok_or_else(|| miette!("Missing baseline"))?;
        let names = for_client(hash)?.ok_or_else(|| miette!("Missing names"))?;
        assert_eq!(names.region, "Korean");
        assert_eq!(names.build, "2026.10.06.0000.0000");
        assert_eq!(names.packets.len(), 21);
        assert_eq!(
            names.packets.get(&0x301).map(String::as_str),
            Some("ActorCast")
        );
        assert_eq!(
            names.packets.get(&0xbd).map(String::as_str),
            Some("Ability1")
        );
        assert_eq!(
            names.packets.get(&0x114).map(String::as_str),
            Some("NpcSpawn")
        );
        Ok(())
    }

    #[test]
    fn unknown_executable_does_not_inherit_names() -> miette::Result<()> {
        assert!(for_client(&"0".repeat(64))?.is_none());
        Ok(())
    }

    #[rstest]
    #[case("[Korean]\nbuild='other'\npackets={}", "requires")]
    #[case("[Chinese]\nbuild='test'\npackets={}", "No host opcode profile")]
    #[case("[Korean]\nbuild='test'\npackets={}", "no packet names")]
    #[case(
        "[Korean]\nbuild='test'\npackets={A={opcode=1},B={opcode=1}}",
        "duplicate"
    )]
    #[case("[Korean]\nbuild='test'\npackets={A={opcode=0}}", "zero")]
    #[case(
        "[Korean]\nbuild='test'\npackets={A={opcode=65536}}",
        "Invalid bundled"
    )]
    fn rejects_incompatible_profiles(
        #[case] source: &str,
        #[case] message: &str,
    ) -> miette::Result<()> {
        let identity = ClientIdentity {
            region: "Korean".into(),
            build: "test".into(),
        };
        let error = names_for_profile(&identity, source)
            .err()
            .ok_or_else(|| miette!("Expected rejection"))?;
        assert!(format!("{error:?}").contains(message), "{error:?}");
        Ok(())
    }
}
