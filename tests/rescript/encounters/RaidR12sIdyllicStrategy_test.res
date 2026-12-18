open EncounterTimelineScenario
open LindwurmIdyllicModel

let plans = LindwurmIdyllicStrategy.idyllicTetherPlan
let directions = CompassGeometry.directions8

["dn", "em", "caro", "nukemaru"]->Array.forEach(strategy =>
  check(
    "r12s-idyllic-strategy",
    `gives all eight ${strategy} owners an explicit group, tether and destination for either first mechanic`,
    () =>
      [Stack, Defamation]->Array.forEach(
        first => {
          let assignments = directions->Array.map(clone => plans(strategy, clone, first))
          equal(
            assignments->Array.every(
              plan =>
                plan->Option.mapOr(
                  false,
                  plan => directions->Array.includes(plan.values.direction),
                ),
            ),
            true,
          )
          equal(
            assignments
            ->Array.filter(plan => plan->Option.mapOr(false, plan => plan.values.desired == Stack))
            ->Array.length,
            4,
          )
          equal(
            assignments
            ->Array.filter(
              plan =>
                plan->Option.mapOr(false, plan => plan.values.group == LindwurmIdyllicStrategy.E),
            )
            ->Array.length,
            4,
          )
          equal(
            assignments->Array.every(
              plan =>
                plan->Option.mapOr(false, plan => plan.values.order >= 1 && plan.values.order <= 4),
            ),
            true,
          )
        },
      ),
  )
)
[
  ("dn", "N", Stack, Stack, "E", 1, "N"),
  ("dn", "E", Defamation, Stack, "W", 3, "SW"),
  ("caro", "N", Stack, Defamation, "E", 1, "NE"),
  ("caro", "E", Stack, Stack, "E", 3, "S"),
  ("nukemaru", "NE", Defamation, Defamation, "E", 1, "N"),
  ("nukemaru", "E", Stack, Defamation, "W", 4, "NW"),
  ("em", "N", Defamation, Stack, "W", 2, "SW"),
  ("em", "SW", Stack, Defamation, "W", 2, "SE"),
]->Array.forEach(((strategy, clone, first, desired, group, order, direction)) =>
  check(
    "r12s-idyllic-strategy",
    `preserves the pinned ${strategy}/${clone}/${Driver.text(first)} assignment`,
    () =>
      partial(
        plans(strategy, clone, first)
        ->Option.getOrThrow
        ->(plan => plan.LindwurmIdyllicStrategy.values),
        {
          "desired": desired,
          "group": group,
          "order": order,
          "direction": direction,
        },
      ),
  )
)
check("r12s-idyllic-strategy", "keeps the basic option free of prescribed tether assignments", () =>
  equal(plans("none", "N", Stack), None)
)
