type storage = {
  getItem: string => Nullable.t<string>,
  setItem: (string, string) => unit,
}
type saved = SettingsCodec.saved
type baseline = Blocked | Writable(option<string>)
type t = {load: unit => SettingsCodec.load, save: saved => bool}

@send external read: (storage, string) => Nullable.t<string> = "getItem"
@send external write: (storage, string, string) => unit = "setItem"

let key = "rangbot.settings"
let create = (getStorage): t => {
  let baseline = ref(Blocked)
  let load = () => {
    baseline := Blocked
    try {
      let raw = read(getStorage(), key)->Nullable.toOption
      let result = SettingsCodec.decode(raw)
      switch result {
      | Loaded(_) | Missing(_) => baseline := Writable(raw)
      | Invalid(_) | Unsupported(_) | Error(_) => ()
      }
      result
    } catch {
    | _ => SettingsCodec.Error({})
    }
  }
  let save = value =>
    switch baseline.contents {
    | Blocked => false
    | Writable(expected) =>
      try {
        let encoded = SettingsCodec.encode(value)
        let storage = getStorage()

        // Another window may have replaced or deleted the document since load.
        if read(storage, key)->Nullable.toOption != expected {
          false
        } else {
          write(storage, key, encoded)
          baseline := Writable(Some(encoded))
          true
        }
      } catch {
      | _ => false
      }
    }
  {load, save}
}
