import { chatRulesSchema, hostChatRuleSchema } from "$src/engine/chat/chat-rules-schema";
import type { LogEvent } from "$src/engine/log/log-event";
import type { overlayInput } from "$src/engine/overlay/overlay-input";
import type { Immutable } from "immer";

import type { timelineDocument } from "./timeline-document";
import { timelinePlan } from "./timeline-plan";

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

// This profile maps only fields the existing parser actually returns; actor state is unavailable.
const actorFields = ["id", "sourceId", "source", "targetId", "target"],
  controlFields = ["id", "category", "param1", "param2", "param3", "param4"],
  fields: Readonly<Record<string, readonly string[]>> = {
    Ability: actorFields,
    ActorControl: ["instance", "command", "data0", "data1", "data2", "data3"],
    ActorControlExtra: controlFields,
    ActorControlSelfExtra: [...controlFields, "param5", "param6"],
    AddedCombatant: ["id", "name", "npcBaseId", "npcNameId", "job", "level", "ownerId", "worldId"],
    BattleTalk2: ["instance", "npcId", "npcNameId", "instanceContentTextId", "displayMs"],
    ChangeZone: ["id", "name"],
    Countdown: ["id", "worldId", "name", "countdownTime", "result"],
    CountdownCancel: ["id", "worldId", "name"],
    GainsEffect: ["effectId", "sourceId", "source", "targetId", "target", "count"],
    GameLog: ["code", "line"],
    HeadMarker: ["id", "targetId", "target"],
    InCombat: [
      "inACTCombat",
      "inGameCombat",
      "isACTChanged",
      "isGameChanged",
      "isGameEntering",
      "isGameLeaving",
    ],
    LosesEffect: ["effectId", "sourceId", "source", "targetId", "target", "count"],
    MapEffect: ["instance", "flags", "location"],
    NameToggle: ["id", "name", "targetId", "targetName", "toggle"],
    NetworkCancelAbility: ["id", "name", "reason", "source", "sourceId"],
    NpcYell: ["npcId", "npcNameId", "npcYellId"],
    SpawnNpcExtra: ["id", "parentId", "tetherId", "animationState"],
    StartsUsing: actorFields,
    SystemLogMessage: ["instance", "id", "param0", "param1", "param2"],
    Tether: actorFields,
    WasDefeated: ["sourceId", "source", "targetId", "target"],
  },
  zone = (id: string, name: string | null): Observation => {
    const zoneId = id.toUpperCase();
    // A callback can omit the name. Only an available name can match a name predicate.
    if (typeof name === "string") {
      return { fields: { id: zoneId, name }, kind: "ChangeZone" };
    }
    return { fields: { id: zoneId }, kind: "ChangeZone" };
  },
  message = (input: ReturnType<typeof overlayInput.read>): Observation | undefined => {
    const event = input?.event;
    if (event?.type === "ChangeZone") {
      return zone(event.zoneID.toString(16), event.zoneName);
    }
    if (event?.type === "InCombat") {
      // The callback has no change flags. Only numbered line 260 can satisfy those predicates.
      return {
        fields: {
          inACTCombat: String(Number(event.inACTCombat)),
          inGameCombat: String(Number(event.inGameCombat)),
        },
        kind: event.type,
      };
    }
    return undefined;
  },
  extendedObservation = (event: Event): Observation | undefined => {
    if (event.kind === "SystemLogMessage") {
      return {
        kind: event.kind,
        fields: {
          instance: event.instance.toUpperCase(),
          id: event.id.toUpperCase(),
          param0: event.param0.toUpperCase(),
          param1: event.param1.toUpperCase(),
          param2: event.param2.toUpperCase(),
        },
      };
    }
    if (event.kind === "AddedCombatant") {
      // Preserve producer field meanings; e.g. npcBaseId is not the displayed NPC name ID.
      return {
        kind: event.kind,
        fields: {
          id: event.id.toUpperCase(),
          name: event.name,
          npcBaseId: event.npcBaseId.toUpperCase(),
          npcNameId: event.npcNameId.toUpperCase(),
          job: event.job.toUpperCase(),
          level: event.level.toUpperCase(),
          ownerId: event.ownerId.toUpperCase(),
          worldId: event.worldId.toUpperCase(),
        },
      };
    }
    if (event.kind === "NetworkCancelAbility") {
      // Keep the source's cancellation reason available for authored filters.
      return {
        fields: {
          id: event.id.toUpperCase(),
          name: event.name,
          reason: event.reason,
          source: event.source,
          sourceId: event.sourceId.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "ActorControlExtra" || event.kind === "ActorControlSelfExtra") {
      // The self packet has two extra words and keeps its own signal identity.
      return {
        fields: {
          category: event.category.toUpperCase(),
          id: event.id.toUpperCase(),
          param1: event.param1.toUpperCase(),
          param2: event.param2.toUpperCase(),
          param3: event.param3.toUpperCase(),
          param4: event.param4.toUpperCase(),
          ...(event.kind === "ActorControlSelfExtra"
            ? { param5: event.param5.toUpperCase(), param6: event.param6.toUpperCase() }
            : {}),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "Countdown" || event.kind === "CountdownCancel") {
      return {
        fields: {
          id: event.id.toUpperCase(),
          name: event.name,
          worldId: event.worldId.toUpperCase(),
          // Expose the result so authors can require a successful start explicitly.
          ...(event.kind === "Countdown"
            ? { countdownTime: String(event.countdownTime), result: event.result.toUpperCase() }
            : {}),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "BattleTalk2") {
      // Dialogue display duration is already in milliseconds. Preserve IDs as hexadecimal text.
      return {
        fields: {
          displayMs: String(event.displayMs),
          instance: event.instance.toUpperCase(),
          instanceContentTextId: event.instanceContentTextId.toUpperCase(),
          npcId: event.npcId.toUpperCase(),
          npcNameId: event.npcNameId.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "NpcYell") {
      // Match stable dialogue and NPC identifiers without depending on localized text.
      return {
        fields: {
          npcId: event.npcId.toUpperCase(),
          npcNameId: event.npcNameId.toUpperCase(),
          npcYellId: event.npcYellId.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "NameToggle") {
      return {
        kind: event.kind,
        fields: {
          id: event.id.toUpperCase(),
          name: event.name,
          targetId: event.targetId.toUpperCase(),
          targetName: event.targetName,
          toggle: event.toggle.toUpperCase(),
        },
      };
    }
    if (event.kind === "MapEffect") {
      return {
        fields: {
          flags: event.flags.toUpperCase(),
          location: event.location.toUpperCase(),
          // Batched packets carry no instance. A missing field must not satisfy a predicate.
          ...(event.instance === "" ? {} : { instance: event.instance.toUpperCase() }),
        },
        kind: event.kind,
      };
    }
    return undefined;
  },
  observation = (event: Event): Observation | undefined => {
    if (event.kind === "zone") {
      return zone(event.zoneId, event.name);
    }
    if (event.kind === "ActorControl") {
      // Only line 33 carries Director commands. Extra actor-control families have separate meanings.
      return {
        fields: {
          command: event.command.toUpperCase(),
          data0: event.data0.toUpperCase(),
          data1: event.data1.toUpperCase(),
          data2: event.data2.toUpperCase(),
          data3: event.data3.toUpperCase(),
          instance: event.instance.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "InCombat") {
      // Keep the four line 260 flags independent and match their wire spelling in KDL.
      return {
        fields: {
          inACTCombat: String(Number(event.inACTCombat)),
          inGameCombat: String(Number(event.inGameCombat)),
          isACTChanged: String(Number(event.isACTChanged)),
          isGameChanged: String(Number(event.isGameChanged)),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "WasDefeated" || event.kind === "Tether") {
      // Preserve actor direction and use the tether identifier, rather than the adjacent wire words.
      return {
        fields: {
          ...(event.kind === "Tether" ? { id: event.id.toUpperCase() } : {}),
          source: event.source,
          sourceId: event.sourceId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    if (event.kind === "GainsEffect" || event.kind === "LosesEffect") {
      return {
        fields: {
          count: event.count.toUpperCase(),
          effectId: event.effectId.toUpperCase(),
          source: event.source,
          sourceId: event.sourceId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: event.kind,
      };
    }
    // Cactbot's Ability matcher intentionally covers 21/22; retain each log's identity on the event.
    if (
      event.kind === "StartsUsing" ||
      ((event.kind === "Ability" || event.kind === "NetworkAOEAbility") && event.targetIndex === 0)
    ) {
      return {
        fields: {
          id: event.abilityId.toUpperCase(),
          source: event.source,
          sourceId: event.sourceId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: event.kind === "StartsUsing" ? "StartsUsing" : "Ability",
      };
    }
    if (event.kind === "headMarker") {
      return {
        fields: {
          id: event.markerId.toUpperCase(),
          target: event.target,
          targetId: event.targetId.toUpperCase(),
        },
        kind: "HeadMarker",
      };
    }
    if (event.kind === "gameLog") {
      return { fields: { code: event.code.toUpperCase(), line: event.text }, kind: "GameLog" };
    }
    if (event.kind === "SpawnNpcExtra") {
      return {
        kind: event.kind,
        fields: {
          id: event.id.toUpperCase(),
          parentId: event.parentId.toUpperCase(),
          tetherId: event.tetherId.toUpperCase(),
          animationState: event.animationState.toUpperCase(),
        },
      };
    }
    return extendedObservation(event);
  },
  checkFields = (signal: Signal, diagnostics: Diagnostic[]): void => {
    const available = Object.hasOwn(fields, signal.kind) ? fields[signal.kind] : undefined;
    if (available === undefined) {
      diagnostics.push({ field: undefined, kind: signal.kind, reason: "unsupported-kind" });
    } else {
      for (const field of Object.keys(signal.fields)) {
        if (!available.includes(field)) {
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
  // An unsupported alternative blocks the complete subscription bundle.
  inspect = (document: Immutable<ReturnType<typeof timelineDocument.read>>) => {
    const diagnostics: Diagnostic[] = [],
      rules = new Map<string, ChatRule>(),
      signalKinds = new Set<string>();
    for (const signal of timelinePlan.signals(document)) {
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
      chatRules: result.success && diagnostics.length === 0 ? result.data : [],
      diagnostics,
      signalKinds,
    };
  },
  timelineInput = { inspect, message, observation };

export { timelineInput };
