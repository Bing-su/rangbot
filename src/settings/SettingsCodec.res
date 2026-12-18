open ZodSchema

type saved = {
  alertOutput: string,
  contentLanguage: string,
  logLanguage: string,
  uiLanguage: string,
  overlayPosition?: SurfacePosition.position,
  alertsPosition: option<SurfacePosition.position>,
  speechEnabled: bool,
  soundEnabled: bool,
  overlayAlerts: bool,
  overlayTimeline: bool,
  triggerOptions: dict<string>,
  overlayScale: int,
  timelineDensity: string,
  timelineOptions: TimelinePreferences.options,
  overlayStyle: string,
  surfaceSizes: SurfacePosition.surfaces<SurfacePosition.size>,
  surfaceOpacity: SurfacePosition.surfaces<SurfaceGeometry.opacity>,
  version: int,
}
@tag("kind")
type load =
  | @as("loaded") Loaded({value: saved})
  | @as("missing") Missing({value: saved})
  | @as("unsupported") Unsupported({raw: string, version: int})
  | @as("invalid") Invalid({raw: string})
  | @as("error") Error({raw?: string})

type header = {version: int}
@module("smol-toml") external parseToml: string => unknown = "parse"
@module("smol-toml") external stringifyToml: saved => string = "stringify"
@get external language: unknown => option<string> = "logLanguage"
@set external setLanguage: (unknown, string) => unit = "logLanguage"
external alertOutputName: AlertOutput.alertOutputMode => string = "%identity"

let version = 12
let defaults: saved = {
  alertOutput: alertOutputName(AlertOutput.defaultMode),
  alertsPosition: None,
  contentLanguage: "followUi",
  logLanguage: "followPlugin",
  overlayAlerts: true,
  overlayScale: SurfaceOptions.overlayScale.defaultValue,
  overlayStyle: "light",
  overlayTimeline: true,
  timelineDensity: "comfortable",
  timelineOptions: TimelinePreferences.defaults,
  surfaceSizes: SurfaceOptions.surfaceSize.defaults,
  surfaceOpacity: SurfaceOptions.surfaceOpacity.defaults,
  soundEnabled: true,
  speechEnabled: true,
  triggerOptions: Dict.make(),
  uiLanguage: "system",
  version,
}

let position: t<option<SurfacePosition.position>> =
  strict({"left": int32(), "top": int32()})->optional
let settingsSchema: t<saved> = strict({
  "contentLanguage": LanguagePreferences.contentLanguage,
  "logLanguage": LanguagePreferences.logLanguage,
  "uiLanguage": LanguagePreferences.interfaceLanguage,
  "overlayPosition": position,
  "alertsPosition": position,
  "speechEnabled": boolean(),
  "soundEnabled": boolean(),
  "alertOutput": AlertOutput.schema->default(AlertOutput.defaultMode),
  "overlayAlerts": boolean(),
  "overlayTimeline": boolean(),
  "triggerOptions": TriggerOptions.triggerOptions,
  "overlayScale": SurfaceOptions.overlayScale.schema,
  "timelineDensity": SurfaceOptions.presentation.timelineDensity,
  "timelineOptions": TimelinePreferences.schema->default(TimelinePreferences.defaults),
  "overlayStyle": SurfaceOptions.presentation.style,
  "surfaceSizes": strict({
    "timeline": SurfaceOptions.surfaceSize.schema,
    "alerts": SurfaceOptions.surfaceSize.schema,
  })->default(SurfaceOptions.surfaceSize.defaults),
  "surfaceOpacity": strict({
    "timeline": SurfaceOptions.surfaceOpacity.schema,
    "alerts": SurfaceOptions.surfaceOpacity.schema,
  })->default(SurfaceOptions.surfaceOpacity.defaults),
  "version": literal(version),
})
let headerSchema: t<header> = object({"version": integer()->nonnegative})

let read = raw => {
  let document = parseToml(raw)
  switch safeParse(headerSchema, document).data {
  | Some(header) if header.version != version => Unsupported({raw, version: header.version})
  | _ =>
    // The old version-12 default meant the same thing as following the plugin.
    if language(document) == Some("unknown") {
      setLanguage(document, defaults.logLanguage)
    }
    switch safeParse(settingsSchema, document).data {
    | Some(value) => Loaded({value: value})
    | None => Invalid({raw: raw})
    }
  }
}

let decode = raw =>
  switch raw {
  | None => Missing({value: defaults})
  | Some(raw) =>
    try {
      read(raw)
    } catch {
    | _ => Invalid({raw: raw})
    }
  }
let encode = input => parse(settingsSchema, input)->stringifyToml

type api = {
  decode: option<string> => load,
  defaults: saved,
  encode: unknown => string,
  version: int,
}
let settings: api = {decode, defaults, encode, version}
