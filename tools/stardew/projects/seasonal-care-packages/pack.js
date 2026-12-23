// Seasonal Care Packages: twice a season a friendly villager sends a short letter with a small parcel
// of seasonal goods. Eight letters (two per season), each once per save, on day 10 and day 20 of its
// season, and since 1.3 four more from year 2 on (day 5). No money, nothing beyond a few forage
// items, crops, treats or farm goods.
//
// How the letters are sent (Stardew Valley 1.6, documented on the wiki, not tested in the game):
// - The letters are Data/mail entries ("<text>[#]<letter name>", @ = player name, ^ = line break).
//   https://stardewvalleywiki.com/Modding:Mail_data#Format
// - The parcel is the 1.6 mail command "%item id [<item ID> <count>]+ %%": "If multiple items are
//   listed … one set will be picked randomly", so every parcel holds one of three small seasonal
//   stacks (a surprise, like a real care package). Item IDs are qualified (O) IDs from
//   Modding:Objects/Object sprites (tools/stardew/data/items.json).
//   https://stardewvalleywiki.com/Modding:Mail_data#Value
// - The mail page advises against the date keys ("spring_10") and points to trigger actions, so each
//   letter is sent by one Data/TriggerActions entry: Trigger "DayStarted", Condition
//   "SEASON_DAY <season> 10, PLAYER_HAS_MET Current <sender>", Action "AddMail Current <id> Now".
//   Entries run once per player by default, so each letter comes once per save: on day 10 of the first
//   matching season in which the player has met the sender.
//   https://stardewvalleywiki.com/Modding:Trigger_actions#Data/TriggerActions
//   https://stardewvalleywiki.com/Modding:Game_state_queries#Date_.26_time
// - Content Patcher only applies the EditData patches; {{ModId}} keeps the IDs unique (tokens.md) and
//   the text comes from i18n (translations.md).
//
// Fairness: every choice is worth at most 300g at its base sell price (prices from each item's wiki
// page, checked 2026-11-21), less than a single early-game crop harvest, and the senders are villagers
// the player meets in town during the first days.
//
// 1.1, German: i18n/de.json has every letter and title in German (texts and the German names with
// their wiki sources in de.js). Content Patcher picks the file for the game language and falls back
// to default.json (author-guide/translations.md); every key here has a German text. Same parcels,
// same senders, same day; the English texts stay as in 1.0.
//
// 1.2, more senders: a second letter each season, on day 20, from Jodi (spring), Lewis (summer),
// Leah (fall) and Emily (winter). Same mechanism, same rules (met the sender, once per save, at most
// 300g per choice). The 1.0 letters keep their IDs ({{ModId}}_Spring …), so a save that already got
// them does not get them again; the new ones have their own IDs ({{ModId}}_Spring2 …). Day 20 is no
// festival day in any season (spring: Egg Festival 13, Flower Dance 24; summer: Luau 11, Moonlight
// Jellies 28; fall: Fair 16, Spirit's Eve 27; winter: Festival of Ice 8, Night Market 15-17, Winter
// Star 25; https://stardewvalleywiki.com/Festivals). Their parcels are farm goods: crops, eggs,
// milk and cheese; their sell prices are the ones Honest Sell Prices documents with their wiki
// revisions (Crops 193979, Animals 195447, Artisan Goods 195351).
//
// 1.3, year two: Evelyn, Gus, Caroline and Marnie write a second letter, from year 2 on, on day 5
// of their season. Condition "SEASON_DAY <season> 5, YEAR 2, PLAYER_HAS_MET Current <sender>,
// PLAYER_HAS_MAIL Current {{ModId}}_<their 1.0 letter>": YEAR <min> without a max is "this year or
// later" (Modding:Game_state_queries, Date & time), and PLAYER_HAS_MAIL with its default type Any
// includes the received list (same page, revision 193977, as noted in Museum Rewards Plus). So the
// year-two letter never comes before the first one: a sender met late in year 1 sends the first
// letter on day 10 of year 2 and the second one on day 5 of the following year. Day 5 rather than
// day 10: two letters from the same sender can never arrive on the same morning, and day 5 is no
// festival day in any season (list above). Same rules: once per save, at most 300g per choice, no
// money. Their parcels are again goods the sender would have at hand, with the sell prices that
// Honest Sell Prices documents (same revisions as above): flowers and a cauliflower from Evelyn,
// hot peppers, radishes or a melon from Gus, tea leaves, green tea or amaranth from Caroline, large
// eggs, goat milk or mayonnaise from Marnie. The 1.0 and 1.2 letters keep their IDs and days.
//
// 1.4, welcome parcel (the idea of the set-aside Welcome Kit, Nr. 8 of the plan, which fits better
// here: similar content in one project): Mayor Lewis sends a welcome letter with a small starter
// parcel on the second morning of a new farm. Condition "SEASON_DAY spring 2, YEAR 1 1" (first year
// only, as Grandpa's Letters and Joja Junk Mail use it), no PLAYER_HAS_MET: Lewis greets every new
// farmer on arrival, and the letter does not claim that the player talked to him. Day 2 rather than
// day 1: the first morning starts right after the arrival, and day 2 is a normal morning; it is no
// festival day (list above) and no other letter of this pack falls on it. A save that is already past
// spring 2 of year 1 does not get it (a welcome letter in year 3 would make no sense). Same rules:
// once per save, at most 300g per choice, no money. The choices are items whose sell prices are
// already documented above: ten parsnip seeds, three potatoes or four leeks.

