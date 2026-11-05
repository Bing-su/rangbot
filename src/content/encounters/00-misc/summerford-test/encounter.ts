import { type EncounterDefinition, hasJobLabel } from "$src/content/authoring";
import { resolveLogText } from "$src/content/timeline-log-text";
import { content } from "$src/engine/content";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";

type SharedState = { pokeCount: number };

// Match each localized echo to the game-world name from the same catalog.
const watchNames = new Map(
  [english, korean].flatMap((source) => {
    const { logText, names } = content.readCatalog(source),
      targetName = names["Striking Dummy"];
    if (typeof targetName !== "string") {
      throw new Error("The dummy watch requires a single combatant name per catalog");
    }
    return resolveLogText([logText])("watchDummy").map((echo) => [echo, targetName] as const);
  }),
);

// Exercise visible, speech-only, and hidden-event cues through the shared session.
export const encounter = {
  id: "summerford",
  zoneId: "86",
  initialState: () => ({ pokeCount: 0 }),
  triggers: [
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
        timeoutMs: 49_000,
        until: ({ query }) => query?.kind === "distance" && query.distance < 5,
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
          : { actorIds: [player.id], maxAgeMs: 1000, timeoutMs: 1000 };
      },
      outputMessages: ["playerHp", "playerHpUnavailable"],
      // A successful position reply can still omit HP on the current memory profile.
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
      on: { kind: "timelineCue", eventId: "playerRole" },
      alert: {
        messageKey: "playerRole",
        resolve: (world) => {
          // PlayerStats is change-driven. Keep its last value until identity or source invalidation.
          const sample = world.localJob(),
            player = sample.kind === "available" ? sample.observation : undefined,
            job = player?.job;
          return {
            messageKey: "playerRole",
            values: {
              job: job !== undefined && hasJobLabel(job) ? job : "unknown",
              role: player?.role ?? "unknown",
            },
          };
        },
      },
    },
    {
      id: "clap-audio",
      on: { kind: "timelineCue", eventId: "dummyClap" },
      alert: { display: false, messageKey: "dummyClap", sound: "powerUp", speechKey: "dummyClap" },
    },
    {
      id: "psych-alert",
      on: { kind: "timelineCue", eventId: "dummyPsych" },
      alert: { messageKey: "dummyPsych", speechKey: "dummyPsychSpeech", severity: "alert" },
    },
    {
      id: "stack-warning",
      on: { kind: "timelineCue", eventId: "angryDummy", beforeMs: 2000 },
      alert: { messageKey: "stackForAngryDummy", speechKey: "stackSpeech", severity: "info" },
    },
    {
      id: "castbar-speech",
      on: { kind: "timelineCue", eventId: "longCastbar", beforeMs: 1000 },
      alert: {
        display: false,
        messageKey: "longCastbarWarning",
        speechKey: "longCastbarWarning",
        severity: "alert",
      },
    },
    {
      id: "final-sting-warning",
      on: { kind: "timelineCue", eventId: "finalSting", beforeMs: 4000 },
      alert: { messageKey: "finalStingWarning", severity: "alert" },
    },
    {
      id: "hidden-alarm",
      on: { kind: "timelineCue", eventId: "death", beforeMs: 3000 },
      alert: { messageKey: "death", severity: "alarm" },
    },
  ],
} satisfies EncounterDefinition<SharedState>;
