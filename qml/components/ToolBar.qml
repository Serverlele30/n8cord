import QtQuick 1.1
import "../js/theme.js" as T

// Belle-Werkzeugleiste unten: links Zurueck, rechts die Knoepfe der Seite
Item {
    id: tb
    property bool canBack: false
    property variant icons: []
    signal back()
    signal action(int index)

    height: 56

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: T.barTop }
            GradientStop { position: 1.0; color: T.barBottom }
        }
    }
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: T.barLine }

    Item {
        id: backBtn
        visible: tb.canBack
        width: 76; height: parent.height
        anchors.left: parent.left
        Rectangle {
            anchors.centerIn: parent; width: 60; height: 42; radius: 6; smooth: true
            visible: backMa.pressed
            gradient: Gradient {
                GradientStop { position: 0.0; color: T.pressTop }
                GradientStop { position: 1.0; color: T.pressBottom }
            }
        }
        Image { anchors.centerIn: parent; source: "../icons/back.png" }
        MouseArea { id: backMa; anchors.fill: parent; onClicked: tb.back() }
    }

    Row {
        anchors { right: parent.right; rightMargin: 6; top: parent.top; bottom: parent.bottom }
        Repeater {
            model: tb.icons.length
            Item {
                width: 70; height: tb.height
                Rectangle {
                    anchors.centerIn: parent; width: 58; height: 42; radius: 6; smooth: true
                    visible: icMa.pressed
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: T.pressTop }
                        GradientStop { position: 1.0; color: T.pressBottom }
                    }
                }
                Image { anchors.centerIn: parent; source: "../icons/" + tb.icons[index] + ".png" }
                MouseArea { id: icMa; anchors.fill: parent; onClicked: tb.action(index) }
            }
        }
    }
}
