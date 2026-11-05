use serde::{Deserialize, Serialize};

use crate::opcodes::Report;

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(crate) struct Client {
    pub(crate) client_sha256: String,
    pub(crate) region: Option<String>,
    pub(crate) build: Option<String>,
    pub(crate) profile_sha256: Option<String>,
}

impl From<&Report> for Client {
    fn from(report: &Report) -> Self {
        Self {
            client_sha256: report.client_sha256.clone(),
            region: report.names.as_ref().map(|names| names.region.clone()),
            build: report.names.as_ref().map(|names| names.build.clone()),
            profile_sha256: report
                .names
                .as_ref()
                .map(|names| names.profile_sha256.clone()),
        }
    }
}

#[derive(Serialize)]
pub(crate) struct Inventory {
    pub(crate) format_version: u32,
    pub(crate) kind: &'static str,
    pub(crate) client: Client,
    pub(crate) direction: &'static str,
    pub(crate) channel: &'static str,
    pub(crate) dispatcher_rva: u32,
    pub(crate) table_rva: u32,
    pub(crate) packets: Vec<InventoryPacket>,
}

#[derive(Serialize)]
pub(crate) struct InventoryPacket {
    pub(crate) opcode: u16,
    pub(crate) case_rva: u32,
    pub(crate) name: Option<String>,
}
