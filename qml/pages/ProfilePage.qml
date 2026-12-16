import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U
import "../js/api.js" as Api

// Profil eines Nutzers: Bild, Status, Über mich, Rollen, gemeinsame Server, Knöpfe.
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string userId: ""
    property string guildId: ""
    property string name: ""
    property string title: p.n ? p.n : (name.length ? name : "Profil")
    property string subtitle: loading ? "lade …" : (p.u ? "@" + p.u : "")
    property bool busy: loading
    property bool loading: false
    property variant icons: []
    property variant p: ({})
    property variant owner: ({ alive: true })

    function start() { load(); }
    function action(i) { }
    function cleanup() { owner.alive = false; }

    function load() {
        loading = true;
        Api.call("profile", { u: userId, g: guildId }, function(ok, d, err) {
            loading = false;
            if (!ok) { page.app.toast("Profil: " + err); return; }
            page.p = d;
        }, owner);
    }
    function relText(r) { return r === 1 ? "Freund" : r === 3 ? "Möchte dein Freund sein" : r === 4 ? "Anfrage gesendet" : ""; }
    function message() {
        var d = p, a = app;
        if (d.dm) { a.later(function() { a.openChat(d.dm, "", d.n); }); return; }
        Api.call("dm.open", { u: userId }, function(ok, r, err) {
            if (!ok) { a.toast("Unterhaltung ging nicht: " + err); return; }
            a.later(function() { a.openChat(r.id, "", r.n || d.n); });
        });
    }
    function friend(act) {
        var m = act === "add" ? "friend.add" : act === "accept" ? "friend.accept" : "friend.remove";
        var args = act === "add" ? { name: p.u } : { u: userId };
        Api.call(m, args, function(ok, d, err) {
            if (!ok) { page.app.toast(err); return; }
            page.app.toast(act === "add" ? "Anfrage gesendet" : act === "accept" ? "Jetzt befreundet" : "Erledigt");
            page.load();
        }, owner);
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.height + 30
        clip: true
        Column {
            id: col
            width: parent.width
            spacing: 0
            // Banner in Akzentfarbe, darauf das Bild
            Rectangle {
                width: parent.width; height: 70
                color: page.p.bc ? page.p.bc : T.blurple
            }
            Item {
                width: parent.width; height: 58
                Rectangle {
                    x: T.pad - 4; y: -44
                    width: 96; height: 96; radius: 48; smooth: true
                    color: "#000000"
                    Avatar { anchors.centerIn: parent; size: 86; key: page.p.av ? page.p.av : ""; name: page.title; status: page.p.ps ? page.p.ps : "" }
                }
            }
            Column {
                x: T.pad; width: parent.width - 2 * T.pad
                spacing: 4
                Text { width: parent.width; text: page.title; color: "white"; font.pixelSize: 22; font.bold: true; elide: Text.ElideRight }
                Text { width: parent.width; text: (page.p.u ? "@" + page.p.u : "") + (page.p.pr ? "  ·  " + page.p.pr : "") + (page.p.bot ? "  ·  BOT" : ""); color: T.text2; font.pixelSize: T.fs_small; elide: Text.ElideRight }
                Text { visible: !!page.p.ps; text: U.statusName(page.p.ps) + (page.p.cs ? "  ·  " + page.p.cs : ""); color: T.text2; font.pixelSize: T.fs_small; width: parent.width; wrapMode: Text.Wrap }
                Text { visible: !!page.p.rel; text: page.relText(page.p.rel); color: T.link; font.pixelSize: T.fs_small }
            }
            Item { width: 1; height: 14 }
            // Knöpfe
            Row {
                x: T.pad
                spacing: 8
                visible: !page.p.me && !page.loading && !!page.p.id
                BelleButton { label: "Nachricht"; accent: T.blurple; onClicked: page.message() }
                BelleButton { visible: !page.p.bot && (page.p.rel === 0 || page.p.rel === undefined); label: "Freund +"; onClicked: page.friend("add") }
                BelleButton { visible: page.p.rel === 3; label: "Annehmen"; accent: T.green; onClicked: page.friend("accept") }
                BelleButton { visible: page.p.rel === 3 || page.p.rel === 4; label: page.p.rel === 3 ? "Ablehnen" : "Zurückziehen"; onClicked: page.friend("remove") }
                BelleButton { visible: page.p.rel === 1; label: "Entfreunden"; onClicked: page.app.choose("Freundschaft beenden?", page.title, ["Entfernen"], function(i) { if (i === 0) page.friend("remove"); }) }
            }
            Item { width: 1; height: 10 }
            ListHeading { visible: !!page.p.bio; text: "Über mich" }
            Text {
                visible: !!page.p.bio
                x: T.pad; width: parent.width - 2 * T.pad
                textFormat: Text.RichText; wrapMode: Text.Wrap
                text: page.p.bio ? U.html(page.p.bio) : ""
                color: T.text; font.pixelSize: T.fs_small + 1
                onLinkActivated: appHelper.openUrl(link)
            }
            Item { visible: !!page.p.bio; width: 1; height: 10 }
            ListHeading { visible: !!(page.p.roles && page.p.roles.length > 0); text: "Rollen" }
            Flow {
                visible: !!(page.p.roles && page.p.roles.length > 0)
                x: T.pad; width: parent.width - 2 * T.pad
                spacing: 6
                Repeater {
                    model: page.p.roles ? page.p.roles.length : 0
                    Rectangle {
                        width: rl.width + 26; height: 26; radius: 13; smooth: true
                        color: "#232428"
                        Rectangle { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; smooth: true; color: page.p.roles[index].c }
                        Text { id: rl; x: 22; anchors.verticalCenter: parent.verticalCenter; text: page.p.roles[index].n; color: T.text; font.pixelSize: T.fs_tiny + 1 }
                    }
                }
            }
            Item { visible: !!(page.p.roles && page.p.roles.length > 0); width: 1; height: 10 }
            ListHeading { text: "Mitglied seit" ; visible: !!page.p.since }
            Text {
                visible: !!page.p.since
                x: T.pad; width: parent.width - 2 * T.pad
                text: "Discord: " + U.dateOf(page.p.since) + (page.p.joined ? "\nDieser Server: " + U.dateOf(page.p.joined) : "")
                color: T.text2; font.pixelSize: T.fs_small; lineHeight: 1.2
            }
            Item { width: 1; height: 10 }
            ListHeading { visible: !!(page.p.mg && page.p.mg.length > 0); text: "Gemeinsame Server" }
            Text {
                visible: !!(page.p.mg && page.p.mg.length > 0)
                x: T.pad; width: parent.width - 2 * T.pad
                wrapMode: Text.Wrap
                text: page.p.mg ? page.p.mg.join(", ") : ""
                color: T.text2; font.pixelSize: T.fs_small
            }
        }
    }
}
