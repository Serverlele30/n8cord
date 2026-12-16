.pragma library
// Emoji-Liste (kommt einmal vom Server) und zuletzt benutzte Emojis

var cats = null;        // [{ n, e: [zeichen], k: [bildcode], w: [englischer name] }]
var custom = {};        // Server-ID -> [{ n, id, a }]

function setCats(list) {
    cats = [];
    for (var i = 0; i < list.length; i++) {
        var g = list[i];
        cats.push({ n: g.n, e: g.e.split(" "), k: g.k.split(" "), w: g.w.split(" ") });
    }
}

// Ein Eintrag: c = Text zum Einfügen, r = Reaktions-Kennung, k = Bild-Schlüssel, n = Name
function uni(c, code, name) { return { c: c, r: c, k: "e:" + code, n: name || "" }; }
function cust(e) {
    return { c: ":" + e.n + ":", r: e.n + ":" + e.id, k: "c:" + e.id, n: e.n, tok: (e.a ? "<a:" : "<:") + e.n + ":" + e.id + ">" };
}

// Suche in allen Gruppen (englische Namen, z. B. "heart", "thumbs")
function search(q, max) {
    var out = [];
    q = q.toLowerCase().replace(/\s+/g, "_");
    if (!cats || q.length < 2) return out;
    for (var i = 0; i < cats.length && out.length < max; i++) {
        var g = cats[i];
        for (var j = 0; j < g.e.length && out.length < max; j++)
            if (g.w[j].indexOf(q) >= 0) out.push(uni(g.e[j], g.k[j], g.w[j]));
    }
    return out;
}

// ":name:" (englischer Name aus der Liste) -> Emoji, für selbst getippte Kürzel
var _names = null;
function byName(name) {
    if (!cats) return "";
    if (!_names) {
        _names = {};
        for (var i = 0; i < cats.length; i++)
            for (var j = 0; j < cats[i].e.length; j++) _names[cats[i].w[j]] = cats[i].e[j];
    }
    return _names.hasOwnProperty(name) ? _names[name] : "";
}
