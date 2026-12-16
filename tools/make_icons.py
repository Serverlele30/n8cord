#!/usr/bin/env python3
"""Erzeugt die Symbole der App (icons-src/*.svg -> qml/icons/*.png). Braucht: pip install cairosvg"""
import os, cairosvg

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, '..', 'icons-src')
OUT = os.path.join(HERE, '..', 'qml', 'icons')

def stroke(d, c='#ffffff', w=2.4, size=24, extra=''):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">'
            '<g fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round">%s</g>%s</svg>' % (size, size, c, w, d, extra))

def fill(d, c='#ffffff', size=24):
    return '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><g fill="%s">%s</g></svg>' % (size, size, c, d)

MIC = '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21M8.5 21h7"/>'
HEADSET = '<path d="M4 15v-3a8 8 0 0 1 16 0v3"/><rect x="3" y="14" width="4.5" height="6.5" rx="1.8"/><rect x="16.5" y="14" width="4.5" height="6.5" rx="1.8"/>'
SPEAKER = '<path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4z"/><path d="M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"/>'
BUBBLE = '<path d="M4 5.5h16v10H10l-4.5 4v-4H4z"/>'
SERVERS = '<circle cx="12" cy="6" r="3.2"/><circle cx="6" cy="17" r="3.2"/><circle cx="18" cy="17" r="3.2"/>'
MORE = '<path d="M4 6.5h16M4 12h16M4 17.5h16"/>'

