import QtQuick 1.1
import "../js/theme.js" as T
import "../js/util.js" as U

// Eine Nachricht im Chat. Rollen aus dem ListModel der Chat-Seite:
// mid, aid, an, av, bot, t, h, ed, me, mn, sys, rpn, rpx, atts, embs, stks, rxs, compact, dayHead, pending
Item {
    id: msg
    property variant page: null
    property int row: index          // Zeile in der Liste (index in den Repeatern ist ein anderer)
    width: ListView.view ? ListView.view.width : 360
    height: col.height + (compact ? 2 : 8)

    property int textLeft: 58
    property int contentW: width - textLeft - 10
    property variant attList: atts.length ? JSON.parse(atts) : []
    property variant embList: embs.length ? JSON.parse(embs) : []
    property variant stkList: stks.length ? JSON.parse(stks) : []
    property variant rxList: rxs.length ? JSON.parse(rxs) : []

    // Untergrund: Erwähnung (gelb hinterlegt), Druck-Markierung
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: dayRow.visible ? dayRow.height : 0
        color: ma.pressed ? "#1b3a57" : (mn ? T.mentionBg : "transparent")
    }
    Rectangle {
        visible: mn
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; topMargin: dayRow.visible ? dayRow.height : 0 }
        width: 3
        color: T.mentionBar
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        onPressAndHold: if (msg.page) msg.page.messageMenu(msg.row)
    }

    Column {
        id: col
        width: parent.width
        y: compact ? 1 : 4

        // Tages-Trenner
        Item {
            id: dayRow
            visible: dayHead.length > 0
            width: parent.width
            height: visible ? 34 : 0
            Rectangle { anchors { left: parent.left; right: dayLabel.left; rightMargin: 8; leftMargin: T.pad; verticalCenter: parent.verticalCenter } height: 1; color: "#3a3a3a" }
            Text { id: dayLabel; anchors.centerIn: parent; text: dayHead; color: T.text2; font.pixelSize: T.fs_tiny; font.bold: true }
            Rectangle { anchors { left: dayLabel.right; right: parent.right; leftMargin: 8; rightMargin: T.pad; verticalCenter: parent.verticalCenter } height: 1; color: "#3a3a3a" }
        }

        // Antwort auf …
        Item {
            visible: rpx.length > 0 || rpn.length > 0
            width: parent.width
            height: visible ? 20 : 0
            Rectangle {   // Bogen-Linie wie im Discord-Client
                x: 28; y: 10; width: 24; height: 10
                color: "transparent"; border.color: "#4e5058"; border.width: 2; radius: 4
            }
            Text {
                x: msg.textLeft; width: msg.contentW
                anchors.verticalCenter: parent.verticalCenter
                text: (rpn.length ? "<b>@" + rpn + "</b>  " : "") + rpx
                textFormat: Text.StyledText
                color: T.text2
                font.pixelSize: T.fs_tiny + 1
                elide: Text.ElideRight
            }
        }

        Item {
            width: parent.width
            height: Math.max(compact ? 0 : 40, body.height)

            Avatar {
                visible: !compact
                x: 10; y: 2
                size: 38
                key: av
                name: an
                MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: if (msg.page) msg.page.openAuthor(msg.row) }
            }
            Text {
                visible: compact && ma.pressed
                x: 8; y: 3; width: 44
                text: U.timeOf(t)
                color: T.text3
                font.pixelSize: 10
            }

            Column {
                id: body
                x: msg.textLeft
                width: msg.contentW
                spacing: 3

                Row {
                    visible: !compact
                    spacing: 6
                    Text { text: an; color: me ? "#c9d7ff" : "#ffffff"; font.pixelSize: T.fs_body; font.bold: true }
                    Rectangle {
                        visible: bot
                        width: 30; height: 15; radius: 3; color: T.blurple; anchors.verticalCenter: parent.verticalCenter
                        Text { anchors.centerIn: parent; text: "BOT"; color: "white"; font.pixelSize: 9; font.bold: true }
                    }
                    Text { text: U.fullWhen(t); color: T.text3; font.pixelSize: T.fs_tiny; anchors.verticalCenter: parent.verticalCenter }
                }

                Text {
                    visible: sys.length > 0
                    width: parent.width
                    text: an + " " + sys
                    color: T.text2
                    font.pixelSize: T.fs_small
                    font.italic: true
                    wrapMode: Text.Wrap
                }

                Text {
                    id: content
                    visible: h.length > 0
                    width: parent.width
                    text: U.html(h) + (ed ? ' <font size="1" color="#7a7a7a">(bearbeitet)</font>' : "")
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    color: pending ? T.text3 : "#e6e6e6"
                    font.pixelSize: T.fs_body
                    onLinkActivated: appHelper.openUrl(link)
                }

                // Anhänge
                Repeater {
                    model: msg.attList.length
                    Item {
                        property variant a: msg.attList[index]
                        property variant sz: U.fit(a.w, a.h, Math.min(msg.contentW, 260), 220)
                        width: a.img ? sz.w : msg.contentW
                        height: a.img ? sz.h : 52
                        Rectangle {
                            anchors.fill: parent
                            color: a.img ? "#111111" : T.embedBg
                            border.color: "#2a2a2a"
                            radius: 4
                        }
                        Image {
                            visible: a.img
                            anchors.fill: parent
                            source: a.img ? U.imgUrl(a.k, sz.w, sz.h) : ""
                            sourceSize.width: sz.w
                            sourceSize.height: sz.h
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                        Row {
                            visible: !a.img
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Image { source: "../icons/file.png"; anchors.verticalCenter: parent.verticalCenter }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Text { text: a.n; color: T.link; font.pixelSize: T.fs_small; width: msg.contentW - 60; elide: Text.ElideMiddle }
                                Text { text: (a.vid ? "Video · " : "") + U.size(a.sz); color: T.text3; font.pixelSize: T.fs_tiny }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: if (msg.page) { if (a.img) msg.page.openImage(a.k, a.w, a.h, a.url); else appHelper.openUrl(a.url); }
                            onPressAndHold: if (msg.page) msg.page.messageMenu(msg.row)
                        }
                    }
                }

                // Einbettungen (Link-Vorschauen, Bot-Nachrichten)
                Repeater {
                    model: msg.embList.length
                    Item {
                        property variant e: msg.embList[index]
                        property bool onlyImg: !e.ti && !e.d && !e.f && !e.au && !e.pr && e.img
                        property variant isz: U.fit(e.w, e.h, Math.min(msg.contentW - (onlyImg ? 0 : 20), 260), 200)
                        width: onlyImg ? isz.w : msg.contentW
                        height: onlyImg ? isz.h : ec.height + 14
                        Rectangle {
                            visible: !parent.onlyImg
                            anchors.fill: parent
                            color: T.embedBg
                            radius: 4
                            Rectangle { width: 4; height: parent.height; color: e.c ? e.c : "#4e5058"; radius: 2 }
                        }
                        Column {
                            id: ec
                            visible: !parent.onlyImg
                            x: 12; y: 7
                            width: parent.width - 20
                            spacing: 4
                            Text { visible: !!e.pr; width: parent.width; text: e.pr || ""; color: T.text2; font.pixelSize: T.fs_tiny; elide: Text.ElideRight }
                            Text { visible: !!e.au; width: parent.width; text: e.au || ""; color: "#ffffff"; font.pixelSize: T.fs_small; font.bold: true; elide: Text.ElideRight }
                            Text {
                                visible: !!e.ti
                                width: parent.width
                                text: e.ti || ""
                                color: e.u ? T.link : "#ffffff"
                                font.pixelSize: T.fs_small + 1
                                font.bold: true
                                wrapMode: Text.Wrap
                                MouseArea { anchors.fill: parent; enabled: !!e.u; onClicked: appHelper.openUrl(e.u); onPressAndHold: if (msg.page) msg.page.messageMenu(msg.row) }
                            }
                            Text {
                                visible: !!e.d
                                width: parent.width
                                text: U.html(e.d || "")
                                textFormat: Text.RichText
                                wrapMode: Text.Wrap
                                color: "#d0d0d0"
                                font.pixelSize: T.fs_small
                                onLinkActivated: appHelper.openUrl(link)
                            }
                            Repeater {
                                model: e.f ? e.f.length : 0
                                Column {
                                    width: ec.width
                                    Text { width: parent.width; text: e.f[index].n; color: "#ffffff"; font.pixelSize: T.fs_tiny + 1; font.bold: true; wrapMode: Text.Wrap }
                                    Text { width: parent.width; text: U.html(e.f[index].v); textFormat: Text.RichText; color: "#d0d0d0"; font.pixelSize: T.fs_tiny + 1; wrapMode: Text.Wrap }
                                }
                            }
                            Image {
                                visible: !!e.img
                                width: e.img ? isz.w : 0
                                height: e.img ? isz.h : 0
                                source: e.img ? U.imgUrl(e.img, isz.w, isz.h) : ""
                                sourceSize.width: isz.w
                                sourceSize.height: isz.h
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                                MouseArea { anchors.fill: parent; onClicked: if (msg.page) msg.page.openImage(e.img, e.w, e.h, e.u || ""); onPressAndHold: if (msg.page) msg.page.messageMenu(msg.row) }
                            }
                        }
                        Image {
                            visible: parent.onlyImg
                            anchors.fill: parent
                            source: parent.onlyImg ? U.imgUrl(e.img, isz.w, isz.h) : ""
                            sourceSize.width: isz.w
                            sourceSize.height: isz.h
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                            MouseArea { anchors.fill: parent; onClicked: if (msg.page) msg.page.openImage(e.img, e.w, e.h, e.u || ""); onPressAndHold: if (msg.page) msg.page.messageMenu(msg.row) }
                        }
                    }
                }

                // Sticker
                Repeater {
                    model: msg.stkList.length
                    Item {
                        property variant s: msg.stkList[index]
                        width: s.k ? 120 : msg.contentW
                        height: s.k ? 120 : 20
                        Image { visible: !!s.k; anchors.fill: parent; source: s.k ? U.imgUrl(s.k, 120, 120) : ""; asynchronous: true; fillMode: Image.PreserveAspectFit }
                        Text { visible: !s.k; text: "Sticker: " + s.n; color: T.text2; font.pixelSize: T.fs_small; font.italic: true }
                    }
                }

                // Reaktionen
                Flow {
                    visible: msg.rxList.length > 0
                    width: parent.width
                    spacing: 5
                    Repeater {
                        model: msg.rxList.length
                        Rectangle {
                            property variant r: msg.rxList[index]
                            width: rxRow.width + 14
                            height: 26
                            radius: 7
                            smooth: true
                            color: r.me ? T.reactMine : T.reactBg
                            border.color: r.me ? T.blurple : "#2e2f33"
                            Row {
                                id: rxRow
                                anchors.centerIn: parent
                                spacing: 4
                                Text { text: U.html(r.e); textFormat: Text.RichText; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: r.n; color: r.me ? "#dee0fc" : T.text2; font.pixelSize: T.fs_tiny + 1; font.bold: true; anchors.verticalCenter: parent.verticalCenter }
                            }
                            MouseArea { anchors.fill: parent; onClicked: if (msg.page) msg.page.toggleReaction(mid, r.raw, !r.me) }
                        }
                    }
                }
            }
        }
    }
}
