import type { iconSchema } from "$src/engine/icon";
import {
  Check,
  CircleDot,
  Clock,
  Expand,
  GitFork,
  GitMerge,
  Info,
  Move,
  Repeat,
  ShieldAlert,
  Timer,
  TriangleAlert,
  Users,
  createElement,
} from "lucide";
import type { IconNode } from "lucide";
import type { z } from "zod";

type Icon = z.infer<typeof iconSchema>;
const sources = {
  "ui.clock": Clock,
  "ui.timer": Timer,
  "status.info": Info,
  "status.warning": TriangleAlert,
  "mechanic.spread": Expand,
  "mechanic.stack": Users,
  "mechanic.tankbuster": ShieldAlert,
  "mechanic.raidwide": CircleDot,
  "mechanic.move": Move,
  "structure.choice": GitFork,
  "structure.selected": Check,
  "structure.merge": GitMerge,
  "structure.loop": Repeat,
} satisfies Record<Icon, IconNode>;
const cache = new Map<string, Promise<HTMLImageElement>>();
const loadIcon = async (id: Icon, color: string): Promise<HTMLImageElement | undefined> => {
  const key = `${id}:${color}`;
  let pending = cache.get(key);
  if (pending === undefined) {
    const image = new Image();
    const svg = createElement(sources[id], { stroke: color }).outerHTML;
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
    pending = image.decode().then(() => image);
    cache.set(key, pending);
  }
  // A missing graphic must not hide a combat instruction; the caller records the failure.
  return pending.catch(() => undefined);
};

export { loadIcon };
export type IconLoader = typeof loadIcon;
