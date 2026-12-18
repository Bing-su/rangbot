type instance
type translatorOptions = {lng: string, ns: string}
type interpolator
type formatter
type services = {interpolator: interpolator, formatter?: formatter}
type interpolation = {escapeValue: bool}
type callback = Nullable.t<unknown> => unit
type errorOptions = {cause: unknown}

@module("i18next") external create: unit => instance = "createInstance"
@module("i18next") external configure: ('options, callback) => instance = "createInstance"
@get external services: instance => services = "services"
@get external language: instance => string = "language"
@get external initialized: instance => bool = "isInitialized"
@send external init: (instance, 'options) => promise<unit> = "init"
@send external fixed: (instance, string) => LocalizedText.t = "getFixedT"
@send external exists: (instance, string, translatorOptions) => bool = "exists"
@send external addFormatter: (formatter, string, unknown => string) => unit = "add"
@send
external nest: (interpolator, string, (unknown, unknown) => string, dict<unit>) => string = "nest"
@send external translate: (instance, string, 'options) => 'result = "t"
@send external addResourceBundle: (instance, string, string, 'catalog) => unit = "addResourceBundle"
@new external causeError: (string, errorOptions) => JsError.t = "Error"

let requireInitialization = message =>
  cause =>
    cause
    ->Nullable.toOption
    ->Option.forEach(cause => JsError.throw(causeError(message, {cause: cause})))
