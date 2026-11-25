type Status = "queued" | "started" | "ended" | "expired" | "cancelled" | "failed";
type Request = {
  text: string;
  language: string;
  owner: string | undefined;
  expiresAt: number;
  onError: () => void;
  onStatus?: ((status: Status) => void) | undefined;
};
let pending: Request[] = [],
  active:
    | {
        request: Request;
        utterance: SpeechSynthesisUtterance;
        timer: ReturnType<typeof setTimeout>;
      }
    | undefined;

function cancelSynthesis() {
  try {
    globalThis.speechSynthesis.cancel();
  } catch {
    // Shutdown may remove the speech service before the page is destroyed.
  }
}

function next() {
  if (active !== undefined) {
    return;
  }
  const request = pending.shift();
  if (request === undefined) {
    return;
  }
  if (performance.now() >= request.expiresAt) {
    request.onStatus?.("expired");
    next();
    return;
  }
  // Dispatch and completion call each other after module initialization.
  // oxlint-disable-next-line no-use-before-define
  start(request);
}
function start(request: Request) {
  try {
    const utterance = new SpeechSynthesisUtterance(request.text),
      finish = (status: "ended" | "failed" | "expired", cancelPlayback = false) => {
        if (active?.utterance !== utterance) {
          return;
        }
        clearTimeout(active.timer);
        active = undefined;
        if (cancelPlayback) {
          cancelSynthesis();
        }
        request.onStatus?.(status);
        if (status === "failed") {
          request.onError();
        }
        next();
      },
      timer = setTimeout(
        () => {
          // Surface silent service failure; retrying could duplicate an unseen start.
          if (active?.utterance !== utterance) {
            return;
          }
          finish(performance.now() >= request.expiresAt ? "expired" : "failed", true);
        },
        Math.min(3000, Math.max(0, request.expiresAt - performance.now())),
      );
    utterance.lang = request.language;
    utterance.addEventListener("start", () => {
      if (active?.utterance !== utterance) {
        return;
      }
      // Voice initialization can finish after the mechanic's deadline, e.g. on its first callout.
      if (performance.now() >= request.expiresAt) {
        finish("expired", true);
        return;
      }
      clearTimeout(active.timer);
      request.onStatus?.("started");
    });
    utterance.addEventListener("end", () => finish("ended"));
    utterance.addEventListener("error", () => finish("failed"));
    active = { request, utterance, timer };
    globalThis.speechSynthesis.speak(utterance);
  } catch {
    if (active !== undefined) {
      clearTimeout(active.timer);
    }
    active = undefined;
    request.onStatus?.("failed");
    request.onError();
    next();
  }
}
const stopActive = () => {
    const current = active;
    active = undefined;
    if (current !== undefined) {
      clearTimeout(current.timer);
      current.request.onStatus?.("cancelled");
    }
    cancelSynthesis();
  },
  cancel = () => {
    const discarded = pending;
    pending = [];
    for (const request of discarded) {
      request.onStatus?.("cancelled");
    }
    stopActive();
  },
  cancelOwner = (owner: string) => {
    pending = pending.filter((request) => {
      if (request.owner !== owner) {
        return true;
      }
      request.onStatus?.("cancelled");
      return false;
    });
    if (active?.request.owner === owner) {
      stopActive();
      next();
    }
  },
  speak = (
    text: string,
    language: string,
    options: {
      onError: () => void;
      owner: string | undefined;
      expiresAt?: number;
      onStatus?: (status: Status) => void;
    },
  ) => {
    pending.push({
      ...options,
      text,
      language,
      expiresAt: options.expiresAt ?? performance.now() + 10_000,
    });
    options.onStatus?.("queued");
    next();
  },
  available = () => {
    const browser: Partial<Pick<typeof globalThis, "speechSynthesis">> = globalThis;
    return browser.speechSynthesis !== undefined;
  },
  canPreview = () => available() && active === undefined && pending.length === 0,
  speech = { available, cancel, cancelOwner, canPreview, speak };

export { speech };
export type { Status as SpeechStatus };
