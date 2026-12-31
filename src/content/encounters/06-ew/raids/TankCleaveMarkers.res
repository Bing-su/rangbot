open EncounterDefinition

let rule = (id, markerId) =>
  PersonalTargetWindow.observe(
    id,
    Markers({markerId: One(markerId)}),
    ~collectMs=300.0,
    ~suppressMs=5000.0,
    (onSelf, _, _) => [authoredAlert(onSelf ? "global.tankCleave" : "global.avoidTankCleave")],
  )
