import alarmCue from "./assets/sounds/alarm.webm";
import alertCue from "./assets/sounds/alert.webm";
import infoCue from "./assets/sounds/info.webm";
import { severityOrder } from "./engine/alert-presentation";
import powerUp from "./lib/power-up.webm";

const cues = { info: infoCue, alert: alertCue, alarm: alarmCue };
const sources = { ...cues, powerUp };

interface AlertSound {
  severity?: keyof typeof cues | undefined;
  sound?: "powerUp" | undefined;
  display?: boolean | undefined;
}

const selectAlert = <Alert extends AlertSound>(alerts: readonly Alert[]) => {
  let selected: { alert: Alert; cue: keyof typeof sources } | undefined;
  let selectedOrder = Infinity;
  for (const alert of alerts) {
    const severity = alert.severity ?? "info";
    const cue = alert.sound ?? (alert.display === false ? undefined : severity);
    const order = severityOrder[severity];
    if (cue !== undefined && order < selectedOrder) {
      selected = { alert, cue };
      selectedOrder = order;
    }
  }
  return selected;
};

let current: HTMLAudioElement | undefined = undefined,
  generation = 0,
  owner: string | undefined;

const cancel = () => {
    generation += 1;
    owner = undefined;
    if (current !== undefined) {
      current.pause();
      current = undefined;
    }
  },
  cancelOwner = (id: string) => {
    if (owner === id) {
      cancel();
    }
  },
  play = async (name: keyof typeof sources, onError: () => void, id?: string) => {
    cancel();
    const request = generation;
    try {
      const audio = new Audio(sources[name]);
      audio.volume = name === "info" ? 0.5 : 0.3;
      current = audio;
      owner = id;
      audio.addEventListener("error", () => {
        if (request === generation) {
          onError();
        }
      });
      await audio.play();
    } catch {
      if (request === generation) {
        onError();
      }
    }
  },
  canPreview = () => current === undefined || current.paused || current.ended,
  sound = { cancel, cancelOwner, canPreview, selectAlert, play };

export { sound };
