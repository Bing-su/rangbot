import type { Rule } from "$project/tests/reference/mechanic-contract";

interface State {
  last?: Readonly<{
    actionId: string;
    actionKind: "Ability" | "NetworkAOEAbility";
    actionSequence: string;
    damage: number | undefined;
    immunity: "observed" | "unknown";
    immunityApplicationSequence?: number;
    sourceId: string;
    targetId: string;
  }>;
}

const create = () => {
    const initial: State = {},
      rules: readonly Rule<State>[] = [
        {
          id: "hallowed-damage-evidence",
          on: { kind: ["Ability", "NetworkAOEAbility"] },
          postRun: (state, { event, world }) => {
            const {
                actionSequence,
                damage,
                id: actionId,
                kind: actionKind,
                sourceId,
                targetId,
              } = event,
              player = world.primaryPlayer();
            if (
              (actionKind !== "Ability" && actionKind !== "NetworkAOEAbility") ||
              actionSequence === undefined ||
              actionId === undefined ||
              sourceId === undefined ||
              player === undefined ||
              targetId !== player.id
            ) {
              return;
            }
            // Read immunity only after attributing this action to the current player.
            const immunity = world.statusEffect({ effectId: "52", sourceId: targetId, targetId }),
              judgment = { actionId, actionKind, actionSequence, damage, sourceId, targetId };
            if (immunity.kind === "active") {
              state.last = {
                ...judgment,
                immunity: "observed",
                immunityApplicationSequence: immunity.observation.applicationSequence,
              };
              return;
            }
            state.last = {
              ...judgment,
              immunity: "unknown",
            };
          },
        },
      ];
    return { initial, rules };
  },
  hallowedDamage = { create };

export { hallowedDamage };
