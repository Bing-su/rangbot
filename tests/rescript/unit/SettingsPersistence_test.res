module Controller = SettingsController
module Codec = SettingsCodec

type storage = {getItem: string => Null.t<string>, setItem: (string, string) => unit}
type fixture = {
  controller: Controller.controller,
  stored: Map.t<string, string>,
  diagnostics: array<DiagnosticRecord.kind>,
  contexts: array<ReplayRecording.context>,
  rejectContextOnce: ref<bool>,
}
@module("vite-plus/test") @scope("vi") external stub: (string, 'value) => unit = "stubGlobal"
@module("vite-plus/test") @scope("vi") external restore: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"

let key = "rangbot.settings"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let check = (title, run) => Vitest.verify("settings controller persistence " ++ title, run)
let encode = state => Codec.encode(Replay.raw(state))
let setup = raw => {
  let stored = Map.make()
  raw->Option.forEach(value => stored->Map.set(key, value))
  let storage: storage = {
    getItem: key => stored->Map.get(key)->Null.fromOption,
    setItem: (key, value) => stored->Map.set(key, value),
  }
  stub("localStorage", storage)
  let diagnostics = []
  let contexts = []
  let rejectContextOnce = ref(false)
  let controller = Controller.create({
    diagnostic: kind => diagnostics->Array.push(kind)->ignore,
    hasHost: () => false,
    hasInput: () => false,
    setContext: context => {
      contexts->Array.push(context)->ignore
      if rejectContextOnce.contents {
        rejectContextOnce := false
        JsError.throwWithMessage("Another active option is invalid")
      }
    },
  })
  controller.load()
  {controller, stored, diagnostics, contexts, rejectContextOnce}
}
let load = stored => Codec.decode(stored->Map.get(key))
let refuseWrite = () =>
  stub("localStorage", {"setItem": () => JsError.throwWithMessage("Storage unavailable")})
let booleanOption = defaultValue => {
  let parsed = ZodSchema.parse(
    ContentOptionSchema.contentSettingsSchema,
    {
      "titleKey": "title",
      "options": [
        {"id": "enabled", "kind": "boolean", "labelKey": "enabled", "defaultValue": defaultValue},
      ],
    },
  )
  EncounterScenario.at(parsed.options, 0)
}
afterEach(restore)

check("applies the output mode without overwriting either overlay switch", () => {
  let {controller} = setup(None)
  controller.savePreferences({
    overlayTimeline: false,
    overlayAlerts: true,
    alertOutput: Sound,
  })->ignore
  equal(controller.visibility, {"overlayTimeline": false, "overlayAlerts": false})
  equal(controller.audioEnabled, true)
  controller.savePreferences({alertOutput: Text})->ignore
  equal(controller.visibility, {"overlayTimeline": false, "overlayAlerts": true})
  equal(controller.audioEnabled, false)
  controller.savePreferences({overlayAlerts: false})->ignore
  equal(controller.visibility.overlayAlerts, false)
})

check("keeps opacity changes on the selected window across reloads", () => {
  let {controller, stored} = setup(None)
  controller.setOpacity(Background, 17.0)->ignore
  controller.selectSurface(Alerts)
  controller.setOpacity(Content, 42.0)->ignore
  let restored = setup(stored->Map.get(key)).controller
  equal(
    restored.appearance.surfaceOpacity,
    {
      "timeline": {"background": 17.0, "content": 100.0},
      "alerts": {"background": 80.0, "content": 42.0},
    },
  )
})

check("persists language modes without replacing them with resolved languages", () => {
  let {controller, stored} = setup(None)
  equal(controller.savePreferences({}), true)
  partial(
    load(stored),
    {"kind": "loaded", "value": {"uiLanguage": "system", "contentLanguage": "followUi"}},
  )
})

check("saves an offline content choice before committing or propagating context", () => {
  let {controller, stored, contexts} = setup(
    Some(encode({...Codec.defaults, triggerOptions: dict{"other.keep": "preserved"}})),
  )
  let option = booleanOption(true)
  equal(controller.selectContentOption("example", option, "false"), true)
  equal(controller.state.triggerOptions, {"other.keep": "preserved", "example.enabled": "false"})
  equal(contexts, [{"logLanguage": "unknown", "options": controller.state.triggerOptions}])
  partial(
    load(stored),
    {"kind": "loaded", "value": {"triggerOptions": controller.state.triggerOptions}},
  )
  let previous = stored->Map.get(key)
  contexts->Array.splice(~start=0, ~remove=contexts->Array.length, ~insert=[])
  refuseWrite()
  equal(controller.selectContentOption("example", option, "true"), false)
  equal(controller.state.triggerOptions->Dict.get("example.enabled"), Some("false"))
  equal(stored->Map.get(key), previous)
  equal(contexts, [])
})

check("preserves unsupported data when a preference changes", () => {
  let raw = "version = 999\nprivate = \"keep\""
  let {controller, stored, diagnostics} = setup(Some(raw))
  equal(controller.savePreferences({soundEnabled: false}), false)
  equal(stored->Map.get(key), Some(raw))
  equal(diagnostics, ["settingsError"])
})

check(
  "retains saved repairs and reports context application failures until the remaining choices are valid",
  () => {
    let {controller, stored, rejectContextOnce} = setup(
      Some(encode({...Codec.defaults, triggerOptions: dict{"other.invalid": "preserved"}})),
    )
    let option = booleanOption(false)
    rejectContextOnce := true
    equal(controller.selectContentOption("example", option, "true"), false)
    equal(controller.state.settingsApplyFailed, true)
    partial(
      load(stored),
      {
        "kind": "loaded",
        "value": {"triggerOptions": {"other.invalid": "preserved", "example.enabled": "true"}},
      },
    )
    equal(controller.selectContentOption("example", option, "false"), true)
    equal(controller.state.settingsApplyFailed, false)
  },
)

let beginDrag = (controller: Controller.controller) =>
  controller.receivePosition(
    Timeline,
    {enabled: true, size: Some({width: 700.0, height: 600.0}), position: None},
  )
check("saves committed geometry while dragging, then commits only when positioning ends", () => {
  let {controller, stored} = setup(None)
  let original = controller.state.surfaceSizes.timeline.width
  beginDrag(controller)
  controller.savePreferences({})->ignore
  partial(
    load(stored),
    {"kind": "loaded", "value": {"surfaceSizes": {"timeline": {"width": original}}}},
  )
  controller.receivePosition(
    Timeline,
    {enabled: false, size: None, position: Some({left: 120.0, top: 80.0})},
  )
  partial(
    load(stored),
    {
      "kind": "loaded",
      "value": {
        "surfaceSizes": {"timeline": {"width": 700.0}},
        "overlayPosition": {"left": 120, "top": 80},
      },
    },
  )
})

check("retains the active preference and prior stored data when writing fails", () => {
  let {controller, stored} = setup(None)
  controller.savePreferences({})->ignore
  let previous = stored->Map.get(key)
  refuseWrite()
  equal(controller.savePreferences({soundEnabled: false}), false)
  equal(controller.state.soundEnabled, false)
  equal(controller.state.settingsFailed, true)
  equal(stored->Map.get(key), previous)
})

check("publishes one completed position change and keeps the prior snapshot intact", () => {
  let {controller, stored} = setup(None)
  let written = ref(None)
  let calls = ref(0)
  beginDrag(controller)
  let before = controller.getSnapshot()
  let unsubscribe = controller.subscribe(() => {
    calls := calls.contents + 1
    written := stored->Map.get(key)
  })
  controller.receivePosition(
    Timeline,
    {enabled: false, size: None, position: Some({left: 42.0, top: 60.0})},
  )
  equal(calls.contents, 1)
  equal(before.surfacePositioning.timeline, true)
  equal(before.surfacePositions.timeline, None)
  equal(controller.getSnapshot().surfacePositioning.timeline, false)
  partial(
    Codec.decode(written.contents),
    {
      "kind": "loaded",
      "value": {
        "surfaceSizes": {"timeline": {"width": 700.0}},
        "overlayPosition": {"left": 42, "top": 60},
      },
    },
  )
  unsubscribe()
  controller.selectSurface(Alerts)
  equal(calls.contents, 1)
})

check("locks writes after a failed reload and recovers after a valid reload", () => {
  let {controller, stored} = setup(None)
  let unsupported = "version = 999"
  stored->Map.set(key, unsupported)
  controller.load()
  equal(controller.savePreferences({soundEnabled: false}), false)
  equal(stored->Map.get(key), Some(unsupported))
  stored->Map.set(key, encode(Codec.defaults))
  controller.load()
  equal(controller.state.settingsFailed, false)
  equal(controller.savePreferences({soundEnabled: true}), true)
})

check("restores defaults when a previously loaded settings file was removed", () => {
  let {controller, stored} = setup(Some(encode({...Codec.defaults, overlayScale: 150})))
  stored->Map.clear
  controller.load()
  equal(controller.state.overlayScale, Codec.defaults.overlayScale)
  equal(stored->Map.size, 0)
})

check("preserves external changes between load and save and resumes after reload", () => {
  let {controller, stored} = setup(None)
  equal(controller.savePreferences({soundEnabled: false}), true)
  let other = encode({...Codec.defaults, uiLanguage: "ko"})
  stored->Map.set(key, other)
  equal(controller.savePreferences({speechEnabled: true}), false)
  equal(stored->Map.get(key), Some(other))
  equal(controller.state.settingsFailed, true)
  controller.load()
  equal(controller.savePreferences({speechEnabled: true}), true)
  partial(load(stored), {"value": {"uiLanguage": "ko", "speechEnabled": true}})
  stored->Map.delete(key)->ignore
  equal(controller.savePreferences({soundEnabled: false}), false)
  equal(stored->Map.has(key), false)
})

check("protects a newer format written after startup", () => {
  let {controller, stored} = setup(None)
  let newer = "version = 999\nprivate = true"
  stored->Map.set(key, newer)
  equal(controller.savePreferences({soundEnabled: false}), false)
  equal(stored->Map.get(key), Some(newer))
})
