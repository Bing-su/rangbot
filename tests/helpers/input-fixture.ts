// Tests can send malformed or incomplete inputs through the real validation boundary.
export type InputFixture =
  | string
  | number
  | boolean
  | null
  | undefined
  | readonly InputFixture[]
  | { readonly [field: string]: InputFixture };
