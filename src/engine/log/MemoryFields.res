type event = {entries: array<(string, string)>}

@tag("kind")
type field =
  | @as("missing") Missing({value?: string})
  | @as("duplicate") Duplicate({value?: string})
  | @as("value") Value({value: string})

// Duplicate evidence cannot establish a field, even when both values agree.
let readMemoryField = (event, key) => {
  let rec scan = (index, found) =>
    switch event.entries->Array.get(index) {
    | Some((name, value)) if name == key =>
      switch found {
      | None => scan(index + 1, Some(value))
      | Some(_) => Duplicate({})
      }
    | Some(_) => scan(index + 1, found)
    | None =>
      switch found {
      | Some(value) => Value({value: value})
      | None => Missing({})
      }
    }
  scan(0, None)
}

let memoryNpcId = event =>
  switch readMemoryField(event, "BNpcID") {
  | Value({value}) if HexFields.hexDigits->RegExp.test(value) => Some(HexFields.hexKey(value))
  | _ => None
  }

let memoryNumber = (event, key) =>
  switch readMemoryField(event, key) {
  | Value({value}) => ZodSchema.safeParse(LogWireFields.actDecimal, value).data
  | _ => None
  }

type position = {x: float, y: float}

// A complete sample comes from one memory record.
let memoryPosition = event =>
  switch (memoryNumber(event, "PosX"), memoryNumber(event, "PosY")) {
  | (Some(x), Some(y)) => Some({x, y})
  | _ => None
  }
