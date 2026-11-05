import type { EncounterDefinition, RuleContext } from "$src/content/authoring";
import { actionDamage } from "$src/engine/log/action-damage";

type Actions = "Ability" | "NetworkAOEAbility";
type DamageDefinition = EncounterDefinition<Readonly<Record<string, never>>, { damage: Actions }>;

const observe = ({ event, world }: RuleContext<Actions>) => {
    const player = world.primaryPlayer();
    if (player === undefined || event.targetId !== player.id) {
      return undefined;
    }
    const { abilityId, actionSequence, kind, sourceId, targetId } = event,
      immunity = world.statusEffect({ effectId: "52", sourceId: targetId, targetId }),
      damage = actionDamage(event);
    return {
      localState: {
        actionId: abilityId,
        actionKind: kind,
        actionSequence,
        sourceId,
        targetId,
        immunity: immunity.kind === "active" ? "observed" : "unknown",
        ...(damage === undefined ? {} : { damage }),
        ...(immunity.kind === "active"
          ? {
              immunityApplicationSequence: immunity.observation.applicationSequence,
            }
          : {}),
      },
    };
  },
  hallowedDamageRule = {
    id: "hallowed-damage-evidence",
    scope: "territory",
    eventGroup: "damage",
    events: {
      Ability: { postRun: observe },
      NetworkAOEAbility: { postRun: observe },
    },
  } satisfies NonNullable<DamageDefinition["triggers"]>[number];

export { hallowedDamageRule };
