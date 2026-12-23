// German texts (i18n/de.json, since 1.1) for every letter of pack.js. The villagers say "du" to the
// player, as on their German pages (Evelyn rev 29403, Gus rev 29216, Caroline rev 29056, Marnie
// rev 29182). Same greeting as Joja Junk Mail's German letters ("Hallo @,"). @ = player name,
// ^ = line break, same as English. The letters name no item, as in English (the parcel is a surprise).
//
// Game names are the official German names: the [[de:…]] link of the English wiki page
// (stardewvalleywiki.com, revision in brackets) and the German page of de.stardewvalleywiki.com
// (revision after "de"), which links back with [[en:…]].
//   Evelyn (191129) → Evelyn (de 29403) · George (193909) → George (de 28909) · Gus (195359) → Gus
//   (de 29216) · Caroline (195373) → Caroline (de 29056) · Marnie (191544) → Marnie (de 29182)
//   The Stardrop Saloon (194225) → Kneipe zum Sternenfall (de 29163); "die Kneipe" for short, as
//   Gus says on his German page (like More to Say's German lines)
//   Seasons (194195) → Jahreszeiten (de 29775: Frühling, Sommer, Herbst, Winter)
// No run of 6 or more words from the cached German wiki pages (checked once with a script).
// 1.2: Jodi, Lewis, Leah and Emily keep their English names in the German game, like the senders
// above (the German wiki was not reachable in the night session that wrote these letters, so no
// revisions here). The new letters name no item and no place either.
// 1.3: the year-two letters of Evelyn, Gus, Caroline and Marnie, same rules; "die Kneipe" as above,
// George as above. No item names (the parcel stays a surprise).
// 1.4: Lewis's welcome letter, same rules; "Bürgermeister" (mayor) in the signature,
// "Pelikan Stadt" for Pelican Town (German name as documented in Joja Junk Mail's de.js, Pelican Town
// rev 192583). The title names "Willkommen" instead of a season.

