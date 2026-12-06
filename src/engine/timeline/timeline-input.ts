import { chatRulesSchema, hostChatRuleSchema } from "$src/engine/chat/chat-rules-schema";
import { hexKey } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import type { Immutable } from "immer";

import type { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";
import { compileSignalPattern, fixedHexPatternWidths } from "./timeline-signal";

type Event = LogEvent;
type Signal = ReturnType<typeof timelinePlan.signals>[number];
type ChatRule = ReturnType<typeof hostChatRuleSchema.parse>;
interface Observation {
  readonly kind: string;
  readonly fields: Readonly<Record<string, string>>;
}
interface Diagnostic {
  readonly kind: string;
  readonly field: string | undefined;
  readonly reason: "unsupported-kind" | "unsupported-field" | "unsupported-chat-filter";
}
type AbilityExecutionFilter = Readonly<{
  abilityIds: ReadonlySet<string>;
  sourceIds: ReadonlySet<string>;
  patterns: readonly AbilityPattern[];
}>;
type AbilityPattern = Readonly<{
  source: string;
  widths: readonly number[];
  ignoreCase: boolean;
}>;
const abilityRegexes = new WeakMap<AbilityPattern, RegExp>();

function tracksAbilityExecution(
  filter: AbilityExecutionFilter | undefined,
  sourceId: string,
  abilityId: string,
): boolean {
  if (filter === undefined || filter.abilityIds.has(abilityId) || filter.sourceIds.has(sourceId)) {
    return true;
  }
  return filter.patterns.some((pattern) => {
    const { source, widths, ignoreCase } = pattern;
    let regex = abilityRegexes.get(pattern);
    if (regex === undefined) {
      regex = compileSignalPattern(source, ignoreCase);
      abilityRegexes.set(pattern, regex);
    }
    // For a fixed width, only one spelling with leading zeroes can match this identity.
    return widths.some(
      (width) => abilityId.length <= width && regex.test(abilityId.padStart(width, "0")),
    );
  });
}

function fixedAbilityPatterns(field: Signal["fields"][string] | undefined) {
  if (field?.kind !== "regex") {
    return undefined;
  }
  const patterns: AbilityPattern[] = [];
  for (const source of field.values) {
    const widths = fixedHexPatternWidths(source);
    if (widths === undefined) {
      return undefined;
    }
    patterns.push({ source, widths, ignoreCase: field.ignoreCase === true });
  }
  return patterns;
}

type Parsed<Kind extends Event["kind"]> = Extract<Event, { kind: Kind }>;
type FieldReaders<Input> = Readonly<Record<string, (input: Input) => string | undefined>>;

function readFields<Input>(readers: FieldReaders<Input>, input: Input) {
  const projected: Record<string, string> = {};
  for (const [name, read] of Object.entries(readers)) {
    const value = read(input);
    if (value !== undefined) {
      projected[name] = value;
    }
  }
  return projected;
}

const actorFields = {
  source: (event: { source: string }) => event.source,
  sourceId: (event: { sourceId: string }) => event.sourceId.toUpperCase(),
  target: (event: { target: string }) => event.target,
  targetId: (event: { targetId: string }) => event.targetId.toUpperCase(),
};
const abilityFields = {
  ...actorFields,
  id: (event: { abilityId: string }) => event.abilityId.toUpperCase(),
};
const controlFields = {
  category: (event: Parsed<"ActorControlExtra"> | Parsed<"ActorControlSelfExtra">) =>
    event.category.toUpperCase(),
  id: (event: { id: string }) => event.id.toUpperCase(),
  param1: (event: { param1: string }) => event.param1.toUpperCase(),
  param2: (event: { param2: string }) => event.param2.toUpperCase(),
  param3: (event: { param3: string }) => event.param3.toUpperCase(),
  param4: (event: { param4: string }) => event.param4.toUpperCase(),
};
const countdownFields = {
  id: (event: { id: string }) => event.id.toUpperCase(),
  name: (event: { name: string }) => event.name,
  worldId: (event: { worldId: string }) => event.worldId.toUpperCase(),
};
const effectFields = {
  ...actorFields,
  count: (event: { count: string }) => event.count.toUpperCase(),
  effectId: (event: { effectId: string }) => event.effectId.toUpperCase(),
};
type CombatTransition = "entered" | "left" | undefined;
const transitionFields = {
  isGameEntering: (transition: CombatTransition) => String(Number(transition === "entered")),
  isGameLeaving: (transition: CombatTransition) => String(Number(transition === "left")),
};
type CombatFlags = {
  inACTCombat: boolean;
  inGameCombat: boolean;
  isACTChanged?: boolean;
  isGameChanged?: boolean;
};
const flag = (value: boolean | undefined) =>
  value === undefined ? undefined : String(Number(value));
const combatFields = {
  inACTCombat: (event: CombatFlags) => flag(event.inACTCombat),
  inGameCombat: (event: CombatFlags) => flag(event.inGameCombat),
  isACTChanged: (event: CombatFlags) => flag(event.isACTChanged),
  isGameChanged: (event: CombatFlags) => flag(event.isGameChanged),
};

// Field readers define both the KDL vocabulary and the projection from parsed input.
const logFields = {
  ActorControl: {
    command: (event: Parsed<"ActorControl">) => event.command.toUpperCase(),
    data0: (event: Parsed<"ActorControl">) => event.data0.toUpperCase(),
    data1: (event: Parsed<"ActorControl">) => event.data1.toUpperCase(),
    data2: (event: Parsed<"ActorControl">) => event.data2.toUpperCase(),
    data3: (event: Parsed<"ActorControl">) => event.data3.toUpperCase(),
    instance: (event: Parsed<"ActorControl">) => event.instance.toUpperCase(),
  },
  ActorControlExtra: controlFields,
  ActorControlSelfExtra: {
    ...controlFields,
    param5: (event: Parsed<"ActorControlSelfExtra">) => event.param5.toUpperCase(),
    param6: (event: Parsed<"ActorControlSelfExtra">) => event.param6.toUpperCase(),
  },
  AddedCombatant: {
    id: (event: Parsed<"AddedCombatant">) => event.id.toUpperCase(),
    name: (event: Parsed<"AddedCombatant">) => event.name,
    npcBaseId: (event: Parsed<"AddedCombatant">) => event.npcBaseId.toUpperCase(),
    npcNameId: (event: Parsed<"AddedCombatant">) => event.npcNameId.toUpperCase(),
    job: (event: Parsed<"AddedCombatant">) => event.job.toUpperCase(),
    level: (event: Parsed<"AddedCombatant">) => event.level.toUpperCase(),
    ownerId: (event: Parsed<"AddedCombatant">) => event.ownerId.toUpperCase(),
    worldId: (event: Parsed<"AddedCombatant">) => event.worldId.toUpperCase(),
  },
  BattleTalk2: {
    displayMs: (event: Parsed<"BattleTalk2">) => String(event.displayMs),
    instance: (event: Parsed<"BattleTalk2">) => event.instance.toUpperCase(),
    instanceContentTextId: (event: Parsed<"BattleTalk2">) =>
      event.instanceContentTextId.toUpperCase(),
    npcId: (event: Parsed<"BattleTalk2">) => event.npcId.toUpperCase(),
    npcNameId: (event: Parsed<"BattleTalk2">) => event.npcNameId.toUpperCase(),
  },
  Countdown: {
    ...countdownFields,
    countdownTime: (event: Parsed<"Countdown">) => String(event.countdownTime),
    result: (event: Parsed<"Countdown">) => event.result.toUpperCase(),
  },
  CountdownCancel: countdownFields,
  GainsEffect: effectFields,
  LosesEffect: effectFields,
  MapEffect: {
    flags: (event: Parsed<"MapEffect">) => event.flags.toUpperCase(),
    location: (event: Parsed<"MapEffect">) => event.location.toUpperCase(),
    // Batched packets carry no instance. A missing field cannot satisfy a predicate.
    instance: (event: Parsed<"MapEffect">) =>
      event.instance === "" ? undefined : event.instance.toUpperCase(),
  },
  NameToggle: {
    id: (event: Parsed<"NameToggle">) => event.id.toUpperCase(),
    name: (event: Parsed<"NameToggle">) => event.name,
    targetId: (event: Parsed<"NameToggle">) => event.targetId.toUpperCase(),
    targetName: (event: Parsed<"NameToggle">) => event.targetName,
    toggle: (event: Parsed<"NameToggle">) => event.toggle.toUpperCase(),
  },
  NetworkCancelAbility: {
    id: (event: Parsed<"NetworkCancelAbility">) => event.id.toUpperCase(),
    name: (event: Parsed<"NetworkCancelAbility">) => event.name,
    reason: (event: Parsed<"NetworkCancelAbility">) => event.reason,
    source: actorFields.source,
    sourceId: actorFields.sourceId,
  },
  NpcYell: {
    npcId: (event: Parsed<"NpcYell">) => event.npcId.toUpperCase(),
    npcNameId: (event: Parsed<"NpcYell">) => event.npcNameId.toUpperCase(),
    npcYellId: (event: Parsed<"NpcYell">) => event.npcYellId.toUpperCase(),
  },
  SpawnNpcExtra: {
    id: (event: Parsed<"SpawnNpcExtra">) => event.id.toUpperCase(),
    parentId: (event: Parsed<"SpawnNpcExtra">) => event.parentId.toUpperCase(),
    tetherId: (event: Parsed<"SpawnNpcExtra">) => event.tetherId.toUpperCase(),
    animationState: (event: Parsed<"SpawnNpcExtra">) => event.animationState.toUpperCase(),
  },
  StartsUsing: abilityFields,
  SystemLogMessage: {
    instance: (event: Parsed<"SystemLogMessage">) => event.instance.toUpperCase(),
    id: (event: Parsed<"SystemLogMessage">) => event.id.toUpperCase(),
    param0: (event: Parsed<"SystemLogMessage">) => event.param0.toUpperCase(),
    param1: (event: Parsed<"SystemLogMessage">) => event.param1.toUpperCase(),
    param2: (event: Parsed<"SystemLogMessage">) => event.param2.toUpperCase(),
  },
  Tether: { ...actorFields, id: (event: Parsed<"Tether">) => event.id.toUpperCase() },
  WasDefeated: actorFields,
} satisfies Partial<{ [Kind in Event["kind"]]: FieldReaders<Parsed<Kind>> }>;

const otherFields = {
  Ability: abilityFields,
  ChangeZone: {
    id: (event: { id: string }) => event.id.toUpperCase(),
    name: (event: { name: string | null }) => event.name ?? undefined,
  },
  GameLog: {
    code: (event: Parsed<"gameLog">) => event.code.toUpperCase(),
    line: (event: Parsed<"gameLog">) => event.text,
  },
  HeadMarker: {
    id: (event: Parsed<"headMarker">) => event.markerId.toUpperCase(),
    target: actorFields.target,
    targetId: actorFields.targetId,
  },
  InCombat: { ...combatFields, ...transitionFields },
};

function withCombatTransition(signal: Observation, transition: CombatTransition): Observation {
  return {
    kind: signal.kind,
    fields: { ...signal.fields, ...readFields(transitionFields, transition) },
  };
}

function message(input: ReturnType<typeof overlayInput.read>): Observation | undefined {
  const event = input?.event;
  if (event?.type === "ChangeZone") {
    return {
      kind: event.type,
      fields: readFields(otherFields.ChangeZone, {
        id: event.zoneID.toString(16),
        name: event.zoneName,
      }),
    };
  }
  if (event?.type === "InCombat") {
    // Only numbered line 260 supplies the producer's change flags.
    const { inACTCombat, inGameCombat } = event;
    return { kind: event.type, fields: readFields(combatFields, { inACTCombat, inGameCombat }) };
  }
  return undefined;
}

function observation(event: Event): Observation | undefined {
  if (event.kind === "zone") {
    return {
      kind: "ChangeZone",
      fields: readFields(otherFields.ChangeZone, { id: event.zoneId, name: event.name }),
    };
  }
  if (event.kind === "Ability" || event.kind === "NetworkAOEAbility") {
    return { kind: "Ability", fields: readFields(otherFields.Ability, event) };
  }
  if (event.kind === "headMarker") {
    return { kind: "HeadMarker", fields: readFields(otherFields.HeadMarker, event) };
  }
  if (event.kind === "gameLog") {
    return { kind: "GameLog", fields: readFields(otherFields.GameLog, event) };
  }
  if (event.kind === "InCombat") {
    return { kind: event.kind, fields: readFields(combatFields, event) };
  }
  const kind = event.kind;
  if (!Object.hasOwn(logFields, kind)) {
    return undefined;
  }
  // SAFETY: The own-key check identifies a registered kind and the mapped declaration binds its readers to that event variant.
  // oxlint-disable-next-line typescript/no-unsafe-type-assertion
  const readers = logFields[kind as keyof typeof logFields] as FieldReaders<Event>;
  return { kind, fields: readFields(readers, event) };
}

const signalFields = new Map(
  Object.entries({ ...logFields, ...otherFields }).map(([kind, readers]) => [
    kind,
    new Set(Object.keys(readers)),
  ]),
);
const checkFields = (signal: Signal, diagnostics: Diagnostic[]): void => {
    const available = signalFields.get(signal.kind);
    if (available === undefined) {
      diagnostics.push({ field: undefined, kind: signal.kind, reason: "unsupported-kind" });
    } else {
      for (const field of Object.keys(signal.fields)) {
        if (!available.has(field)) {
          diagnostics.push({ field, kind: signal.kind, reason: "unsupported-field" });
        }
      }
    }
  },
  collectChatRules = (
    signal: Signal,
    rules: Map<string, ChatRule>,
    diagnostics: Diagnostic[],
  ): void => {
    if (signal.kind !== "GameLog") {
      return;
    }
    // Read chat fields only after confirming the signal family.
    const { code, line } = signal.fields;
    if (
      code?.kind !== "literal" ||
      line === undefined ||
      (line.kind === "regex" && line.ignoreCase === true)
    ) {
      diagnostics.push({ field: "line", kind: signal.kind, reason: "unsupported-chat-filter" });
      return;
    }
    for (const value of code.values) {
      for (const text of line.values) {
        const result = hostChatRuleSchema.safeParse({
          code: value,
          mode: line.kind === "literal" ? "exact" : "regex",
          text,
        });
        if (!result.success || result.data.code !== value) {
          diagnostics.push({
            field: "line",
            kind: signal.kind,
            reason: "unsupported-chat-filter",
          });
        } else {
          rules.set(JSON.stringify(result.data), result.data);
        }
      }
    }
  },
  // Eligibility must be constant across the whole target batch, including rows with different
  // target fields or leading zeroes. Regexes can distinguish spellings of the same identity.
  abilityExecutionFilter = (signals: readonly Signal[]): AbilityExecutionFilter | undefined => {
    const abilityIds = new Set<string>();
    const sourceIds = new Set<string>();
    const patterns = new Map<string, AbilityPattern>();
    for (const signal of signals) {
      if (signal.kind !== "Ability") {
        continue;
      }
      const { id, sourceId } = signal.fields;
      if (id?.kind === "literal") {
        for (const ability of id.values) {
          abilityIds.add(hexKey(ability));
        }
      } else if (sourceId?.kind === "literal") {
        for (const source of sourceId.values) {
          sourceIds.add(hexKey(source));
        }
      } else {
        const fixedPatterns = fixedAbilityPatterns(id);
        if (fixedPatterns === undefined) {
          return undefined;
        }
        for (const pattern of fixedPatterns) {
          patterns.set(JSON.stringify([pattern.source, pattern.ignoreCase]), pattern);
        }
      }
    }
    return { abilityIds, sourceIds, patterns: [...patterns.values()] };
  },
  // An unsupported alternative blocks the complete subscription bundle.
  inspect = (document: Immutable<ReturnType<typeof timelineDocument.read>>) => {
    const diagnostics: Diagnostic[] = [],
      rules = new Map<string, ChatRule>(),
      signalKinds = new Set<string>();
    const signals = timelinePlan.signals(document);
    for (const signal of signals) {
      signalKinds.add(signal.kind);
      checkFields(signal, diagnostics);
      collectChatRules(signal, rules, diagnostics);
    }
    // Validate the final deduplicated list, e.g. repeated syncs must not consume extra host slots.
    const result = chatRulesSchema.safeParse([...rules.values()]);
    if (!result.success) {
      diagnostics.push({ field: undefined, kind: "GameLog", reason: "unsupported-chat-filter" });
    }
    return {
      abilityExecutionFilter: abilityExecutionFilter(signals),
      chatRules: result.success && diagnostics.length === 0 ? result.data : [],
      diagnostics,
      signalKinds,
    };
  },
  timelineInput = { inspect, message, observation, tracksAbilityExecution, withCombatTransition };

export { timelineInput };
