type idFor = string => string

let pick = (pairs, savage): idFor =>
  normal =>
    switch pairs->Dict.get(normal) {
    | Some(hard) => savage ? hard : normal
    | None => JsError.throwWithMessage("Missing Criterion action pair for " ++ normal)
    }

let actionTable = (savage, entries) =>
  entries
  ->Array.map((((normal, hard), value)) => (savage ? hard : normal, value))
  ->EncounterDefinition.matchAbility
