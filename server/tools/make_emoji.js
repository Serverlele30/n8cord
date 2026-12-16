// Erzeugt lib/emoji-data.json aus unicode-emoji-json (MIT). Aufruf: node tools/make_emoji.js <pfad/zu/data-by-group.json>
const fs = require('fs'), path = require('path');
const groups = require(path.resolve(process.argv[2]));
const de = { smileys_emotion: 'Smileys', people_body: 'Leute', animals_nature: 'Natur', food_drink: 'Essen', travel_places: 'Reisen', activities: 'Aktivität', objects: 'Objekte', symbols: 'Symbole', flags: 'Flaggen' };
const out = [];
for (const g of groups) {
  if (!de[g.slug]) continue;
  const e = g.emojis.filter((x) => parseFloat(x.emoji_version) <= 15.0).map((x) => [x.emoji, x.slug]);
  out.push({ n: de[g.slug], s: g.slug, e });
}
fs.writeFileSync(path.join(__dirname, '..', 'lib', 'emoji-data.json'), JSON.stringify(out));
console.log(out.map((g) => g.n + ' ' + g.e.length).join(', '));
