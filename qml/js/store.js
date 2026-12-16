.pragma library
// Einstellungen in einer kleinen SQLite-Tabelle (wie LiveNavi), im Speicher zwischengespeichert.

var _handle = null;
var _mem = {};

function db() {
    if (!_handle) {
        _handle = openDatabaseSync("N8Cord", "1.0", "N8Cord Einstellungen", 100000);
        _handle.transaction(function(tx) { tx.executeSql("CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT)"); });
    }
    return _handle;
}

var _defaults = {
    "notify": true,          // Hinweis bei DMs und Erwähnungen
    "vibrate": true,
    "ptt": false,            // Drücken zum Sprechen
    "half": true,            // Echo-Schutz (Mikro zu, solange andere sprechen)
    "sens": 5,               // Empfindlichkeit 1..10
    "volume": 100,           // Lautstärke in %
    "micgain": 300,          // Mikro-Verstärkung in %
    "loud": true,            // Ton über Lautsprecher (sonst Hörmuschel)
    "lastTab": 0,
    "tipsShown": false
};

function get(key) {
    if (_mem.hasOwnProperty(key)) return _mem[key];
    var v = _defaults.hasOwnProperty(key) ? _defaults[key] : null;
    try {
        db().readTransaction(function(tx) {
            var r = tx.executeSql("SELECT v FROM kv WHERE k = ?", [key]);
            if (r.rows.length > 0) v = JSON.parse(r.rows.item(0).v);
        });
    } catch (e) { console.log("Einstellung lesen " + key + ": " + e); }
    _mem[key] = v;
    return v;
}

function set(key, value) {
    _mem[key] = value;
    try {
        db().transaction(function(tx) { tx.executeSql("INSERT OR REPLACE INTO kv(k, v) VALUES(?, ?)", [key, JSON.stringify(value)]); });
    } catch (e) { console.log("Einstellung schreiben " + key + ": " + e); }
}
