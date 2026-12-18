// Register once on ActionExecution. A personal ActionEffect may arrive after
// another hit or after the encounter has cleared this mechanic's sequence.
type hit = {key: string, announced: bool}
type t = array<hit>

let record = (hits: t, key) => hits->Array.concat([{key, announced: false}])

let claimPersonal = (hits: t, key) => {
  let index = hits->Array.findIndex(hit => hit.key == key && !hit.announced)
  if index < 0 {
    None
  } else {
    let updated = hits->Array.mapWithIndex((hit, i) => i == index ? {...hit, announced: true} : hit)
    Some((updated, index + 1))
  }
}
