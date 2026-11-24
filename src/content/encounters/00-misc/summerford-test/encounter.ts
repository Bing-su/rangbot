import { resolveLogText } from "$src/compiler/timeline-translations";
import { type EncounterDefinition, defineEncounter, diagram, hasJobLabel } from "$src/content/api";
import { content } from "$src/engine/content";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";

type SharedState = { pokeCount: number };

// Query a literal game-world term; name replacements may contain regex syntax such as (?:A|B).
const watchNames = new Map(
  [english, korean].flatMap((source) => {
    const catalog = content.readCatalog(source),
      { logText } = catalog,
      targetName = content.term(catalog, "dummyTarget");
    return resolveLogText([logText])("watchDummy").map((echo) => [echo, targetName] as const);
  }),
);

// Exercise visible, speech-only, and hidden-event cues through the shared session.
export const encounter = defineEncounter({
  id: "summerford",
  zoneId: "86",
  initialState: () => ({ pokeCount: 0 }),
  triggers: [
    {
      id: "speech-showcase",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showSpeech" } },

      // A single observation queues two callouts, e.g. to expose cancel-on-speak regressions.
      postRun: () => ({
        alerts: [
          { messageKey: "stackSpeech", speechKey: "stackSpeech", durationMs: 8000 },
          { messageKey: "spreadSpeech", speechKey: "spreadSpeech", durationMs: 8000 },
        ],
      }),
    },
    {
      id: "overlay-showcase",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showOverlay" } },

      // One observation deliberately produces all three severities, including a diagram.
      postRun: () => ({
        alerts: [
          { messageKey: "trainingReady", severity: "info", icon: "status.info", durationMs: 8000 },
          {
            messageKey: "dangerInstruction",
            severity: "alarm",
            icon: "status.warning",
            durationMs: 6000,
          },
          {
            messageKey: "gatherAtCenter",
            severity: "alert",
            icon: "mechanic.stack",
            durationMs: 10000,
            instruction: diagram.grid3x3({ column: 1, row: 1, north: "top" }),
          },
        ],
      }),
    },
    {
      id: "grid-diagram",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showGridDiagram" } },
      alert: {
        messageKey: "gridDiagram",
        severity: "alert",
        instruction: diagram.grid3x3({ column: 2, row: 2, north: "right" }),
      },
    },
    {
      id: "sector-diagram",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showSectorDiagram" } },
      alert: {
        messageKey: "sectorDiagram",
        severity: "alert",
        instruction: diagram.arena("top", [
          {
            kind: "sector",
            center: { x: 0.5, y: 0.55 },
            startDegrees: 315,
            endDegrees: 45,
            radius: 0.4,
            role: "danger",
          },
          { kind: "marker", position: { x: 0.5, y: 0.8 }, radius: 0.1, role: "safe" },
        ]),
      },
    },
    {
      id: "path-diagram",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showPathDiagram" } },
      alert: {
        messageKey: "pathDiagram",
        severity: "alert",
        instruction: diagram.screen([
          { kind: "marker", position: { x: 0.5, y: 0.5 }, radius: 0.17, role: "danger" },
          {
            kind: "path",
            points: [
              { x: 0.24, y: 0.78 },
              { x: 0.76, y: 0.78 },
              { x: 0.76, y: 0.36 },
            ],
            role: "safe",
            width: 0.035,
          },
          {
            kind: "marker",
            position: { x: 0.76, y: 0.24 },
            radius: 0.1,
            label: "A",
            role: "safe",
          },
        ]),
      },
    },
    {
      id: "silence-probe",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "showSilence" } },
      postRun: ({ world }) => {
        const job = world.player.job();
        if (job.kind !== "available" || job.definition === undefined) {
          return { alerts: [{ messageKey: "silenceUnknown" }] };
        }
        return {
          alerts: [
            {
              messageKey: world.player.hasCapability("silence")
                ? "silenceAvailable"
                : "silenceUnavailable",
            },
          ],
        };
      },
    },
    {
      id: "poke-counter",
      eventKind: "gameLog",
      match: { code: "001D", text: { logText: "pokeDummy", mode: "suffix" } },
      updateState: ({ state }) => ({ pokeCount: state.pokeCount + 1 }),
      resolve: ({ state }) => ({ count: state.pokeCount }),
      alert: { messageKey: "pokeDummy", severity: "info" },
    },
    {
      id: "laugh-warning",
      eventKind: "gameLog",
      match: { code: "001D", text: { logText: "laughDummy", mode: "suffix" } },
      suppressMs: 5000,
      alert: { messageKey: "laughDummy", severity: "alarm", speechKey: "laughDummy" },
    },
    {
      id: "watch-dummy",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "watchDummy" } },
      delayMs: 1000,
      task: { key: () => "dummy-distance" },
      request: ({ event }) => {
        const targetName = watchNames.get(event.text);
        return targetName === undefined
          ? undefined
          : { targetName, maxAgeMs: 1000, timeoutMs: 1000 };
      },
      watch: {
        intervalMs: 1000,
        timeoutMs: 9000,
        until: ({ query }) => query?.kind === "distance" && query.distance < 5,
        onExpire: () => ({ alerts: [{ messageKey: "dummyWatchExpired", severity: "info" }] }),
      },
      alert: { messageKey: "dummyNearby", severity: "info" },
    },
    {
      id: "sample-player-hp",
      eventKind: "gameLog",
      match: { code: "0038", text: { logText: "samplePlayerHp" } },
      request: ({ world }) => {
        const player = world.primaryPlayer();
        return player === undefined
          ? undefined
          : { actorIds: [player.id], maxAgeMs: 1000, timeoutMs: 1000, required: ["health"] };
      },

      // An unsupported memory profile expires without inventing HP.
      postRun: ({ query }) => {
        const health = query?.kind === "positions" ? query.positions[0]?.health : undefined;
        return {
          alerts: [
            health === undefined
              ? { messageKey: "playerHpUnavailable" }
              : { messageKey: "playerHp", values: health },
          ],
        };
      },
    },
    {
      id: "player-role",
      on: { kind: "timelineCue", eventId: "opening/main/reaction/roleProbe/playerRole" },
      alert: {
        messageKey: "playerRole",
        resolve: (world) => {
          // Job evidence is change-driven; keep its last value until identity or source invalidation.
          const sample = world.player.job(),
            player = sample.kind === "available" ? sample.observation : undefined,
            job = player?.job;
          return {
            messageKey: "playerRole",
            values: {
              job: job !== undefined && hasJobLabel(job) ? job : "unknown",
              role:
                sample.kind === "available"
                  ? (sample.definition?.combatRole ?? "unknown")
                  : "unknown",
            },
          };
        },
      },
    },
    {
      id: "audio-probe",
      on: { kind: "timelineCue", eventId: "opening/main/reaction/audio/audioReady" },
      alert: {
        display: false,
        messageKey: "audioReady",
        sound: "powerUp",
        speechKey: "audioReady",
      },
    },
    {
      id: "spread-probe",
      on: { kind: "timelineCue", eventId: "opening/main/reaction/spread/spreadInstruction" },
      alert: {
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        severity: "alert",
      },
    },
    {
      id: "stack-warning",
      on: { kind: "timelineCue", eventId: "centerGather", beforeMs: 2000 },
      alert: {
        messageKey: "gatherAtCenter",
        speechKey: "stackSpeech",
        severity: "info",
        icon: "mechanic.stack",
      },
    },
    {
      id: "castbar-speech",
      on: { kind: "timelineCue", eventId: "trainingCast", beforeMs: 1000 },
      alert: {
        display: false,
        messageKey: "castWarning",
        speechKey: "castWarning",
        severity: "alert",
      },
    },
    {
      id: "raidwide-warning",
      on: { kind: "timelineCue", eventId: "trainingRaidwide", beforeMs: 4000 },
      alert: { messageKey: "raidwideWarning", severity: "alert", icon: "status.warning" },
    },
    {
      id: "hidden-alarm",
      on: { kind: "timelineCue", eventId: "audioCheckpoint", beforeMs: 3000 },
      alert: {
        display: false,
        messageKey: "audioCheckpoint",
        speechKey: "audioCheckpoint",
        severity: "alarm",
      },
    },
    {
      id: "spread-practice",
      on: { kind: "timelineCue", eventId: "spreadPractice" },
      alert: {
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        icon: "mechanic.spread",
      },
    },
    {
      id: "training-complete",
      on: { kind: "timelineCue", eventId: "trainingComplete" },
      alert: {
        messageKey: "trainingComplete",
        speechKey: "trainingComplete",
        sound: "powerUp",
        severity: "info",
        // Finish at 30 s must expire this 28 s cue before the preview clock stops.
        durationMs: 2000,
      },
    },
  ],
} satisfies EncounterDefinition<SharedState>);
