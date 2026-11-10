import { type DoorbossState, initialDoorboss } from "./doorboss-model";
import type { TowerAssignment } from "./entrance";
import { type FleshState, initialFlesh } from "./flesh-model";
import { type IdyllicState, initialIdyllic } from "./idyllic-model";
import { type ManaState, initialMana } from "./mana-model";
import { type MeteorState, initialMeteor } from "./meteor-model";
import { type ReplicationOne, initialReplicationOne } from "./replication-one-model";
import {
  type ReplicationCollection,
  type ReplicationPlan,
  emptyReplication,
} from "./replication-two";

export type State = {
  phase:
    | "doorboss"
    | "curtainCall"
    | "slaughtershed"
    | "replication1"
    | "replication2"
    | "reenactment1"
    | "idyllic"
    | "reenactment2";
  towerAssignment: TowerAssignment | null;
  hasRot: boolean;
  doorboss: DoorbossState;
  flesh: FleshState;
  slaughterDodge: "left" | "right" | "knockbackNE" | "knockbackNW" | null;
  replicationCounter: number;
  replication1: ReplicationOne;
  mutation: "alpha" | "beta" | null;
  mana: ManaState;
  meteor: MeteorState;
  idyllic: IdyllicState;
  replication2: {
    collection: ReplicationCollection;
    plan: ReplicationPlan | null;
    initialAnnounced: boolean;
    assignmentAnnounced: boolean;
    followupStarted: boolean;
    bossId: string | null;
  };
};

export const initialReplication = (): State["replication2"] => ({
  collection: emptyReplication(),
  plan: null,
  initialAnnounced: false,
  assignmentAnnounced: false,
  followupStarted: false,
  bossId: null,
});
export const initialState = (): State => ({
  phase: "doorboss",
  hasRot: false,
  doorboss: initialDoorboss(),
  flesh: initialFlesh(),
  slaughterDodge: null,
  towerAssignment: null,
  replicationCounter: 0,
  replication1: initialReplicationOne(),
  mutation: null,
  mana: initialMana(),
  meteor: initialMeteor(),
  idyllic: initialIdyllic(),
  replication2: initialReplication(),
});