// season → [German letter text (signed), title]
export const DE = {
  spring: ['Hallo @,^^der Garten wacht auf, und ich auch, ganz langsam! George sagt, ich mache viel zu viel Aufhebens um die Neuen in der Stadt, aber ich wollte dir eine Kleinigkeit zur Jahreszeit schicken.^^Pflanz es, koch es oder stell es in eine Vase ... ganz wie es deinen Tag schöner macht.^^   -Evelyn',
    'Ein Frühlingspaket von Evelyn'],
  summer: ['Hallo @!^^Es ist so heiß, dass man auf den Stufen der Kneipe ein Spiegelei braten könnte. Ich habe dir ein paar Leckereien für den Sommer eingepackt. Arbeite nicht zu hart da draußen in der Sonne, und komm mal auf ein kaltes Getränk vorbei.^^   -Dein Freund Gus',
    'Ein Sommerpaket von Gus'],
  fall: ['Hallo @,^^auf meinen Spaziergängen in diesem Herbst habe ich ein paar Dinge gesammelt und dabei an dich gedacht. Das Tal ist um diese Jahreszeit so großzügig, da wäre es doch falsch, nicht zu teilen.^^Gönn dir ab und zu eine Pause bei einer Tasse Tee, ja?^^   -Caroline',
    'Ein Herbstpaket von Caroline'],
  winter: ['Hallo @,^^der Winter ist da, und die Tiere und ich machen es uns gemütlich. Unter dem Schnee habe ich ein paar Leckereien für den Winter gefunden und das Beste davon für dich beiseitegelegt. So eine Nachbarschaft hat man schließlich nicht alle Tage.^^Lass den Ofen nicht ausgehen, und hol deine Tiere in den kalten Nächten herein.^^   -Marnie',
    'Ein Winterpaket von Marnie'],
  // since 1.2
  spring2: ['Hallo @,^^unser kleiner Garten hinter dem Haus hat uns diesen Frühling viel mehr geschenkt, als meine Familie essen kann, also habe ich dir etwas davon beiseitegelegt. Frisches Gemüse macht jedes Abendessen besser.^^Ich hoffe, die Farm meint es gut mit dir!^^   -Jodi',
    'Ein Frühlingspaket von Jodi'],
  summer2: ['Hallo @,^^der Sommer ist in vollem Gange, und die Stadt ist stolz, dass wieder jemand das alte Land bewirtschaftet. Nimm bitte ein paar Sachen aus meinem eigenen Garten an.^^Mach weiter so, und vergiss nicht, dich an den heißen Nachmittagen auszuruhen.^^   -Lewis',
    'Ein Sommerpaket von Lewis'],
  fall2: ['Hallo @,^^jemand hat mir eine Schnitzerei mit einem ganzen Korb Gemüse bezahlt, viel mehr, als ein Mensch allein essen kann. Ich teile lieber mit jemandem aus der Nachbarschaft, als etwas verderben zu lassen.^^Genieß die bunten Herbstfarben da draußen!^^   -Leah',
    'Ein Herbstpaket von Leah'],
  winter2: ['Hallo @!^^Ich habe die Küche für den Winter gefüllt und am Ende viel zu viel gekauft. Ich hatte so ein Gefühl, dass jemand draußen auf der Farm diesen Monat ein bisschen extra Wärme gebrauchen kann.^^Mach es dir gemütlich!^^   -Emily',
    'Ein Winterpaket von Emily'],
  // since 1.3: year two
  spring3: ['Hallo @,^^kaum zu glauben, dass es schon ein ganzes Jahr her ist, seit ich dir das erste Paket geschickt habe! Die Blumen kommen wieder, und George schimpft über die Bienen, wie jeden Frühling.^^Ich habe dir etwas aus dem Garten gepflückt. Danke, dass du die alte Farm wieder zum Leben erweckt hast.^^   -Evelyn',
    'Ein zweites Frühlingspaket von Evelyn'],
  summer3: ['Hallo @!^^Wieder ein Sommer, und du bist immer noch da draußen und bewirtschaftest das Land. Die ganze Kneipe ist beeindruckt. Diese Woche hatte ich mehr frisches Gemüse in der Küche, als ich kochen konnte, also habe ich dir etwas davon beiseitegelegt.^^Scharf, knackig oder süß, lass dich überraschen.^^   -Dein Freund Gus',
    'Ein zweites Sommerpaket von Gus'],
  fall3: ['Hallo @,^^der Herbst ist wieder da, meine liebste Zeit für eine warme Tasse und einen ruhigen Nachmittag. Mein kleiner Garten hat dieses Jahr gut getragen, also habe ich dir etwas davon eingepackt.^^Wenn du mal bei einem Tee plaudern möchtest, weißt du ja, wo du mich findest.^^   -Caroline',
    'Ein zweites Herbstpaket von Caroline'],
  winter3: ['Hallo @,^^dein zweiter Winter im Tal! Die Tiere und ich haben uns auf die Kälte eingestellt, und sie waren in letzter Zeit fleißig, also habe ich dir ein bisschen extra beiseitegelegt.^^Vergiss nicht, deine eigenen Tiere hereinzuholen, wenn der Wind scharf wird.^^   -Marnie',
    'Ein zweites Winterpaket von Marnie'],
  // since 1.4: the welcome letter
  welcome: ['Hallo @,^^willkommen in Pelikan Stadt! Auf der alten Farm hat schon lange niemand mehr gewohnt, und die ganze Stadt freut sich, dass dort wieder Licht im Fenster brennt.^^Jeder Neuankömmling bekommt von der Stadt eine Kleinigkeit für die ersten Tage, und hier ist deine. Wenn du etwas brauchst, meine Tür steht dir immer offen.^^   -Bürgermeister Lewis',
    'Ein Willkommenspaket von Lewis']
};

// season → its German name (Jahreszeiten, de 29775); every title names it
export const SEASONS_DE = { spring: 'Frühling', summer: 'Sommer', fall: 'Herbst', winter: 'Winter' };
