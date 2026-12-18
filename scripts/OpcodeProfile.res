open ZodSchema

type region = | @as("Chinese") Chinese | @as("Global") Global | @as("Korean") Korean | @as("TC") Tc
let regions = [Chinese, Global, Korean, Tc]
external regionName: region => string = "%identity"
let upstreamRegion = region => region == Tc ? "TraditionalChinese" : regionName(region)

type packet = {opcode: int, @as("minimum_payload_bytes") minimumBytes: float}
type regional = {build: string, packets: dict<packet>}

let buildId = text()->matchText(/^\d{4}\.\d{2}\.\d{2}\.\d{4}\.\d{4}$/u)
let opcode = integer()->minInt(1)->maxInt(65_535)
let packet: t<packet> = strict({
  "opcode": opcode,
  "minimum_payload_bytes": finiteNumber()->integral->positive,
})
let regional: t<regional> = strict({"build": buildId, "packets": record(text(), packet)})

let uniqueOpcodes = (profile: regional) => {
  let packets = profile.packets->Dict.valuesToArray
  packets->Array.map((packet: packet) => packet.opcode)->Set.fromArray->Set.size ==
    packets->Array.length
}
let localProfile = regional->refineMessage(uniqueOpcodes, "Duplicate opcode in regional profile")
let sourceTable = record(text(), unknown())
