import QtQuick 1.1
import "../components"
import "../js/theme.js" as T
import "../js/util.js" as U

// Bild groß ansehen: doppelt tippen = vergrößern, Werkzeugleiste: im Browser öffnen
Item {
    id: page
    anchors.fill: parent
    property variant app: null
    property string key: ""
    property int w: 0
    property int h: 0
    property string url: ""
    property string title: "Bild"
    property string subtitle: w && h ? w + " × " + h : ""
    property bool busy: pic.status === Image.Loading
    property variant icons: url.length ? ["link"] : []
    property real zoom: 1.0
    function action(i) { if (i === 0 && url.length) appHelper.openUrl(url); }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: Math.max(width, pic.width)
        contentHeight: Math.max(height, pic.height)
        clip: true
        Image {
            id: pic
            property variant sz: U.fit(page.w, page.h, flick.width, flick.height)
            width: sz.w * page.zoom
            height: sz.h * page.zoom
            x: Math.max(0, (flick.width - width) / 2)
            y: Math.max(0, (flick.height - height) / 2)
            source: page.key.length ? U.imgUrl(page.key, 640, 640) : ""
            sourceSize.width: 640
            sourceSize.height: 640
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        MouseArea {
            anchors.fill: parent
            onDoubleClicked: { page.zoom = page.zoom > 1 ? 1 : 2; }
        }
    }
    Spinner { anchors.centerIn: parent; visible: pic.status === Image.Loading; running: visible }
    Text { anchors.centerIn: parent; visible: pic.status === Image.Error; text: "Bild nicht ladbar"; color: T.text2; font.pixelSize: T.fs_body }
}
