import QtQuick 2.6
import QtMultimedia 5.0
import Sailfish.Silica 1.0
import "Translations.js" as Translations

Page {
    id: page
    property var backend
    property string language: "en"
    function tr(text) { return Translations.translate(language, text) }
    property string capturePath: ""
    property bool captured: false
    property bool capturing: false
    property string error: ""
    property string suggestedName: ""
    property int turns: 0
    property real cropLeft: 0
    property real cropTop: 0
    property real cropRight: 1
    property real cropBottom: 1
    signal photoAccepted(string path, var edits)

    function rotateBy(step) {
        turns = (turns + step + 4) % 4
        cropLeft = 0
        cropTop = 0
        cropRight = 1
        cropBottom = 1
    }

    Component.onCompleted: backend.call("fuel.receipt_capture_path", [], function(result) {
        capturePath = result.path || ""
        error = result.error ? tr(result.error) : ""
    })
    Component.onDestruction: if (capturePath) backend.call("fuel.clear_receipt", [capturePath])

    Camera {
        id: camera
        captureMode: Camera.CaptureStillImage
        focus.focusMode: CameraFocus.FocusContinuous
        cameraState: page.status === PageStatus.Active && !page.captured &&
                     Qt.application.state === Qt.ApplicationActive ? Camera.ActiveState : Camera.LoadedState
        onError: {
            page.capturing = false
            page.error = errorString
        }
        imageCapture.onImageSaved: {
            page.capturing = false
            page.rotateBy(-page.turns)
            page.captured = true
        }
        imageCapture.onCaptureFailed: {
            page.capturing = false
            page.error = message
        }
    }

    Column {
        anchors.fill: parent
        spacing: Theme.paddingMedium
        PageHeader { title: page.tr("Kassenbeleg fotografieren") }
        Item {
            width: parent.width
            height: Math.max(100, page.height - Theme.itemSizeLarge * (page.captured ? 6 : 5))
            VideoOutput {
                anchors.fill: parent
                visible: !page.captured
                source: camera
                fillMode: VideoOutput.PreserveAspectFit
            }
            Item {
                id: previewArea
                anchors.fill: parent
                anchors.margins: Theme.itemSizeSmall / 2 + Theme.paddingLarge
                Image {
                    id: preview
                    anchors.centerIn: parent
                    width: page.turns % 2 ? parent.height : parent.width
                    height: page.turns % 2 ? parent.width : parent.height
                    rotation: 90 * page.turns
                    visible: page.captured
                    cache: false
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 1200
                    source: page.captured && page.capturePath ? "file://" + page.capturePath : ""
                }
            }
            Item {
                id: crop
                anchors.centerIn: parent
                width: page.turns % 2 ? preview.paintedHeight : preview.paintedWidth
                height: page.turns % 2 ? preview.paintedWidth : preview.paintedHeight
                visible: page.captured && preview.status === Image.Ready
                Rectangle {
                    x: page.cropLeft * crop.width
                    y: page.cropTop * crop.height
                    width: (page.cropRight - page.cropLeft) * crop.width
                    height: (page.cropBottom - page.cropTop) * crop.height
                    color: "transparent"
                    border.color: "white"
                    border.width: 2
                }
                Repeater {
                    model: 4
                    Item {
                        id: handle
                        readonly property bool leftCorner: index % 2 === 0
                        readonly property bool topCorner: index < 2
                        width: Theme.itemSizeSmall
                        height: width
                        x: (leftCorner ? page.cropLeft : page.cropRight) * crop.width - width / 2
                        y: (topCorner ? page.cropTop : page.cropBottom) * crop.height - height / 2
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * 0.6
                            height: width
                            radius: width / 2
                            color: Theme.highlightColor
                            border.color: "white"
                            border.width: 2
                        }
                        MouseArea {
                            anchors.fill: parent
                            preventStealing: true
                            property point lastPoint
                            onPressed: lastPoint = mapToItem(crop, mouse.x, mouse.y)
                            onPositionChanged: {
                                if (!pressed || crop.width <= 0 || crop.height <= 0) return
                                var point = mapToItem(crop, mouse.x, mouse.y)
                                var dx = (point.x - lastPoint.x) / crop.width
                                var dy = (point.y - lastPoint.y) / crop.height
                                lastPoint = point
                                if (handle.leftCorner)
                                    page.cropLeft = Math.max(0, Math.min(page.cropRight - 0.15, page.cropLeft + dx))
                                else
                                    page.cropRight = Math.min(1, Math.max(page.cropLeft + 0.15, page.cropRight + dx))
                                if (handle.topCorner)
                                    page.cropTop = Math.max(0, Math.min(page.cropBottom - 0.15, page.cropTop + dy))
                                else
                                    page.cropBottom = Math.min(1, Math.max(page.cropTop + 0.15, page.cropBottom + dy))
                            }
                        }
                    }
                }
            }
        }
        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * x
            wrapMode: Text.Wrap
            text: page.error || (page.captured ? page.tr("Zum Zuschneiden die Eckpunkte ziehen.") :
                                  page.tr("Richte die Kamera auf den ganzen Beleg."))
        }
        TextField {
            id: receiptName
            width: parent.width
            visible: page.captured
            label: page.tr("Dateiname")
            text: page.suggestedName
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            EnterKey.onClicked: focus = false
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.captured
            spacing: Theme.paddingMedium
            Button { text: page.tr("↶ Links drehen"); onClicked: page.rotateBy(-1) }
            Button { text: page.tr("↷ Rechts drehen"); onClicked: page.rotateBy(1) }
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            enabled: (page.captured && preview.status === Image.Ready) || (!page.captured && !page.capturing && !!page.capturePath && camera.imageCapture.ready)
            text: page.captured ? page.tr("Foto hochladen") : page.tr("Foto aufnehmen")
            onClicked: {
                if (page.captured) {
                    var path = page.capturePath
                    page.capturePath = ""
                    page.photoAccepted(path, {turns: page.turns, left: page.cropLeft, top: page.cropTop,
                                              right: page.cropRight, bottom: page.cropBottom, filename: receiptName.text.trim() || page.suggestedName})
                    pageStack.pop()
                } else {
                    page.error = ""
                    page.capturing = true
                    if (camera.imageCapture.captureToLocation(page.capturePath) < 0)
                        page.capturing = false
                }
            }
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.captured
            text: page.tr("Erneut aufnehmen")
            onClicked: page.captured = false
        }
    }
}
