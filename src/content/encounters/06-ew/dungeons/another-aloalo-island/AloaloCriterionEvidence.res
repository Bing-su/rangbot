module Fight = AloaloCriterionState
module Input = CombatContext
type member = Fight.member
type status = Fight.status

let addMember = (members: array<member>, id, name) =>
  members->Array.some(member => member.id == id) ? members : members->Array.concat([{id, name}])

let addStatus = (statuses: array<status>, event: Input.event) =>
  statuses->Array.some(status => status.id == event.targetId && status.effectId == event.effectId)
    ? statuses
    : statuses->Array.concat([
        {id: event.targetId, name: event.target, effectId: event.effectId, count: event.count},
      ])

let roster = (world: Input.world) =>
  world.partyRoster()->Option.mapOr([], roster =>
    roster.event.party->Array.filter(member => member.inParty)
  )

let unmarkedParty = (world: Input.world, marked: array<member>): array<member> =>
  roster(world)
  ->Array.filter(member => {
    let actor = world.actor(Some(member.id))
    !(marked->Array.some(marked => actor.matches(marked.id)))
  })
  ->Array.map(member => {
    Fight.id: member.id,
    name: member.name->Null.toOption->Option.getOr("???"),
  })

let standardParty = world => {
  let roles =
    roster(world)->Array.map((member: Input.member) => world.actor(Some(member.id)).role())
  roles->Array.length == 4 &&
  roles->Array.every(Option.isSome) &&
  roles->Array.filter(role => role == Some("dps"))->Array.length == 2
}
let isDps = (world: Input.world, id) => world.actor(Some(id)).role() == Some("dps")
