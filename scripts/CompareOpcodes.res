open ZodSchema
module Profile = OpcodeProfile

type packet = {opcode: int, size: float}
type args = {positionals: array<string>}
type url
@module("node:util") external parseArgs: 'settings => args = "parseArgs"
@module("node:fs/promises") external read: ('path, @as("utf8") _) => promise<string> = "readFile"
@module("smol-toml") external toml: string => unknown = "parse"
@val @scope(("Bun", "JSONC")) external jsonc: string => unknown = "parse"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val external main: bool = "import.meta.main"
@val external moduleUrl: string = "import.meta.url"
@val external decimal: float => string = "String"
@new external url: (string, string) => url = "URL"
@val @scope("Object") external has: (dict<'value>, string) => bool = "hasOwn"

let upstreamPacket: t<packet> = object({
  "opcode": Profile.opcode,
  "size": finiteNumber()->integral->nonnegativeFloat,
})
let upstreamProfile = record(Profile.buildId, record(text(), upstreamPacket))
let comparePacket = (name, current: Profile.packet, next) =>
  switch next {
  | None => ["  " ++ name ++ ": missing upstream"]
  | Some(next) =>
    let changes = []
    if next.opcode != current.opcode {
      changes->Array.push(
        "  " ++
        name ++
        ": opcode " ++
        Int.toString(current.opcode) ++
        " → " ++
        Int.toString(next.opcode),
      )
    }

    // Zero in the upstream table leaves the producer size unspecified.
    if next.size != 0.0 && next.size < current.minimumBytes {
      changes->Array.push(
        "  " ++
        name ++
        ": decoder minimum " ++
        decimal(current.minimumBytes) ++
        " B exceeds upstream table " ++
        decimal(next.size) ++ " B",
      )
    }
    changes
  }

let compareRegion = (region, profile: Profile.regional, upstream) => {
  let candidates = upstream->Dict.toArray
  let selected = switch candidates {
  | [candidate] => Some(candidate)
  | _ => candidates->Array.find(((build, _)) => build == profile.build)
  }
  let (build, packets) = switch selected {
  | Some(candidate) => candidate
  | None =>
    let names = candidates->Array.map(((build, _)) => build)->Array.join(", ")
    JsError.throwWithMessage(
      "No unambiguous upstream build for " ++
      region ++
      " (local " ++
      profile.build ++
      "). Candidates: " ++
      (names == "" ? "none" : names) ++ ".",
    )
  }
  let upstreamPackets = packets->Dict.toArray->Map.fromArray
  let changes =
    profile.packets
    ->Dict.toArray
    ->Array.flatMap(((name, current)) =>
      comparePacket(name, current, upstreamPackets->Map.get(name))
    )
  let additions =
    packets
    ->Dict.toArray
    ->Array.filterMap(((name, candidate)) => {
      if has(profile.packets, name) {
        None
      } else {
        let size =
          candidate.size == 0.0
            ? "size unspecified"
            : "table size " ++ decimal(candidate.size) ++ " B"
        Some(
          "  " ++
          name ++
          ": upstream only (opcode " ++
          Int.toString(candidate.opcode) ++
          ", " ++
          size ++ ")",
        )
      }
    })
  [region ++ ": " ++ profile.build ++ " → " ++ build]
  ->Array.concat(changes)
  ->Array.concat(additions)
}

let compareOpcodes = (local, upstream) =>
  Profile.regions->Array.flatMap(region => {
    let localName = Profile.regionName(region)
    compareRegion(
      localName,
      parse(Profile.localProfile, local->Dict.get(localName)),
      parse(upstreamProfile, upstream->Dict.get(Profile.upstreamRegion(region))),
    )
  })

let run = async () => {
  let {positionals} = parseArgs({"allowPositionals": true})
  let path = switch positionals {
  | [path] => path
  | _ => JsError.throwWithMessage("Usage: bun run compare:opcodes <path-to-upstream-opcodes.jsonc>")
  }
  let localPath = url("../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", moduleUrl)
  let (local, upstream) = await Promise.all2((read(localPath), read(path)))
  let report = compareOpcodes(
    parse(Profile.sourceTable, toml(local)),
    parse(Profile.sourceTable, jsonc(upstream)),
  )
  stdout(report->Array.join("\n") ++ "\n")
}
if main {
  await run()
}
