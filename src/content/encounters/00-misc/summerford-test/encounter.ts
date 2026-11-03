import type { EncounterDefinition } from "$src/content/authoring";

// Exercise visible, speech-only, and hidden-event cues through the shared session.
export const encounter = {
  id: "summerford",
  zoneId: "86",
  triggers: [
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
} satisfies EncounterDefinition;
