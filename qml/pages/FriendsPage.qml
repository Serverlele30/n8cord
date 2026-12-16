import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api

// Freunde: offene Anfragen oben (annehmen/ablehnen), dann online, dann offline.
// Hinzufügen geht über die Suche (Lupe) auf der Direkt-Seite.
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string title: "Freunde"
    property string subtitle: loading ? "lade …" : online + " online · " + count + " gesamt"
    property bool busy: loading
    property bool loading: false
    property int online: 0
    property int count: 0
    property variant icons: ["refresh"]
    property variant owner: ({ alive: true })

    function start() { load(); }
    function action(i) { if (i === 0) load(); }
    function cleanup() { owner.alive = false; }
    function refresh() { load(); }

    function load() {
        loading = true;
        Api.call("friends", {}, function(ok, d, err) {
            loading = false;
            if (!ok) { page.app.toast(err); return; }
            fModel.clear();
            var onl = 0, n = 0;
            for (var i = 0; i < d.list.length; i++) {
                var f = d.list[i];
                var sec = f.ty === 3 ? "Anfragen an dich" : f.ty === 4 ? "Gesendete Anfragen" : f.ps === "offline" ? "Offline" : "Online";
                if (f.ty === 1) { n++; if (f.ps !== "offline") onl++; }
                fModel.append({ id: f.id, n: f.n, u: f.u, av: f.av, ps: f.ty === 1 ? f.ps : "", cs: f.cs || "", ty: f.ty, sec: sec });
            }
            page.online = onl; page.count = n;
        }, owner);
    }
    function act(id, m) {
        Api.call(m, { u: id }, function(ok, d, err) {
            if (!ok) { page.app.toast(err); return; }
            page.load();
        }, owner);
    }
    function openRow(r) {
        var x = fModel.get(r), a = app;
        a.later(function() { a.openProfile(x.id, "", x.n); });
    }

    ListModel { id: fModel }

    EmptyState {
        anchors.centerIn: parent
        visible: !page.loading && list.count === 0
        title: "Noch keine Freunde"
        text: "Freunde hinzufügen: auf „Direkt“ die Lupe antippen und den Benutzernamen eingeben."
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        model: fModel
        section.property: "sec"
        section.delegate: ListHeading { width: list.width; text: section }
        delegate: Item {
            width: list.width
            height: 60
            Rectangle {
                anchors.fill: parent
                visible: rowMa.pressed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: T.pressTop }
                    GradientStop { position: 1.0; color: T.pressBottom }
                }
            }
            Avatar { id: av; x: T.pad; anchors.verticalCenter: parent.verticalCenter; size: 40; key: model.av; name: model.n; status: model.ps }
            Column {
                anchors { left: av.right; leftMargin: 12; right: btns.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                Text { width: parent.width; text: model.n; color: model.ps === "offline" ? T.text2 : "white"; font.pixelSize: T.fs_body; elide: Text.ElideRight }
                Text { width: parent.width; text: model.cs.length ? model.cs : (model.ty === 1 ? U.statusName(model.ps) : "@" + model.u); color: T.text3; font.pixelSize: T.fs_tiny + 1; elide: Text.ElideRight }
            }
            MouseArea { id: rowMa; anchors.fill: parent; onClicked: page.openRow(index) }
            Row {
                id: btns
                anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter }
                spacing: 6
                BelleButton { visible: model.ty === 3; width: 54; height: 38; label: "Ja"; accent: T.green; onClicked: page.act(model.id, "friend.accept") }
                BelleButton { visible: model.ty === 3 || model.ty === 4; width: 54; height: 38; icon: "close"; onClicked: page.act(model.id, "friend.remove") }
            }
            Rectangle { anchors { left: av.right; leftMargin: 12; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
        }
    }
}