import { DE, SEASONS_DE } from './de.js';

export const DAYS = [2, 5, 10, 20]; // no festival falls on day 2, 5, 10 or 20 of any season (https://stardewvalleywiki.com/Festivals)
// since 1.3: letters for year 2 on (day 5), each waits for the sender's first letter
export const YEAR_TWO = { spring3: 'spring', summer3: 'summer', fall3: 'fall', winter3: 'winter' };
// since 1.4: the welcome letter, the only letter on day 2 and the only one without PLAYER_HAS_MET
export const WELCOME = 'welcome';
export const MAX_VALUE = 300;

// sell prices (base quality) from the item pages on the wiki
export const PRICES = {
  '(O)472': 10, '(O)20': 60, '(O)18': 30,
  '(O)396': 80, '(O)398': 80, '(O)233': 120,
  '(O)410': 20, '(O)408': 90, '(O)404': 40,
  '(O)412': 70, '(O)416': 100, '(O)414': 150,
  // since 1.2 (sell prices as in Honest Sell Prices, see the header)
  '(O)24': 35, '(O)192': 80, '(O)250': 110,
  '(O)256': 60, '(O)270': 50, '(O)258': 50,
  '(O)282': 75, '(O)272': 60, '(O)280': 160,
  '(O)176': 50, '(O)184': 125, '(O)424': 230,
  // since 1.3 (same source)
  '(O)591': 30, '(O)597': 50, '(O)190': 175,
  '(O)260': 40, '(O)264': 90, '(O)254': 250,
  '(O)815': 50, '(O)614': 100, '(O)300': 150,
  '(O)174': 95, '(O)436': 225, '(O)306': 190
};

