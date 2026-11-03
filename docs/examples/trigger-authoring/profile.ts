import type { MessageArguments } from "$src/content/pilots/complex/messages.generated";
import { authoring } from "$src/engine/authoring/trigger-authoring";
import type { Rule as AuthorRule, RuleData } from "$src/engine/authoring/trigger-authoring";
import { logEvent } from "$src/engine/log/log-event";
/* oxlint-disable typescript/no-generated-empty-object-type -- Query positions use x/y; omitted advanced data intentionally has no fields. */
import { z } from "zod";

type Queries = Readonly<{
  combatantsById: {
    input: { ids: readonly string[] };
    value: readonly { id: string; x: number; y: number }[];
  };
}>;
type Rule<
  Kind extends z.output<typeof events>["kind"],
  State = undefined,
  Data extends RuleData<Queries> = Record<never, never>,
> = AuthorRule<z.output<typeof events>, State, Kind, Queries, Data>;
// Reuse original action identities and cast/status fields; timeline/query examples are not live capabilities.
const events = z.discriminatedUnion("kind", [
    logEvent.ability,
    logEvent.aoeAbility,
    logEvent.cast.pick({
      abilityId: true,
      castTimeMs: true,
      kind: true,
      sourceId: true,
      targetId: true,
    }),
    logEvent.gainsEffect.pick({
      count: true,
      durationMs: true,
      effectId: true,
      kind: true,
      sourceId: true,
      targetId: true,
    }),
    logEvent.losesEffect.pick({ effectId: true, kind: true, sourceId: true, targetId: true }),
    z.strictObject({
      eventId: z.enum(["helloWorld", "latent1", "latent4"]),
      kind: z.literal("timelineCue"),
      visible: z.boolean(),
    }),
  ]),
  sdk = authoring.forEvents<z.output<typeof events>, Queries>(),
  text = authoring.messages<MessageArguments>(),
  profile = { ...sdk, eventSchemas: events.options, text };
export { profile };
export type { Rule };
