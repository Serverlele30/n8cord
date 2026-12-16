import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/api.js" as Api

// Reiter „Server“: alle Server in der Reihenfolge wie im Discord-Client
Item {
    id: page
    property variant app: null
    property alias model: list.model
    property string title: "Server"
    property string subtitle: list.count ? list.count + " Server" : ""
    property bool busy: false
    property variant icons: ["refresh"]

    function action(i) { if (i === 0 && app) app.loadHome(); }
    function loaded() { }
    function guildMenu(id, n, mut) {
        var a = app;
        a.choose(n, "", ["Alles als gelesen markieren", mut ? "Stummschaltung aufheben" : "Server stummschalten"], function(i) {
            if (i === 0) Api.call("readall", { g: id }, function(ok, d, err) { a.toast(ok ? "Gelesen (" + d.n + " Kanäle)" : err); });
            else if (i === 1) Api.call("mute", { g: id, v: !mut }, function(ok, d, err) { a.toast(ok ? (mut ? "Stummschaltung aufgehoben" : "Stummgeschaltet") : err); });
        });
    }

    ListView {
        id: list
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
            // Ungelesen-Pille links wie im Discord-Client
            Rectangle {
                visible: model.u && !model.mut
                x: -4; anchors.verticalCenter: parent.verticalCenter
                width: 8; height: 10; radius: 4; color: "#ffffff"
            }
            Avatar { id: av; x: T.pad; anchors.verticalCenter: parent.verticalCenter; size: 44; key: model.ic; name: model.n; square: true }
            Text {
                anchors { left: av.right; leftMargin: 12; right: badge.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                text: model.n
                elide: Text.ElideRight
                color: model.mut ? T.text3 : (model.u || model.m > 0 ? "#ffffff" : "#c8c8c8")
                font.pixelSize: T.fs_body + 1
                font.bold: (model.u && !model.mut) || model.m > 0
            }
            Badge { id: badge; anchors { right: chev.left; rightMargin: 6; verticalCenter: parent.verticalCenter } count: model.m }
            Image { id: chev; anchors { right: parent.right; rightMargin: T.pad; verticalCenter: parent.verticalCenter } source: "../icons/chevron.png" }
            Rectangle { anchors { left: av.right; leftMargin: 12; right: parent.right; bottom: parent.bottom } height: 1; color: T.separator }
            MouseArea {
                id: rowMa
                anchors.fill: parent
                onClicked: { var id = model.id, n = model.n; page.app.later(function() { page.app.openGuild(id, n); }); }
                onPressAndHold: page.guildMenu(model.id, model.n, model.mut)
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: list.count === 0
        title: !link.online ? "Keine Verbindung zum Server" : (page.app && page.app.loginState === 1 ? "Noch keine Server" : "")
        text: !link.online ? link.status : ""
    }
}
