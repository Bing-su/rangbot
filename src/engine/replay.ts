import { z } from "zod";

import inputAdapter from "./input-adapter";
import session from "./session";

const run = (encounter: unknown, input: unknown) => {
    const events = z.array(z.unknown()).parse(input),
      frames: ReturnType<typeof session.create>[] = [];
    let current = session.create(encounter);
    for (const event of events) {
      current = session.step(current, event);
      frames.push(current);
    }
    return { current, frames };
  },
  runOrdered = (encounter: unknown, sourceId: unknown, input: unknown) => {
    const events = z.array(z.unknown()).parse(input),
      frames: ReturnType<typeof inputAdapter.step>[] = [];
    let current = inputAdapter.create(encounter, sourceId);
    for (const event of events) {
      const frame = inputAdapter.step(current, event);
      current = frame.state;
      frames.push(frame);
    }
    return { current, frames };
  },
  replay = { run, runOrdered };

export default replay;
