import chatRulesSchema from "./chat-rules-schema";
import session from "./session";

const rulesSchema = chatRulesSchema,
  fromEncounters = (inputs: readonly unknown[]) => {
    const definitions = inputs.flatMap((input) => {
        const current = session.create(input),
          { encounter } = current;
        return [
          ...encounter.chatSync,
          ...encounter.chatActions,
          ...encounter.chatResets,
          ...encounter.chatResyncs,
          ...encounter.chatJumps,
          ...encounter.chatTriggers,
          ...encounter.proximityWatches,
          ...(current.structured?.chatRules ?? []),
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
