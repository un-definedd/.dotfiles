import QtQuick
import QtQuick.Effects

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: config.backgroundColor || "#101010"

    readonly property real s: height / 1080
    readonly property color fg: config.foreground || "#e0e0e0"
    readonly property color accent: config.accent || "#8899aa"
    readonly property color muted: config.muted || "#707070"
    readonly property color error: config.error || "#e06c75"
    readonly property string font: "JetBrains Mono"
    property string userName: userModel.lastUser
    property var now: new Date()

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    Repeater {
        model: userModel
        Item {
            Component.onCompleted: if (index === 0 && root.userName === "") root.userName = model.name
        }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            password.text = ""
            message.text = "Wrong password"
            password.forceActiveFocus()
        }
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        source: config.background || ""
        sourceSize: Qt.size(root.width, root.height)
        fillMode: Image.PreserveAspectCrop
        layer.enabled: true
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        visible: wallpaper.status === Image.Ready
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 32
        blur: 0.6
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.5
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -300 * root.s
        text: Qt.formatDate(root.now, "dddd, MMMM dd")
        color: root.fg
        opacity: 0.75
        font.family: root.font
        font.pixelSize: 29 * root.s
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -180 * root.s
        text: Qt.formatTime(root.now, "h:mm AP")
        color: root.fg
        opacity: 0.75
        font.family: root.font
        font.weight: Font.ExtraBold
        font.pixelSize: 107 * root.s
    }

    Rectangle {
        id: field
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 200 * root.s
        width: 250 * root.s
        height: 60 * root.s
        radius: height / 2
        color: Qt.alpha(root.color, 0.4)
        border.color: root.accent
        border.width: 2

        TextInput {
            id: password
            anchors.fill: parent
            anchors.leftMargin: field.radius
            anchors.rightMargin: field.radius
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignHCenter
            echoMode: TextInput.Password
            passwordCharacter: "●"
            clip: true
            focus: true
            cursorDelegate: Item {}
            color: root.fg
            font.family: root.font
            font.pixelSize: 16 * root.s
            font.letterSpacing: 6 * root.s
            onTextChanged: message.text = ""
            onAccepted: sddm.login(root.userName, text, sessionModel.lastIndex)
            Keys.onEscapePressed: text = ""
            Component.onCompleted: forceActiveFocus()
        }

        Text {
            anchors.centerIn: parent
            visible: password.text === ""
            text: "Input Password..."
            color: root.fg
            opacity: 0.6
            font.family: root.font
            font.italic: true
            font.pixelSize: 16 * root.s
        }
    }

    Text {
        id: message
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: field.bottom
        anchors.topMargin: 16 * root.s
        text: ""
        color: root.error
        font.family: root.font
        font.pixelSize: 15 * root.s
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: message.bottom
        anchors.topMargin: 4 * root.s
        visible: keyboard.capsLock
        text: "Caps Lock"
        color: root.muted
        font.family: root.font
        font.pixelSize: 15 * root.s
    }

    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 32 * root.s
        spacing: 28 * root.s

        Repeater {
            model: [
                { label: "suspend", enabled: sddm.canSuspend, run: () => sddm.suspend() },
                { label: "reboot", enabled: sddm.canReboot, run: () => sddm.reboot() },
                { label: "power off", enabled: sddm.canPowerOff, run: () => sddm.powerOff() }
            ]
            Text {
                required property var modelData
                visible: modelData.enabled
                text: modelData.label
                color: area.containsMouse ? root.accent : root.muted
                font.family: root.font
                font.pixelSize: 15 * root.s
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: parent.modelData.run()
                }
            }
        }
    }

    Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 32 * root.s
        text: root.userName
        color: root.muted
        font.family: root.font
        font.pixelSize: 15 * root.s
    }
}
