import powerUp from "./lib/power-up.webm";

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
  play = async (name: "powerUp", onError: () => void, id?: string) => {
    cancel();
    const request = generation;
    try {
      const audio = new Audio({ powerUp }[name]);
      audio.volume = 0.3;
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
  sound = { cancel, cancelOwner, canPreview, play };

export { sound };
