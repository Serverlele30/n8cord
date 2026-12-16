import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api

// Threads eines Kanals bzw. Beiträge eines Forums, neueste zuerst. Antippen öffnet den Chat.
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string channelId: ""
    property string guildId: ""
    property string chName: ""
    property bool forum: false
    property string title: forum ? chName : "Threads"
    property string subtitle: loading ? "lade …" : (forum ? (list.count ? list.count + (more ? "+" : "") + " Beiträge" : "Forum") : "#" + chName)
    property bool busy: loading
    property bool loading: false
    property bool more: false
    property variant icons: ["plus", "refresh"]
    property variant owner: ({ alive: true })

    function start() { load(false); }
    function action(i) {
        if (i === 0) { var a = app, ch = channelId, g = guildId, n = chName, f = forum; a.later(function() { a.newThread(ch, g, n, f); }); }
        else load(false);
    }
    function cleanup() { owner.alive = false; }
    function shown() { }
    function hidden() { }

    function load(next) {
        if (!channelId || loading) return;
        loading = true;
        Api.call("threads", { ch: channelId, off: next ? thModel.count : 0 }, function(ok, d, err) {
            loading = false;
            if (!ok) { if (page.app) page.app.toast("Threads: " + err); return; }
            if (d.n) page.chName = d.n;
            page.forum = !!d.forum;
            page.more = !!d.more;
            if (!next) thModel.clear();
            for (var i = 0; i < d.list.length; i++) {
                var t = d.list[i];
                thModel.append({ id: t.id, n: t.n, cnt: t.cnt || 0, t: t.t || 0, arch: !!t.arch, lock: !!t.lock,
                                 by: t.by || "", u: !!t.u, m: t.m || 0, x: t.x || "" });
            }
        }, owner);
    }

    ListModel { id: thModel }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: thModel
        cacheBuffer: 400
        delegate: Item {
            width: list.width
            height: col.height + 20
            Rectangle {
                anchors.fill: parent
                visible: rowMa.pressed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: T.pressTop }
                    GradientStop { position: 1.0; color: T.pressBottom }
                }
            }
            Image {
                id: ic
                x: T.pad; y: 12
                source: "../icons/" + (page.forum ? "forum" : "thread") + (model.u ? "_on" : "") + ".png"
            }
            Column {
                id: col
                anchors { left: ic.right; leftMargin: 10; right: side.left; rightMargin: 8 }
                y: 10
                spacing: 2
                Text {
                    width: parent.width
                    text: model.n
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: model.u || model.m > 0 ? "#ffffff" : (model.arch ? T.text3 : "#d0d0d0")
                    font.pixelSize: T.fs_body
                    font.bold: model.u || model.m > 0
                }
                Text {
                    visible: model.x.length > 0
                    width: parent.width
                    text: model.x
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: T.text2
                    font.pixelSize: T.fs_tiny + 1
                }
                Text {
                    width: parent.width
                    text: (model.by.length ? model.by + " · " : "") + model.cnt + (model.cnt === 1 ? " Nachricht" : " Nachrichten")
                          + (model.lock ? " · gesperrt" : (model.arch ? " · archiviert" : ""))
                    elide: Text.ElideRight
                    color: T.text3
                    font.pixelSize: T.fs_tiny
                }
            }
            Column {
                id: side
                anchors { right: parent.right; rightMargin: T.pad }
                y: 12
                spacing: 4
                Text { anchors.right: parent.right; text: model.t ? U.shortWhen(model.t) : ""; color: T.text3; font.pixelSize: T.fs_tiny }
                Badge { anchors.right: parent.right; count: model.m; dot: model.u && model.m === 0 }
            }
            Rectangle { anchors { left: ic.right; leftMargin: 10; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            MouseArea {
                id: rowMa
                anchors.fill: parent
                onClicked: {
                    var id = model.id, n = model.n, row = index;
                    page.app.later(function() {
                        thModel.setProperty(row, "u", false);
                        page.app.openThread(id, page.guildId, n, page.channelId, page.chName);
                    });
                }
            }
        }
        footer: Item {
            width: list.width
            height: page.more ? 56 : 0
            visible: page.more
            BelleButton {
                anchors.centerIn: parent
                width: 200
                label: page.loading ? "lade …" : "Ältere laden"
                onClicked: page.load(true)
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: thModel.count === 0
        busy: page.loading
        title: page.loading ? "" : (page.forum ? "Keine Beiträge" : "Keine Threads")
        text: page.loading ? "" : "In diesem Kanal gibt es nichts zu sehen."
    }
}
