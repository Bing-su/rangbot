import { type RuleContext, classifyTarget } from "$src/content/api";

export function markerTarget(
  context: Pick<RuleContext<"StartsUsing">, "event" | "world">,
): ReturnType<typeof classifyTarget>["relation"] {
  const { event, world } = context;
  // A cast that names the caster as its target does not identify a marker recipient.
  if (world.actor(event.sourceId).matches(event.targetId)) {
    return "unknown";
  }
  return classifyTarget(context).relation;
}
