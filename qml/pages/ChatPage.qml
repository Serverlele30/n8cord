import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api
import "../js/emoji.js" as E

// Chat eines Kanals oder einer DM. Wird nur EINMAL gebaut und für jeden Kanal wiederverwendet
// (N8-Regel: Seiten mit Eingabefeld nie löschen).
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string channelId: ""
    property string guildId: ""
    property string title: ""
    property string chanName: ""
    property bool isThread: false
    property string parentName: ""
    property variant backStack: []       // Kanal, aus dem ein Thread geöffnet wurde (Zurück führt dorthin)
    property string topic: ""
    property string typingText: ""
    property string dmUid: ""          // Gegenüber in einer 1:1-DM (für den Status)
    property string dmStatus: ""
    property string subtitle: isThread ? (parentName.length ? "Thread in #" + parentName : "Thread") : (dmUid.length && dmStatus.length ? U.statusName(dmStatus) : topic)
    property bool busy: loading
    property bool loading: false
    property bool loadingOlder: false
    property bool more: false
    property bool readOnly: false
    property bool showInput: !readOnly || inputMode.length > 0
    property variant icons: !channelId.length ? [] : (inputMode.length ? ["close"] : (guildId.length ? ["search", "menu"] : ["search", "call", "menu"]))
    property string inputMode: ""       // "" | search | thread  (Eingabefeld wird für Suche / Thread-Titel benutzt)
    property bool threadForum: false
    property bool muted: false
    property bool canPin: true
    property variant owner: ({ alive: true })
    property string replyId: ""
    property string replyName: ""
    property string editId: ""
    property bool atEnd: true
    property int newBelow: 0
    property double lastTypingSent: 0
    property string reactId: ""          // Emoji-Auswahl wählt gerade eine Reaktion für diese Nachricht
    property variant customMap: ({})
    // Datei-Upload
    property int upId: 0
    property int upOff: 0
    property int upSize: 0
    property string upName: ""
    property bool uploading: upSize > 0
    property bool canAttach: true     // ":name:" -> "<:name:id>" für Server-Emojis im Eingabefeld

    function action(i) {
        var a = icons[i];
        if (a === "close") { setMode(""); return; }
        if (a === "search") { setMode("search"); return; }
        if (a === "call") { app.joinCall(channelId, chanName); return; }
        if (a === "menu") chatMenu();
    }

    function setMode(m) {
        if (m === "" && inputMode === "thread" && threadForum) { inputMode = ""; app.later(function() { page.app.back(); }); return; }
        inputMode = m;
        input.text = "";
        replyId = ""; editId = "";
        if (m.length) focusInput(); else closeKeyboard();
    }

    // Menü der Seite (drei Punkte)
    function chatMenu() {
        var opts = [], acts = [];
        if (!guildId.length && dmUid.length) { opts.push("Profil ansehen"); acts.push("profile"); }
        opts.push("Angeheftete Nachrichten"); acts.push("pins");
        if (guildId.length && !isThread) {
            opts.push("Threads"); acts.push("threads");
            opts.push("Neuen Thread starten"); acts.push("newthread");
        }
        opts.push(muted ? "Stummschaltung aufheben" : "Stummschalten"); acts.push("mute");
        if (guildId.length) { opts.push("In allen Kanälen suchen"); acts.push("searchall"); }
        app.choose(title, topic, opts, function(i) {
            if (i < 0) return;
            var a = acts[i];
            if (a === "profile") page.app.openProfile(page.dmUid, "", page.title);
            else if (a === "pins") page.app.openMsgList("pins", page.channelId, page.guildId, page.title);
            else if (a === "threads") page.app.openThreads(page.channelId, page.guildId, page.chanName, false);
            else if (a === "newthread") { page.threadForum = false; page.setMode("thread"); }
            else if (a === "searchall") page.setMode("searchall");
            else if (a === "mute") {
                var nv = !page.muted;
                Api.call("mute", { ch: page.channelId, v: nv }, function(ok, d, err) {
                    if (!ok) { page.app.toast(err); return; }
                    page.muted = nv;
                    page.app.toast(nv ? "Stummgeschaltet" : "Stummschaltung aufgehoben");
                }, owner);
            }
        });
    }

    // Neuer Forumsbeitrag (aus der Beitragsliste): Seite ohne Nachrichten, nur Eingabe
    function newForumPost(ch, g, name) {
        openChannel(ch, g, name, false);
        owner.alive = false; owner = { alive: true }; loading = false;
        title = name;
        threadForum = true;
        inputMode = "thread";
        focusInput();
    }

    function sendMode(text) {
        var m = inputMode;
        if (m === "search" || m === "searchall") {
            var a = app, ch = channelId, g = guildId, n = title;
            inputMode = ""; input.text = ""; closeKeyboard();
            a.later(function() { a.openMsgList("search", m === "searchall" ? "" : ch, g, n, text); });
            return;
        }
        if (m === "thread") {
            var lines = text.split("\n");
            var name = lines[0].substring(0, 100), body = lines.slice(1).join("\n").replace(/^\s+/, "");
            if (!body.length && threadForum) body = name;
            sendBtn.sending = true;
            var parentCh = channelId, parentName = chanName, gid = guildId, wasForum = threadForum;
            Api.call("thread.create", { ch: parentCh, name: name, text: body }, function(ok, d, err) {
                sendBtn.sending = false;
                if (!ok) { page.app.toast("Thread ging nicht: " + err); return; }
                page.inputMode = ""; input.text = ""; page.threadForum = false;
                var a2 = page.app;
                a2.later(function() { a2.openThread(d.id, gid, d.n, wasForum ? "" : parentCh, wasForum ? "" : parentName); });
            }, owner);
        }
    }

    function goBack() {
        if (!backStack.length) return false;
        var b = backStack[0];
        openChannel(b.ch, b.g, b.n, b.th);
        return true;
    }

    // ---------------------------------------------------------------- Öffnen / Schließen
    function openChannel(ch, g, name, thread) {
        owner.alive = false;               // Antworten des vorigen Kanals verwerfen
        owner = { alive: true };
        channelId = ch;
        guildId = g;
        chanName = name;
        isThread = !!thread;
        parentName = "";
        backStack = [];
        title = g && !isThread ? "#" + name : name;
        inputMode = ""; threadForum = false; muted = false;
        topic = "";
        typingText = "";
        readOnly = false;
        replyId = ""; replyName = ""; editId = "";
        newBelow = 0;
        msgModel.clear();
        input.text = "";
        customMap = {};
        reactId = "";
        emojiPanel.hide();
        if (app) app.viewChannel = ch;
        load();
    }

    function load() {
        loading = true;
        Api.call("messages", { ch: channelId, n: 30 }, function(ok, d, err) {
            loading = false;
            if (!ok) { if (page.app) page.app.toast("Nachrichten: " + err); return; }
            if (d.info) {
                if (d.info.th) page.isThread = true;
                if (d.info.pn) page.parentName = d.info.pn;
                if (d.info.n) { page.chanName = d.info.n; page.title = page.guildId && !page.isThread ? "#" + d.info.n : d.info.n; }
                page.topic = d.info.top || "";
                page.readOnly = !!d.info.ro;
                page.canAttach = d.info.att !== false;
                page.muted = !!d.info.mut;
                page.canPin = d.info.pinp !== false;
            }
            msgModel.clear();
            for (var i = 0; i < d.msgs.length; i++) append(d.msgs[i]);
            more = d.more;
            page.atEnd = true;
            list.positionViewAtEnd();
            endTimer.restart();
            ack();
        }, owner);
    }

    function reconnected() { if (channelId) load(); }

    function start() { }
    function shown() {
        if (!channelId) return;
        if (app) app.viewChannel = channelId;
        Api.call("focus", { ch: channelId, g: guildId || null });
        ack();
    }
    function hidden() {
        closeKeyboard();
        emojiPanel.hide();
        if (app) app.viewChannel = "";
        Api.call("focus", { ch: null });
    }
    function cleanup() {
        hidden();
        owner.alive = false;
        channelId = "";
        msgModel.clear();
    }

    // ---------------------------------------------------------------- Nachrichten-Liste
    function rowFor(m, prev) {
        var compact = false;
        var dayHead = "";
        if (!prev || U.dayKey(prev.t) !== U.dayKey(m.t)) dayHead = U.dayLabel(m.t);
        else if (prev.aid === m.a.id && !m.rp && !m.sys && !prev.sys && m.t - prev.t < 7 * 60000) compact = true;
        return {
            mid: m.id, aid: m.a.id, an: m.a.n, av: m.a.av, bot: !!m.a.bot, t: m.t,
            h: m.h || "", ed: !!m.ed, me: !!m.me, mn: !!m.mn, sys: m.sys || "",
            rpn: m.rp ? (m.rp.n || "") : "", rpx: m.rp ? U.html(m.rp.x || "").replace(/<[^>]*>/g, "") : "",
            atts: m.at ? JSON.stringify(m.at) : "", embs: m.em ? JSON.stringify(m.em) : "",
            stks: m.stk ? JSON.stringify(m.stk) : "", rxs: m.rx ? JSON.stringify(m.rx) : "",
            compact: compact, dayHead: dayHead, pending: false, pin: !!m.pin
        };
    }

    function append(m) {
        var prev = msgModel.count ? msgModel.get(msgModel.count - 1) : null;
        msgModel.append(rowFor(m, prev));
    }

    function indexOf(id) {
        for (var i = msgModel.count - 1; i >= 0; i--) if (msgModel.get(i).mid === id) return i;
        return -1;
    }

    function serverEvent(e, d) {
        if (e === "msg") {
            if (indexOf(d.m.id) >= 0) return;
            var wasEnd = atEnd;
            append(d.m);
            if (msgModel.count > 200) msgModel.remove(0, 50);
            if (wasEnd) { list.positionViewAtEnd(); endTimer.restart(); if (app && app.active) ackSoon.restart(); }
            else newBelow++;
            if (d.m.a.n && typingText.indexOf(d.m.a.n) === 0) typingText = "";
        } else if (e === "msgupd") {
            var i = indexOf(d.m.id);
            if (i < 0) return;
            var row = rowFor(d.m, i > 0 ? msgModel.get(i - 1) : null);
            var old = msgModel.get(i);
            row.compact = old.compact; row.dayHead = old.dayHead;
            msgModel.set(i, row);
        } else if (e === "msgdel") {
            var j = indexOf(d.id);
            if (j >= 0) msgModel.remove(j);
        } else if (e === "typing") {
            typingText = d.n + " tippt …";
            typingTimer.restart();
        }
    }

    function loadOlder() {
        if (!more || loadingOlder || loading || !msgModel.count) return;
        loadingOlder = true;
        var before = msgModel.get(0).mid;
        Api.call("messages", { ch: channelId, before: before, n: 30 }, function(ok, d, err) {
            loadingOlder = false;
            if (!ok) return;
            more = d.more;
            if (!d.msgs.length) return;
            // vorne einfügen; die bisher erste Nachricht bekommt ggf. ihren Tages-Kopf zurück
            var first = msgModel.get(0);
            for (var i = d.msgs.length - 1; i >= 0; i--) {
                var prev = i > 0 ? d.msgs[i - 1] : null;
                msgModel.insert(0, rowFor(d.msgs[i], prev ? { t: prev.t, aid: prev.a.id, sys: prev.sys || "" } : null));
            }
            var last = d.msgs[d.msgs.length - 1];
            var k = d.msgs.length;
            var fix = rowFor({ id: first.mid, a: { id: first.aid }, t: first.t, sys: first.sys, rp: first.rpx.length ? {} : null }, { t: last.t, aid: last.a.id, sys: last.sys || "" });
            msgModel.setProperty(k, "dayHead", fix.dayHead);
            msgModel.setProperty(k, "compact", fix.compact);
            list.positionViewAtIndex(k, ListView.Beginning);
        }, owner);
    }

    function ack() {
        if (!channelId || !msgModel.count || !app || !app.active) return;
        Api.call("ack", { ch: channelId, id: msgModel.get(msgModel.count - 1).mid });
    }

    // ---------------------------------------------------------------- Senden
    function withCustom(text) {
        for (var k in customMap) if (customMap.hasOwnProperty(k)) text = text.split(k).join(customMap[k]);
        // selbst getippte Kürzel wie :thumbs_up: oder :red_heart:
        return text.replace(/:([a-z0-9_]{2,40}):/g, function(all, n) { var e = E.byName(n); return e.length ? e : all; });
    }

    function send() {
        var text = withCustom(input.text.replace(/^\s+|\s+$/g, ""));
        if (!text.length) return;
        if (inputMode.length) { sendMode(text); return; }
        if (editId.length) {
            var eid = editId;
            Api.call("edit", { ch: channelId, id: eid, text: text }, function(ok, d, err) {
                if (!ok) { page.app.toast("Bearbeiten ging nicht: " + err); return; }
                page.serverEvent("msgupd", d);
            }, owner);
            editId = "";
            input.text = "";
            return;
        }
        var args = { ch: channelId, text: text };
        if (replyId.length) args.reply = replyId;
        sendBtn.sending = true;
        Api.call("send", args, function(ok, d, err) {
            sendBtn.sending = false;
            if (!ok) {
                page.app.toast("Nicht gesendet: " + err);
                if (!input.text.length) input.text = text;   // Text nicht verlieren
                return;
            }
            page.serverEvent("msg", d);
            list.positionViewAtEnd();
        }, owner);
        input.text = "";
        replyId = ""; replyName = "";
        lastTypingSent = 0;
    }

    function typed() {
        var now = new Date().getTime();
        if (input.text.length && now - lastTypingSent > 8000 && !editId.length) {
            lastTypingSent = now;
            Api.call("typing", { ch: channelId });
        }
    }

    function closeKeyboard() {
        if (edit.closeSoftwareInputPanel) edit.closeSoftwareInputPanel();
        edit.focus = false;
    }

    // ---------------------------------------------------------------- Menü einer Nachricht
    property variant quick: ["1f44d", "2764", "1f602", "1f62e", "1f622", "1f525"]
    property variant quickRaw: ["👍", "❤️", "😂", "😮", "😢", "🔥"]

    function messageMenu(row) {
        if (row < 0 || row >= msgModel.count) return;
        var m = msgModel.get(row);
        var id = m.mid, mine = m.me, name = m.an, html = m.h;
        var plain = html.replace(/<br>/g, "\n").replace(/<img[^>]*alt="([^"]*)"[^>]*>/g, "$1").replace(/<[^>]*>/g, "")
                        .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");
        var opts = [], acts = [];
        if (!readOnly) { opts.push("Antworten"); acts.push("reply"); }
        opts.push("Reagieren …"); acts.push("react");
        if (plain.length) { opts.push("Text kopieren"); acts.push("copy"); }
        if (mine && plain.length) { opts.push("Bearbeiten"); acts.push("edit"); }
        if (mine) { opts.push("Löschen"); acts.push("delete"); }
        if (canPin && !m.sys) { opts.push(m.pin ? "Lösen (nicht mehr angeheftet)" : "Anheften"); acts.push("pin"); }
        if (!mine) { opts.push("Profil von " + name); acts.push("profile"); }
        var aid = m.aid, pinned = m.pin;
        app.choose(name, plain.length > 140 ? plain.substring(0, 140) + " …" : plain, opts, function(i) {
            if (i < 0) return;
            var a = acts[i];
            if (a === "reply") { replyId = id; replyName = name; focusInput(); }
            else if (a === "copy") { appHelper.copy(plain); page.app.toast("Kopiert"); }
            else if (a === "profile") page.app.openProfile(aid, page.guildId, name);
            else if (a === "pin") {
                Api.call("pin", { ch: channelId, id: id, add: !pinned }, function(ok, d, err) {
                    if (!ok) { page.app.toast(err); return; }
                    var r = page.indexOf(id);
                    if (r >= 0) msgModel.setProperty(r, "pin", !pinned);
                    page.app.toast(pinned ? "Gelöst" : "Angeheftet");
                }, owner);
            }
            else if (a === "edit") { editId = id; input.text = plain; focusInput(); }
            else if (a === "delete") {
                page.app.choose("Nachricht löschen?", "", ["Löschen"], function(j) {
                    if (j === 0) Api.call("del", { ch: channelId, id: id }, function(ok, d, err) { if (!ok) page.app.toast(err); else page.serverEvent("msgdel", { id: id }); }, owner);
                });
            } else if (a === "react") reactMenu(id);
        });
    }

    function reactMenu(id) {
        var opts = [], raws = [];
        for (var i = 0; i < quick.length; i++) {
            opts.push('<img src="' + U.imgUrl("e:" + quick[i], 28, 28) + '" width="28" height="28">');
            raws.push(quickRaw[i]);
        }
        opts.push("Alle Emojis …");
        app.choose("Reaktion", "", opts, function(k) {
            if (k < 0) return;
            if (k < raws.length) { toggleReaction(id, raws[k], true); return; }
            page.closeKeyboard();
            page.reactId = id;
            emojiPanel.show(page.guildId);
        });
    }

    // ---------------------------------------------------------------- Fotos und Dateien
    function attachMenu() {
        if (uploading) { app.toast("Es wird schon etwas gesendet"); return; }
        if (!canAttach) { app.toast("In diesem Kanal darfst du keine Dateien senden"); return; }
        closeKeyboard();
        emojiPanel.hide();
        app.choose("Senden", input.text.length ? "Der Text im Feld wird mitgeschickt." : "", ["Foto", "Datei (unverändert)"], function(i) {
            if (i < 0) return;
            var path = uploader.pick(i === 0);
            if (!path.length) return;
            page.startUpload(path, i === 0);
        });
    }

    function startUpload(path, shrink) {
        var size = uploader.prepare(path, shrink);
        if (size <= 0) { app.toast(uploader.error.length ? uploader.error : "Datei ist leer"); return; }
        var ch = channelId, text = withCustom(input.text.replace(/^\s+|\s+$/g, "")), reply = replyId;
        upName = uploader.name;
        upOff = 0;
        upSize = size;
        Api.call("up.start", { ch: ch, name: uploader.name, size: size }, function(ok, d, err) {
            if (!ok) { page.upSize = 0; page.app.toast("Senden ging nicht: " + err); return; }
            page.upId = d.u;
            page.upText = text;
            page.upReply = reply;
            upTimer.start();
        }, owner);
        input.text = "";
        replyId = ""; replyName = "";
    }
    property string upText: ""
    property string upReply: ""

    function uploadStep() {
        if (!link.online) { upTimer.stop(); upSize = 0; app.toast("Verbindung weg – Datei nicht gesendet"); return; }
        for (var k = 0; k < 2 && upOff < upSize; k++) {
            if (uploader.pending() > 24000) return;
            var n = uploader.sendChunk(upId, upOff, 16384);
            if (n <= 0) { upTimer.stop(); upSize = 0; app.toast("Senden abgebrochen"); return; }
            upOff += n;
        }
        if (upOff < upSize) return;
        upTimer.stop();
        var args = { u: upId, text: upText };
        if (upReply.length) args.reply = upReply;
        Api.call("up.end", args, function(ok, d, err) {
            page.upSize = 0;
            uploader.clear();
            if (!ok) { page.app.toast("Datei nicht gesendet: " + err); return; }
            page.serverEvent("msg", d);
            list.positionViewAtEnd();
        }, owner);
    }
    Timer { id: upTimer; interval: 40; repeat: true; onTriggered: page.uploadStep() }

    // Emoji-Knopf neben dem Eingabefeld: Auswahl auf/zu (statt Tastatur)
    function toggleEmoji() {
        if (emojiPanel.open && !reactId.length) { emojiPanel.hide(); focusInput(); return; }
        reactId = "";
        closeKeyboard();
        emojiPanel.show(guildId);
    }

    function emojiPicked(item) {
        if (reactId.length) {
            var id = reactId;
            reactId = "";
            emojiPanel.hide();
            toggleReaction(id, item.r, true);
            return;
        }
        // Im Feld als :name: zeigen (die N8-Schrift hat keine Emojis), beim Senden ersetzen
        var shown = item.c, m = customMap;
        if (item.tok && item.tok.length) m[shown] = item.tok;
        else if (item.n && item.n.length) { shown = ":" + item.n + ":"; m[shown] = item.c; }
        customMap = m;
        var pos = edit.cursorPosition;
        var t = edit.text;
        if (pos < 0 || pos > t.length) pos = t.length;
        edit.text = t.substring(0, pos) + shown + t.substring(pos);
        edit.cursorPosition = pos + shown.length;
    }

    function toggleReaction(id, raw, add) {
        Api.call("react", { ch: channelId, id: id, e: raw, add: add }, function(ok, d, err) { if (!ok) page.app.toast("Reaktion: " + err); }, owner);
    }

    function openImage(key, w, h, url) { app.openImage(key, w, h, url); }
    function openAuthor(row) {
        if (row < 0 || row >= msgModel.count) return;
        var m = msgModel.get(row), a = app, g = guildId;
        a.later(function() { a.openProfile(m.aid, g, m.an); });
    }

    function focusInput() {
        emojiPanel.hide();
        reactId = "";
        edit.forceActiveFocus();
        if (edit.openSoftwareInputPanel) edit.openSoftwareInputPanel();
    }

    Timer { id: typingTimer; interval: 9000; onTriggered: page.typingText = "" }
    Timer { id: ackSoon; interval: 1500; onTriggered: page.ack() }
    // Nach dem Laden noch einmal ans Ende (Bilder ändern die Höhen)
    Timer { id: endTimer; interval: 400; repeat: false; onTriggered: { list.positionViewAtEnd(); page.atEnd = true; } }

    ListModel { id: msgModel }

    // ---------------------------------------------------------------- Oberfläche
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: typingBar.top }
        clip: true
        model: msgModel
        cacheBuffer: 800
        property variant chat: page     // "page: page" im Delegaten zeigt auf sich selbst
        delegate: MessageItem { page: list.chat }
        header: Item {
            width: list.width
            height: 44
            Spinner { anchors.centerIn: parent; visible: page.loadingOlder; running: visible }
            Text {
                anchors.centerIn: parent
                visible: !page.more && !page.loading && msgModel.count > 0
                text: "Anfang der Unterhaltung"
                color: T.text3
                font.pixelSize: T.fs_tiny
            }
        }
        onContentYChanged: {
            page.atEnd = atYEnd || contentHeight <= height;
            if (page.atEnd) page.newBelow = 0;
            if (contentY < 200 && !page.loading && msgModel.count > 0 && moving) page.loadOlder();
        }
        onMovementStarted: page.closeKeyboard()
        // Bilder/Vorschauen laden nach und machen Zeilen höher: unten bleiben, wenn wir unten waren
        onContentHeightChanged: if (page.atEnd && !moving && !flicking && msgModel.count > 0) stickTimer.restart()
        onHeightChanged: if (page.atEnd && msgModel.count > 0) stickTimer.restart()
    }
    Timer { id: stickTimer; interval: 30; onTriggered: if (page.atEnd) list.positionViewAtEnd() }

    // Knopf „nach unten“ mit Zahl neuer Nachrichten
    Rectangle {
        visible: !page.atEnd && msgModel.count > 0
        anchors { right: parent.right; rightMargin: 12; bottom: typingBar.top; bottomMargin: 10 }
        width: 46; height: 46; radius: 23; smooth: true
        color: downMa.pressed ? T.pressBottom : "#e02b2d31"
        border.color: "#555555"
        Image { anchors.centerIn: parent; source: "../icons/down.png" }
        Badge { anchors { right: parent.right; top: parent.top; margins: -4 } count: page.newBelow }
        MouseArea { id: downMa; anchors.fill: parent; onClicked: { list.positionViewAtEnd(); page.newBelow = 0; page.atEnd = true; page.ack(); } }
    }

    EmptyState {
        anchors.centerIn: list
        visible: msgModel.count === 0
        busy: page.loading
        title: page.loading ? "" : "Noch keine Nachrichten"
        text: page.loading ? "" : "Schreib die erste!"
    }

    // Tipp-Hinweis
    Item {
        id: typingBar
        anchors { left: parent.left; right: parent.right; bottom: replyBar.top }
        height: page.typingText.length ? 20 : 0
        Text {
            anchors { left: parent.left; leftMargin: T.pad; verticalCenter: parent.verticalCenter }
            text: page.typingText
            color: T.text2
            font.pixelSize: T.fs_tiny
            font.italic: true
        }
    }

    // Antwort / Bearbeiten
    Rectangle {
        id: replyBar
        anchors { left: parent.left; right: parent.right; bottom: inputBar.top }
        height: page.replyId.length || page.editId.length || page.uploading || page.inputMode.length ? 32 : 0
        visible: height > 0
        color: "#1a1b1e"
        Text {
            anchors { left: parent.left; leftMargin: T.pad; right: replyClose.left; verticalCenter: parent.verticalCenter }
            text: page.inputMode === "search" ? "Suche in <b>" + page.title + "</b> – Begriff eingeben, senden"
                  : page.inputMode === "searchall" ? "Suche im ganzen Server – Begriff eingeben, senden"
                  : page.inputMode === "thread" ? (page.threadForum ? "Neuer Beitrag: 1. Zeile Titel, darunter Text" : "Neuer Thread: 1. Zeile Titel, darunter erste Nachricht")
                  : page.uploading ? "Sende <b>" + page.upName + "</b> … " + Math.round(100 * page.upOff / Math.max(1, page.upSize)) + " %"
                  : (page.editId.length ? "Nachricht bearbeiten" : "Antwort an <b>" + page.replyName + "</b>")
            textFormat: Text.StyledText
            color: T.text2
            font.pixelSize: T.fs_tiny + 1
            elide: Text.ElideRight
        }
        Item {
            id: replyClose
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 44
            Image { anchors.centerIn: parent; source: "../icons/close.png"; width: 18; height: 18; smooth: true }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (page.inputMode.length) { page.setMode(""); return; }
                    if (page.uploading) { upTimer.stop(); Api.call("up.cancel", { u: page.upId }); page.upSize = 0; uploader.clear(); return; }
                    if (page.editId.length) input.text = "";
                    page.replyId = ""; page.editId = "";
                }
            }
        }
        Rectangle {
            visible: page.uploading
            anchors { left: parent.left; bottom: parent.bottom }
            height: 3
            width: parent.width * page.upOff / Math.max(1, page.upSize)
            color: T.blurple
        }
    }

    // Eingabe (Belle: helles Feld). Wächst bis 4 Zeilen, danach scrollt es.
    Rectangle {
        id: inputBar
        anchors { left: parent.left; right: parent.right; bottom: emojiPanel.top }
        height: page.showInput ? input.height + 14 : 40
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.barTop }
            GradientStop { position: 1.0; color: "#141414" }
        }
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: T.barLine }

        Text {
            visible: !page.showInput
            anchors.centerIn: parent
            text: "Du darfst in diesem Kanal nicht schreiben"
            color: T.text3
            font.pixelSize: T.fs_small
        }

        Item {
            id: attachBtn
            visible: page.showInput
            width: page.inputMode.length ? 0 : 34
            anchors { left: parent.left; leftMargin: 2; bottom: parent.bottom }
            height: 48
            clip: true
            opacity: page.uploading ? 0.4 : 1
            Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 6; color: T.pressBottom; visible: attachMa.pressed }
            Image { anchors.centerIn: parent; source: "../icons/attach.png" }
            MouseArea { id: attachMa; anchors.fill: parent; onClicked: page.attachMenu() }
        }

        // Emoji-Knopf (zeigt die Tastatur, wenn die Auswahl offen ist)
        Item {
            id: smileBtn
            visible: page.showInput
            anchors { left: attachBtn.right; bottom: parent.bottom }
            width: 34; height: 48
            Rectangle { anchors.fill: parent; anchors.margins: 4; radius: 6; color: T.pressBottom; visible: smileMa.pressed }
            Image { anchors.centerIn: parent; source: emojiPanel.open && !page.reactId.length ? "../icons/keyboard.png" : "../icons/smile_btn.png" }
            MouseArea { id: smileMa; anchors.fill: parent; onClicked: page.toggleEmoji() }
        }

        Rectangle {
            id: input
            visible: page.showInput
            property alias text: edit.text
            property int lineH: oneLine.paintedHeight > 0 ? oneLine.paintedHeight : 20
            anchors { left: smileBtn.right; leftMargin: 4; right: sendBtn.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            height: Math.min(Math.max(edit.paintedHeight, lineH), lineH * 4) + 16
            radius: 6
            smooth: true
            color: T.field
            border.width: 2
            border.color: edit.activeFocus ? T.accent : "#9a9a9a"
            clip: true

            Text { id: oneLine; visible: false; text: "Xg"; font.pixelSize: T.fs_body }
            MouseArea { anchors.fill: parent; onClicked: page.focusInput() }

            Flickable {
                id: flick
                anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 8; bottomMargin: 8 }
                contentWidth: width
                contentHeight: edit.paintedHeight
                clip: true
                flickableDirection: Flickable.VerticalFlick
                boundsBehavior: Flickable.StopAtBounds
                function ensureVisible(r) {
                    if (contentY >= r.y) contentY = r.y;
                    else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height;
                }
                TextEdit {
                    id: edit
                    width: flick.width
                    color: T.fieldText
                    font.pixelSize: T.fs_body
                    wrapMode: TextEdit.Wrap
                    selectByMouse: false
                    onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
                    onTextChanged: page.typed()
                }
            }
            Text {
                x: 8; y: 8
                text: page.inputMode === "search" || page.inputMode === "searchall" ? "Suchbegriff …" : page.inputMode === "thread" ? "Titel …" : (page.title.length ? "Nachricht an " + page.title : "Nachricht")
                width: parent.width - 16
                elide: Text.ElideRight
                color: T.fieldHint
                font.pixelSize: T.fs_body
                visible: edit.text === "" && !edit.activeFocus
            }
        }

        Rectangle {
            id: sendBtn
            visible: page.showInput
            property bool sending: false
            anchors { right: parent.right; rightMargin: 8; bottom: input.bottom }
            width: 48; height: 40; radius: 6; smooth: true
            opacity: edit.text.length && !sending ? 1.0 : 0.5
            border.color: sendMa.pressed ? T.pressBottom : "#3a4bc7"
            gradient: Gradient {
                GradientStop { position: 0.0; color: sendMa.pressed ? T.pressTop : "#7380ff" }
                GradientStop { position: 1.0; color: sendMa.pressed ? T.pressBottom : T.blurple }
            }
            Image { anchors.centerIn: parent; source: "../icons/send.png" }
            MouseArea { id: sendMa; anchors.fill: parent; onClicked: if (!sendBtn.sending) page.send() }
        }
    }

    EmojiPanel {
        id: emojiPanel
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        onPicked: page.emojiPicked(item)
    }

    // Hinweis, wenn eine Reaktion ausgewählt wird
    Rectangle {
        visible: emojiPanel.open && page.reactId.length > 0
        anchors { left: parent.left; right: parent.right; bottom: emojiPanel.top }
        height: 34
        color: "#1a1b1e"
        Text { anchors { left: parent.left; leftMargin: T.pad; verticalCenter: parent.verticalCenter } text: "Reaktion auswählen"; color: T.text2; font.pixelSize: T.fs_small }
        Item {
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 44
            Image { anchors.centerIn: parent; source: "../icons/close.png"; width: 18; height: 18; smooth: true }
            MouseArea { anchors.fill: parent; onClicked: { page.reactId = ""; emojiPanel.hide(); } }
        }
    }
}
