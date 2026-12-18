type storageReader = {getItem: string => Nullable.t<string>}
type storageWriter = {setItem: (string, string) => unit}

type saved = SettingsCodec.saved
type loadResult = SettingsCodec.load

let decode = SettingsCodec.decode
let encode = SettingsCodec.encode

@send external read: (storageReader, string) => Nullable.t<string> = "getItem"
@send external write: (storageWriter, string, string) => unit = "setItem"

let key = "rangbot.settings"
let load = getStorage =>
  try {
    read(getStorage(), key)->Nullable.toOption->decode
  } catch {
  | _ => SettingsCodec.Error({})
  }

let save = (getStorage, value) =>
  try {
    let encoded = encode(value)
    write(getStorage(), key, encoded)
    true
  } catch {
  | _ => false
  }

type api = {
  load: (unit => storageReader) => loadResult,
  save: (unit => storageWriter, saved) => bool,
}
let settingsStore: api = {load, save}
