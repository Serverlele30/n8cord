import QtQuick 1.1
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api
import "../js/emoji.js" as E
import "../js/store.js" as Store

// Emoji-Auswahl unter dem Eingabefeld: Zuletzt benutzt, Emojis des Servers, Unicode-Gruppen.
// Bleibt dauerhaft in der Chat-Seite (wird nie gelöscht).
Rectangle {
    id: panel
    property string guildId: ""
    property bool open: false
    property bool loading: false
    property int cat: 0               // 0 = zuletzt, 1 = Server, ab 2 = Unicode-Gruppen
    property variant owner: ({ alive: true })
    signal picked(variant item)

    color: "#111214"
    height: open ? 236 : 0
    visible: height > 0
    clip: true

    function show(g) {
        if (guildId !== g) { guildId = g; owner.alive = false; owner = { alive: true }; }
        open = true;
        load();
    }
    function hide() { open = false; }

    function load() {
        var needUni = !E.cats;
        var g = guildId;
        if (!needUni && (!g || E.custom[g] !== undefined)) { fillTabs(); return; }
        loading = true;
        Api.call("emojis", { uni: needUni, g: g || null }, function(ok, d, err) {
            panel.loading = false;
            if (!ok) { console.log("Emojis: " + err); return; }
            if (d.cats) E.setCats(d.cats);
            if (g) { var c = E.custom; c[g] = d.custom || []; E.custom = c; }
            panel.fillTabs();
        }, owner);
    }

    function recent() { var r = Store.get("emojiRecent"); return r ? r : []; }
    function remember(item) {
        var r = recent(), out = [item];
        for (var i = 0; i < r.length && out.length < 40; i++) if (r[i].r !== item.r) out.push(r[i]);
        Store.set("emojiRecent", out);
    }

    function fillTabs() {
        tabModel.clear();
        var r = recent();
        tabModel.append({ k: "", icon: "clock", n: "Zuletzt" });
        var cu = guildId && E.custom[guildId] ? E.custom[guildId] : [];
        tabModel.append({ k: cu.length ? "c:" + cu[0].id : "", icon: cu.length ? "" : "-", n: "Server" });
        if (E.cats) for (var i = 0; i < E.cats.length; i++) tabModel.append({ k: "e:" + E.cats[i].k[0], icon: "", n: E.cats[i].n });
        if (cat === 1 && !cu.length) cat = 0;
        if (cat === 0 && !r.length) cat = cu.length ? 1 : 2;
        fillGrid();
    }

    function fillGrid() {
        grid.contentY = 0;
        gridModel.clear();
        var i;
        if (cat === 0) {
            var r = recent();
            for (i = 0; i < r.length; i++) gridModel.append(r[i]);
        } else if (cat === 1) {
            var cu = guildId && E.custom[guildId] ? E.custom[guildId] : [];
            for (i = 0; i < cu.length; i++) { var x = E.cust(cu[i]); gridModel.append({ c: x.c, r: x.r, k: x.k, n: x.n, tok: x.tok }); }
        } else if (E.cats && E.cats[cat - 2]) {
            var g = E.cats[cat - 2];
            for (i = 0; i < g.e.length; i++) gridModel.append({ c: g.e[i], r: g.e[i], k: "e:" + g.k[i], n: g.w[i], tok: "" });
        }
    }

    function choose(row) {
        var m = gridModel.get(row);
        var item = { c: m.c, r: m.r, k: m.k, n: m.n, tok: m.tok ? m.tok : "" };
        remember(item);
        picked(item);
    }

    ListModel { id: tabModel }
    ListModel { id: gridModel }

    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: T.barLine }

    // Gruppen-Leiste
    ListView {
        id: tabs
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1 }
        height: 40
        orientation: ListView.Horizontal
        model: tabModel
        clip: true
        delegate: Item {
            width: model.icon === "-" ? 0 : 44
            height: 40
            visible: width > 0
            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                radius: 6
                color: panel.cat === index ? "#2f3136" : "transparent"
            }
            Image { anchors.centerIn: parent; visible: model.icon === "clock"; source: "../icons/clock.png" }
            Image {
                anchors.centerIn: parent
                visible: model.k.length > 0
                width: 24; height: 24
                sourceSize.width: 24; sourceSize.height: 24
                source: model.k.length ? U.imgUrl(model.k, 24, 24) : ""
                asynchronous: true
            }
            MouseArea { anchors.fill: parent; onClicked: { var i = index; panel.cat = i; tabTimer.start(); } }
        }
    }
    Timer { id: tabTimer; interval: 1; onTriggered: panel.fillGrid() }

    Text {
        id: catName
        anchors { left: parent.left; leftMargin: T.pad; top: tabs.bottom }
        height: 18
        text: tabModel.count > panel.cat ? tabModel.get(panel.cat).n : ""
        color: T.text3
        font.pixelSize: T.fs_tiny
    }

    GridView {
        id: grid
        anchors { left: parent.left; right: parent.right; top: catName.bottom; bottom: parent.bottom; leftMargin: 2 }
        clip: true
        model: gridModel
        cellWidth: Math.floor((width - 2) / 9)
        cellHeight: 40
        cacheBuffer: 120
        delegate: Item {
            width: grid.cellWidth
            height: grid.cellHeight
            Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 6; color: "#3a3d44"; visible: cellMa.pressed }
            Image {
                anchors.centerIn: parent
                width: 28; height: 28
                sourceSize.width: 28; sourceSize.height: 28
                source: U.imgUrl(model.k, 28, 28)
                asynchronous: true
            }
            MouseArea { id: cellMa; anchors.fill: parent; onClicked: panel.choose(index) }
        }
    }

    Text {
        anchors.centerIn: grid
        visible: gridModel.count === 0
        text: panel.loading ? "Lade Emojis …" : (panel.cat === 0 ? "Noch keine benutzt" : "Keine Emojis")
        color: T.text3
        font.pixelSize: T.fs_small
    }
}
