// German config texts (i18n/de.json), the German half of CONFIG_TEXT and SECTION_TEXT in pack.js:
// field name, tooltip and the labels of the AllowValues values, plus the "Goods" section (Content
// Patcher author-guide/config.md, "Translations"). The German game says "du" to the player, so these
// texts do too; short labels for the config menu.
//
// Official German game names are only used where they are already documented in this repo
// (Honest Sell Prices de.js: Handwerkswaren, Tierprodukte, Käse, Wein, Trüffelöl, Eier, Milch, Wolle,
// Entenfedern, Hasenpfoten, Trüffel; Calmer Fish / Fish Pond Bounty: Köder). Everything else is
// plain descriptive German (a cart, cooked dishes, seeds, ores …), not an item or place name, so
// nothing can disagree with the German game. The cap labels keep the English "2x" form (checked
// in pack.js), which reads the same in German.

export const SECTION_DE = {
  name: 'Waren',
  description: 'Wähle, welche Warenarten die Preisgrenze bekommen. Eine abgewählte Art behält die Preise, die der Händlerwagen selbst würfelt.'
};

const KINDS_DE = {
  CookedDishes: { name: 'Gekochte Gerichte', what: 'gekochten Gerichten' },
  CropsForaging: { name: 'Ernte und Sammelgut', what: 'Ernte, Obst, Blumen und Sammelgut' },
  SeedsFertilizer: { name: 'Samen und Dünger', what: 'Samen, Setzlingen, Dünger und Bodenverbesserern (seltene Samen und Kaffeebohnen behalten ihren Preis in jedem Fall)' },
  FishBeachForage: { name: 'Fisch und Strandfunde', what: 'Fisch und Funden vom Strand wie Muscheln, Korallen und Seeigeln' },
  ArtisanGoods: { name: 'Handwerkswaren', what: 'Handwerkswaren wie Käse, Wein und Trüffelöl' },
  AnimalProducts: { name: 'Tierprodukte', what: 'Eiern, Milch, Wolle, Entenfedern, Hasenpfoten und Trüffeln' },
  Crafting: { name: 'Hergestelltes', what: 'selbst hergestellten Dingen wie Bomben, Zäunen, Böden, Wegen und Sprinklern' },
  Resources: { name: 'Rohstoffe', what: 'Rohstoffen wie Erzen, Barren, Kohle, Lehm, Holz und Stein' },
  TapperProducts: { name: 'Sirup, Harz und Teer', what: 'Sirup, Harz und Teer von Bäumen' },
  BaitTackle: { name: 'Köder und Angelzubehör', what: 'Ködern und Angelzubehör wie Posen, Spinnern und Haken' },
  MonsterLoot: { name: 'Monsterbeute', what: 'Fledermausflügeln, Käferfleisch, Schleim und Essenzen' }
};

export const CONFIG_DE = {
  PriceCap: {
    name: 'Preisgrenze',
    description: 'Höchster Preis am Händlerwagen, als Vielfaches des normalen Verkaufspreises einer Ware. Möbel, seltene Samen, Kaffeebohnen und die seltenen Sonderwaren behalten ihren Preis.',
    values: { 2: '2x der Verkaufspreis', 3: '3x der Verkaufspreis', 4: '4x der Verkaufspreis (am mildesten)' }
  },
  ...Object.fromEntries(Object.entries(KINDS_DE).map(([k, t]) => [k, {
    name: t.name,
    description: `Begrenzt den Preis des Händlerwagens bei ${t.what}. Abwählen, damit er dafür seine eigenen Preise behält.`
  }]))
};
