// German config texts (i18n/de.json), the German half of CONFIG_TEXT in pack.js: field name,
// tooltip and the labels of the AllowValues values (Content Patcher author-guide/config.md,
// "Translations"). Du-form, short labels for the config menu, German decimal comma.
//
// Part of the pack since 1.1 (the planned update "Deutsch", data/serie/stardew.json, Nr. 24).
//
// Game names are the official German names: the [[de:…]] link of the English wiki page
// (stardewvalleywiki.com, revision in brackets) and the German page of de.stardewvalleywiki.com
// (revision after "de").
//   Duck (195334) → Ente (de 30108) · Goat (195332) → Ziege (de 29916) · Sheep (195321) → Schaf
//   (de 29563) · Rabbit (195310) → Hase (de 29336) · Ostrich (195338) → Strauß (de 29467) ·
//   Dinosaur (195336) → Dinosaurier (de 29869) · Chicken (195314) → Huhn · Cow (195327) → Kuh
//   (de 29302) · Pig (195340) → Schwein (de 29483) · Wool (195591) → Wolle
//   Plurals as the German page Tiere writes them (de 29935, the [[de:]] link of Animals 195447):
//   "Hühner, Enten, Hasen und Dinosaurier", "Ziegen", "Schafe", "Kühe", "Schweine", heading
//   "Strauße"; "Freundschaft" and "Herzen" ("600 Freundschaft (3 Herzen)") from the same page.
//   Level names Sanft / Großzügig as in Fish Pond Bounty's de.js.
//   Since 1.2: one checkbox per animal group in the section "Tiere" (the German page name above),
//   "normales Spiel" for the base game as in Generous Geodes' and Fish Pond Bounty's de.js.

export const CONFIG_DE = {
  Production: {
    name: 'Produktion',
    description: 'Wie viel früher Tiere, die nicht jeden Tag etwas produzieren, ihre Erzeugnisse bringen. Ab Großzügig bekommen Schafe ihre schnellere Wolle schon ab 1 Herz statt ab 4,5 Herzen. Hühner, Kühe und Schweine produzieren schon jeden Tag und bleiben unverändert.',
    values: {
      Gentle: 'Sanft: Hasen, Strauße, Dinosaurier 1 Tag früher',
      Generous: 'Großzügig: Enten und Ziegen täglich, andere 1 Tag früher',
      Abundant: 'Üppig: wie Großzügig, Hasen, Strauße, Dinosaurier 2 Tage früher'
    }
  },
  Ducks: { name: 'Enten', description: 'Enten legen ihre Eier früher (ab Großzügig). Nimm das Häkchen weg, damit Enten wie im normalen Spiel bleiben.' },
  Goats: { name: 'Ziegen', description: 'Ziegen geben ihre Milch früher (ab Großzügig). Nimm das Häkchen weg, damit Ziegen wie im normalen Spiel bleiben.' },
  Sheep: { name: 'Schafe', description: 'Schafe bekommen ihre schnellere Wolle schon ab 1 Herz statt ab 4,5 Herzen (ab Großzügig). Nimm das Häkchen weg, damit Schafe wie im normalen Spiel bleiben.' },
  Rabbits: { name: 'Hasen', description: 'Hasen produzieren auf jeder Stufe früher. Nimm das Häkchen weg, damit Hasen wie im normalen Spiel bleiben.' },
  Ostriches: { name: 'Strauße', description: 'Strauße legen ihre Eier auf jeder Stufe früher. Nimm das Häkchen weg, damit Strauße wie im normalen Spiel bleiben.' },
  Dinosaurs: { name: 'Dinosaurier', description: 'Dinosaurier legen ihre Eier auf jeder Stufe früher. Nimm das Häkchen weg, damit Dinosaurier wie im normalen Spiel bleiben.' }
};

export const SECTION_DE = {
  Animals: { name: 'Tiere', description: 'Wähle, für welche Tiere die Stufe gilt. Ein Tier ohne Häkchen produziert wie im normalen Spiel.' }
};
