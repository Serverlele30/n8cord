'use strict';
// Discord-Markdown -> einfaches HTML, das Qt 4.7 (QML Text, RichText) darstellen kann.
// Bilder (Emoji) zeigen auf die lokale Bild-Schnittstelle der App: "img:<art>:<schlüssel>".
// Die App ersetzt "img:" durch ihre lokale Adresse.

const EMOJI_RE = /(?:\p{Extended_Pictographic}|\p{Regional_Indicator})(?:️|‍(?:\p{Extended_Pictographic})️?|\p{Emoji_Modifier}|\p{Regional_Indicator}|⃣)*/gu;
const KEYCAP_RE = /[0-9#*]️?⃣/gu;

function esc(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

// Twemoji-Dateiname: Codepunkte in hex, FE0F weglassen außer bei ZWJ-Folgen mit Keycap
function emojiCode(e) {
  const cps = [...e].map((c) => c.codePointAt(0));
  const keep = cps.includes(0x200d) ? cps : cps.filter((c) => c !== 0xfe0f);
  return keep.map((c) => c.toString(16)).join('-');
}

function emojiImg(code, size, alt) {
  return '<img src="img:e:' + code + '" width="' + size + '" height="' + size + '" alt="' + esc(alt || '') + '">';
}

function fmtTime(unix, style) {
  const d = new Date(unix * 1000);
  const o = { timeZone: 'Europe/Berlin' };
  const date = d.toLocaleDateString('de-DE', Object.assign({ day: '2-digit', month: '2-digit', year: 'numeric' }, o));
  const time = d.toLocaleTimeString('de-DE', Object.assign({ hour: '2-digit', minute: '2-digit' }, o));
  switch (style) {
    case 't': return time;
    case 'T': return d.toLocaleTimeString('de-DE', o);
    case 'd': return date;
    case 'D': return d.toLocaleDateString('de-DE', Object.assign({ day: 'numeric', month: 'long', year: 'numeric' }, o));
    case 'R': {
      const s = Math.round((unix * 1000 - Date.now()) / 1000);
      const a = Math.abs(s);
      const v = a < 3600 ? Math.round(a / 60) + ' Min.' : a < 86400 ? Math.round(a / 3600) + ' Std.' : a < 86400 * 45 ? Math.round(a / 86400) + ' Tag(en)' : a < 86400 * 365 ? Math.round(a / 86400 / 30) + ' Monat(en)' : Math.round(a / 86400 / 365) + ' Jahr(en)';
      return s >= 0 ? 'in ' + v : 'vor ' + v;
    }
    default: return date + ' ' + time;
  }
}

// ctx: { users(id)->name, channels(id)->name, roles(id)->{name,color}, me }
function inline(src, ctx) {
  // Platzhalter für Code-Spans, damit darin nichts formatiert wird
  const slots = [];
  const keep = (html) => { slots.push(html); return '\u0000' + (slots.length - 1) + '\u0000'; };
  let s = src;
  s = s.replace(/``([^`]+?)``|`([^`\n]+?)`/g, (m, a, b) => keep('<font face="monospace" color="#e3e3e3">' + esc(a || b) + '</font>'));
  // Links mit Text [text](url)
  s = s.replace(/\[([^\]\n]{1,200})\]\((https?:\/\/[^\s)]+)\)/g, (m, t, u) => keep('<a href="' + esc(u) + '">' + esc(t) + '</a>'));
  // nackte Links
  s = s.replace(/<?(https?:\/\/[^\s<>]+[^\s<>.,:;"')\]])>?/g, (m, u) => keep('<a href="' + esc(u) + '">' + esc(u.length > 60 ? u.slice(0, 57) + '…' : u) + '</a>'));
  // Erwähnungen, Kanäle, Rollen, eigene Emoji, Zeitstempel
  s = s.replace(/<@!?(\d+)>/g, (m, id) => {
    const mine = id === ctx.me;
    return keep('<font color="' + (mine ? '#ffd37a' : '#8fb5ff') + '">@' + esc(ctx.users(id) || 'unbekannt') + '</font>');
  });
  s = s.replace(/<@&(\d+)>/g, (m, id) => {
    const r = ctx.roles(id);
    return keep('<font color="' + (r && r.color ? r.color : '#8fb5ff') + '">@' + esc(r ? r.name : 'Rolle') + '</font>');
  });
  s = s.replace(/<#(\d+)>/g, (m, id) => keep('<font color="#8fb5ff">#' + esc(ctx.channels(id) || 'Kanal') + '</font>'));
  s = s.replace(/<(a?):(\w+):(\d+)>/g, (m, a, name, id) => keep('<img src="img:c:' + id + '" width="' + ctx.emojiSize + '" height="' + ctx.emojiSize + '" alt=":' + esc(name) + ':">'));
  s = s.replace(/<t:(-?\d+)(?::([tTdDfFR]))?>/g, (m, t, st) => keep('<font color="#c9c9c9">' + esc(fmtTime(parseInt(t, 10), st || 'f')) + '</font>'));
  s = s.replace(/@(everyone|here)\b/g, (m) => keep('<font color="#ffd37a">' + m + '</font>'));

  s = esc(s);
  // Formatierungen (Reihenfolge wichtig)
  s = s.replace(/\|\|(.+?)\|\|/g, '<font color="#9a9a9a" style="background-color:#3a3a3a">$1</font>');
  s = s.replace(/\*\*\*(.+?)\*\*\*/g, '<b><i>$1</i></b>');
  s = s.replace(/\*\*(.+?)\*\*/g, '<b>$1</b>');
  s = s.replace(/__(.+?)__/g, '<u>$1</u>');
  s = s.replace(/(^|[^\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)/g, '$1<i>$2</i>');
  s = s.replace(/(^|[^\w])_(?!\s)(.+?)(?<!\s)_(?!\w)/g, '$1<i>$2</i>');
  s = s.replace(/~~(.+?)~~/g, '<s>$1</s>');
  // Unicode-Emoji als Bild
  const big = ctx.emojiSize;
  s = s.replace(KEYCAP_RE, (m) => emojiImg(emojiCode(m), big, m));
  s = s.replace(EMOJI_RE, (m) => emojiImg(emojiCode(m), big, m));
  s = s.replace(/\u0000(\d+)\u0000/g, (m, i) => slots[+i]);
  return s;
}

// Nur Emoji (bis 27) und Leerraum -> große Emoji wie im Discord-Client
function onlyEmoji(text) {
  const t = text.replace(/<a?:\w+:\d+>/g, 'X').replace(EMOJI_RE, 'X').replace(/\s+/g, '');
  return t.length > 0 && t.length <= 27 && /^X+$/.test(t);
}

function render(content, ctx) {
  if (!content) return '';
  ctx = Object.assign({ users: () => '', channels: () => '', roles: () => null, me: '' }, ctx);
  ctx.emojiSize = onlyEmoji(content) ? 40 : 20;
  const out = [];
  const lines = content.replace(/\r/g, '').split('\n');
  let i = 0;
  while (i < lines.length) {
    const l = lines[i];
    // Codeblock
    if (/^```/.test(l)) {
      const buf = [];
      const first = l.replace(/^```\w*/, '');
      if (first.endsWith('```') && first.length >= 3) { buf.push(first.slice(0, -3)); i++; }
      else {
        if (first) buf.push(first);
        i++;
        while (i < lines.length && !/```\s*$/.test(lines[i])) buf.push(lines[i++]);
        if (i < lines.length) { const last = lines[i].replace(/```\s*$/, ''); if (last) buf.push(last); i++; }
      }
      out.push('<table width="100%" cellpadding="4" bgcolor="#1e1f22"><tr><td><font face="monospace" color="#dcdcdc">' +
        esc(buf.join('\n')).replace(/\n/g, '<br>').replace(/ {2}/g, '&nbsp; ') + '</font></td></tr></table>');
      continue;
    }
    // Überschriften
    let m = l.match(/^(#{1,3}) (.+)/);
    if (m) {
      const size = m[1].length === 1 ? '+2' : m[1].length === 2 ? '+1' : '+0';
      out.push('<font size="' + size + '"><b>' + inline(m[2], ctx) + '</b></font>');
      i++;
      continue;
    }
    m = l.match(/^-# (.+)/);
    if (m) { out.push('<font size="-1" color="#9a9a9a">' + inline(m[1], ctx) + '</font>'); i++; continue; }
    // Zitate
    if (/^>>> /.test(l)) {
      const rest = [l.slice(4)].concat(lines.slice(i + 1));
      out.push('<table cellpadding="0"><tr><td width="4" bgcolor="#4e5058"></td><td>&nbsp;' + rest.map((x) => inline(x, ctx)).join('<br>&nbsp;') + '</td></tr></table>');
      break;
    }
    if (/^> ?/.test(l)) {
      const q = [];
      while (i < lines.length && /^> ?/.test(lines[i])) q.push(lines[i++].replace(/^> ?/, ''));
      out.push('<table cellpadding="0"><tr><td width="4" bgcolor="#4e5058"></td><td>&nbsp;' + q.map((x) => inline(x, ctx)).join('<br>&nbsp;') + '</td></tr></table>');
      continue;
    }
    // Aufzählung
    m = l.match(/^(\s*)[-*] (.+)/);
    if (m) { out.push((m[1].length ? '&nbsp;&nbsp;&nbsp;' : '') + '• ' + inline(m[2], ctx)); i++; continue; }
    out.push(inline(l, ctx));
    i++;
  }
  // Tabellen bringen selbst einen Umbruch mit
  let html = '';
  for (let k = 0; k < out.length; k++) {
    html += out[k];
    if (k < out.length - 1 && !out[k].startsWith('<table') && !out[k + 1].startsWith('<table')) html += '<br>';
  }
  return html;
}

// Kurzer Klartext (Vorschau, Benachrichtigung, Antwort-Zitat)
function plain(content, ctx) {
  ctx = Object.assign({ users: () => '', channels: () => '', roles: () => null }, ctx);
  return (content || '')
    .replace(/<@!?(\d+)>/g, (m, id) => '@' + (ctx.users(id) || 'unbekannt'))
    .replace(/<@&(\d+)>/g, (m, id) => { const r = ctx.roles(id); return '@' + (r ? r.name : 'Rolle'); })
    .replace(/<#(\d+)>/g, (m, id) => '#' + (ctx.channels(id) || 'Kanal'))
    .replace(/<a?:(\w+):\d+>/g, ':$1:')
    .replace(/<t:(-?\d+)(?::([tTdDfFR]))?>/g, (m, t, st) => fmtTime(parseInt(t, 10), st || 'f'))
    .replace(/\|\|(.+?)\|\|/g, '▒▒▒')
    .replace(/[*_~`]{1,3}/g, '')
    .replace(/\s+/g, ' ')
    .trim();
}

module.exports = { render, plain, esc, emojiCode, fmtTime };
