/* oxlint-disable id-length, typescript/no-generated-empty-object-type -- Query positions use x/y; omitted advanced data intentionally has no fields. */
import { z } from "zod";

import type { MessageArguments } from "../../../src/content/pilots/complex/messages.generated";
import authoring from "../../../src/engine/trigger-authoring";
import type { Rule as AuthorRule, RuleData } from "../../../src/engine/trigger-authoring";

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
// Illustrative SDK catalog, not a live parser or a restriction on the eventual complete event inventory.
const events = z.discriminatedUnion("kind", [
    z.strictObject({
      abilityId: z.string(),
      castTimeMs: z.number(),
      kind: z.literal("StartsUsing"),
      sourceId: z.string(),
      targetId: z.string(),
    }),
    z.strictObject({
      count: z.number(),
      durationMs: z.number(),
      effectId: z.string(),
      kind: z.literal("GainsEffect"),
      sourceId: z.string(),
      targetId: z.string(),
    }),
    z.strictObject({
      effectId: z.string(),
      kind: z.literal("LosesEffect"),
      sourceId: z.string(),
      targetId: z.string(),
    }),
    z.strictObject({
      eventId: z.enum(["helloWorld", "latent1", "latent4"]),
      kind: z.literal("timelineCue"),
      visible: z.boolean(),
    }),
  ]),
  sdk = authoring.forEvents<z.output<typeof events>, Queries>(),
  text = authoring.messages<MessageArguments>(),
  profile = { ...sdk, eventSchemas: events.options, text };
export default profile;
// oxlint-disable-next-line import/no-named-export -- Authors may name an advanced rule's data once.
export type { Rule };
