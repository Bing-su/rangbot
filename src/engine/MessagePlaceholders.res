@send external matches: (string, RegExp.t) => Iterator.t<array<string>> = "matchAll"

let collect = message => {
  let values = Set.make()
  message
  ->matches(/\{\{\s*-?\s*([^},]+)(?:,[^}]*)?\}\}/g)
  ->Array.fromIterator
  ->Array.forEach(match => {
    let name = match->Array.get(1)->Option.mapOr("", String.trim)
    values->Set.add(name)->ignore
  })
  values
}

let same = (expected, actual) =>
  expected->Set.size == actual->Set.size &&
    expected->Set.values->Array.fromIterator->Array.every(name => actual->Set.has(name))