// letter key → season, day, sender, the three possible parcels [item ID, count], letter text, title.
// The key names the mail ID ({{ModId}}_<Key>) and the i18n keys (letter.<key>, title.<key>).
export const PACKAGES = {
  spring: {
    season: 'spring',
    day: 10,
    from: 'Evelyn',
    items: [['(O)472', 5], ['(O)20', 3], ['(O)18', 3]],
    text: "Dear @,^^The garden is waking up, and so am I, slowly! George says I fuss too much over the new folks in town, but I wanted you to have a little something for the season.^^Plant it, cook it or put it in a vase... whatever makes your day brighter.^^   -Evelyn",
    title: 'A Spring Parcel From Evelyn'
  },
  summer: {
    season: 'summer',
    day: 10,
    from: 'Gus',
    items: [['(O)396', 3], ['(O)398', 3], ['(O)233', 2]],
    text: "Hey there, @!^^It's hot enough to fry an egg on the saloon steps. I packed a few summer treats for you. Don't work too hard out in that sun, and stop by for a cold drink sometime.^^   -Your friend, Gus",
    title: 'A Summer Parcel From Gus'
  },
  fall: {
    season: 'fall',
    day: 10,
    from: 'Caroline',
    items: [['(O)410', 5], ['(O)408', 2], ['(O)404', 4]],
    text: "Dear @,^^I gathered a few things on my walks this fall and thought of you. The valley is so generous this time of year, it seems wrong not to share.^^Take a break for a cup of tea now and then, okay?^^   -Caroline",
    title: 'A Fall Parcel From Caroline'
  },
  winter: {
    season: 'winter',
    day: 10,
    from: 'Marnie',
    items: [['(O)412', 2], ['(O)416', 2], ['(O)414', 1]],
    text: "Dear @,^^Winter's here, and the animals and I are hunkering down. I found a few winter treats under the snow and set some aside for my favorite neighbor.^^Keep your stove lit, and keep your animals inside on the cold nights.^^   -Marnie",
    title: 'A Winter Parcel From Marnie'
  },
  // since 1.2: a second sender each season, on day 20
  spring2: {
    season: 'spring',
    day: 20,
    from: 'Jodi',
    items: [['(O)24', 5], ['(O)192', 3], ['(O)250', 2]],
    text: "Hello @,^^Our little garden behind the house gave us far more than my family can eat this spring, so I set some aside for you. Fresh vegetables make any supper better.^^I hope the farm is treating you well!^^   -Jodi",
    title: 'A Spring Parcel From Jodi'
  },
  summer2: {
    season: 'summer',
    day: 20,
    from: 'Lewis',
    items: [['(O)256', 4], ['(O)270', 5], ['(O)258', 5]],
    text: "Dear @,^^Summer is in full swing, and the town is proud to have a farmer working the old land again. Please accept a few things from my own garden.^^Keep up the good work, and don't forget to rest on the hot afternoons.^^   -Lewis",
    title: 'A Summer Parcel From Lewis'
  },
  fall2: {
    season: 'fall',
    day: 20,
    from: 'Leah',
    items: [['(O)282', 3], ['(O)272', 4], ['(O)280', 1]],
    text: "Hi @,^^Someone paid me for a carving with a whole basket of vegetables, which is far more than one person can eat. I'd rather share it with a neighbor than let it go to waste.^^Enjoy the fall colors out there!^^   -Leah",
    title: 'A Fall Parcel From Leah'
  },
  winter2: {
    season: 'winter',
    day: 20,
    from: 'Emily',
    items: [['(O)176', 5], ['(O)184', 2], ['(O)424', 1]],
    text: "Hi @!^^I stocked up the kitchen for winter and ended up with way too much. I had a feeling someone out on the farm could use a little extra warmth this month.^^Stay cozy!^^   -Emily",
    title: 'A Winter Parcel From Emily'
  },
  // since 1.3: year two, on day 5, from the senders of the 1.0 letters
  spring3: {
    season: 'spring',
    day: 5,
    from: 'Evelyn',
    items: [['(O)591', 5], ['(O)597', 3], ['(O)190', 1]],
    text: "Dear @,^^Can you believe it has been a whole year since I sent you that first parcel? The flowers are coming up again, and George grumbles about the bees, as he does every spring.^^I picked a little something from the garden for you. Thank you for bringing the old farm back to life.^^   -Evelyn",
    title: 'A Second Spring Parcel From Evelyn'
  },
  summer3: {
    season: 'summer',
    day: 5,
    from: 'Gus',
    items: [['(O)260', 5], ['(O)264', 3], ['(O)254', 1]],
    text: "Hey, @!^^Another summer, and you're still out there working the land. The whole saloon is impressed. I had more fresh produce in the kitchen than I could cook this week, so I set some aside for you.^^Spicy, crunchy or sweet, let it be a surprise.^^   -Your friend, Gus",
    title: 'A Second Summer Parcel From Gus'
  },
  fall3: {
    season: 'fall',
    day: 5,
    from: 'Caroline',
    items: [['(O)815', 5], ['(O)614', 2], ['(O)300', 2]],
    text: "Dear @,^^Fall is here again, my favorite time for a warm cup and a quiet afternoon. My little garden did well this year, so I packed a bit of it for you.^^If you ever want to sit and talk over tea, you know where to find me.^^   -Caroline",
    title: 'A Second Fall Parcel From Caroline'
  },
  winter3: {
    season: 'winter',
    day: 5,
    from: 'Marnie',
    items: [['(O)174', 3], ['(O)436', 1], ['(O)306', 1]],
    text: "Dear @,^^Your second winter in the valley! The animals and I have settled in for the cold, and they've been generous lately, so I put a little extra aside for you.^^Don't forget to bring your own animals in when the wind turns sharp.^^   -Marnie",
    title: 'A Second Winter Parcel From Marnie'
  },
  // since 1.4: the welcome parcel, on the second morning of a new farm (first year only)
  welcome: {
    season: 'spring',
    day: 2,
    from: 'Lewis',
    items: [['(O)472', 10], ['(O)192', 3], ['(O)20', 4]],
    text: "Dear @,^^Welcome to Pelican Town! It has been a long time since anyone lived on that old farm, and the whole town is glad to see a light in the window again.^^Every newcomer gets a little something from the town to help with the first days, so here is yours. If you need anything, my door is always open.^^   -Lewis",
    title: 'A Welcome Parcel From Lewis'
  }
};

const cap = s => s[0].toUpperCase() + s.slice(1);

