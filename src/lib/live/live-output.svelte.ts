import { diagnostics } from "$src/diagnostics";
import { alertPresentation } from "$src/engine/alert-presentation";
import { content } from "$src/engine/content";
import type { OverlayFrame } from "$src/lib/overlay/overlay-frame";
import type { settingsController } from "$src/lib/settings/settings-controller.svelte";
import { sound } from "$src/sound";
import { speech } from "$src/speech";
import type { SpeechStatus } from "$src/speech";
import type { i18n as I18n } from "i18next";

import type { RoutedFrame } from "./live-connection.svelte";

interface Options {
  preferences: ReturnType<typeof settingsController.create>;
  contentFor: (id: string | undefined) => { i18n: I18n };
  contentLanguage: () => string;
  demoFrame: () => OverlayFrame | undefined;
  diagnostic: (kind: ReturnType<typeof diagnostics.append>[number]["kind"]) => void;
}
interface OutputState {
  alerts: Parameters<typeof alertPresentation.apply>[0];
  recentAlerts: ReturnType<typeof diagnostics.appendAlert>;
  speechStatus: SpeechStatus | "idle";
  speechCounts: Record<SpeechStatus, number>;
  soundFailed: boolean;
  speechFailed: boolean;
}
const alertDurationMs = 4000;
// Coordinate visible and audible output so owner cancellation reaches every output channel.
const create = (options: Options) => {
  const state = $state<OutputState>({
    alerts: [],
    recentAlerts: [],
    speechStatus: "idle",
    speechCounts: { queued: 0, started: 0, ended: 0, expired: 0, cancelled: 0, failed: 0 },
    soundFailed: false,
    speechFailed: false,
  });
  const recordSpeechStatus = (status: SpeechStatus) => {
    state.speechStatus = status;
    state.speechCounts[status] += 1;
  };

  const failSpeech = () => {
    if (!state.speechFailed) {
      options.diagnostic("speechError");
    }
    state.speechFailed = true;
  };

  const failSound = () => {
    if (!state.soundFailed) {
      options.diagnostic("soundError");
    }
    state.soundFailed = true;
  };

  const clearContentAlerts = (ids: readonly string[]): void => {
    const closed = new Set(ids);
    for (const alert of state.alerts) {
      if (
        alert.contentId !== undefined &&
        closed.has(alert.contentId) &&
        alert.scope !== "territory" &&
        alert.outputId !== undefined
      ) {
        speech.cancelOwner(alert.outputId);
        sound.cancelOwner(alert.outputId);
      }
    }
    state.alerts = state.alerts.filter(
      (alert) =>
        alert.scope === "territory" ||
        alert.contentId === undefined ||
        !closed.has(alert.contentId),
    );
    for (const id of closed) {
      for (const scope of ["encounter", "phase"]) {
        const owner = JSON.stringify(["content", id, scope]);
        speech.cancelOwner(owner);
        sound.cancelOwner(owner);
      }
    }
  };

  const audioOwner = (alert: (typeof state.alerts)[number]) =>
    alert.outputId ??
    (alert.contentId === undefined
      ? undefined
      : JSON.stringify(["content", alert.contentId, alert.scope ?? "encounter"]));

  const speakAlert = (alert: (typeof state.alerts)[number], elapsedMs: number) => {
    if (
      !options.preferences.state.speechEnabled ||
      alert.speechKey === undefined ||
      elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)
    ) {
      return;
    }
    const translation = content.translate(
      options.contentFor(alert.contentId).i18n,
      alert.speechKey,
      {
        language: options.contentLanguage(),
        values: alert.values,
      },
    );
    if (translation.kind === "missing") {
      failSpeech();
      return;
    }
    state.speechFailed = false;
    speech.speak(translation.text, translation.language, {
      onError: failSpeech,
      owner: audioOwner(alert),
      expiresAt:
        performance.now() +
        Math.max(0, (alert.durationMs ?? alertDurationMs) - (elapsedMs - alert.dueMs)),
      onStatus: recordSpeechStatus,
    });
  };

  const cancelLiveAudio = () => {
    // Live source resets must not retract the isolated demo's callouts.
    if (options.demoFrame() === undefined) {
      speech.cancel();
      sound.cancel();
    }
  };
  const presentLiveAlerts = (next: RoutedFrame, elapsedMs: number): void => {
    const changes = next.state.session.alertChanges,
      presented = alertPresentation.apply(state.alerts, changes);
    for (const change of changes) {
      if (change.kind === "retract") {
        speech.cancelOwner(change.id);
        sound.cancelOwner(change.id);
      }
    }
    state.alerts = [
      ...presented.visible,
      ...next.state.session.alerts.filter((alert) => alert.display !== false),
    ].filter((alert) => elapsedMs - alert.dueMs < (alert.durationMs ?? alertDurationMs));
    const announcements: typeof state.alerts = [
      ...next.state.session.alerts,
      ...presented.announce,
    ];
    for (const alert of announcements) {
      if (elapsedMs - alert.dueMs >= (alert.durationMs ?? alertDurationMs)) {
        // Expired alerts were never delivered to the user.
        continue;
      }
      state.recentAlerts = diagnostics.appendAlert(state.recentAlerts, {
        display: alert.display !== false,
        key: alert.messageKey,
        severity: alert.severity,
        time: Date.now(),
      });
      // Demo audio owns the output while its isolated encounter is on screen.
      if (options.demoFrame() !== undefined) {
        continue;
      }
      speakAlert(alert, elapsedMs);
      if (options.preferences.state.soundEnabled && alert.sound !== undefined) {
        state.soundFailed = false;
        sound.play(alert.sound, failSound, audioOwner(alert)).catch(failSound);
      }
    }
  };
  return {
    state,
    recordSpeechStatus,
    clearContentAlerts,
    cancelLiveAudio,
    presentLiveAlerts,
  };
};
const liveOutput = { create, alertDurationMs };
export { liveOutput };
