
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.components
import qs

Item {
    id: root

    implicitWidth: 520
    implicitHeight: 230

    property var cavaBars: []

    readonly property var ryotunesPlayer: {
        const players = Mpris.players.values;

        for (const item of players) {
            if (String(item.identity || "").toLowerCase().includes("ryotunes"))
                return item;
        }

        return null;
    }

    readonly property var player: {
        const players = Mpris.players.values;

        // Keep Ryotunes selected while paused so playback can be resumed.
        if (ryotunesPlayer)
            return ryotunesPlayer;

        // Otherwise prefer whichever other player is currently playing.
        for (const item of players) {
            if (item.isPlaying)
                return item;
        }

        // Keep an available paused player selectable as well.
        return players.length > 0 ? players[0] : null;
    }

    readonly property color textColor: Theme.foreground
    readonly property color mutedColor: Theme.muted
    readonly property color accentColor: Theme.aqua

    property bool seeking: false
    property real seekPreview: 0

    readonly property real displayedPosition: seeking
        ? seekPreview
        : (player ? player.position : 0)

    function formatTime(seconds) {
        const total = Math.max(0, Math.floor(seconds || 0));
        const minutes = Math.floor(total / 60);
        const remaining = total % 60;

        return minutes + ":" + remaining.toString().padStart(2, "0");
    }

    function openRyotunes() {
        if (ryotunesPlayer && ryotunesPlayer.canRaise) {
            ryotunesPlayer.raise();
        } else {
            Quickshell.execDetached(["ryotunes"]);
        }
    }

    function updateSeekPreview(x, width) {
        if (!player || !player.canSeek || !player.positionSupported || player.length <= 0)
            return;

        const ratio = Math.max(0, Math.min(1, x / Math.max(1, width)));
        seekPreview = ratio * player.length;
    }

    function commitSeek() {
        if (player && player.canSeek && player.positionSupported && player.length > 0)
            player.position = seekPreview;

        seeking = false;
    }

    // MPRIS position is not continuously notified by default.
    Timer {
        interval: 200
        repeat: true
        running: root.player !== null && root.player.isPlaying
        onTriggered: {
            if (root.player)
                root.player.positionChanged();
        }
    }

    // ALBUM ARTWORK

    Rectangle {
        id: artworkFrame

        width: 158
        height: 158
        radius: 19

        anchors.left: parent.left
        anchors.leftMargin: 2
        anchors.verticalCenter: parent.verticalCenter

        color: Theme.bg2
        border.width: 1
        border.color: Theme.bg4
        clip: true

        Image {
            id: artwork

            anchors.fill: parent

            source: root.player ? root.player.trackArtUrl : ""

            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true

            opacity: status === Image.Ready ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 450
                    easing.type: Easing.OutCubic
                }
            }
        }

        Image {
            anchors.centerIn: parent
            width: 76
            height: 76
            source: Quickshell.iconPath("ryotunes", "audio-x-generic")
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: !root.player
        }

        Text {
            anchors.centerIn: parent

            text: "♫"
            color: root.accentColor

            font.pixelSize: 55
            font.family: Theme.iconFontFamily

            visible: root.player !== null && artwork.status !== Image.Ready
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            height: 36
            color: Theme.bg0
            opacity: 0.82

            Text {
                anchors.centerIn: parent

                text: root.player ? "NOW PLAYING" : "OPEN RYOTUNES"
                color: root.textColor

                font.pixelSize: 9
                font.weight: Font.DemiBold
                font.letterSpacing: 1.4
                font.family: Theme.fontFamily
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.openRyotunes()
        }
    }

    // MAIN MUSIC CONTENT

    Column {
        id: content

        anchors.left: artworkFrame.right
        anchors.leftMargin: 20
        anchors.right: parent.right
        anchors.rightMargin: 5
        anchors.verticalCenter: parent.verticalCenter

        spacing: 0

        // PLAYER IDENTITY

        Row {
            width: parent.width
            height: 16

            Text {
                text: root.player && root.player.identity
                    ? root.player.identity.toUpperCase()
                    : "RYOTUNES"

                color: root.accentColor

                font.pixelSize: 9
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                font.family: Theme.fontFamily

                anchors.verticalCenter: parent.verticalCenter
            }

            Item {
                width: Math.max(0, parent.width - 100)
                height: 1
            }

            Rectangle {
                width: 6
                height: 6
                radius: 3

                color: root.player && root.player.isPlaying
                    ? root.accentColor
                    : root.mutedColor

                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }
            }
        }

        Item {
            width: parent.width
            height: 7
        }

        // TRACK TITLE

        Text {
            width: parent.width

            text: root.player
                ? (root.player.trackTitle || "Unknown Track")
                : "Nothing playing"

            color: root.textColor

            font.family: Theme.fontFamily
            font.pixelSize: 17
            font.weight: Font.Bold

            elide: Text.ElideRight
        }

        Item {
            width: parent.width
            height: 3
        }

        // ARTIST

        Text {
            width: parent.width

            text: root.player
                ? (root.player.trackArtist || root.player.trackAlbum || "Unknown Artist")
                : "Click the artwork to launch your player"

            color: root.mutedColor

            font.family: Theme.fontFamily
            font.pixelSize: 11

            elide: Text.ElideRight
        }

        Item {
            width: parent.width
            height: 15
        }

        // CAVA VISUALIZER

        Item {
            width: parent.width
            height: 39

            Row {
                anchors.centerIn: parent
                spacing: 4

                Repeater {
                    model: root.cavaBars

                    delegate: Rectangle {
                        required property var modelData
                        required property int index

                        width: 5

                        height: root.player && root.player.isPlaying
                            ? Math.max(3, Math.min(36, Number(modelData) * 0.36))
                            : 3

                        radius: 2.5
                        color: root.accentColor

                        opacity: root.player && root.player.isPlaying
                            ? 0.55 + Math.min(0.45, Number(modelData) / 220)
                            : 0.2

                        anchors.verticalCenter: parent.verticalCenter

                        Behavior on height {
                            NumberAnimation {
                                duration: 110
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 180
                            }
                        }
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 8
        }

        // INTERACTIVE PROGRESS BAR

        Item {
            id: progressArea

            width: parent.width
            height: 20

            Rectangle {
                id: progressTrack

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: seekMouse.containsMouse || root.seeking ? 5 : 4
                radius: 3

                Behavior on height {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                color: Theme.bg3
                clip: true

                Rectangle {
                    id: progressFill

                    width: root.player && root.player.length > 0
                        ? progressTrack.width * Math.max(
                            0,
                            Math.min(1, root.displayedPosition / root.player.length)
                        )
                        : 0

                    height: parent.height
                    radius: 2
                    color: root.accentColor

                    Behavior on width {
                        enabled: !root.seeking
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Rectangle {
                id: progressHandle

                width: seekMouse.containsMouse || root.seeking ? 12 : 8
                height: seekMouse.containsMouse || root.seeking ? 12 : 8
                radius: width / 2
                y: (parent.height - height) / 2
                x: Math.max(
                    0,
                    Math.min(
                        progressTrack.width - width,
                        progressTrack.width * (
                            root.player && root.player.length > 0
                                ? root.displayedPosition / root.player.length
                                : 0
                        ) - width / 2
                    )
                )

                color: root.accentColor
                border.width: 2
                border.color: Theme.bg0
                visible: root.player !== null && root.player.length > 0
                opacity: seekMouse.containsMouse || root.seeking ? 1 : 0.82

                Behavior on width {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                Behavior on height {
                    NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    NumberAnimation { duration: 130 }
                }

                Behavior on x {
                    enabled: !root.seeking
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                id: seekMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.player !== null
                    && root.player.canSeek
                    && root.player.positionSupported
                    && root.player.length > 0

                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                onPressed: mouse => {
                    root.seeking = true;
                    root.updateSeekPreview(mouse.x, width);
                }

                onPositionChanged: mouse => {
                    if (pressed)
                        root.updateSeekPreview(mouse.x, width);
                }

                onReleased: root.commitSeek()
                onCanceled: root.seeking = false
            }
        }

        Item {
            width: parent.width
            height: 1
        }

        // TRACK TIMESTAMPS

        Row {
            width: parent.width

            Text {
                id: elapsedTime

                text: root.player
                    ? root.formatTime(root.displayedPosition)
                    : "0:00"

                color: root.mutedColor

                font.family: "JetBrains Mono"
                font.pixelSize: 9
            }

            Item {
                width: Math.max(
                    0,
                    parent.width - elapsedTime.implicitWidth - totalTime.implicitWidth
                )
                height: 1
            }

            Text {
                id: totalTime

                text: root.player
                    ? root.formatTime(root.player.length)
                    : "0:00"

                color: root.mutedColor

                font.family: "JetBrains Mono"
                font.pixelSize: 9
            }
        }

        Item {
            width: parent.width
            height: 9
        }

        // PLAYBACK CONTROLS

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 34

            // PREVIOUS

            Rectangle {
                width: 34
                height: 34
                radius: 17

                color: previousMouse.containsMouse
                    ? Theme.bg3
                    : "transparent"

                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: 150 }
                }

                Text {
                    anchors.centerIn: parent

                    text: "󰒮"

                    color: root.player && root.player.canGoPrevious
                        ? root.textColor
                        : root.mutedColor

                    font.family: Theme.iconFontFamily
                    font.pixelSize: 19
                }

                MouseArea {
                    id: previousMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        if (root.player && root.player.canGoPrevious)
                            root.player.previous();
                    }
                }
            }

            // PLAY / PAUSE

            Rectangle {
                id: playButton

                width: 40
                height: 40
                radius: 20

                color: root.accentColor

                anchors.verticalCenter: parent.verticalCenter

                scale: playMouse.pressed ? 0.92
                    : playMouse.containsMouse ? 1.08 : 1

                Behavior on scale {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }

                Text {
                    anchors.centerIn: parent

                    text: root.player && root.player.isPlaying
                        ? "󰏤"
                        : "󰐊"

                    color: Theme.bg0

                    font.family: Theme.iconFontFamily
                    font.pixelSize: 21
                }

                MouseArea {
                    id: playMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        if (root.player && root.player.canTogglePlaying)
                            root.player.togglePlaying();
                        else if (!root.player)
                            root.openRyotunes();
                    }
                }
            }

            // NEXT

            Rectangle {
                width: 34
                height: 34
                radius: 17

                color: nextMouse.containsMouse
                    ? Theme.bg3
                    : "transparent"

                anchors.verticalCenter: parent.verticalCenter

                Behavior on color {
                    ColorAnimation { duration: 150 }
                }

                Text {
                    anchors.centerIn: parent

                    text: "󰒭"

                    color: root.player && root.player.canGoNext
                        ? root.textColor
                        : root.mutedColor

                    font.family: Theme.iconFontFamily
                    font.pixelSize: 19
                }

                MouseArea {
                    id: nextMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        if (root.player && root.player.canGoNext)
                            root.player.next();
                    }
                }
            }
        }
    }
}
