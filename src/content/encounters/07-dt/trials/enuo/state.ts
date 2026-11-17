import type { PortalDirection, Rotation } from "$src/content/encounters/07-dt/trials/enuo-geometry";

export type State = {
  rotation: Rotation;
  portals: { sourceId: string; direction: PortalDirection }[];
  flareTargets: string[];
  addsAnnounced: boolean;
};
