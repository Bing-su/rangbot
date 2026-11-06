import { expect, it, vi } from "vite-plus/test";

import { contentCatalog } from "./content-catalog";

vi.setConfig({ testTimeout: 5000 });

it("roundtrips numeric keys, dotted declarations, multiline values and array priority", () => {
  const source = `timeline.'20' = 'twenty'
timeline.'3' = 'three'
[messages]
description = '''
[names]
Fake = "not a declaration"
'''
[names]
'Boss=One' = [
  'Boss #1', # not a comment inside a string
  'Boss #2',
]
'12' = 'twelve'
'2' = 'two'
`;
  const catalog = contentCatalog.read(source);
  expect(catalog.timeline).toEqual({ "20": "twenty", "3": "three" });
  expect(catalog.names["Boss=One"]).toEqual(["Boss #1", "Boss #2"]);
  expect(contentCatalog.read(contentCatalog.write(catalog))).toEqual(catalog);
});

it("resolves file-local and explicit global terms and rejects missing or circular unused terms", () => {
  const catalog = contentCatalog.read(`[terms]
meteor = '메테오'
label = '$t(terms.meteor) $t(global.cast)'
'global.cast' = '(시전)'
`);
  expect(contentCatalog.resolveTerms(catalog).resolve("$t(terms.label)")).toBe("메테오 (시전)");
  expect(() =>
    contentCatalog.resolveTerms(contentCatalog.read('[terms]\na="$t(terms.b)"')),
  ).toThrow("Missing term reference: b");
  expect(() =>
    contentCatalog.resolveTerms(contentCatalog.read('[terms]\na="$t(terms.b)"\nb="$t(terms.a)"')),
  ).toThrow("Circular term reference: a -> b -> a");
});

it("accepts inline rule tables and rejects unsupported term references", () => {
  expect(contentCatalog.read("timeline = { '20' = 'a', '3' = 'b' }").timeline).toEqual({
    "20": "a",
    "3": "b",
  });
  expect(() =>
    contentCatalog.resolveTerms(contentCatalog.read("[terms]\na = '$t(other.key)'")),
  ).toThrow("Invalid term reference: other.key");
});