export default async function ({ items, npcs }) {
  const mail = {};
  const triggers = {};
  const i18n = {};
  const de = {};
  if (Object.keys(PACKAGES).slice(0, 4).join() !== 'spring,summer,fall,winter') throw new Error('the 1.0 letters keep their keys');
  const slots = new Set();
  for (const [key, p] of Object.entries(PACKAGES)) {
    const { season } = p;
    if (!SEASONS_DE[season]) throw new Error(`${key}: unknown season ${season}`);
    const first = YEAR_TWO[key];
    const welcome = key === WELCOME;
    if ((p.day === 5) !== Boolean(first)) throw new Error(`${key}: day 5 is for the year-two letters only`);
    if ((p.day === 2) !== welcome) throw new Error(`${key}: day 2 is for the welcome letter only`);
    if (welcome && season !== 'spring') throw new Error(`${key}: the welcome letter comes in spring of year 1`);
    if (first && (PACKAGES[first]?.from !== p.from || PACKAGES[first].season !== season)) throw new Error(`${key}: a year-two letter comes from the sender of the first ${season} letter`);
    if (!DAYS.includes(p.day)) throw new Error(`${key}: day ${p.day} is not one of ${DAYS.join(', ')}`);
    if (slots.has(`${season} ${p.day}`)) throw new Error(`${key}: two letters on ${season} ${p.day}`);
    slots.add(`${season} ${p.day}`);
    if (!welcome && !new RegExp(`^${season}\\d*$`).test(key)) throw new Error(`${key}: the key must start with its season`);
    if (!npcs.npcs[p.from]) throw new Error(`${p.from} is not in npcs.json`);
    if (npcs.npcs[p.from].island) throw new Error(`${p.from} lives on Ginger Island`);
    if (!p.text.includes(`-${p.from}`) && !p.text.includes(`, ${p.from}`)) throw new Error(`${key}: the letter is not signed by ${p.from}`);
    if (/%|\[#\]/.test(p.text + p.title)) throw new Error(`${key}: no mail commands in the text`);
    for (const [id, count] of p.items) {
      if (!items.items[id]) throw new Error(`${id} is not in items.json`);
      if (!(id in PRICES)) throw new Error(`${id} (${items.items[id]}) has no price`);
      if (PRICES[id] * count > MAX_VALUE) throw new Error(`${key}: ${count} × ${items.items[id]} is worth more than ${MAX_VALUE}g`);
    }
    const id = `{{ModId}}_${cap(key)}`;
    const parcel = p.items.map(([item, count]) => `${item} ${count}`).join(' ');
    i18n[`letter.${key}`] = p.text;
    i18n[`title.${key}`] = p.title;
    // German (since 1.1): same sender, greeting, Du-form, no mail commands (as in Joja Junk Mail).
    const [deText, deTitle] = DE[key] || [];
    if (!deText || !deTitle) throw new Error(`${key}: German text missing in de.js`);
    if (/[%[\]¦{}#$]/.test(deText + deTitle)) throw new Error(`${key}: mail command characters in the German text`);
    if (!deText.startsWith('Hallo @')) throw new Error(`${key}: the German letter must greet the player ("Hallo @,")`);
    if (/\b(Sie|Ihnen|Ihr|Ihre)\b/.test(deText)) throw new Error(`${key}: German letters use the Du-form`);
    if (!new RegExp(`(-|\\s)${p.from}$`).test(deText)) throw new Error(`${key}: the German letter is not signed by ${p.from}`);
    if (!deTitle.includes(welcome ? 'Willkommen' : SEASONS_DE[season]) || !deTitle.endsWith(` ${p.from}`)) throw new Error(`${key}: the German title must name ${welcome ? 'Willkommen' : SEASONS_DE[season]} and ${p.from}`);
    de[`letter.${key}`] = deText;
    de[`title.${key}`] = deTitle;
    mail[id] = `{{i18n:letter.${key}}}%item id ${parcel} %%[#]{{i18n:title.${key}}}`;
    triggers[id] = {
      Id: id,
      Trigger: 'DayStarted',
      Condition: welcome
        ? `SEASON_DAY ${season} ${p.day}, YEAR 1 1`
        : first
          ? `SEASON_DAY ${season} ${p.day}, YEAR 2, PLAYER_HAS_MET Current ${p.from}, PLAYER_HAS_MAIL Current {{ModId}}_${cap(first)}`
          : `SEASON_DAY ${season} ${p.day}, PLAYER_HAS_MET Current ${p.from}`,
      Actions: [`AddMail Current ${id} Now`]
    };
  }
  if (Object.keys(DE).join() !== Object.keys(PACKAGES).join()) throw new Error('de.js must have exactly the letters of PACKAGES');
  if (Object.keys(de).sort().join() !== Object.keys(i18n).sort().join()) throw new Error('i18n/de.json must have exactly the keys of default.json');
  return {
    'content.json': {
      Format: '2.9.0',
      Changes: [
        { LogName: 'Care package letters', Action: 'EditData', Target: 'Data/mail', Entries: mail },
        { LogName: 'Send a parcel on day 10 and day 20 of each season, on day 5 from year 2 on, and a welcome parcel on spring 2 of year 1', Action: 'EditData', Target: 'Data/TriggerActions', Entries: triggers }
      ]
    },
    'i18n/default.json': i18n,
    'i18n/de.json': de
  };
}
