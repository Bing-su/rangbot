open ZodSchema

type descriptor
@val @scope("Object") external keys: dict<string> => array<string> = "keys"
@val @scope("Object")
external ownDescriptor: (unknown, string) => option<descriptor> = "getOwnPropertyDescriptor"

let triggerOptionKey = text()->matchText(/^[A-Za-z0-9._-]+$/)->limitText(64)
let triggerOptions =
  unknown()
  // Zod discards this key, so reject the original input if it would lose a stored value.
  ->refineMessage(value =>
    switch Type.Classify.classify(value) {
    | Null | Undefined => true
    | _ => ownDescriptor(value, "__proto__")->Option.isNone
    }
  , "Unsupported option key: __proto__")
  ->pipe(
    record(triggerOptionKey, text()->limitText(256))->refine(values =>
      values->keys->Array.length <= 64
    ),
  )
