import QtQuick 1.1
import "components"
import "pages"
import "js/api.js" as Api
import "js/store.js" as Store
import "js/util.js" as U
import "js/theme.js" as T
import "js/nav.js" as Nav

// N8Cord – Discord fürs Nokia N8 (Qt Quick 1.1, Symbian-Belle-Stil wie LiveNavi)
// Reiter: Direkt | Server | Sprache | Mehr, darüber ein Seitenstapel (Kanäle, Chat, Bild).
Rectangle {
    id: root
    width: 360
    height: 640
    color: T.bg

    property int tab: 0
    property int depth: 0
    property Item topPage: null
    property bool tabsBehind: false
    property bool active: Qt.application ? Qt.application.active : true

    // Zustand
    property bool online: link.online
    property bool gwUp: false
    property int loginState: 0          // 0 = unbekannt, 1 = angemeldet, 2 = Anmeldung nötig
    property string loginError: ""
    property variant me: ({ id: "", n: "", u: "", av: "", status: "online" })
    property variant vinfo: ({ status: "aus", guild: "", channel: "", mute: false, deaf: false, cn: "", gn: "", members: [] })
    property variant speakingMap: ({})
    property int speakVersion: 0
    property bool inVoice: vinfo.status !== "aus" && vinfo.channel !== ""
    property int dmMentions: 0
    property bool dmUnread: false
    property int guildMentions: 0
    property bool guildUnread: false
    property string viewChannel: ""     // Chat, der gerade offen ist
    property string viewGuild: ""       // Server, dessen Kanalliste offen ist

    ListModel { id: dmModel }
    ListModel { id: guildModel }

    // ---------------------------------------------------------------- Navigation
    function tabAt(i) { return i === 0 ? dmTab : i === 1 ? guildTab : i === 2 ? voiceTab : moreTab; }
    function currentPage() { return topPage ? topPage : tabAt(tab); }

    function selectTab(i) {
        if (i === tab && depth === 0) return;
        popAll();
        var old = tabAt(tab);
        tab = i;
        if (old.hidden) old.hidden();
        if (tabAt(i).shown) tabAt(i).shown();
    }

    function push(file, props) {
        finishSlide();
        console.log("Seite auf: " + file + ", Tiefe " + (Nav.pages.length + 1));
        // Die Chat-Seite (mit Eingabefeld) wird nur einmal gebaut und nie gelöscht (N8-Regel:
        // ein gelöschtes Eingabefeld lässt das N8 beim nächsten Tippen abstürzen).
        var keep = (file === "ChatPage.qml");
        if (keep && Nav.chatPage) {
            for (var n = 0; n < Nav.pages.length; n++) if (Nav.pages[n] === Nav.chatPage) { while (Nav.pages.length > n) pop(true); break; }
        }
        var holder = null, obj = null;
        if (keep && Nav.chatPage) {
            obj = Nav.chatPage;
            holder = obj.parent;
            holder.visible = true;
            obj.visible = true;
        } else {
            var comp = Qt.createComponent(Qt.resolvedUrl("pages/" + file));
            if (comp.status !== Component.Ready) {
                console.log("Seite " + file + ": " + comp.errorString());
                toast("Seite " + file + " fehlerhaft");
                return null;
            }
            holder = Qt.createQmlObject('import QtQuick 1.1; Rectangle { color: "#000000"; width: parent ? parent.width : 0; height: parent ? parent.height : 0 }', stackHost, "holder");
            obj = comp.createObject(holder);
            if (!obj) { holder.destroy(); toast("Seite " + file + " konnte nicht erstellt werden"); return null; }
            obj.app = root;
            if (keep) Nav.chatPage = obj;
        }
        if (props) for (var k in props) obj[k] = props[k];
        var below = currentPage();
        if (below.hidden) below.hidden();
        var belowStack = Nav.pages.length > 0 ? Nav.pages[Nav.pages.length - 1] : null;
        if (!belowStack) tabsBehind = true;
        Nav.pages.push(obj);
        depth = Nav.pages.length;
        topPage = obj;
        if (obj.start) obj.start();
        Nav.slide = { mode: "push", holder: holder, page: belowStack };
        holder.x = stackHost.width;
        slideAnim.target = holder;
        slideAnim.to = 0;
        slideAnim.start();
        return obj;
    }

    function pop(instant) {
        if (Nav.pages.length === 0) return;
        finishSlide();
        var top = Nav.pages.pop();
        console.log("Seite zu (" + (top.title || "") + "), Tiefe " + Nav.pages.length);
        root.forceActiveFocus();   // Fokus/Tastatur weg von Feldern der Seite
        if (top.cleanup) { try { top.cleanup(); } catch (e) { console.log("cleanup: " + e); } }
        depth = Nav.pages.length;
        topPage = depth > 0 ? Nav.pages[depth - 1] : null;
        if (topPage) topPage.visible = true;
        else tabsBehind = true;
        var now = currentPage();
        if (now.shown) now.shown();
        Nav.slide = { mode: "pop", holder: top.parent, page: top };
        if (instant) { finishSlide(); return; }
        slideAnim.target = top.parent;
        slideAnim.to = stackHost.width;
        slideAnim.start();
    }

    function finishSlide() {
        var s = Nav.slide;
        if (!s) return;
        Nav.slide = null;
        slideAnim.stop();
        if (s.mode === "push") {
            s.holder.x = 0;
            if (s.page) s.page.visible = false;
        } else {
            s.page.visible = false;
            s.holder.visible = false;
            if (s.page === Nav.chatPage) {
                s.holder.x = 0;          // Chat-Seite bleibt für das nächste Mal liegen
            } else {
                s.page.destroy(3000);
                s.holder.destroy(3500);
            }
        }
        tabsBehind = false;
    }

    function popAll() { while (Nav.pages.length > 0) pop(true); }

    function back() {
        if (sheet.visible) { closeSheet(-1); return; }
        if (depth > 0) {
            if (topPage === Nav.chatPage && Nav.chatPage.goBack()) return;
            pop();
            return;
        }
        choose("N8Cord", "Im Hintergrund weiterlaufen, damit Nachrichten und Sprache ankommen?",
               ["Im Hintergrund weiterlaufen", "Beenden"], function(i) {
            if (i === 0) appHelper.sendToBackground();
            else if (i === 1) quitApp();
        });
    }

    function quitApp() {
        console.log("Beenden");
        if (inVoice) Api.call("voice.leave", {});
        voice.stop();
        quitTimer.start();
    }
    Timer { id: quitTimer; interval: 400; onTriggered: Qt.quit() }

    // Funktion erst nach dem aktuellen Ereignis ausführen (Listen-Klicks, N8-Regel)
    function later(fn) {
        Nav.queue.push(fn);
        laterTimer.restart();
    }

    // ---------------------------------------------------------------- Seiten öffnen
    function openGuild(id, name) {
        push("ChannelsPage.qml", { guildId: "" + id, title: "" + name });
    }

    function openChat(ch, g, name, isThread) {
        var p = push("ChatPage.qml", {});
        if (p) {
            p.openChannel("" + ch, g ? "" + g : "", "" + (name || ""), !!isThread);
            var di = g ? -1 : findDm("" + ch);
            p.dmUid = di >= 0 ? dmModel.get(di).uid : "";
            p.dmStatus = di >= 0 ? dmModel.get(di).ps : "";
        }
        return p;
    }

    // Threads eines Kanals / Beiträge eines Forums
    function openThreads(ch, g, name, forum) {
        push("ThreadsPage.qml", { channelId: "" + ch, guildId: "" + g, chName: "" + name, forum: !!forum });
    }

    // Thread öffnen. Kam man aus einem Chat (Kanal → Threads), führt „Zurück“ wieder in diesen Kanal.
    function openThread(id, g, name, parentCh, parentName) {
        var c = Nav.chatPage, prev = null;
        if (c && c.channelId.length) for (var i = 0; i < Nav.pages.length; i++) if (Nav.pages[i] === c) prev = { ch: c.channelId, g: c.guildId, n: c.chanName, th: c.isThread };
        var p = openChat(id, g, name, true);
        if (p && prev && prev.ch !== id) p.backStack = [prev];
    }

    // Aus einer Benachrichtigung: Server-Kanalliste + Chat
    function jumpTo(ch, g, name) {
        if (sheet.visible) closeSheet(-1);
        popAll();
        if (g) {
            if (tab !== 1) selectTab(1);
            var row = findGuild(g);
            openGuild(g, row >= 0 ? guildModel.get(row).n : "Server");
        } else if (tab !== 0) {
            selectTab(0);
        }
        openChat(ch, g, name);
    }

    // Neuer Thread (Kanal) bzw. neuer Beitrag (Forum)
    function newThread(ch, g, name, forum) {
        var p = push("ChatPage.qml", {});
        if (!p) return;
        if (forum) p.newForumPost("" + ch, "" + g, "" + name);
        else { p.openChannel("" + ch, "" + g, "" + name, false); p.threadForum = false; p.setMode("thread"); }
    }
    function openProfile(uid, g, name) { if (uid) push("ProfilePage.qml", { userId: "" + uid, guildId: g ? "" + g : "", name: "" + (name || "") }); }
    function openMsgList(mode, ch, g, name, q) { push("MsgListPage.qml", { mode: mode, channelId: "" + (ch || ""), guildId: "" + (g || ""), chName: "" + (name || ""), query: "" + (q || "") }); }
    function openFriends() { push("FriendsPage.qml", {}); }

    function openImage(key, w, h, url) {
        push("ImagePage.qml", { key: key, w: w || 0, h: h || 0, url: url || "" });
    }

    // ---------------------------------------------------------------- Auswahl / Hinweise
    function choose(title, message, options, cb) {
        Nav.sheetCallback = cb;
        sheetTitle.text = title || "";
        sheetMessage.text = message || "";
        sheetOptions.model = options;
        sheet.visible = true;
    }
    function closeSheet(index) {
        sheet.visible = false;
        var cb = Nav.sheetCallback;
        Nav.sheetCallback = null;
        if (cb) { var f = cb, i = index; later(function() { f(i); }); }
    }
    function alert(title, text) { choose(title, text, ["OK"], null); }

    property string toastCh: ""
    property string toastG: ""
    property string toastName: ""
    function toast(msg, ch, g, name) {
        toastTimer.interval = msg.length < 60 ? 3000 : 5000;
        toastText.text = msg;
        toastCh = ch || ""; toastG = g || ""; toastName = name || "";
        toastBox.opacity = 1;
        toastTimer.restart();
    }

    // ---------------------------------------------------------------- Daten vom Server
    function findGuild(id) { for (var i = 0; i < guildModel.count; i++) if (guildModel.get(i).id === id) return i; return -1; }
    function findDm(id) { for (var i = 0; i < dmModel.count; i++) if (dmModel.get(i).id === id) return i; return -1; }

    function fillHome(d) {
        if (!d) return;
        if (d.me) me = d.me;
        guildModel.clear();
        for (var i = 0; i < d.guilds.length; i++) {
            var g = d.guilds[i];
            guildModel.append({ id: g.id, n: g.n, ic: g.ic || "", ini: g.ini || "", u: !!g.u, m: g.m || 0, mut: !!g.mut });
        }
        dmModel.clear();
        for (var j = 0; j < d.dms.length; j++) {
            var c = d.dms[j];
            dmModel.append({ id: c.id, n: c.n || "?", av: c.av || "", t: c.t || 0, u: !!c.u, m: c.m || 0, mut: !!c.mut, grp: !!c.grp, uid: c.uid || "", ps: c.ps || "" });
        }
        recount();
        if (guildTab.loaded) guildTab.loaded();
        if (dmTab.loaded) dmTab.loaded();
    }

    function recount() {
        var m = 0, u = false;
        for (var i = 0; i < dmModel.count; i++) { var d = dmModel.get(i); m += d.m; if (d.u) u = true; }
        dmMentions = m; dmUnread = u;
        m = 0; u = false;
        for (var j = 0; j < guildModel.count; j++) { var g = guildModel.get(j); m += g.m; if (g.u && !g.mut) u = true; }
        guildMentions = m; guildUnread = u;
    }

    function loadHome() {
        Api.call("home", {}, function(ok, d, err) {
            if (ok) fillHome(d);
            else console.log("home: " + err);
        });
    }

    function onHello(ok, d, err) {
        if (!ok) { console.log("hello: " + err); return; }
        console.log("Server " + d.v + ", angemeldet " + d.login + (d.pending ? " (wird angemeldet)" : ""));
        gwUp = !!d.gw;
        if (d.login) {
            loginState = 1;
            if (d.me) me = d.me;
            loadHome();
            if (inVoice || vinfo.status !== "aus") Api.call("voice.info", {}, function(ok2, v) { if (ok2) setVoice(v); });
        } else if (d.pending) {
            loginState = 0;     // Server meldet sich gerade bei Discord an, 'login' kommt gleich
        } else {
            loginState = 2;
        }
    }

    function setVoice(v) {
        vinfo = v;
        if (v.status === "aus") {
            if (voice.running) voice.stop();
            speakingMap = ({});
        } else if (!voice.running) {
            voice.micMuted = !!v.mute;
            voice.start();
            if (voice.error.length) toast(voice.error);
        }
        if (voice.running && voice.micMuted !== !!v.mute) voice.micMuted = !!v.mute;
    }

    function handleEvent(e, d) {
        switch (e) {
        case "login":
            if (d.ok) {
                loginState = 1; loginError = "";
                if (d.me) me = d.me;
                if (loginPage.reset) loginPage.reset();
            } else {
                loginError = d.error || "";
                if (d.needLogin || loginState !== 1) loginState = 2;
                if (loginPage.failed) loginPage.failed(loginError);
            }
            break;
        case "gw": gwUp = !!d.up; break;
        case "home": fillHome(d); break;
        case "homechg": homeTimer.restart(); break;
        case "chanchg":
        case "vstate":
            if (topPage && topPage.guildId === d.g && topPage.refreshSoon) topPage.refreshSoon();
            if (e === "vstate" && inVoice && d.g === vinfo.guild) voiceTimer.restart();
            break;
        case "voice": setVoice(d); break;
        case "call": onCall(d); break;
        case "friends": if (topPage && topPage.refresh) topPage.refresh(); break;
        case "presence":
            for (var pi = 0; pi < dmModel.count; pi++) if (dmModel.get(pi).uid === d.u) dmModel.setProperty(pi, "ps", d.s);
            if (Nav.chatPage && Nav.chatPage.dmUid === d.u) Nav.chatPage.dmStatus = d.s;
            break;
        case "speaking": {
            var m = speakingMap;
            var n = {};
            for (var k in m) n[k] = m[k];
            if (d.sp) n[d.u] = true; else delete n[d.u];
            speakingMap = n;
            speakVersion++;
            break;
        }
        case "msg": case "msgupd": case "msgdel": case "typing":
            if (Nav.chatPage && Nav.chatPage.channelId === (d.m ? d.m.ch : d.ch)) Nav.chatPage.serverEvent(e, d);
            break;
        case "unread": applyUnread(d); break;
        case "notify": notify(d); break;
        case "qr":
            ++qrNo;
            if (d.alt) { img.putBase64("qa" + qrNo, d.alt); loginPage.altUrl = img.base + "/m/qa" + qrNo; } else loginPage.altUrl = "";
            img.putBase64("qr" + qrNo, d.png); loginPage.qrUrl = img.base + "/m/qr" + qrNo;
            break;
        case "qruser": loginPage.scanned(d.name, d.av); break;
        case "qrstate": if (d.s === "captcha") loginPage.captchaWait(); else loginPage.checking(); break;
        default: break;
        }
    }
    property int qrNo: 0

    function applyUnread(d) {
        if (d.g) {
            var gi = findGuild(d.g);
            if (gi >= 0 && d.gU) { guildModel.setProperty(gi, "u", !!d.gU.unread); guildModel.setProperty(gi, "m", d.gU.mentions || 0); }
            if (topPage && topPage.guildId === d.g && topPage.setUnread) topPage.setUnread(d.ch, !!d.unread, d.mentions || 0);
        } else {
            var di = findDm(d.ch);
            if (di >= 0) { dmModel.setProperty(di, "u", !!d.unread); dmModel.setProperty(di, "m", d.mentions || 0); }
            else homeTimer.restart();     // neue DM -> Liste neu holen
            if (d.unread) dmTab.bump(d.ch);
        }
        recount();
    }

    function notify(d) {
        var viewing = active && viewChannel === d.ch && depth > 0 && topPage === Nav.chatPage;
        if (viewing) return;
        if (!Store.get("notify")) return;
        console.log("Hinweis: " + d.title);
        if (!active) {
            appHelper.banner(d.title, d.text);
            if (Store.get("vibrate")) appHelper.vibrate(350);
            appHelper.wake();
        } else {
            if (Store.get("vibrate")) appHelper.vibrate(120);
            toast(d.title + ": " + d.text, d.ch, d.g || "", d.dm ? d.title : "");
        }
    }

    // ---------------------------------------------------------------- Sprache
    function joinVoice(ch, name, gname) {
        if (vinfo.channel === ch && vinfo.status !== "aus") { selectTab(2); return; }
        var go = function() {
            vinfo = { status: "verbinde", guild: "", channel: ch, mute: voice.micMuted, deaf: false, cn: name, gn: gname || "", members: [] };
            voice.micMuted = false;
            voice.start();
            Api.call("voice.join", { ch: ch }, function(ok, d, err) {
                if (!ok) { toast(err); voice.stop(); vinfo = { status: "aus", guild: "", channel: "", mute: false, deaf: false, cn: "", gn: "", members: [] }; }
            });
        };
        choose("Sprachkanal", "„" + name + "“ beitreten?" + (inVoice ? " (Du verlässt dabei „" + vinfo.cn + "“.)" : "") +
               (Store.get("ptt") ? "" : "\nTipp: Mit Kopfhörer klingt es am besten."), ["Beitreten"], function(i) { if (i === 0) go(); });
    }

    // ---------------------------------------------------------------- Anrufe (DMs, experimentell)
    property string ringCh: ""
    function joinCall(ch, name) {
        if (vinfo.channel === ch && vinfo.status !== "aus") { selectTab(2); return; }
        var go = function() {
            ringCh = "";
            vinfo = { status: "verbinde", guild: "", dm: true, channel: ch, mute: false, deaf: false, cn: name, gn: "Anruf", members: [] };
            voice.micMuted = false;
            voice.start();
            selectTab(2);
            Api.call("call.join", { ch: ch }, function(ok, d, err) {
                if (!ok) { toast(err); voice.stop(); vinfo = { status: "aus", guild: "", channel: "", mute: false, deaf: false, cn: "", gn: "", members: [] }; }
            });
        };
        if (ringCh === ch) { go(); return; }
        choose("Anrufen", "„" + name + "“ anrufen?" + (inVoice ? " (Du verlässt dabei „" + vinfo.cn + "“.)" : "") +
               "\nTipp: Mit Kopfhörer klingt es am besten.", ["Anrufen"], function(i) { if (i === 0) go(); });
    }
    function onCall(d) {
        var mine = vinfo.channel === d.ch && vinfo.status !== "aus";
        if (d.ringing && !mine) {
            if (ringCh === d.ch) return;
            ringCh = d.ch;
            console.log("Anruf von " + d.n);
            if (!active) { appHelper.banner("Anruf", d.n + " ruft an"); appHelper.wake(); }
            appHelper.vibrate(600);
            ringTimer.restart();
            var ch = d.ch, n = d.n;
            choose("Eingehender Anruf", d.n + " ruft dich an.", ["Annehmen", "Ablehnen"], function(i) {
                ringTimer.stop();
                if (i === -2) return;           // Anruf wurde anderswo beendet/angenommen
                if (i === 0) joinCall(ch, n);
                else { ringCh = ""; Api.call("call.decline", { ch: ch }); }
            });
        } else if (!d.ringing && ringCh === d.ch) {
            ringCh = "";
            ringTimer.stop();
            if (sheet.visible && sheetTitle.text === "Eingehender Anruf") closeSheet(-2);
            if (!d.active) toast("Verpasster Anruf von " + d.n, d.ch, "", d.n);
        }
        if (mine && !d.active) leaveVoice();
    }
    Timer { id: ringTimer; interval: 2500; repeat: true; onTriggered: if (root.ringCh.length) appHelper.vibrate(600); else stop() }

    function leaveVoice() {
        Api.call("voice.leave", {});
        voice.stop();
        vinfo = { status: "aus", guild: "", channel: "", mute: false, deaf: false, cn: "", gn: "", members: [] };
        speakingMap = ({});
    }

    function setMute(v) {
        voice.micMuted = v;
        Api.call("voice.mute", { v: v }, function(ok, d) { if (ok) refreshVoiceInfo(); });
    }
    function setDeaf(v) {
        if (v) voice.micMuted = true;
        Api.call("voice.deaf", { v: v, unmute: !v }, function(ok, d) { if (ok) { if (!v) voice.micMuted = false; refreshVoiceInfo(); } });
    }
    function refreshVoiceInfo() {
        Api.call("voice.info", {}, function(ok, d) { if (ok) { var keep = vinfo.status; vinfo = d; if (d.status === "aus" && keep !== "aus") setVoice(d); } });
    }

    // ---------------------------------------------------------------- Ereignisse
    Connections {
        target: link
        onMessage: {
            var ev = Api.dispatch(json);
            if (ev) { try { root.handleEvent(ev.e, ev.d || {}); } catch (ex) { console.log("Ereignis " + ev.e + ": " + ex); } }
        }
        onOnlineChanged: {
            console.log("Verbindung zum Server: " + (link.online ? "ja" : "nein"));
            if (link.online) {
                Api.call("hello", { rate: voice.rate, ver: appHelper.version }, root.onHello);
                if (Nav.chatPage && depth > 0 && topPage === Nav.chatPage) Nav.chatPage.reconnected();
            } else {
                Api.failAll();
                gwUp = false;
            }
        }
        onRejected: toast("Server lehnt die App ab – Schlüssel/Kopplung prüfen (LIESMICH)")
    }

    onActiveChanged: {
        var p = currentPage();
        if (active) {
            if (!link.online) link.reconnectNow();
            if (p.shown) p.shown();
        } else {
            if (p.hidden) p.hidden();
        }
    }

    Component.onCompleted: {
        Api.init(link);
        U.base = img.base;
        voice.pushToTalk = Store.get("ptt");
        voice.halfDuplex = Store.get("half");
        voice.sensitivity = Store.get("sens");
        voice.volume = Store.get("volume");
        voice.micGain = Store.get("micgain");
        voice.loudspeaker = Store.get("loud");
        var t = Store.get("lastTab");
        if (t >= 0 && t <= 1) tab = t;
    }
    onTabChanged: if (tab <= 1) Store.set("lastTab", tab)

    Timer {
        id: laterTimer
        interval: 1
        onTriggered: {
            var q = Nav.queue;
            Nav.queue = [];
            for (var i = 0; i < q.length; i++) { try { q[i](); } catch (e) { console.log("later: " + e); } }
        }
    }
    Timer { id: homeTimer; interval: 1200; onTriggered: if (loginState === 1) root.loadHome() }
    Timer { id: voiceTimer; interval: 600; onTriggered: root.refreshVoiceInfo() }

    // ---------------------------------------------------------------- Oberfläche
    Header {
        id: header
        z: 10
        anchors { top: parent.top; left: parent.left; right: parent.right }
        title: root.loginState === 2 && link.online ? "Anmeldung" : root.currentPage().title
        subtitle: !link.online ? "Server: " + link.status : (!root.gwUp && root.loginState === 1 ? "Discord: verbinde …" : root.currentPage().subtitle)
        subtitleColor: (!link.online || (!root.gwUp && root.loginState === 1)) ? "#ffad42" : ""
        busy: root.currentPage().busy === true || !link.online
    }

    TabBar {
        id: tabBar
        z: 10
        anchors { top: header.bottom; left: parent.left; right: parent.right }
        current: root.tab
        badges: [root.dmMentions, root.guildMentions, 0, 0]
        dots: [root.dmUnread, root.guildUnread, false, false]
        greens: [false, false, root.inVoice, false]
        onSelected: root.selectTab(index)
    }

    Item {
        id: content
        anchors { top: tabBar.bottom; left: parent.left; right: parent.right; bottom: voiceBar.top }
        clip: true

        Item {
            id: tabHost
            anchors.fill: parent
            visible: root.depth === 0 || root.tabsBehind
            DmPage { id: dmTab; app: root; model: dmModel; anchors.fill: parent; visible: root.tab === 0 }
            GuildsPage { id: guildTab; app: root; model: guildModel; anchors.fill: parent; visible: root.tab === 1 }
            VoicePage { id: voiceTab; app: root; anchors.fill: parent; visible: root.tab === 2 }
            MorePage { id: moreTab; app: root; anchors.fill: parent; visible: root.tab === 3 }
        }
        Item { id: stackHost; anchors.fill: parent }
    }

    NumberAnimation {
        id: slideAnim
        property: "x"
        duration: 220
        easing.type: Easing.OutCubic
        onRunningChanged: if (!running) root.finishSlide()
    }

    VoiceBar {
        id: voiceBar
        z: 10
        anchors { left: parent.left; right: parent.right; bottom: toolBar.top }
        height: root.inVoice && !(root.tab === 2 && root.depth === 0) ? 46 : 0
        visible: height > 0
        channel: root.vinfo.cn || ""
        server: root.vinfo.gn || ""
        status: root.vinfo.status
        muted: voice.micMuted
        talking: voice.transmitting
        onOpen: root.selectTab(2)
        onToggleMute: root.setMute(!voice.micMuted)
        onHangup: root.leaveVoice()
    }

    ToolBar {
        id: toolBar
        z: 10
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        canBack: true
        icons: root.currentPage().icons ? root.currentPage().icons : []
        onBack: root.back()
        onAction: root.currentPage().action(index)
    }

    // Hinweis oben (antippen öffnet den Chat)
    Rectangle {
        id: toastBox
        z: 200
        opacity: 0
        visible: opacity > 0
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8; topMargin: 56 }
        height: toastText.paintedHeight + 24
        radius: 8
        smooth: true
        color: "#e6202225"
        border.color: "#4a4a4a"
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Text {
            id: toastText
            anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
            wrapMode: Text.Wrap
            maximumLineCount: 4
            color: "white"
            font.pixelSize: T.fs_small + 1
        }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                toastBox.opacity = 0;
                if (root.toastCh.length) { var c = root.toastCh, g = root.toastG, n = root.toastName; root.later(function() { root.jumpTo(c, g, n); }); }
            }
        }
        Timer { id: toastTimer; onTriggered: toastBox.opacity = 0 }
    }

    // ---------------------------------------------------------------- Auswahl-Menü (Belle-Popup)
    Rectangle {
        id: sheet
        visible: false
        z: 100
        anchors.fill: parent
        color: "#b0000000"
        MouseArea { anchors.fill: parent; onClicked: root.closeSheet(-1) }

        Rectangle {
            id: sheetBox
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8; bottomMargin: 12 }
            height: sheetHead.height + sheetList.height + cancelBox.height + 18
            radius: 8
            smooth: true
            color: T.popup
            border.width: 1
            border.color: T.popupLine
            MouseArea { anchors.fill: parent }

            Rectangle {
                id: sheetHead
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                height: (sheetTitle.text.length || sheetMessage.text.length) ? headCol.height + 18 : 6
                radius: 8
                color: "transparent"
                Column {
                    id: headCol
                    anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; top: parent.top; topMargin: 10 }
                    spacing: 3
                    Text { id: sheetTitle; visible: text.length > 0; width: parent.width; wrapMode: Text.WordWrap; color: T.text; font.pixelSize: T.fs_body + 1 }
                    Text { id: sheetMessage; visible: text.length > 0; width: parent.width; wrapMode: Text.WordWrap; color: T.text2; font.pixelSize: T.fs_small; maximumLineCount: 6; elide: Text.ElideRight }
                }
                Rectangle {
                    visible: sheetTitle.text.length > 0 || sheetMessage.text.length > 0
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 1; color: T.popupLine
                }
            }
            Flickable {
                id: sheetList
                anchors { top: sheetHead.bottom; left: parent.left; right: parent.right; margins: 1 }
                height: Math.min(sheetCol.height, root.height - 260)
                contentHeight: sheetCol.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: sheetCol
                    width: parent.width
                    Repeater {
                        id: sheetOptions
                        Item {
                            width: sheetCol.width
                            height: 52
                            Rectangle {
                                anchors.fill: parent
                                visible: optMa.pressed
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: T.pressTop }
                                    GradientStop { position: 1.0; color: T.pressBottom }
                                }
                            }
                            Text {
                                anchors { left: parent.left; right: parent.right; leftMargin: 16; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                elide: Text.ElideRight
                                text: modelData
                                textFormat: Text.AutoText
                                color: T.text
                                font.pixelSize: T.fs_body
                            }
                            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12 } height: 1; color: T.separator }
                            MouseArea { id: optMa; anchors.fill: parent; onClicked: root.closeSheet(index) }
                        }
                    }
                }
            }
            Rectangle {
                id: cancelBox
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 9 }
                height: 46
                radius: 6
                smooth: true
                border.width: 1
                border.color: T.barLine
                gradient: Gradient {
                    GradientStop { position: 0.0; color: cancelMa.pressed ? T.pressTop : "#4a4a4a" }
                    GradientStop { position: 1.0; color: cancelMa.pressed ? T.pressBottom : "#202020" }
                }
                Text { anchors.centerIn: parent; text: "Abbrechen"; color: T.text; font.pixelSize: T.fs_body }
                MouseArea { id: cancelMa; anchors.fill: parent; onClicked: root.closeSheet(-1) }
            }
        }
    }

    // ---------------------------------------------------------------- Anmeldung (QR-Code)
    LoginPage {
        id: loginPage
        z: 50
        app: root
        anchors { top: tabBar.top; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: root.loginState === 2 && link.online
    }
}
