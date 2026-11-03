let active: { utterance: SpeechSynthesisUtterance; owner: string | undefined } | undefined =
  undefined;

const cancel = () => {
    active = undefined;
    try {
      globalThis.speechSynthesis.cancel();
    } catch {
      // The browser may expose no speech service during shutdown.
    }
  },
  cancelOwner = (owner: string) => {
    if (active?.owner === owner) {
      cancel();
    }
  },
  track = (utterance: SpeechSynthesisUtterance, onError: () => void, owner: string | undefined) => {
    const clear = () => {
      if (active?.utterance === utterance) {
        active = undefined;
      }
    };
    utterance.addEventListener("end", clear);
    utterance.addEventListener("error", (event) => {
      clear();
      if (event.error !== "canceled" && event.error !== "interrupted") {
        onError();
      }
    });
    active = { owner, utterance };
  },
  speak = (
    text: string,
    language: string,
    {
      onError,
      owner,
    }: {
      onError: () => void;
      owner: string | undefined;
    },
  ) => {
    try {
      if (
        // TypeScript declares this API unconditionally, but hosts may omit it.
        // oxlint-disable-next-line typescript/no-unnecessary-condition
        globalThis.speechSynthesis === undefined ||
        typeof SpeechSynthesisUtterance !== "function"
      ) {
        throw new Error("Speech synthesis is unavailable");
      }
      // A newer callout replaces older queued speech so it cannot play after the mechanic.
      cancel();
      const utterance = new SpeechSynthesisUtterance(text);
      utterance.lang = language;
      track(utterance, onError, owner);
      globalThis.speechSynthesis.speak(utterance);
    } catch {
      active = undefined;
      onError();
    }
  },
  canPreview = () =>
    typeof globalThis.speechSynthesis !== "undefined" &&
    !globalThis.speechSynthesis.speaking &&
    !globalThis.speechSynthesis.pending &&
    active === undefined,
  speech = { cancel, cancelOwner, canPreview, speak };

export { speech };
