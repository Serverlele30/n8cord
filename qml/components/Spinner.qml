import QtQuick 1.1
import "../js/theme.js" as T

// Ladeanzeige: drei pulsierende Punkte (leicht fuer das N8)
Row {
    id: sp
    property bool running: true
    spacing: 6
    Repeater {
        model: 3
        Rectangle {
            width: 9; height: 9; radius: 4.5
            color: T.text2
            opacity: 0.3
            SequentialAnimation on opacity {
                running: sp.running && sp.visible
                loops: Animation.Infinite
                PauseAnimation { duration: index * 160 }
                NumberAnimation { to: 1.0; duration: 280 }
                NumberAnimation { to: 0.3; duration: 280 }
                PauseAnimation { duration: (2 - index) * 160 }
            }
        }
    }
}
