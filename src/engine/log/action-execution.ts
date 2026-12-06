import { z } from "zod";

import { wire } from "./events/wire";
import { hexDigits, hexField, hexKey } from "./hex-field";
import type { LogEvent } from "./log-event";

type ExecutionFields = Pick<
  Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>,
  "sourceId" | "abilityId" | "actionSequence"
>;
type ExecutionIdentity = readonly [sourceId: string, abilityId: string, sequence: string];
type ActionEffect = Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>;
type ExecutionHistory = ReadonlyMap<string, ReadonlyMap<string, ReadonlySet<string>>>;

const hex = z.string().regex(hexDigits);
const actionExecutionSchema = z.strictObject({
  kind: z.literal("ActionExecution"),
  sourceId: hexField(hex, 8),
  source: z.string(),
  abilityId: hexField(hex.transform((id) => id.toUpperCase())),
  ability: z.string(),
  actionSequence: hexField(hex.clone()),
  time: wire.time,
});
type ActionExecution = z.output<typeof actionExecutionSchema>;
type ExecutionObservation = { history: ExecutionHistory; execution: ActionExecution | undefined };

function actionExecutionIdentity({
  sourceId,
  abilityId,
  actionSequence,
}: ExecutionFields): ExecutionIdentity {
  return [hexKey(sourceId), hexKey(abilityId), hexKey(actionSequence)];
}

function actionExecutionKey(event: ExecutionFields): string {
  return actionExecutionIdentity(event).join(":");
}

function isActionEffect(event: LogEvent | undefined): event is ActionEffect {
  return event?.kind === "Ability" || event?.kind === "NetworkAOEAbility";
}

function firstExecution(
  history: ExecutionHistory,
  event: ActionEffect,
  [sourceId, abilityId, sequence]: ExecutionIdentity,
): ExecutionObservation {
  const actions = history.get(sourceId);
  const sequences = actions?.get(abilityId);
  if (sequences?.has(sequence) === true) {
    return { history, execution: undefined };
  }
  const execution: ActionExecution = {
    kind: "ActionExecution",
    sourceId: event.sourceId,
    source: event.source,
    abilityId: event.abilityId,
    ability: event.ability,
    actionSequence: event.actionSequence,
    time: event.time,
  };
  const nextActions = new Map(actions).set(abilityId, new Set(sequences).add(sequence));
  return { history: new Map(history).set(sourceId, nextActions), execution };
}

export {
  type ActionExecution,
  type ExecutionHistory,
  actionExecutionIdentity,
  actionExecutionKey,
  actionExecutionSchema,
  firstExecution,
  isActionEffect,
};
