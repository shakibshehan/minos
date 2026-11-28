
import QtQuick
import Quickshell
import qs

Item {
    id: root

    width: 440
    height: 430

    function clearAll() {
        for (const item of ShellState.notifications) {
            if (item.source && item.source.tracked)
                item.source.dismiss();
        }

        ShellState.clearNotifications();
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.bg0
    }

    Column {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // HEADER
        Row {
            width: parent.width
            height: 34
            spacing: 8

            Column {
                id: titleColumn

                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Text {
                    text: "Notifications"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                Text {
                    text: ShellState.notifications.length === 1
                        ? "1 notification"
                        : ShellState.notifications.length + " notifications"

                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }

            Item {
                width: Math.max(
                    0,
                    parent.width - 32 - titleColumn.implicitWidth - 16
                )
                height: 1
            }

            Rectangle {
                width: 32
                height: 32
                radius: 9
                color: clearMouse.containsMouse
                    ? Theme.bg3
                    : Theme.bg1

                Text {
                    anchors.centerIn: parent
                    text: "⌫"
                    color: Theme.muted
                    font.pixelSize: 17
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: ShellState.notifications.length > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.clearAll()
                }

                opacity: ShellState.notifications.length > 0 ? 1 : 0.4

                Behavior on opacity {
                    NumberAnimation { duration: 160 }
                }
            }
        }

        // NOTIFICATION HISTORY
        Item {
            width: parent.width
            height: parent.height - 46

            ListView {
                id: notificationList

                anchors.fill: parent
                spacing: 8
                clip: true
                model: ShellState.notifications

                delegate: Item {
                    id: notificationDelegate

                    required property var modelData
                    required property int index

                    width: notificationList.width
                    height: 88

                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: Theme.bg1
                        border.width: 1
                        border.color: Theme.bg2

                        Row {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 10

                            Rectangle {
                                width: 34
                                height: 34
                                radius: 10
                                color: Theme.bg3
                                anchors.top: parent.top

                                Text {
                                    anchors.centerIn: parent
                                    text: notificationDelegate.modelData.appName
                                        ? notificationDelegate.modelData.appName
                                            .charAt(0).toUpperCase()
                                        : "?"

                                    color: Theme.aqua
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                }
                            }

                            Column {
                                width: parent.width - 62
                                spacing: 4

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        width: parent.width - 55
                                        text: notificationDelegate.modelData.appName
                                        color: Theme.aqua
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: 49
                                        text: Qt.formatDateTime(
                                            new Date(notificationDelegate.modelData.receivedAt),
                                            "hh:mm"
                                        )
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                Text {
                                    width: parent.width
                                    text: notificationDelegate.modelData.summary
                                    color: Theme.foreground
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: notificationDelegate.modelData.body
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.rightMargin: 7
                            anchors.topMargin: 7
                            width: 21
                            height: 21
                            radius: 7
                            color: dismissMouse.containsMouse
                                ? Theme.bg3
                                : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                color: Theme.muted
                                font.pixelSize: 16
                            }

                            MouseArea {
                                id: dismissMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    const item = notificationDelegate.modelData;

                                    if (item.source && item.source.tracked)
                                        item.source.dismiss();

                                    ShellState.removeNotification(
                                        notificationDelegate.index
                                    );
                                }
                            }
                        }
                    }
                }

                add: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: 220
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        property: "y"
                        from: -10
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                remove: Transition {
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: 150
                    }
                }
            }

            // EMPTY STATE
            Column {
                anchors.centerIn: parent
                spacing: 9
                visible: ShellState.notifications.length === 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "♧"
                    color: Theme.mutedDark
                    font.pixelSize: 34
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "You're all caught up"
                    color: Theme.foreground
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "New notifications will appear here"
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                }
            }
        }
    }
}
