import type { Immutable } from "immer";

import type { TimelineStructure } from "./timeline-document";

type Document = Immutable<TimelineStructure>;
type Phase = Document["phases"][number];
type Branch = Phase["branches"][number];
type Loop = Phase["loops"][number];

type Scope =
  | { kind: "fight"; body: Pick<Document, "events">; phase?: undefined }
  | { kind: "phase"; body: Phase; phase: Phase }
  | { kind: "sequence"; body: Phase["sequences"][number]; phase: Phase }
  | { kind: "branch"; body: Branch; phase: Phase; loop?: Loop | undefined }
  | {
      kind: "option";
      body: Branch["options"][number];
      phase: Phase;
      branch: Branch;
      loop?: Loop | undefined;
    }
  | { kind: "merge"; body: NonNullable<Branch["merge"]>; phase: Phase; loop?: Loop | undefined }
  | { kind: "loop"; body: Loop; phase: Phase };

function* nestedScopes(scope: Scope): Generator<Scope> {
  yield scope;
  if (scope.kind === "branch") {
    const { body, phase, loop } = scope;
    for (const option of body.options) {
      yield { kind: "option", body: option, phase, branch: body, loop };
      for (const child of option.loops) {
        yield* nestedScopes({ kind: "loop", body: child, phase });
      }
    }
    if (body.merge !== undefined) {
      yield { kind: "merge", body: body.merge, phase, loop };
    }
  } else if (scope.kind === "loop") {
    for (const child of scope.body.branches) {
      yield* nestedScopes({ kind: "branch", body: child, phase: scope.phase, loop: scope.body });
    }
  }
}

export type { Scope as DocumentScope };

export function* timelineScopes(document: Pick<Document, "events" | "phases">): Generator<Scope> {
  yield { kind: "fight", body: document };
  for (const phase of document.phases) {
    yield { kind: "phase", body: phase, phase };
    for (const sequence of phase.sequences) {
      yield { kind: "sequence", body: sequence, phase };
    }
    for (const branch of phase.branches) {
      yield* nestedScopes({ kind: "branch", body: branch, phase });
    }
    for (const loop of phase.loops) {
      yield* nestedScopes({ kind: "loop", body: loop, phase });
    }
  }
}
