open ZodSchema

let actorIdSchema =
  text()
  ->matchText(HexFields.hexDigits)
  ->transform(HexFields.hexKey)
  ->pipe(text()->limitText(8))
  ->transform(HexFields.observedActorId)

let normalizeActorId = value => value == "" ? None : parse(actorIdSchema, value)

let sameActor = (left, right) =>
  switch (left, right) {
  | (Some(left), Some(right)) =>
    // Padded and unpadded spellings refer to the same actor.
    switch normalizeActorId(left) {
    | Some(id) => normalizeActorId(right) == Some(id)
    | None => false
    }
  | _ => false
  }
