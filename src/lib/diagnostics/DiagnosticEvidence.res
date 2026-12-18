type status =
  | @as("passed") Passed
  | @as("failed") Failed
  | @as("manual") Manual
  | @as("pending") Pending
  | @as("unavailable") Unavailable

type values = dict<JSON.t>
type result = {
  testId: string,
  mode: string,
  status: string,
  code: string,
  durationMs: float,
  fixtureId?: string,
  expected?: JSON.t,
  actual?: JSON.t,
  logIds?: array<string>,
  stage?: string,
}

type recorded = {...result, recordedAt: string}

type run = {
  runId: string,
  selection: string,
  results: array<recorded>,
  environment: HostVersions.versions,
  schemaVersion: int,
  startedAt: string,
}

external json: values => JSON.t = "%identity"
external text: string => JSON.t = "%identity"
external number: float => JSON.t = "%identity"
external flag: bool => JSON.t = "%identity"
external nullableNumber: Null.t<float> => JSON.t = "%identity"
external nullableText: Null.t<string> => JSON.t = "%identity"
external nullableFlag: Null.t<bool> => JSON.t = "%identity"
external name: status => string = "%identity"
@val @scope("performance") external now: unit => float = "now"
@val @scope("Math") external round: float => float = "round"

let elapsed = start => round(now() -. start)
let optionalNumber = value => value->Null.fromOption->nullableNumber
let hostLog = id => id->Null.toOption->Option.mapOr([], id => ["host:" ++ Float.toString(id)])
let sameSource = (host, local) =>
  host->Null.toOption->Option.mapOr(false, source => local == Some(source))

let live = (testId, status, code, actual) => {
  let result: result = {testId, mode: "live", durationMs: 0.0, status: name(status), code}
  switch actual {
  | Some(actual) => {...result, actual: json(actual)}
  | None => result
  }
}

type fallback = {defaultValue: string}
type clipboard

@send external label: (LocalizedText.t, Nullable.t<unit>, string, fallback) => string = "call"
@val @scope("navigator") external clipboard: clipboard = "clipboard"
@send external writeText: (clipboard, string) => promise<unit> = "writeText"
@module("react")
external withStatus: (
  string,
  {"data-status": string, "className": string},
  React.element,
) => React.element = "createElement"
external toJson: 'a => JSON.t = "%identity"

let copy = value => writeText(clipboard, JSON.stringify(toJson(value), ~space=2))

let labelOr = (translate, key, value) => label(translate, Nullable.null, key, {defaultValue: value})

let testName = (translate, testId) => {
  let parts = testId->String.split(".")
  let key = parts->Array.slice(~start=0, ~end=2)->Array.join("_")->String.replaceAll("-", "_")
  let label = labelOr(translate, "diagnostics.checkNames." ++ key, testId)
  parts->Array.length > 2 ? label ++ " · " ++ parts->Array.slice(~start=2)->Array.join(".") : label
}
