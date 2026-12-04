import QtQuick

// Compact, in-memory credentials. The QR includes its own white quiet zone.
Rectangle {
    id: card
    required property string ssid
    required property string password
    required property string qr

    implicitHeight: Math.max(qrImage.height, details.implicitHeight) + 16
    color: Theme.tileOff
    radius: 2

    Image {
        id: qrImage
        x: 8
        y: 8
        width: card.qr ? 144 : 0
        height: width
        source: card.qr
        cache: false
        smooth: false
        fillMode: Image.PreserveAspectFit
    }

    Column {
        id: details
        x: card.qr ? 164 : 12
        y: 12
        width: parent.width - x - 12
        spacing: 5

        Text {
            text: "NETWORK"
            color: Theme.faint
            font.family: Theme.uiFont
            font.pixelSize: 9
        }
        Text {
            width: parent.width
            text: card.ssid
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            color: Theme.fg
            font.family: Theme.uiFont
            font.pixelSize: 11
        }
        Text {
            text: "PASSWORD"
            topPadding: 4
            color: Theme.faint
            font.family: Theme.uiFont
            font.pixelSize: 9
        }
        Text {
            width: parent.width
            text: card.password
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            color: Theme.fg
            font.family: Theme.uiFont
            font.pixelSize: 11
        }
        Text {
            width: parent.width
            visible: !!card.qr
            text: "Scan to join Wi-Fi"
            topPadding: 4
            wrapMode: Text.WordWrap
            color: Theme.muted
            font.family: Theme.uiFont
            font.pixelSize: 10
        }
    }
}