ICONS = {
    'clock': stroke('<circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3.5 2"/>', c='#b5bac1', w=2.0, size=22),
    'attach': stroke('<path d="M20 11.5l-7.8 7.8a5 5 0 0 1-7-7L13 4.5a3.4 3.4 0 0 1 4.8 4.8l-7.7 7.7a1.7 1.7 0 0 1-2.4-2.4l7-7"/>', c='#d0d0d0', w=2.0),
    'smile_btn': stroke('<circle cx="12" cy="12" r="8.5"/><path d="M8.5 14.5a4.5 4.5 0 0 0 7 0"/><path d="M9 9.5h.01M15 9.5h.01" stroke-width="3"/>', c='#d0d0d0', w=2.0),
    'keyboard': stroke('<rect x="2.5" y="6" width="19" height="12" rx="2"/><path d="M6 10h.01M9 10h.01M12 10h.01M15 10h.01M18 10h.01M7.5 14h9" stroke-width="2.4"/>', c='#d0d0d0', w=1.8),
    'search': stroke('<circle cx="10.5" cy="10.5" r="6.5"/><path d="M15.5 15.5L20 20"/>'),
    'thread': stroke('<path d="M4 5.5h16v10H10l-4.5 4v-4H4z"/><path d="M8 9.5h8M8 12.5h5"/>', c='#9a9a9a', w=1.8, size=20),
    'thread_on': stroke('<path d="M4 5.5h16v10H10l-4.5 4v-4H4z"/><path d="M8 9.5h8M8 12.5h5"/>', c='#ffffff', w=1.8, size=20),
    'forum_on': stroke('<path d="M3.5 4.5h12v8h-7l-3.5 3v-3H3.5z"/><path d="M18.5 9h2v8h-1.5v3l-3.5-3H10v-2"/>', c='#ffffff', w=1.8, size=20),
    'call': fill('<path d="M6.6 3.5l3 3.3-1.9 2.6a12 12 0 0 0 6.9 6.9l2.6-1.9 3.3 3-1.7 3A16.5 16.5 0 0 1 3.6 5.2z"/>'),
    'photo': stroke('<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="8.5" cy="10" r="1.8"/><path d="M21 16l-5.5-5.5L6 19"/>'),
    'back': stroke('<path d="M15 4l-8 8 8 8"/>', w=2.6),
    'close': stroke('<path d="M6 6l12 12M18 6L6 18"/>'),
    'chevron': stroke('<path d="M9 5l7 7-7 7"/>', c='#6c6c6c', w=2.2, size=16),
    'send': fill('<path d="M3 11.2L20.5 3.5 14 21l-2.8-7.3z"/>'),
    'plus': stroke('<path d="M12 5v14M5 12h14"/>'),
    'minus': stroke('<path d="M5 12h14"/>'),
    'reply': stroke('<path d="M10 6L4 12l6 6"/><path d="M4.5 12H14a6 6 0 0 1 6 6v1"/>', size=18),
    'hash': stroke('<path d="M9.5 4L7.5 20M16.5 4l-2 16M4.5 9h16M3.5 15h16"/>', c='#9a9a9a', w=2.0, size=20),
    'hash_on': stroke('<path d="M9.5 4L7.5 20M16.5 4l-2 16M4.5 9h16M3.5 15h16"/>', c='#ffffff', w=2.0, size=20),
    'voicech': stroke(SPEAKER, c='#9a9a9a', w=2.0, size=20),
    'voicech_on': stroke(SPEAKER, c='#ffffff', w=2.0, size=20),
    'announce': stroke('<path d="M4 10v4h3l9 5V5L7 10z"/><path d="M7 14l1.5 5"/>', c='#9a9a9a', w=2.0, size=20),
    'announce_on': stroke('<path d="M4 10v4h3l9 5V5L7 10z"/><path d="M7 14l1.5 5"/>', c='#ffffff', w=2.0, size=20),
    'forum': stroke('<path d="M3.5 4.5h12v8h-7l-3.5 3v-3H3.5z"/><path d="M18.5 9h2v8h-1.5v3l-3.5-3H10v-2"/>', c='#6c6c6c', w=1.8, size=20),
    'lock': stroke('<rect x="5" y="11" width="14" height="9.5" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>', c='#9a9a9a', w=2.0, size=16),
    'mic': stroke(MIC),
    'mic_off': stroke(MIC + '<path d="M4 4l16 16" stroke="#ff5a52"/>'),
    'mic_small_off': stroke(MIC + '<path d="M4 4l16 16" stroke="#ff5a52"/>', size=16),
    'headset': stroke(HEADSET),
    'headset_off': stroke(HEADSET + '<path d="M4 4l16 16" stroke="#ff5a52"/>'),
    'headset_small_off': stroke(HEADSET + '<path d="M4 4l16 16" stroke="#ff5a52"/>', size=16),
    'hangup': fill('<path d="M2.5 13.6c5.6-4.8 13.4-4.8 19 0l-2.2 3.1-3.9-1.4-.4-2.6a10 10 0 0 0-6 0l-.4 2.6-3.9 1.4z"/>'),
    'gear': stroke('<circle cx="12" cy="12" r="3.2"/><path d="M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/>'),
    'refresh': stroke('<path d="M19 12a7 7 0 1 1-2-4.9"/><path d="M19.5 4v4.5H15"/>'),
    'down': stroke('<path d="M12 5v14M6 13l6 6 6-6"/>'),
    'trash': stroke('<path d="M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13"/>', size=20),
    'edit': stroke('<path d="M4 20l1-4.5L16 4.5l3.5 3.5-11 11z"/>', size=20),
    'copy': stroke('<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 4.5H6A1.5 1.5 0 0 0 4.5 6v10"/>', size=20),
    'smile': stroke('<circle cx="12" cy="12" r="8.5"/><path d="M8.5 14.5a4.5 4.5 0 0 0 7 0"/><path d="M9 9.5h.01M15 9.5h.01" stroke-width="3"/>'),
    'link': stroke('<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>', size=20),
    'power': stroke('<path d="M12 3v8"/><path d="M6.5 6.5a8 8 0 1 0 11 0"/>'),
    'file': stroke('<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4"/>', c='#b5bac1', w=1.8, size=28),
    'play': fill('<path d="M8 5v14l11-7z"/>', size=32),
    'speaker': stroke(SPEAKER),
    'earpiece': stroke('<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M10 5.5h4"/>'),
    'menu': fill('<circle cx="12" cy="5" r="2.2"/><circle cx="12" cy="12" r="2.2"/><circle cx="12" cy="19" r="2.2"/>'),
    'pin': stroke('<path d="M9 3.5h6l-1 6 3.5 3.5h-11L10 9.5z"/><path d="M12 13v7.5"/>'),
    'at': stroke('<circle cx="12" cy="12" r="3.6"/><path d="M15.6 12v1.6a2.6 2.6 0 0 0 5.2 0V12a8.8 8.8 0 1 0-3.5 7"/>'),
    'friends': stroke('<circle cx="9" cy="8" r="3.4"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><path d="M15.5 4.8a3.4 3.4 0 0 1 0 6.4M18 14a6.5 6.5 0 0 1 3.5 6"/>'),
    'user': stroke('<circle cx="12" cy="8" r="3.8"/><path d="M4.5 20.5a7.5 7.5 0 0 1 15 0"/>', size=20),
    'tab_dm': stroke(BUBBLE, c='#a8a8a8', w=2.0, size=26),
    'tab_dm_on': stroke(BUBBLE, w=2.0, size=26),
    'tab_server': stroke(SERVERS, c='#a8a8a8', w=2.0, size=26),
    'tab_server_on': stroke(SERVERS, w=2.0, size=26),
    'tab_voice': stroke(HEADSET, c='#a8a8a8', w=2.0, size=26),
    'tab_voice_on': stroke(HEADSET, w=2.0, size=26),
    'tab_more': stroke(MORE, c='#a8a8a8', w=2.0, size=26),
    'tab_more_on': stroke(MORE, w=2.0, size=26),
}

os.makedirs(SRC, exist_ok=True)
os.makedirs(OUT, exist_ok=True)
for name, svg in ICONS.items():
    with open(os.path.join(SRC, name + '.svg'), 'w') as f:
        f.write(svg)
    cairosvg.svg2png(bytestring=svg.encode(), write_to=os.path.join(OUT, name + '.png'))
print('%d Symbole erzeugt' % len(ICONS))
