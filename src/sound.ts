import powerUp from "./lib/power-up.webm";

let current: HTMLAudioElement | undefined = undefined,
  generation = 0;

const cancel = () => {
    generation += 1;
    if (current !== undefined) {
      current.pause();
      current = undefined;
    }
  },
  play = async (name: "powerUp", onError: () => void) => {
    cancel();
    const request = generation;
    try {
      const audio = new Audio({ powerUp }[name]);
      audio.volume = 0.3;
      current = audio;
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
  sound = { cancel, canPreview, play };

export { sound };
