import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api

// Liste von Nachrichten aus verschiedenen Kanälen: angeheftet, Erwähnungen, Suchergebnisse.
// Antippen öffnet den Kanal.
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string mode: "pins"        // pins | mentions | search
    property string channelId: ""
    property string guildId: ""
    property string chName: ""
    property string query: ""
    property string title: mode === "pins" ? "Angeheftet" : mode === "mentions" ? "Erwähnungen" : "Suche"
    property string subtitle: loading ? "lade …" : (mode === "search" ? "„" + query + "“ · " + total + " Treffer" : (mode === "pins" ? chName : (list.count ? list.count + " Nachrichten" : "")))
    property bool busy: loading
    property bool loading: false
    property int total: 0
    property variant icons: ["refresh"]
    property variant owner: ({ alive: true })

    function start() { load(false); }
    function action(i) { if (i === 0) load(false); }
    function cleanup() { owner.alive = false; }

    function load(more) {
        if (loading) return;
        loading = true;
        var m = mode === "pins" ? "pins" : mode === "mentions" ? "mentions" : "search";
        var args = mode === "pins" ? { ch: channelId } : mode === "mentions" ? { before: more && mModel.count ? mModel.get(mModel.count - 1).id : "" }
                                                         : { ch: channelId, g: guildId, q: query, off: more ? mModel.count : 0 };
        Api.call(m, args, function(ok, d, err) {
            loading = false;
            if (!ok) { page.app.toast(err); return; }
            if (!more) mModel.clear();
            page.total = d.total || d.list.length;
            for (var i = 0; i < d.list.length; i++) {
                var x = d.list[i];
                mModel.append({ id: x.id, ch: x.ch, g: x.g || page.guildId, cn: x.cn || "", gn: x.gn || "", an: x.a.n, av: x.a.av, t: x.t,
                                h: x.h || (x.at ? "[Anhang]" : x.em ? "[Einbettung]" : ""), att: x.at ? x.at.length : 0 });
            }
        }, owner);
    }
    function openRow(r) {
        var x = mModel.get(r), a = app, name = x.cn.replace(/^#/, "");
        a.later(function() { a.openChat(x.ch, x.g, name.length ? name : page.chName); });
    }

    ListModel { id: mModel }

    EmptyState {
        anchors.centerIn: parent
        visible: !page.loading && list.count === 0
        title: page.mode === "pins" ? "Nichts angeheftet" : page.mode === "mentions" ? "Keine Erwähnungen" : "Nichts gefunden"
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: mModel
        cacheBuffer: 400
        footer: Item {
            width: list.width; height: moreBtn.visible ? 64 : 10
            BelleButton {
                id: moreBtn
                anchors.centerIn: parent
                visible: page.mode !== "pins" && list.count > 0 && (page.mode === "mentions" ? list.count % 25 === 0 : list.count < page.total)
                label: page.loading ? "lade …" : "Mehr laden"
                onClicked: page.load(true)
            }
        }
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
            Avatar { id: av; x: T.pad; y: 10; size: 36; key: model.av; name: model.an }
            Column {
                id: col
                anchors { left: av.right; leftMargin: 10; right: parent.right; rightMargin: T.pad }
                y: 8
                spacing: 2
                Text {
                    visible: page.mode !== "pins"
                    width: parent.width
                    text: model.cn + (model.gn ? "  ·  " + model.gn : "")
                    color: T.listHeadText; font.pixelSize: T.fs_tiny; elide: Text.ElideRight
                }
                Row {
                    spacing: 6
                    Text { text: model.an; color: "white"; font.pixelSize: T.fs_small + 1; font.bold: true }
                    Text { text: U.fullWhen(model.t); color: T.text3; font.pixelSize: T.fs_tiny; anchors.baseline: parent.children[0].baseline }
                }
                Text {
                    width: parent.width
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    maximumLineCount: 6
                    text: U.html(model.h)
                    color: T.text; font.pixelSize: T.fs_small + 1
                }
            }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            MouseArea { id: rowMa; anchors.fill: parent; onClicked: page.openRow(index) }
        }
    }
}
