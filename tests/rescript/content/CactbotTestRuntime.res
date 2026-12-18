type display = {atMs: float, text: string, severity: string, durationMs: float}
type speech = {atMs: float, text: string}
type encounter = {file: string, zoneId: float, job: string, combatantDelayMs?: int}
type runtime = {
  display: array<display>,
  speech: array<speech>,
  log: string => unit,
  reset: unit => unit,
}
type url
type popup
type constructor
type configured = {
  @as("AudioAllowed") audioAllowed: bool,
  @as("SpokenAlertsEnabled") spokenAlertsEnabled: bool,
  @as("SoundAlertsEnabled") soundAlertsEnabled: bool,
  @as("ParserLanguage") parserLanguage: string,
  @as("AlertsLanguage") alertsLanguage: string,
}
type timeline = {
  @as("IsReady") ready: unit => bool,
  @as("SetTimelines") setTimelines: unit => unit,
  @as("StopCombat") stopCombat: unit => unit,
}
type job = {detail: {"name": string, "job": string}}
type zone = {zoneID: float, zoneName: string}
type netlog = {rawLine: string, line: array<string>}
type overlayReply = {combatants?: array<unknown>}
type request = {text: string}
type handler = (string, request => promise<overlayReply>) => unit
type overlay = {setOverlayHandlerOverride: handler}
type mock
type popupModule = {@as("PopupText") popupText: constructor}
type imported<'a> = {@as("default") default_: 'a}
type triggers = {triggers: array<unknown>}

@module("node:path") external join: (string, string) => string = "join"
@module("node:url") external pathUrl: string => url = "pathToFileURL"
@get external href: url => string = "href"
@val external browserGlobal: unknown = "globalThis"
@val @scope("Date") external now: unit => float = "now"
@val external later: (unit => unit, int) => unit = "setTimeout"
@val @scope("Object")
external configure: (dict<unit>, unknown, configured) => configured = "assign"
@get external prototype: constructor => popup = "prototype"
@set external audioAllowed: (configured, bool) => unit = "AudioAllowed"
let makePopup: (
  constructor,
  configured,
  timeline,
  dict<triggers>,
) => popup = %raw(`(Constructor, options, timeline, files) => new Constructor(options, timeline, files)`)
let importSource: string => promise<unknown> = %raw(`url => import(/* @vite-ignore */ url)`)
@send external onJob: (popup, job) => unit = "OnJobChange"
@send external onZone: (popup, zone) => unit = "OnChangeZone"
@send external onLog: (popup, netlog) => unit = "OnNetLog"
@send external reset: popup => unit = "Reset"
@module("vite-plus/test") @scope("vi") external stubGlobal: (string, 'value) => unit = "stubGlobal"
@module("vite-plus/test") @scope("vi") external spyOn: (popup, string) => mock = "spyOn"
@send external implementation: (mock, 'callback) => unit = "mockImplementation"
@module("zod") @scope("z") external callable: unit => ZodSchema.t<unknown> = "function"
@module("zod") @scope("z") external custom: (unknown => bool) => ZodSchema.t<'value> = "custom"
@module("zod") @scope("z") external loose: 'fields => ZodSchema.t<'value> = "looseObject"

let parseCallable = value => ZodSchema.safeParse(callable(), value).data->Option.isSome
let loadRuntime = async (source, encounterFile) => {
  let load = async (relativePath, schema) => {
    let url = join(source, relativePath)->pathUrl->href
    ZodSchema.parse(schema, await importSource(url))
  }
  let popupSchema: ZodSchema.t<popupModule> = ZodSchema.object({"PopupText": custom(parseCallable)})
  let defaultSchema: ZodSchema.t<imported<unknown>> = ZodSchema.object({"default": loose(dict{})})
  let triggerSchema: ZodSchema.t<imported<triggers>> = ZodSchema.object({
    "default": loose({"triggers": ZodSchema.array(ZodSchema.unknown())}),
  })
  let overlaySchema: ZodSchema.t<overlay> = ZodSchema.object({
    "setOverlayHandlerOverride": custom(parseCallable),
  })
  await Promise.all4((
    load("ui/raidboss/popup-text.ts", popupSchema),
    load("ui/raidboss/raidboss_options.ts", defaultSchema),
    load(encounterFile, triggerSchema),
    load("resources/overlay_plugin_api.ts", overlaySchema),
  ))
}

// Replace browser and host calls while PopupText runs its source matching, timing and output.
let prepare = async (source, language, combatants, encounter: encounter): runtime => {
  stubGlobal("window", browserGlobal)
  stubGlobal("document", {"getElementById": _ => Null.null, "addEventListener": () => ()})
  stubGlobal("location", {"search": ""})
  stubGlobal(
    "OverlayPluginApi",
    {
      "ready": true,
      "callHandler": (_message: string, callback: option<string => unit>) =>
        callback->Option.forEach(call => call("{}")),
    },
  )
  let (runtime, defaults, content, overlay) = await loadRuntime(source, encounter.file)
  let display = []
  let speech = []
  let prototype = prototype(runtime.popupText)
  spyOn(prototype, "HookOverlays")->implementation(() => ())
  spyOn(prototype, "AddDebugInstructions")->implementation(() => ())
  spyOn(prototype, "_createTextFor")->implementation((_helper, text, severity, _key, duration) =>
    display->Array.push({atMs: now(), text, severity, durationMs: duration *. 1000.0})->ignore
  )
  overlay.setOverlayHandlerOverride("getCombatants", async _ => {
    switch encounter.combatantDelayMs {
    | None => ()
    | Some(delay) => await Promise.make((resolve, _) => later(resolve, delay))
    }
    {combatants: combatants}
  })
  overlay.setOverlayHandlerOverride("cactbotSay", async ({text}) => {
    speech->Array.push({atMs: now(), text})->ignore
    {combatants: ?None}
  })
  let options = configure(
    dict{},
    defaults.default_,
    {
      audioAllowed: false,
      spokenAlertsEnabled: true,
      soundAlertsEnabled: false,
      parserLanguage: "en",
      alertsLanguage: language,
    },
  )
  let popup = makePopup(
    runtime.popupText,
    options,
    {ready: () => true, setTimelines: () => (), stopCombat: () => ()},
    Dict.fromArray([(encounter.file, content.default_)]),
  )
  // Allow speech after setup so the host override captures it without opening a permission prompt.
  audioAllowed(options, true)
  popup->onJob({detail: {"name": "Player", "job": encounter.job}})
  popup->onZone({zoneID: encounter.zoneId, zoneName: encounter.file})
  {
    display,
    speech,
    log: rawLine => popup->onLog({rawLine, line: rawLine->String.split("|")}),
    reset: () => popup->reset,
  }
}
