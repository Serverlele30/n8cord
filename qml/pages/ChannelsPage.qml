import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/api.js" as Api

// Kanäle eines Servers, nach Kategorien. Sprachkanäle zeigen, wer drin ist (grüner Ring = spricht).
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string guildId: ""
    property string title: "Server"
    property string subtitle: loading ? "lade Kanäle …" : (list.count ? list.count + " Kanäle" : "")
    property bool busy: loading
    property bool loading: false
    property variant icons: ["refresh"]
    property variant owner: ({ alive: true })

    function start() { load(); }
    function action(i) { if (i === 0) load(); }
    function cleanup() { owner.alive = false; refreshTimer.stop(); if (app) app.viewGuild = ""; }
    function shown() { if (app) app.viewGuild = guildId; }
    function hidden() { }
    function refreshSoon() { refreshTimer.restart(); }

    function load() {
        if (!guildId) return;
        if (app) app.viewGuild = guildId;
        loading = true;
        var keepY = list.contentY;
        Api.call("channels", { g: guildId }, function(ok, d, err) {
            loading = false;
            if (!ok) { if (page.app) page.app.toast(err); return; }
            if (d.n) page.title = d.n;
            chModel.clear();
            for (var i = 0; i < d.list.length; i++) {
                var c = d.list[i];
                chModel.append({ id: c.id, n: c.n, ty: c.ty, cat: c.cat || "", u: !!c.u, m: c.m || 0, mut: !!c.mut,
                                 ro: !!c.ro, can: c.can !== false, th: c.th || 0, vm: c.vm ? JSON.stringify(c.vm) : "", top: c.top || "" });
            }
            if (keepY > 0) list.contentY = Math.min(keepY, Math.max(0, list.contentHeight - list.height));
        }, owner);
    }

    function setUnread(ch, u, m) {
        for (var i = 0; i < chModel.count; i++) {
            if (chModel.get(i).id === ch) { chModel.setProperty(i, "u", u); chModel.setProperty(i, "m", m); return; }
        }
    }

    Timer { id: refreshTimer; interval: 700; onTriggered: page.load() }

    ListModel { id: chModel }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: chModel
        cacheBuffer: 600
        section.property: "cat"
        section.criteria: ViewSection.FullString
        section.delegate: ListHeading { text: section.length ? section : "Kanäle" }
        delegate: Item {
            id: row
            width: list.width
            property bool isVoice: model.ty === 2 || model.ty === 13
            property bool isForum: model.ty === 15
            property bool here: page.app && page.app.vinfo.channel === model.id && page.app.inVoice
            property variant members: model.vm.length ? JSON.parse(model.vm) : []
            height: 48 + (isVoice ? members.length * 34 + (members.length ? 4 : 0) : 0)

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 48
                visible: rowMa.pressed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: T.pressTop }
                    GradientStop { position: 1.0; color: T.pressBottom }
                }
            }
            Rectangle {
                visible: model.u && !model.mut
                x: -4; y: 19
                width: 8; height: 10; radius: 4; color: "#ffffff"
            }
            Image {
                id: ic
                x: T.pad + 4; y: 14
                source: "../icons/" + (row.isVoice ? "voicech" : row.isForum ? "forum" : model.ty === 5 ? "announce" : "hash") + ((model.u || row.here) ? "_on" : "") + ".png"
            }
            Text {
                anchors { left: ic.right; leftMargin: 10; right: tail.left; rightMargin: 6 }
                y: 13
                text: model.n
                elide: Text.ElideRight
                color: row.here ? T.green : (model.mut ? T.text3 : (model.u || model.m > 0 ? "#ffffff" : "#a0a4aa"))
                font.pixelSize: T.fs_body + 1
                font.bold: (model.u && !model.mut) || model.m > 0 || row.here
            }
            Row {
                id: tail
                anchors { right: parent.right; rightMargin: T.pad }
                y: 14
                spacing: 6
                Image { visible: model.ro && !row.isVoice && !row.isForum; source: "../icons/lock.png"; anchors.verticalCenter: parent.verticalCenter }
                // aktive Threads: Symbol + Zahl (gedrückt halten öffnet die Liste)
                Row {
                    visible: model.th > 0 && !row.isVoice
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Image { source: "../icons/thread.png"; width: 16; height: 16; smooth: true; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: model.th; color: T.text3; font.pixelSize: T.fs_tiny; anchors.verticalCenter: parent.verticalCenter }
                }
                Image { visible: row.isVoice && !model.can; source: "../icons/lock.png"; anchors.verticalCenter: parent.verticalCenter }
                Badge { count: model.m; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea {
                id: rowMa
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 48
                onPressAndHold: {
                    if (row.isVoice) return;
                    var id = model.id, n = model.n, forum = row.isForum, mut = model.mut, a = page.app, g = page.guildId;
                    var opts = [forum ? "Beiträge" : "Threads", forum ? "Neuer Beitrag" : "Neuer Thread", "Angeheftete Nachrichten", mut ? "Stummschaltung aufheben" : "Stummschalten"];
                    a.choose("#" + n, "", opts, function(i) {
                        if (i === 0) a.openThreads(id, g, n, forum);
                        else if (i === 1) a.newThread(id, g, n, forum);
                        else if (i === 2) a.openMsgList("pins", id, g, "#" + n);
                        else if (i === 3) Api.call("mute", { ch: id, v: !mut }, function(ok, d, err) { a.toast(ok ? (mut ? "Stummschaltung aufgehoben" : "Stummgeschaltet") : err); if (ok) page.load(); });
                    });
                }
                onClicked: {
                    var id = model.id, n = model.n, voiceCh = row.isVoice, forum = row.isForum, can = model.can;
                    page.app.later(function() {
                        if (forum) { page.app.openThreads(id, page.guildId, n, true); return; }
                        if (voiceCh) { if (!can) page.app.toast("Kein Zutritt zu diesem Sprachkanal"); else page.app.joinVoice(id, n, page.title); return; }
                        page.app.openChat(id, page.guildId, n);
                    });
                }
            }

            // Leute im Sprachkanal
            Column {
                visible: row.isVoice && row.members.length > 0
                x: T.pad + 34
                y: 46
                width: parent.width - x - T.pad
                Repeater {
                    model: row.members.length
                    Item {
                        property variant p: row.members[index]
                        property bool talking: page.app && page.app.speakVersion >= 0 && page.app.speakingMap[p.id] === true
                        width: parent.width
                        height: 34
                        Avatar { id: mav; anchors.verticalCenter: parent.verticalCenter; size: 24; key: p.av; name: p.n; ring: parent.talking }
                        Text {
                            anchors { left: mav.right; leftMargin: 10; right: icons2.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            text: p.n
                            elide: Text.ElideRight
                            color: parent.talking ? "#ffffff" : "#b5bac1"
                            font.pixelSize: T.fs_small + 1
                        }
                        Row {
                            id: icons2
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 4
                            Rectangle { visible: !!p.live; width: 34; height: 16; radius: 4; color: T.red; Text { anchors.centerIn: parent; text: "LIVE"; color: "white"; font.pixelSize: 9; font.bold: true } }
                            Image { visible: !!p.mute && !p.deaf; source: "../icons/mic_small_off.png" }
                            Image { visible: !!p.deaf; source: "../icons/headset_small_off.png" }
                        }
                    }
                }
            }
            Rectangle { anchors { left: parent.left; leftMargin: T.pad + 34; right: parent.right; bottom: parent.bottom } height: 1; color: "#1a1a1a" }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: list.count === 0
        busy: page.loading
        title: page.loading ? "" : "Keine sichtbaren Kanäle"
    }
}
