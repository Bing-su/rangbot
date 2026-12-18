module Codec = SettingsCodec
module Check = LogTest.Check
module Surface = SurfaceOptions
let equal = LogTest.equal
let partial = EncounterScenario.partial
let text = EncounterDriver.text
let check = (title, run) => Vitest.verify("settings format " ++ title, run)
let defaults = Codec.defaults
let decode = Codec.decode
let encode = value => Codec.encode(Replay.raw(value))

@module("smol-toml") external toml: 'value => string = "stringify"
@module("fast-check") external record: 'generators => Check.generator<unknown> = "record"
@module("fast-check")
external optionalRecord: (
  'generators,
  {"requiredKeys": array<string>},
) => Check.generator<unknown> = "record"
@module("fast-check") external constant: 'value => Check.generator<'value> = "constant"
@module("fast-check") external boolean: unit => Check.generator<bool> = "boolean"
@module("fast-check") external string: 'limits => Check.generator<string> = "string"
@module("fast-check") external matching: RegExp.t => Check.generator<string> = "stringMatching"
@send external filter: (Check.generator<'a>, 'a => bool) => Check.generator<'a> = "filter"
@module("fast-check")
external dictionary: (
  Check.generator<string>,
  Check.generator<'value>,
  'limits,
) => Check.generator<dict<'value>> = "dictionary"
@set external setRawLanguage: (Codec.saved, string) => unit = "logLanguage"
@val external copy: 'value => 'value = "structuredClone"
@val @scope("Object") external merge: (dict<unit>, 'a, 'b) => unknown = "assign"
@val @scope("Reflect") external delete: ('value, string) => bool = "deleteProperty"
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

let numbers = (minimum, maximum) => Check.integer({"min": minimum, "max": maximum})
let position = record({
  "left": numbers(-2147483648.0, 2147483647.0),
  "top": numbers(-2147483648.0, 2147483647.0),
})
let positions = optionalRecord(
  {"overlayPosition": position, "alertsPosition": position},
  {"requiredKeys": []},
)
let dimensions = record({"width": numbers(240.0, 900.0), "height": numbers(120.0, 1600.0)})
let opacity = record({"background": numbers(0.0, 100.0), "content": numbers(0.0, 100.0)})
let optionKeys = matching(/^[A-Za-z0-9._-]{1,16}$/)->filter(key => key != "__proto__")
// Keep generated values under the 256-unit option limit while exercising TOML escapes.
let optionValues = string({
  "unit": Check.constants(["a", "한", "😀", "\n", "\t", "\"", "\\", "é"]),
  "maxLength": 40,
})
let persisted = record({
  "version": constant(12),
  "uiLanguage": Check.constants(["en", "ko", "system"]),
  "contentLanguage": Check.constants(["en", "ko", "followUi"]),
  "logLanguage": Check.constants(["followPlugin", "en", "ko"]),
  "alertOutput": Check.constants(["textAndSound", "sound", "text", "none"]),
  "overlayAlerts": boolean(),
  "overlayTimeline": boolean(),
  "soundEnabled": boolean(),
  "speechEnabled": boolean(),
  "overlayScale": Check.constants([75, 100, 125, 150]),
  "overlayStyle": Check.constants(["light", "dark"]),
  "timelineDensity": Check.constants(["comfortable", "compact"]),
  "timelineOptions": record({
    "fps": Check.constants([30, 60]),
    "motion": Check.constants(["none", "reduced", "brief", "smooth"]),
    "history": Check.constants([0, 1, 2]),
    "progressSeconds": Check.constants([10, 15, 20]),
    "structure": boolean(),
    "decimals": Check.constants(["always", "imminent"]),
  }),
  "surfaceSizes": record({"timeline": dimensions, "alerts": dimensions}),
  "surfaceOpacity": record({"timeline": opacity, "alerts": opacity}),
  "triggerOptions": dictionary(optionKeys, optionValues, {"maxKeys": 4}),
})

check("normalizes the previous default only on read and never saves it as a preference", () => {
  let previous = copy(defaults)
  setRawLanguage(previous, "unknown")
  partial(
    decode(Some(toml(previous))),
    {"kind": "loaded", "value": {"logLanguage": "followPlugin"}},
  )
  Vitest.expect(() => encode(previous))->errorMatches("logLanguage")
})
["followPlugni", "ja"]->Array.forEach(logLanguage =>
  check("rejects unsupported log preference " ++ logLanguage, () => {
    let invalid = copy(defaults)
    setRawLanguage(invalid, logLanguage)
    let raw = toml(invalid)
    equal(decode(Some(raw)), Codec.Invalid({raw: raw}))
  })
)
let missingDefaults = () =>
  switch decode(None) {
  | Missing({value}) => value
  | _ => JsError.throwWithMessage("Expected default settings")
  }

check("rejects invalid opacity percentages and overlay scales", () => {
  let value = missingDefaults()
  let opacity = value.surfaceOpacity
  Vitest.expect(() =>
    encode({...value, surfaceOpacity: {...opacity, timeline: {background: -1.0, content: 50.0}}})
  )->errorMatches("Too small")
  Vitest.expect(() =>
    encode({...value, surfaceOpacity: {...opacity, alerts: {background: 80.0, content: 101.0}}})
  )->errorMatches("Too big")
  Vitest.expect(() => encode({...value, overlayScale: 0}))->errorMatches(
    "Invalid option: expected one of 75|100|125|150",
  )
})

check(
  "round-trips independent preferences, signed window positions and Unicode options without mutation",
  () => {
    Check.verify(
      Check.twoArguments(persisted, positions, (preferences, windows) => {
        let value = merge(dict{}, preferences, windows)
        let original = copy(value)
        // TOML round-trips the values in null-prototype option maps.
        equal(decode(Some(Codec.encode(value))), {"kind": "loaded", "value": value})
        equal(value, original)
      }),
      {"numRuns": 100},
    )
  },
)

check("preserves source text when an option key would be dropped", () => {
  let value = missingDefaults()
  let triggerOptions = Dict.fromArray([("__proto__", "keep this value")])
  let source = {...value, triggerOptions}
  let raw = toml(source)
  partial(decode(Some(toml({...source, triggerOptions: dict{}}))), {"kind": "loaded"})
  Vitest.expect(() => encode(source))->errorMatches("Unsupported option key")
  equal(decode(Some(raw)), Codec.Invalid({raw: raw}))
  equal(triggerOptions->Dict.toArray, [("__proto__", "keep this value")])
})

[0, 1, 6, 11, 13, 99]->Array.forEach(version =>
  check("preserves unsupported version " ++ text(version) ++ " without migration", () => {
    let raw = `version = ${text(version)}
private = "keep"`
    equal(decode(Some(raw)), Codec.Unsupported({raw, version}))
  })
)

check("preserves ordinary object-property names as option keys", () => {
  let value = {
    ...missingDefaults(),
    triggerOptions: dict{
      "constructor": "constructor value",
      "prototype": "prototype value",
      "toString": "string value",
    },
  }
  equal(decode(Some(encode(value))), Codec.Loaded({value: value}))
})

check("provides defaults only when the file is absent", () => {
  decode(None)
  ->Vitest.expect
  ->LogTest.strictlyEqual({
    "kind": "missing",
    "value": {
      "alertsPosition": None,
      "alertOutput": "textAndSound",
      "surfaceSizes": Surface.surfaceSize.defaults,
      "surfaceOpacity": Surface.surfaceOpacity.defaults,
      "contentLanguage": "followUi",
      "logLanguage": "followPlugin",
      "overlayAlerts": true,
      "overlayScale": 100,
      "overlayStyle": "light",
      "overlayTimeline": true,
      "soundEnabled": true,
      "speechEnabled": true,
      "timelineDensity": "comfortable",
      "timelineOptions": {
        "fps": 60,
        "motion": "smooth",
        "history": 1,
        "progressSeconds": 15,
        "structure": true,
        "decimals": "imminent",
      },
      "triggerOptions": dict{},
      "uiLanguage": "system",
      "version": 12,
    },
  })
})

check("loads older version 12 settings with their channel preferences intact", () => {
  let value = {...defaults, soundEnabled: false, speechEnabled: false, overlayAlerts: false}
  let legacy = copy(value)
  delete(legacy, "alertOutput")->ignore
  delete(legacy, "timelineOptions")->ignore
  let restored = {
    ...value,
    alertOutput: TextAndSound,
    timelineOptions: {
      fps: 60,
      motion: Smooth,
      history: 1,
      progressSeconds: 15,
      structure: true,
      decimals: Imminent,
    },
  }
  equal(decode(Some(toml(legacy))), Codec.Loaded({value: restored}))
})

check("preserves malformed or unsupported settings for recovery", () => {
  let malformed = "[broken"
  let unsupported = "version = 99\nuiLanguage = 'ko'"
  decode(Some(malformed))->Vitest.expect->LogTest.strictlyEqual(Codec.Invalid({raw: malformed}))
  decode(Some(unsupported))
  ->Vitest.expect
  ->LogTest.strictlyEqual(Codec.Unsupported({raw: unsupported, version: 99}))
  decode(Some("version = 12"))
  ->Vitest.expect
  ->LogTest.strictlyEqual(Codec.Invalid({raw: "version = 12"}))
  Vitest.expect(() => encode({...defaults, version: 1}))->errorMatches("version")
})
