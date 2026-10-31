import { z } from "zod";

import chatRuleSchema from "./chat-rule-schema";
import session from "./session";

const maximumRules = 256,
  rulesSchema = z.array(chatRuleSchema).max(maximumRules),
  fromEncounters = (inputs: readonly unknown[]) => {
    const definitions = inputs.flatMap((input) => {
        const { encounter } = session.create(input);
        return [
          ...encounter.chatSync,
          ...encounter.chatActions,
          ...encounter.chatResets,
          ...encounter.chatResyncs,
          ...encounter.chatJumps,
          ...encounter.chatTriggers,
          ...encounter.proximityWatches,
        ];
      }),
      unique = new Map(
        definitions.map(({ code, mode, text }) => {
          const rule = { code, mode, text };
          return [JSON.stringify(rule), rule] as const;
        }),
      );
    return rulesSchema.parse([...unique.values()]);
  },
  fromEncounter = (input: unknown) => fromEncounters([input]),
  chatRules = { fromEncounter, fromEncounters, rulesSchema };

export default chatRules;
