module Capture = CaptureDocument
module Profile = OpcodeProfile

type hash
type counts = {mutable count: int, firstMs: float}
type sizes = Map.t<int, counts>
type packet = {opcode: int, size: int}
type capture = {
  source: Capture.source,
  prefixSize: int,
  packetCount: int,
  fingerprints: Map.t<int, string>,
  observations: Map.t<int, sizes>,
  firstSeen: array<packet>,
}
type fingerprint = {hash: hash, prefix: int}
type sample = {source: Capture.source, @as("packet_count") packetCount: int}
type evidence = {
  opcode: int,
  @as("payload_bytes") size: int,
  @as("action_counts") actionCounts: array<int>,
  @as("first_seen_ms") firstSeen: array<float>,
}
type comparison = {
  @as("format_version") version: int,
  kind: string,
  baseline: sample,
  actions: array<sample>,
  packets: array<evidence>,
}
type status =
  | @as("unobserved") Unobserved
  | @as("complete") Complete
  | @as("truncated") Truncated
  | @as("length_mismatch") LengthMismatch
type coverage = {status: status, @as("mismatched_bytes") mismatches: array<int>}
type layout = {
  name: string,
  opcode: int,
  @as("minimum_bytes") minimum: float,
  coverage: coverage,
  @as("packet_confirmed_coverage") confirmed: Null.t<coverage>,
}
type regionSources = {packet: int, operator: int, profile: int}
type group = {
  region: Profile.region,
  build: string,
  @as("plugin_version") pluginVersion: string,
  @as("capture_count") captureCount: int,
  @as("configured_build") configuredBuild: string,
  @as("profile_matched") profileMatched: bool,
  @as("region_sources") regionSources: regionSources,
  packets: array<layout>,
}
type coverageReport = {@as("format_version") version: int, kind: string, groups: array<group>}

@module("node:crypto") external sha256: @as("sha256") _ => hash = "createHash"
@send external update: (hash, string) => unit = "update"
@send external finish: (hash, @as("hex") _) => string = "digest"

let sample = (capture: capture): sample => {
  source: capture.source,
  packetCount: capture.packetCount,
}
let read = text => {
  let captured = Capture.inspect(text)
  let hashes = Capture.prefixSizes->Array.map(prefix => {hash: sha256(), prefix})
  let observations: Map.t<int, sizes> = Map.make()
  let firstSeen = []
  captured.packets->Array.forEach((packet: Capture.wirePacket) => {
    let header = packet.header->String.toUpperCase
    hashes->Array.forEach(({hash, prefix}) => {
      let prefix = packet.prefix->String.slice(~start=0, ~end=prefix * 3 - 1)->String.toUpperCase
      hash->update(header ++ "\t" ++ prefix ++ "\n")
    })
    let sizes = switch observations->Map.get(packet.opcode) {
    | Some(sizes) => sizes
    | None =>
      let sizes = Map.make()
      observations->Map.set(packet.opcode, sizes)
      sizes
    }
    switch sizes->Map.get(packet.size) {
    | Some(previous) => previous.count = previous.count + 1
    | None =>
      sizes->Map.set(packet.size, {count: 1, firstMs: packet.time})
      firstSeen->Array.push({opcode: packet.opcode, size: packet.size})
    }
  })
  {
    source: captured.source,
    prefixSize: captured.prefixSize,
    packetCount: captured.packets->Array.length,
    fingerprints: hashes->Array.map(({hash, prefix}) => (prefix, finish(hash)))->Map.fromArray,
    observations,
    firstSeen,
  }
}

let sameSource = (left: Capture.source, right: Capture.source) =>
  left.build == right.build &&
  left.region == right.region &&
  left.pluginVersion == right.pluginVersion

let duplicate = captures =>
  captures->Array.someWithIndex((left, index) =>
    captures
    ->Array.slice(~start=index + 1)
    ->Array.some(right => {
      // A common prefix detects retimed or reformatted duplicates across different capture limits.
      let shared = min(left.prefixSize, right.prefixSize)
      left.fingerprints->Map.get(shared) == right.fingerprints->Map.get(shared)
    })
  )
let observation = (capture, {opcode, size}: packet) =>
  capture.observations->Map.get(opcode)->Option.flatMap(sizes => sizes->Map.get(size))

