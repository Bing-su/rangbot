import { cn } from "cn";

type WithoutChild<Value> = Value extends { child?: unknown } ? Omit<Value, "child"> : Value;
type WithoutChildren<Value> = Value extends { children?: unknown }
  ? Omit<Value, "children">
  : Value;
type WithoutChildrenOrChild<Value> = WithoutChildren<WithoutChild<Value>>;
type WithElementRef<Value, ElementType extends HTMLElement = HTMLElement> = Value & {
  ref?: ElementType | null;
};

export {
  cn,
  type WithElementRef,
  type WithoutChild,
  type WithoutChildren,
  type WithoutChildrenOrChild,
};
