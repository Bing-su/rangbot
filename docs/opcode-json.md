# Opcode JSON formats

This reference owns interchange semantics for executable analysis and packet captures. Commands and operational procedures are in [executable comparison](opcode-snapshots.md) and [opcode maintenance](opcode-updates.md).

## Envelope and types

Documents use UTF-8 JSON with `format_version` and `kind`. The current protocol version is `1`. Manually edited host profiles remain TOML; they are a different format.

| Producer                 | `kind`                                                                           | Main fields                                                                        |
| ------------------------ | -------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `opcodes`                | `opcode_inventory`                                                               | `client`, direction/channel, dispatcher/table RVAs, `packets`                      |
| `opcode-inspect`         | `opcode_inspection`                                                              | `client`, `normalization`, one `packet`                                            |
| `opcode-compare`         | `opcode_comparison`                                                              | `baseline`, `candidate`, evidence, payload validation, unresolved count, `packets` |
| `opcode-snapshot`        | `opcode_snapshot`                                                                | `client`, `normalization`, `packets`                                               |
| ACT capture              | `packet_capture`                                                                 | `source`, `payload_prefix_bytes`, `packets`                                        |
| `captures`               | `capture_comparison`                                                             | `baseline`, `actions`, `packets`                                                   |
| `captures --coverage`    | `capture_coverage`                                                               | `groups`                                                                           |
| Capture inspection modes | `map_effect_inspection`, `actor_cast_inspection`, `ability_extra_aoe_inspection` | Source, opcode, hypothesis metadata and packet projections                         |

Fields use `snake_case`. Opcodes, addresses, sizes, counts and elapsed milliseconds are numbers. Missing information is `null`, empty collections are arrays, and nonfinite projections are `null`. Regions are `Global`, `Chinese`, `Korean` or `TC`. Object property order is insignificant; packet order is significant, including equal timestamps.

Analysis commands send JSON to stdout and diagnostics to stderr. An unresolved comparison writes its full report and exits unsuccessfully; malformed input fails before output. Help/version remain plain CLI text.

## Executable analysis

Client identity contains `client_sha256`, `region`, `build` and `profile_sha256`. Hashes are lowercase SHA-256 hex. Unknown executables keep their exact file hash with unavailable provenance fields set to `null`.

Comparison candidates keep opcode and case address together. This excerpt is illustrative, not a complete result or an opcode assignment:

```json
{
  "name": "ActorCast",
  "previous_opcode": 769,
  "status": "matched",
  "candidates": [{ "opcode": 167, "case_rva": 26044624 }]
}
```

Snapshot `normalization` identifies the fingerprint algorithm. Packet records preserve opcode, case RVA, optional name, signature or unavailable reason. Route/wrapper/processing hashes have separate meanings; call addresses and forwarded byte counts are evidence rather than matching-name or wire-layout guarantees. [Match statuses](opcode-snapshots.md#interpret-correspondence) define interpretation.

The [output types](../crates/rangbot-util/src/opcode_output.rs) and [snapshot parser](../crates/rangbot-util/src/opcode_snapshot.rs) define exact fields and invariants. Readers reject incompatible versions/normalization, unknown fields, malformed hashes, duplicate names/opcodes and inconsistent signature states.

## Packet capture

The following empty capture illustrates a complete envelope. Its build/plugin values are examples, not current compatibility claims:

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

| Field                   | Contract                                                                              |
| ----------------------- | ------------------------------------------------------------------------------------- |
| `source.plugin_version` | Two to four dot-separated integer components, each from `0` to `2147483647`           |
| `source.region_source`  | `packet`, `profile` or `operator`; preserves the basis for region selection           |
| `payload_prefix_bytes`  | Declared retained-prefix bound; readers accept the values in the capture schema       |
| `packets[].elapsed_ms`  | Nonnegative integer relative time, nondecreasing in array order                       |
| `opcode`                | Unsigned 16-bit value matching the header                                             |
| `payload_bytes`         | Original length excluding the 32-byte header                                          |
| `header_hex`            | Complete 32-byte header, dash-separated hexadecimal pairs                             |
| `payload_prefix_hex`    | Exactly `min(payload_bytes, payload_prefix_bytes)` bytes; empty string for no payload |

Integer fields are JSON numbers. Equivalent integral forms such as `5`, `5.0` and `5e0` have the same meaning.

The [host replay reader](../dotnet/Rangbot.Host/Ffxiv/Packets/PacketCapture.Replay.cs) validates captures for ACT and CLI replay. The [inspection reader](../scripts/packet-captures.ts) validates the same versioned format for offline coverage and comparison. They reject unknown fields, invalid hex, inconsistent header lengths/opcodes, truncated declared prefixes and regressing time. Changes to producer limits must update both host and script validation; do not infer new limits from one sample file.

## Coverage and replay

Coverage groups preserve `region_sources` and profile matching. Packet coverage contains `status` and `mismatched_bytes`; packet-confirmed coverage is `null` without packet-confirmed evidence. Conflicting lengths remain visible even when another row is complete. [Coverage statuses](opcode-updates.md#interpret-coverage) describe retained bytes rather than field correctness.

Inspection projections are layout hypotheses and use `null` for unavailable fields. Replay consumes validated capture order and emits the decoder's numbered logs/event envelopes. Its output is a different protocol, not another capture document. Keep raw capture/replay data local.

When changing the protocol, update schema, serializer, consuming tools, rejection fixtures and this reference together. A version or normalization change needs an explicit compatibility decision; readers must not reinterpret unknown data as the current format.
