# Opcode JSON formats

Opcode extraction, comparison, references, and ACT packet capture use UTF-8 JSON.
Each result is one object with `format_version: 1` and a `kind`. TSV captures and
TOML code references are no longer accepted. Manually edited host profiles in
`ffxiv-opcodes.toml` remain TOML.

| Producer                                             | `kind`                                                                           | Main fields                                                                                         |
| ---------------------------------------------------- | -------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| `rangbot-util opcodes`                               | `opcode_inventory`                                                               | `client`, `direction`, `channel`, `dispatcher_rva`, `table_rva`, `packets`                          |
| `rangbot-util opcode-inspect`                        | `opcode_inspection`                                                              | `client`, `normalization`, `packet` (one snapshot packet, including an unnamed or unavailable case) |
| `rangbot-util opcode-compare`                        | `opcode_comparison`                                                              | `baseline`, `candidate`, `evidence`, `payload_validation`, `unresolved_count`, `packets`            |
| `rangbot-util opcode-snapshot` and bundled reference | `opcode_snapshot`                                                                | `client`, `normalization`, `packets`                                                                |
| ACT **Stop and save capture**                        | `packet_capture`                                                                 | `source`, `payload_prefix_bytes`, `packets`                                                         |
| `compare:captures`                                   | `capture_comparison`                                                             | `baseline`, `actions`, `packets`                                                                    |
| `coverage:captures`                                  | `capture_coverage`                                                               | `groups`                                                                                            |
| Capture inspection modes                             | `map_effect_inspection`, `actor_cast_inspection`, `ability_extra_aoe_inspection` | `source`, `opcode`, hypothesis metadata, `packets`                                                  |

Opcodes, RVAs, counts, sizes, elapsed milliseconds and projected numeric fields
are JSON numbers. Missing information is `null`; collections with no entries are
empty arrays. Fields use `snake_case`. Regions use `Global`, `Chinese`, `Korean`
or `TC`. Object property order and whitespace have no meaning. Packet array order
is significant, including when two packets have the same timestamp.

## Executable analysis

`client`, `baseline` and `candidate` share `client_sha256`, `region`, `build` and
`profile_sha256`. Hashes use lowercase SHA-256 hexadecimal. An unregistered
executable has its exact hash but uses `null` for the three provenance fields.
Comparison candidates keep each opcode and its address together:

```json
{
  "name": "ActorCast",
  "previous_opcode": 769,
  "status": "matched",
  "candidates": [{ "opcode": 167, "case_rva": 26044624 }]
}
```

The numbers above illustrate the structure. Other statuses are `missing`,
`ambiguous` and `unsupported`. An unresolved comparison writes its complete JSON
result, with `unresolved_count > 0`, and exits unsuccessfully. Diagnostics go to
stderr; stdout contains only JSON. Invalid inputs fail before output is written.
Help and version remain ordinary CLI text.

## ACT captures

```json
{
  "format_version": 1,
  "kind": "packet_capture",
  "source": {
    "region": "Korean",
    "build": "2026.10.06.0000.0000",
    "plugin_version": "3.0.0.0",
    "region_source": "packet"
  },
  "payload_prefix_bytes": 2364,
  "packets": []
}
```

| Packet field         | Meaning                                                                                                      |
| -------------------- | ------------------------------------------------------------------------------------------------------------ |
| `elapsed_ms`         | Nonnegative integer milliseconds since capture start, in nondecreasing order. Can exceed 32-bit range.       |
| `opcode`             | Unsigned 16-bit opcode copied from the header.                                                               |
| `payload_bytes`      | Original payload length, excluding the 32-byte header.                                                       |
| `header_hex`         | All 32 header bytes as dash-separated hexadecimal pairs.                                                     |
| `payload_prefix_hex` | Exactly `min(payload_bytes, payload_prefix_bytes)` bytes in the same encoding, or `""` for an empty payload. |

`region_source` is `packet`, `profile` or `operator`; it records the strength of
the region evidence. New captures retain at most 2,364 payload bytes per packet
and 2,048 packets. JSON captures may declare prefix bounds of 128 or 1,080 bytes
for deliberately shortened evidence. Readers reject incompatible versions and
kinds, unknown properties, missing fields, invalid types, inconsistent headers,
invalid hex, excessive packet counts and regressing clocks.

Coverage groups contain `region_sources` counts and `profile_matched`. Each packet
contains `coverage: { status, mismatched_bytes }` and `packet_confirmed_coverage`,
which is `null` when there are no packet-confirmed captures. Conflicting lengths
remain visible even when status is `complete`. Inspections use `null` for
unavailable projections; ActorCast groups projected values under `fields`.
Nonfinite floating-point projections use `null`.

`replay:captures` consumes JSON and emits the existing ACT numbered log records
and event envelopes so it can feed the same engine as live input. Replay
diagnostics go to stderr. Capture files and replay output can contain player
data; keep them local.
