import QtQuick 1.1
import "../js/theme.js" as T

// Belle-Reiterleiste unter dem Titel; der aktive Reiter im blauen Belle-Verlauf.
// badges: Zahl je Reiter (0 = keine), dots: Punkt für Ungelesenes ohne Zahl
Item {
    id: tabs
    property int current: 0
    property variant titles: ["Direkt", "Server", "Sprache", "Mehr"]
    property variant iconNames: ["tab_dm", "tab_server", "tab_voice", "tab_more"]
    property variant badges: [0, 0, 0, 0]
    property variant dots: [false, false, false, false]
    property variant greens: [false, false, false, false]
    signal selected(int index)

    height: 50

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.barTop }
            GradientStop { position: 1.0; color: T.barBottom }
        }
    }

    Row {
        anchors { fill: parent; margins: 4 }
        spacing: 3
        Repeater {
            model: 4
            Rectangle {
                id: tabRect
                width: (tabs.width - 8 - 9) / 4
                height: parent.height
                radius: 5
                smooth: true
                property bool sel: tabs.current === index
                border.width: 1
                border.color: sel ? T.pressBottom : T.barLine
                gradient: Gradient {
                    GradientStop { position: 0.0; color: (tabMa.pressed || tabRect.sel) ? T.pressTop : "#3a3a3a" }
                    GradientStop { position: 1.0; color: (tabMa.pressed || tabRect.sel) ? T.pressBottom : "#161616" }
                }
                Image {
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 2 }
                    source: "../icons/" + tabs.iconNames[index] + (tabRect.sel ? "_on" : "") + ".png"
                }
                Text {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
                    text: tabs.titles[index]
                    color: tabRect.sel ? "#ffffff" : T.text2
                    font.pixelSize: 11
                }
                // Zähler (rot) oder Punkt (weiß) oben rechts, grün = Sprache aktiv
                Rectangle {
                    visible: tabs.badges[index] > 0
                    anchors { right: parent.right; top: parent.top; margins: 3 }
                    height: 17; width: Math.max(17, badgeText.paintedWidth + 8); radius: 8.5; smooth: true
                    color: T.red
                    Text { id: badgeText; anchors.centerIn: parent; text: tabs.badges[index] > 99 ? "99+" : tabs.badges[index]; color: "white"; font.pixelSize: 11; font.bold: true }
                }
                Rectangle {
                    visible: tabs.badges[index] === 0 && (tabs.dots[index] || tabs.greens[index])
                    anchors { right: parent.right; top: parent.top; margins: 6 }
                    width: 9; height: 9; radius: 4.5; smooth: true
                    color: tabs.greens[index] ? T.green : "#ffffff"
                }
                MouseArea { id: tabMa; anchors.fill: parent; onClicked: tabs.selected(index) }
            }
        }
    }
}
