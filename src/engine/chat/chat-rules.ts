import { encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { session } from "$src/engine/session/session";
import { uniqBy } from "es-toolkit/array";

import { chatRulesSchema } from "./chat-rules-schema";

const fromSessions = (sessions: readonly ReturnType<typeof session.create>[]) => {
    const definitions = sessions.flatMap((current) => {
        const { encounter, structured } = current;
        const resets = encounter.resetOn.flatMap((reset) =>
          "combatTransition" in reset ? [] : encounterLogRule.chatSubscriptions(reset),
        );
        if (structured !== undefined) {
          return [...structured.chatRules, ...resets];
        }
        return [
          ...resets,
          ...encounter.encounterLogRules.flatMap(({ on, task }) =>
            encounterLogRule
              .chatSubscriptions(on)
              .concat(
                task?.cancelOn === undefined || !("on" in task.cancelOn)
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
    return chatRulesSchema.parse(unique);
  },
  fromEncounters = (inputs: readonly unknown[]) =>
    fromSessions(inputs.map((input) => session.create(input))),
  chatRules = { fromEncounters, fromSessions, rulesSchema: chatRulesSchema };

export { chatRules };
