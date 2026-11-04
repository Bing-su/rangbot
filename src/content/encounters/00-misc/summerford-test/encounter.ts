import { type EncounterDefinition, hasJobLabel } from "$src/content/authoring";

type FightState = { pokeCount: number };

// Exercise visible, speech-only, and hidden-event cues through the shared session.
export const encounter = {
  id: "summerford",
  zoneId: "86",
  initialFight: () => ({ pokeCount: 0 }),
  triggers: [
    {
      id: "poke-counter",
      scope: "fight",
      eventKind: "gameLog",
      match: { code: "001D", text: { logText: "pokeDummy", mode: "suffix" } },
      updateFight: ({ fight }) => ({ pokeCount: fight.pokeCount + 1 }),
      resolve: ({ fight }) => ({ count: fight.pokeCount }),
      alert: { messageKey: "pokeDummy", severity: "info" },
    },
    {
      id: "laugh-warning",
      scope: "fight",
      eventKind: "gameLog",
      match: { code: "001D", text: { logText: "laughDummy", mode: "suffix" } },
      suppressMs: 5000,
      alert: { messageKey: "laughDummy", severity: "alarm", speechKey: "laughDummy" },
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
} satisfies EncounterDefinition<FightState>;
