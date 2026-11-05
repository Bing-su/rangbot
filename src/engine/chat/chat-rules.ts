import { encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { session } from "$src/engine/session/session";
import { uniqBy } from "es-toolkit/array";

import { chatRulesSchema } from "./chat-rules-schema";

const rulesSchema = chatRulesSchema,
  fromEncounters = (inputs: readonly unknown[]) => {
    const definitions = inputs.flatMap((input) => {
        const current = session.create(input),
          { encounter } = current;
        return [
          ...encounter.proximityWatches,
          ...(current.structured?.chatRules ?? []),
          ...encounter.resetOn.flatMap(encounterLogRule.chatSubscriptions),
          ...encounter.encounterLogRules.flatMap(({ on, task }) =>
            encounterLogRule
              .chatSubscriptions(on)
              .concat(
                task?.cancelOn === undefined
                  ? []
                  : encounterLogRule.chatSubscriptions(task.cancelOn.on),
              ),
          ),
        ];
      }),
      // Compare only host filter fields; encounter-specific timing must not duplicate subscriptions.
      unique = uniqBy(
        definitions.map(({ code, mode, text }) => ({ code, mode, text })),
        (rule) => JSON.stringify(rule),
      );
    return rulesSchema.parse(unique);
  },
  fromEncounter = (input: unknown) => fromEncounters([input]),
  chatRules = { fromEncounter, fromEncounters, rulesSchema };

export { chatRules };
