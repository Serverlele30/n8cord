import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api

// Reiter „Direkt“: Direktnachrichten und Gruppen, neueste oben
Item {
    id: page
    property variant app: null
    property alias model: list.model
    property string title: "Direktnachrichten"
    property string subtitle: app && app.me && app.me.n ? app.me.n + " · " + U.statusName(app.me.status) : ""
    property bool busy: false
    property variant icons: searching ? ["close"] : ["search", "friends", "at"]
    property bool searching: false
    property variant owner: ({ alive: true })

    function action(i) {
        if (searching) { stopSearch(); return; }
        if (i === 0) startSearch();
        else if (i === 1 && app) app.openFriends();
        else if (i === 2 && app) app.openMsgList("mentions");
    }
    function startSearch() {
        searching = true;
        query.text = "";
        resModel.clear();
        focusTimer.start();        // Tastatur erst, wenn das Feld steht
    }
    function stopSearch() {
        if (query.closeSoftwareInputPanel) query.closeSoftwareInputPanel();
        query.focus = false;
        searching = false;
        query.text = "";
        resModel.clear();
    }
    function hidden() { if (searching) stopSearch(); }
    function runSearch() {
        var q = query.text.replace(/^\s+|\s+$/g, "");
        owner.alive = false;
        owner = { alive: true };
        if (q.length < 1) { resModel.clear(); return; }
        Api.call("find", { q: q }, function(ok, d, err) {
            resModel.clear();
            if (!ok) return;
            for (var i = 0; i < d.list.length; i++) {
                var x = d.list[i];
                resModel.append({ k: x.k, id: x.id, g: x.g || "", n: x.n, sub: x.sub || "", av: x.av || "", u: !!x.u });
            }
            // Benutzername ohne Leerzeichen: Freundschaftsanfrage anbieten
            if (/^@?[a-z0-9_.]{2,32}$/i.test(q)) resModel.append({ k: "add", id: q.replace(/^@/, ""), g: "", n: "Als Freund hinzufügen: @" + q.replace(/^@/, "").toLowerCase(), sub: "Freundschaftsanfrage senden", av: "", u: false });
        }, owner);
    }
    function openResult(k, id, g, n) {
        if (k === "add") {
            Api.call("friend.add", { name: id }, function(ok, d, err) {
                if (!ok) { page.app.toast("Anfrage ging nicht: " + err); return; }
                page.app.toast("Freundschaftsanfrage an @" + id + " gesendet");
                page.stopSearch();
            });
            return;
        }
        if (k === "friend") {
            Api.call("dm.open", { u: id }, function(ok, d, err) {
                if (!ok) { page.app.toast("Unterhaltung ging nicht: " + err); return; }
                page.stopSearch();
                page.app.openChat(d.id, "", d.n);
            });
            return;
        }
        stopSearch();
        app.openChat(id, g, n);
    }
    Timer { id: focusTimer; interval: 300; onTriggered: { query.forceActiveFocus(); if (query.openSoftwareInputPanel) query.openSoftwareInputPanel(); } }
    Timer { id: searchTimer; interval: 350; onTriggered: page.runSearch() }
    function loaded() { }
    // neue Nachricht: Unterhaltung nach oben schieben
    function bump(ch) {
        var m = list.model;
        for (var i = 0; i < m.count; i++) {
            if (m.get(i).id === ch) {
                m.setProperty(i, "t", new Date().getTime());
                if (i > 0) m.move(i, 0, 1);
                return;
            }
        }
    }

    // Suchfeld (bleibt immer bestehen, wird nur ein- und ausgeblendet – N8-Regel)
    Rectangle {
        id: searchBar
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: page.searching ? 52 : 0
        visible: height > 0
        color: "#141414"
        Rectangle {
            anchors { fill: parent; margins: 8 }
            radius: 6
            color: T.field
            border.width: 2
            border.color: query.activeFocus ? T.accent : "#9a9a9a"
            Image { id: lupe; anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter } source: "../icons/search.png"; width: 18; height: 18; smooth: true; opacity: 0.5 }
            TextInput {
                id: query
                anchors { left: lupe.right; leftMargin: 8; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                color: T.fieldText
                font.pixelSize: T.fs_body
                onTextChanged: if (page.searching) searchTimer.restart()
            }
            Text {
                anchors { left: query.left; verticalCenter: parent.verticalCenter }
                visible: query.text === ""
                text: "Personen, DMs und Kanäle suchen"
                color: T.fieldHint
                font.pixelSize: T.fs_body
            }
            MouseArea { anchors.fill: parent; visible: !query.activeFocus; onClicked: focusTimer.start() }
        }
    }

    ListModel { id: resModel }

    ListView {
        id: results
        anchors { left: parent.left; right: parent.right; top: searchBar.bottom; bottom: parent.bottom }
        visible: page.searching
        clip: true
        model: resModel
        onMovementStarted: { if (query.closeSoftwareInputPanel) query.closeSoftwareInputPanel(); }
        delegate: Item {
            width: results.width
            height: 56
            Rectangle {
                anchors.fill: parent
                visible: resMa.pressed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: T.pressTop }
                    GradientStop { position: 1.0; color: T.pressBottom }
                }
            }
            Avatar { id: rav; visible: model.k !== "ch" && model.k !== "add"; x: T.pad; anchors.verticalCenter: parent.verticalCenter; size: 36; key: model.av; name: model.n }
            Image { visible: model.k === "ch" || model.k === "add"; anchors.centerIn: rav; source: model.k === "add" ? "../icons/friends.png" : "../icons/hash" + (model.u ? "_on" : "") + ".png" }
            Column {
                anchors { left: rav.right; leftMargin: 12; right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                Text { width: parent.width; text: model.n; elide: Text.ElideRight; color: model.u ? "#ffffff" : "#d0d0d0"; font.pixelSize: T.fs_body; font.bold: model.u }
                Text { width: parent.width; text: model.sub; elide: Text.ElideRight; color: T.text3; font.pixelSize: T.fs_tiny + 1 }
            }
            Rectangle { anchors { left: rav.right; leftMargin: 12; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            MouseArea {
                id: resMa
                anchors.fill: parent
                onClicked: { var k = model.k, id = model.id, g = model.g, n = model.n; page.app.later(function() { page.openResult(k, id, g, n); }); }
            }
        }
    }
    Text {
        anchors { horizontalCenter: parent.horizontalCenter; top: searchBar.bottom; topMargin: 40 }
        visible: page.searching && resModel.count === 0 && query.text.length > 0
        text: "Nichts gefunden"
        color: T.text3
        font.pixelSize: T.fs_small
    }

    ListView {
        id: list
        visible: !page.searching
        anchors.fill: parent
        clip: true
        cacheBuffer: 400
        delegate: Item {
            width: list.width
            height: 64
            Rectangle {
                anchors.fill: parent
                visible: rowMa.pressed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: T.pressTop }
                    GradientStop { position: 1.0; color: T.pressBottom }
                }
            }
            Avatar { id: av; x: T.pad; anchors.verticalCenter: parent.verticalCenter; size: 44; key: model.av; name: model.n; status: model.grp ? "" : model.ps }
            Column {
                anchors { left: av.right; leftMargin: 12; right: side.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Text {
                    width: parent.width
                    text: model.n
                    elide: Text.ElideRight
                    color: model.u || model.m > 0 ? "#ffffff" : "#d0d0d0"
                    font.pixelSize: T.fs_body + 1
                    font.bold: model.u || model.m > 0
                }
                Text {
                    width: parent.width
                    text: (model.grp ? "Gruppe" : "Direktnachricht") + (model.mut ? " · stumm" : "")
                    color: T.text3
                    font.pixelSize: T.fs_tiny + 1
                    elide: Text.ElideRight
                }
            }
            Column {
                id: side
                anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                spacing: 4
                Text { anchors.right: parent.right; text: U.shortWhen(model.t); color: model.m > 0 ? T.text : T.text3; font.pixelSize: T.fs_tiny }
                Badge { anchors.right: parent.right; count: model.m; dot: model.u && model.m === 0 }
            }
            Rectangle { anchors { left: av.right; leftMargin: 12; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            MouseArea {
                id: rowMa
                anchors.fill: parent
                onClicked: { var id = model.id, n = model.n; page.app.later(function() { page.app.openChat(id, "", n); }); }
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: list.count === 0 && !page.searching
        busy: page.app && page.app.loginState === 1 && link.online && list.count === 0 && !page.app.gwUp
        title: !link.online ? "Keine Verbindung zum Server" : (page.app && page.app.loginState === 1 ? "Keine Direktnachrichten" : "")
        text: !link.online ? link.status : ""
    }
}
