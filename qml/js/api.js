.pragma library
// Anfragen an den Server (über link.request) mit Rückruf.
// owner: Objekt mit alive=true; ist die Seite zu, wird die Antwort verworfen (N8-Regel).

var _cbs = {};
var _link = null;

function init(link) { _link = link; }

function call(method, args, cb, owner) {
    var id = _link ? _link.request(method, JSON.stringify(args || {})) : -1;
    if (id < 0) {
        if (cb) cb(false, null, "Keine Verbindung zum Server");
        return -1;
    }
    if (cb) _cbs[id] = { cb: cb, owner: owner || null };
    return id;
}

// Gibt das Ereignis zurück (oder null bei einer Antwort, die hier erledigt wurde)
function dispatch(json) {
    var o;
    try { o = JSON.parse(json); } catch (e) { console.log("Server-Antwort kaputt: " + e); return null; }
    if (o.t === "res") {
        var c = _cbs[o.id];
        if (!c) return null;
        delete _cbs[o.id];
        if (c.owner && !c.owner.alive) return null;
        try { c.cb(o.ok, o.d, o.err || ""); } catch (e) { console.log("Rückruf-Fehler: " + e); }
        return null;
    }
    if (o.t === "ev") return o;
    return null;
}

// Verbindung weg: offene Anfragen melden Fehler
function failAll() {
    var old = _cbs;
    _cbs = {};
    for (var k in old) {
        var c = old[k];
        if (c.owner && !c.owner.alive) continue;
        try { c.cb(false, null, "Verbindung unterbrochen"); } catch (e) { }
    }
}
