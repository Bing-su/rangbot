import { content } from "$src/engine/content";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";

const globalCatalogs = { en: content.readCatalog(english), ko: content.readCatalog(korean) };

const includeGlobalText = (catalogs: { en: string; ko: string }): { en: string; ko: string } => {
  const merge = (language: "en" | "ko") => {
    const catalog = content.readCatalog(catalogs[language]),
      messages = { ...catalog.messages },
      terms = { ...catalog.terms };
    // Reserve the namespace before composition, including future global names and log text.
    for (const [section, entries] of Object.entries(catalog)) {
      const reservedKey = Object.keys(entries).find((key) => key.startsWith("global."));
      if (reservedKey !== undefined) {
        throw new Error(
          `Encounter catalog uses reserved global prefix: ${language}/${section}/${reservedKey}`,
        );
      }
    }
    for (const [key, message] of Object.entries(globalCatalogs[language].messages)) {
      const name = `global.${key}`;
      messages[name] = message;
    }
    for (const [key, value] of Object.entries(globalCatalogs[language].terms)) {
      if (Object.hasOwn(globalCatalogs[language].messages, key)) {
        throw new Error(`Global message and term share a public key: ${language}/${key}`);
      }
      terms[`global.${key}`] = value;
    }
    return content.writeCatalog(catalog, { messages, terms });
  };
  return { en: merge("en"), ko: merge("ko") };
};

export { includeGlobalText };
