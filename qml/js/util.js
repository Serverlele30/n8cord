.pragma library
// Kleine Helfer: Zeitangaben, Bild-Adressen, HTML der Nachrichten

var base = "";      // http://127.0.0.1:<port> (Bild-Server der App)

function imgUrl(key, w, h, round) {
    if (!key) return "";
    return base + "/i?k=" + encodeURIComponent(key) + "&w=" + (w || 64) + "&h=" + (h || w || 64) + (round ? "&r=1" : "");
}

// "img:<schlüssel>" im HTML des Servers durch lokale Adressen ersetzen
function html(h) {
    if (!h) return "";
    return h.replace(/src="img:([^"]+)" width="(\d+)" height="(\d+)"/g, function(m, k, w, ht) {
        return 'src="' + imgUrl(k, w, ht) + '" width="' + w + '" height="' + ht + '"';
    });
}

function two(n) { return n < 10 ? "0" + n : "" + n; }

var DAYS = ["Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"];

function dayKey(ms) { var d = new Date(ms); return d.getFullYear() * 10000 + d.getMonth() * 100 + d.getDate(); }

function dayLabel(ms) {
    var d = new Date(ms), now = new Date();
    var k = dayKey(ms), today = dayKey(now.getTime()), yest = dayKey(now.getTime() - 86400000);
    if (k === today) return "Heute";
    if (k === yest) return "Gestern";
    if (now.getTime() - ms < 6 * 86400000) return DAYS[d.getDay()];
    return two(d.getDate()) + "." + two(d.getMonth() + 1) + "." + d.getFullYear();
}

function timeOf(ms) { var d = new Date(ms); return two(d.getHours()) + ":" + two(d.getMinutes()); }

function shortWhen(ms) {
    if (!ms) return "";
    var k = dayKey(ms), now = new Date();
    if (k === dayKey(now.getTime())) return timeOf(ms);
    if (k === dayKey(now.getTime() - 86400000)) return "Gestern";
    var d = new Date(ms);
    if (now.getTime() - ms < 6 * 86400000) return DAYS[d.getDay()].substring(0, 2) + ".";
    return two(d.getDate()) + "." + two(d.getMonth() + 1) + ".";
}

function fullWhen(ms) { return dayLabel(ms) + " um " + timeOf(ms); }

function size(bytes) {
    if (bytes > 1048576) return (bytes / 1048576).toFixed(1).replace(".", ",") + " MB";
    if (bytes > 1024) return Math.round(bytes / 1024) + " KB";
    return bytes + " B";
}

// Bildgröße für die Liste (max. Breite/Höhe) unter Beibehaltung des Seitenverhältnisses
function fit(w, h, maxW, maxH) {
    if (!w || !h) return { w: maxW, h: Math.round(maxW * 0.6) };
    var s = Math.min(maxW / w, maxH / h, 1);
    return { w: Math.max(40, Math.round(w * s)), h: Math.max(30, Math.round(h * s)) };
}

function initials(name) {
    var p = (name || "?").split(" ");
    var r = "";
    for (var i = 0; i < p.length && r.length < 2; i++) if (p[i].length) r += p[i].charAt(0).toUpperCase();
    return r || "?";
}

// Farbe aus einer ID (Ersatz-Avatare)
var COLORS = ["#5865f2", "#3ba55c", "#faa61a", "#ed4245", "#eb459e", "#2a95e0", "#9b59b6", "#1abc9c"];
function colorFor(id) {
    var s = "" + id, h = 0;
    for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 1000003;
    return COLORS[h % COLORS.length];
}

function statusName(s) {
    return s === "idle" ? "Abwesend" : s === "dnd" ? "Bitte nicht stören" : s === "invisible" ? "Unsichtbar" : s === "offline" ? "Offline" : "Online";
}
function statusColor(s) {
    return s === "idle" ? "#f0b232" : s === "dnd" ? "#f23f43" : s === "invisible" ? "#80848e" : "#23a55a";
}

var MONTHS = ["Jan.", "Feb.", "März", "Apr.", "Mai", "Juni", "Juli", "Aug.", "Sep.", "Okt.", "Nov.", "Dez."];
function dateOf(ms) { var d = new Date(ms); return d.getDate() + ". " + MONTHS[d.getMonth()] + " " + d.getFullYear(); }