let compareCaptures = (baselineSource, actionSources): comparison => {
  if actionSources->Array.length < 2 {
    JsError.throwWithMessage("Provide at least two independent action captures.")
  }
  let baseline = read(baselineSource)
  let actions = actionSources->Array.map(read)
  if baseline.packetCount == 0 || actions->Array.some(capture => capture.packetCount == 0) {
    JsError.throwWithMessage("Candidate comparison requires nonempty baseline and action captures.")
  }
  if actions->Array.some(capture => !sameSource(capture.source, baseline.source)) {
    JsError.throwWithMessage("Capture region, game build and plugin version must match.")
  }
  if duplicate([baseline]->Array.concat(actions)) {
    JsError.throwWithMessage(
      "Candidate comparison requires distinct baseline and action packet captures.",
    )
  }
  let first = actions->Array.get(0)->Option.getOrThrow
  let packets = first.firstSeen->Array.filterMap(packet =>
    if Option.isSome(observation(baseline, packet)) {
      None
    } else {
      let evidence = actions->Array.filterMap(capture => observation(capture, packet))
      evidence->Array.length != actions->Array.length
        ? None
        : Some({
            opcode: packet.opcode,
            size: packet.size,
            actionCounts: evidence->Array.map(entry => entry.count),
            firstSeen: evidence->Array.map(entry => entry.firstMs),
          })
    }
  )
  {
    version: 1,
    kind: "capture_comparison",
    baseline: sample(baseline),
    actions: actions->Array.map(sample),
    packets,
  }
}

let packetCoverage = (captures, opcode, minimum): coverage => {
  let mismatches = Set.make()
  let readable = ref(false)
  let complete = ref(false)
  captures->Array.forEach(capture =>
    capture.observations
    ->Map.get(opcode)
    ->Option.forEach(sizes =>
      sizes->Map.forEachWithKey(
        (_observed, size) => {
          if Int.toFloat(size) < minimum {
            mismatches->Set.add(size)->ignore
          } else {
            readable := true
            complete := complete.contents || Int.toFloat(capture.prefixSize) >= minimum
          }
        },
      )
    )
  )
  let status = if complete.contents {
    Complete
  } else if readable.contents {
    Truncated
  } else if mismatches->Set.size > 0 {
    LengthMismatch
  } else {
    Unobserved
  }
  // Trailing bytes do not make a readable packet a length mismatch.
  let mismatches = mismatches->Set.values->Array.fromIterator
  mismatches->Array.sort(Int.compare)
  {status, mismatches}
}

let groupKey = (sample: capture) => sample.source.build ++ ":" ++ sample.source.pluginVersion
let regionalCoverage = (region, profile: Profile.regional, regional): array<group> => {
  let byBuild = Map.make()
  regional->Array.forEach(sample => {
    let key = groupKey(sample)
    switch byBuild->Map.get(key) {
    | Some(matching) => matching->Array.push(sample)
    | None => byBuild->Map.set(key, [sample])
    }
  })
  byBuild
  ->Map.values
  ->Array.fromIterator
  ->Array.map(matching => {
    let sample = matching->Array.get(0)->Option.getOrThrow(~message="Missing capture group.")
    let withSource = origin =>
      matching->Array.filter(sample => sample.source.regionSource == origin)
    let confirmed = withSource(Capture.Packet)
    let profileMatched = sample.source.build == profile.build
    let packets = if profileMatched {
      profile.packets
      ->Dict.toArray
      ->Array.map(((name, packet)): layout => {
        let {opcode, minimumBytes} = packet
        let evidence = packetCoverage(matching, opcode, minimumBytes)
        let confirmed =
          confirmed->Array.length == 0
            ? Null.null
            : Null.make(packetCoverage(confirmed, opcode, minimumBytes))
        {name, opcode, minimum: minimumBytes, coverage: evidence, confirmed}
      })
    } else {
      []
    }
    {
      region,
      build: sample.source.build,
      pluginVersion: sample.source.pluginVersion,
      captureCount: matching->Array.length,
      configuredBuild: profile.build,
      profileMatched,
      regionSources: {
        packet: confirmed->Array.length,
        operator: withSource(Capture.Operator)->Array.length,
        profile: withSource(Capture.Profile)->Array.length,
      },
      packets,
    }
  })
}
let coverage = (profileSource, sources): coverageReport => {
  let profiles = ZodSchema.parse(Profile.sourceTable, profileSource)
  let samples = sources->Array.map(read)
  let groups = Profile.regions->Array.flatMap(region => {
    let regional = samples->Array.filter(sample => sample.source.region == region)
    if regional->Array.length == 0 {
      []
    } else {
      let profile = ZodSchema.parse(
        Profile.localProfile,
        profiles->Dict.get(Profile.regionName(region)),
      )
      regionalCoverage(region, profile, regional)
    }
  })
  {version: 1, kind: "capture_coverage", groups}
}
