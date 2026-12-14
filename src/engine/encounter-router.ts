import { z } from "zod";

import { inputAdapter } from "./input/input-adapter";
import { session } from "./session/session";
import { delivery } from "./session/session-delivery";
import { type SessionContextInput, sessionSchemas } from "./session/session-schema";
import { timelineDisplay } from "./timeline/timeline-display";
import { timelinePlan } from "./timeline/timeline-plan";
import { timelineRuntime } from "./timeline/timeline-runtime";
import { projectStatus } from "./timeline/timeline-status";
import { timelineUpcoming } from "./timeline/timeline-upcoming";

type Session = ReturnType<typeof session.create>;
type ActiveContent = { id: string; session: Session };
interface RouteDefinition {
  id: string;
  encounter: unknown;
  zoneIds?: readonly string[] | undefined;
}
type TimelineDiagnostic = NonNullable<Session["structured"]>["frame"]["diagnostics"][number] & {
  contentId: string;
};
interface RoutedSession extends ReturnType<typeof inputAdapter.create> {
  sourceSession: Session;
  entries: ReturnType<typeof prepare>;
  sessions: ActiveContent[];
  selectedId: string | undefined;
  clearedContentIds: string[];
  timelineDiagnostics: TimelineDiagnostic[];
}

const routeDefinition = z.strictObject({
    encounter: z.unknown(),
    id: z.string().nonempty(),
    zoneIds: z.array(sessionSchemas.zoneIdentifier).nonempty().optional(),
  }),
  emptyEncounter = { zoneId: "0" },
  contentOwner = (id: string, owner: string): string => JSON.stringify(["content", id, owner]),
  project = (source: Session, active: readonly ActiveContent[]): Session => ({
    ...(active[0]?.session ?? source),
    world: source.world,
    cleared: source.cleared,
    alerts: active.flatMap(({ id, session: current }) =>
      current.alerts.map((alert) => Object.assign({}, alert, { contentId: id })),
    ),
    alertChanges: active.flatMap(({ id, session: current }) =>
      current.alertChanges.map((change) =>
        change.kind === "retract"
          ? { ...change, id: contentOwner(id, change.id) }
          : {
              ...change,
              id: contentOwner(id, change.id),
              alert: { ...change.alert, contentId: id },
            },
      ),
    ),
    positionRequests: active.flatMap((entry) => entry.session.positionRequests),
    contentFailures: active.flatMap((entry) =>
      entry.session.contentFailures.map((failure) =>
        Object.assign({}, failure, { contentId: entry.id }),
      ),
    ),
    ruleTrace: active.flatMap((entry) =>
      entry.session.ruleTrace.map((trace) => Object.assign({}, trace, { contentId: entry.id })),
    ),
  }),
  prepare = (input: readonly RouteDefinition[]) => {
    let invocationOffset = 0;
    const entries = input.map((route) => {
        try {
          const entry = routeDefinition.parse(route),
            initialSession = session.create(entry.encounter),
            validated = initialSession.encounter,
            zones = entry.zoneIds ?? [validated.zoneId],
            result = {
              encounter: validated,
              initialSession,
              id: entry.id,
              zoneIds: zones,
              invocationOffset,
            };
          invocationOffset += validated.encounterLogRules.length;
          return result;
        } catch (error) {
          const detail = error instanceof Error ? error.message : String(error);
          throw new Error(`${route.id}: ${detail}`, { cause: error });
        }
      }),
      ids = new Set(entries.map((entry) => entry.id));
    if (ids.size !== entries.length || entries.some((entry) => entry.zoneIds.includes("0"))) {
      throw new Error("Encounter IDs must be unique and territory IDs nonzero");
    }
    return Object.freeze(entries);
  },
  createPrepared = (
    entries: ReturnType<typeof prepare>,
    sourceId: string,
    context?: SessionContextInput,
  ): RoutedSession => {
    const source = inputAdapter.create(emptyEncounter, sourceId, context);
    return {
      ...source,
      sourceSession: source.session,
      entries,
      sessions: [],
      selectedId: undefined,
      clearedContentIds: [],
      timelineDiagnostics: [],
    };
  },
  create = (input: readonly RouteDefinition[], sourceId: string, context?: SessionContextInput) =>
    createPrepared(prepare(input), sourceId, context),
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- Routed ingress accepts the same untrusted observations as the ordered input adapter.
  step = (state: ReturnType<typeof create>, input: unknown) => {
    const result = inputAdapter.step(
        { session: state.sourceSession, sourceId: state.sourceId },
        input,
      ),
      observation = result.state.session,
      zoneId = observation.zoneId,
      active =
        zoneId === undefined
          ? []
          : state.entries
              .filter((entry) => entry.zoneIds.includes(zoneId))
              .map((entry) => {
                const previous =
                    state.sessions.find(
                      (item) => item.id === entry.id && item.session.zoneId === zoneId,
                    )?.session ??
                    // Reuse the prepared timeline; territory entry only needs fresh context and the selected zone.
                    session.setContext(
                      { ...entry.initialSession, encounter: { ...entry.encounter, zoneId } },
                      observation.context,
                    ),
                  next = session.stepObserved(
                    { ...previous, invocationOffset: entry.invocationOffset },
                    observation,
                    result.input,
                  );
                return { id: entry.id, session: next };
              });
    return {
      outcome: result.outcome,
      input: result.input,
      state: {
        ...state,
        sourceSession: observation,
        session: project(observation, active),
        sessions: active,
        selectedId: active[0]?.id,
        timelineDiagnostics: active.flatMap((entry) =>
          (entry.session.structured?.frame.diagnostics ?? []).map((diagnostic) =>
            Object.assign({}, diagnostic, { contentId: entry.id }),
          ),
        ),
        clearedContentIds: active
          .filter(
            (entry) =>
              entry.session.encounterReset !== undefined ||
              (entry.session.cleared && entry.session.structured?.frame.running !== true),
          )
          .map((entry) => entry.id),
      },
    };
  },
  timeline = (
    state: ReturnType<typeof create>,
    options: { atMs?: number | undefined; includeHistory?: boolean } = {},
  ) => {
    const views = state.sessions.flatMap(({ id, session: current }) => {
      const recorded = current.structured?.frame;
      if (recorded === undefined) {
        return [];
      }
      // Replay can fall between inputs. Advance a disposable timeline only.
      // The next real signal still starts at the original checkpoint.
      const frame =
        options.atMs !== undefined && options.atMs > recorded.atMs && recorded.running
          ? timelineRuntime.step(recorded, { kind: "advance", atMs: options.atMs, signals: [] })
          : recorded;
      const projection = timelineUpcoming.forDisplay(frame);
      const events = timelinePlan.byId(frame.document);
      return [
        {
          id,
          status: projectStatus(frame, options.includeHistory),
          header: frame.running
            ? {
                id,
                name: frame.document.name,
                elapsedMs:
                  frame.atMs -
                  (frame.clocks.find((clock) => clock.id === "fight")?.originMs ?? frame.atMs),
              }
            : undefined,
          upcoming: projection.rows.map((row) => {
            const name = events.get(row.eventId)?.name;
            if (name === undefined) {
              throw new Error(`Missing upcoming timeline definition: ${row.eventId}`);
            }
            return Object.assign(delivery.upcomingRow(row), {
              contentId: id,
              key: contentOwner(id, row.eventId),
              name,
            });
          }),
          display: timelineDisplay(frame, projection).map((row) =>
            Object.assign({}, row, {
              contentId: id,
              id: row.kind === "choice" ? contentOwner(id, row.id) : row.id,
            }),
          ),
        },
      ];
    });
    const upcoming = views.flatMap((view) => view.upcoming);
    upcoming.sort((left, right) => left.remainingMs - right.remainingMs);
    const active = views.flatMap(({ id, status }) =>
      status === undefined ? [] : [{ id, ...status }],
    );
    const key = JSON.stringify([
      state.sourceId,
      state.session.zoneId,
      active.map(({ id, generation }) => [id, generation]),
    ]);
    return {
      upcoming,
      display: views.flatMap((view) => view.display),
      header: views.find((view) => view.header !== undefined)?.header,
      active,
      key,
    };
  },
  setContext = (state: ReturnType<typeof create>, context: SessionContextInput) => {
    const source = session.setContext(state.sourceSession, context),
      active = state.sessions.map((entry) => ({
        id: entry.id,
        session: session.setContext(entry.session, context),
      }));
    return { ...state, sourceSession: source, sessions: active, session: project(source, active) };
  },
  router = { prepare, createPrepared, create, step, timeline, setContext };

export { router, contentOwner };
export type { RouteDefinition };
