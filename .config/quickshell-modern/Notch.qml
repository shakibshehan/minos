import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import qs.components
import qs.panels
import Quickshell.Networking
import Quickshell.Services.UPower
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick.Effects  // Qt 6.5+ (QuickShell ships with this)
import Quickshell.Services.Notifications

PanelWindow {
    id: window

    readonly property int contentPadding: 14
    readonly property int collapsedHeight: 23
    readonly property int cornerWing: 16
    readonly property int canvasWidth: 900
    readonly property int canvasHeight: 600
    readonly property int requestedTopPadding: ShellState.panel === "launcher" ? 10 : contentPadding
    readonly property int requestedBottomPadding: ShellState.panel === "launcher" ? 4 : contentPadding
    readonly property int displayedTopPadding: displayedPanel === "launcher" ? 10 : contentPadding
    readonly property int displayedBottomPadding: displayedPanel === "launcher" ? 4 : contentPadding




    // SYSTEM MONITOR
    property int cpuUsage: 0
    property int ramUsage: 0
    property int cpuTemperature: 0

    // SYSTEM UPDATES
    property int availableUpdates: 0
    property bool updateCheckFailed: false

    // MUSIC PLAYER
    readonly property var musicPlayer: {
        const players = Mpris.players.values;

        for (const player of players) {
            if (player.isPlaying)
                return player;
        }

        return players.length > 0 ? players[0] : null;
    }

    // CAVA VISUALIZER
    property var cavaBars: Array(24).fill(0)

    // Independent hover state
    property bool hovered: false

    readonly property bool visualExpanded: hovered || ShellState.expanded
    property real notchScale: (hovered || ShellState.expanded)
        ? 1.090
        : 1.0

    Behavior on notchScale {

        NumberAnimation {
            duration: 50
            easing.type: Easing.OutCubic
        }
    }

    // Notch dimensions
    readonly property real targetVisualWidth: ShellState.expanded
        ? ShellState.targetWidth + cornerWing * 2
        : hovered ? 410 : 110


    // NETWORK
    readonly property bool networkConnected: {
        for (const device of Networking.devices.values) {
            if (device.connected)
                return true;
        }
        return false;
    }

    readonly property real wifiSignalStrength: {
        for (const device of Networking.devices.values) {
            if (!device.connected)
                continue;

            for (const network of device.networks.values) {
                if (network.connected)
                    return Math.round(network.signalStrength * 100);
            }
        }

        return 0;
    }
    // BATTERY
    readonly property var battery: {
        for (const device of UPower.devices.values) {
            if (device.isLaptopBattery)
                return device;
        }
        return UPower.displayDevice;
    }

    readonly property real targetVisualHeight: ShellState.expanded
            ? panelContentHeight + requestedTopPadding + requestedBottomPadding
            : hovered ? 100: collapsedHeight
        readonly property real panelContentHeight: {
        if (!ShellState.expanded)
            return 0;

    if (ShellState.panel === "launcher" || ShellState.panel === "wallpaper")
        return requestedPanel ? requestedPanel.implicitHeight : 0;

        return Math.max(
            ShellState.panelHeights[ShellState.panel] || 0,
            requestedPanel ? requestedPanel.implicitHeight : 0
        );
    }
    property bool contentRevealed: false
    property bool clockRevealed: true
    property string displayedPanel: "control"
    readonly property Item activePanel: {
        const panels = {
            "control": controlPanel,
            "launcher": launcherPanel,
            "clipboard": clipboardPanel,
            "todo": todoPanel,
            "notes": quickNotesPanel,
            "theme": themePanel,
            "wallpaper": wallpaperPanel,
            "capture": capturePanel,
            "power": powerPanel,
            "music": musicPanel,
            "notifications": notificationPanel
        };
        return panels[displayedPanel] || null;
    }
    readonly property Item requestedPanel: {
        const panels = {
            "control": controlPanel,
            "launcher": launcherPanel,
            "clipboard": clipboardPanel,
            "todo": todoPanel,
            "notes": quickNotesPanel,
            "theme": themePanel,
            "wallpaper": wallpaperPanel,
            "capture": capturePanel,
            "power": powerPanel,
            "music": musicPanel,
            "notifications": notificationPanel
        };
        return panels[ShellState.panel] || null;
    }

    function focusInitialControl() {
        if (!ShellState.expanded || !activePanel)
            return ;

        if (typeof activePanel.takeInitialFocus === "function") {
            activePanel.takeInitialFocus();
            return ;
        }
        activePanel.forceActiveFocus(Qt.TabFocusReason);
        const firstControl = activePanel.nextItemInFocusChain(true);
        if (firstControl && firstControl !== activePanel)
            firstControl.forceActiveFocus(Qt.TabFocusReason);

    }

    function moveFocus(forward) {
        const current = window.activeFocusItem;
        if (!current) {
            focusInitialControl();
            return ;
        }
        const target = current.nextItemInFocusChain(forward);
        if (target)
            target.forceActiveFocus(forward ? Qt.TabFocusReason : Qt.BacktabFocusReason);

    }

    margins.left: Math.round((screen.width - canvasWidth) / 2)
    implicitWidth: canvasWidth
    implicitHeight: canvasHeight
    color: "transparent"
    aboveWindows: true
    focusable: ShellState.expanded
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        left: true
    }

    component RollingDigit: Item {
        id: digitRoot

        property string digit: "0"
        property string previousDigit: digit
        property int digitSize: window.hovered ? 20 : 15

        readonly property real restingY: (height - outgoing.implicitHeight) / 2

        width: digitSize * 0.62
        height: digitSize * 1.45
        clip: true

        Text {
            id: outgoing

            anchors.horizontalCenter: parent.horizontalCenter
            y: digitRoot.restingY

            text: digitRoot.previousDigit
            color: Theme.foreground
            font.family: "JetBrains Mono"
            font.pixelSize: digitRoot.digitSize
            font.weight: Font.DemiBold
        }

        Text {
            id: incoming

            anchors.horizontalCenter: parent.horizontalCenter
            y: digitRoot.restingY + digitRoot.height

            text: digitRoot.digit
            color: Theme.foreground
            font.family: "JetBrains Mono"
            font.pixelSize: digitRoot.digitSize
            font.weight: Font.DemiBold
        }

        onDigitChanged: {
            outgoing.y = restingY
            incoming.y = restingY + height
            rollAnimation.restart()
        }

        ParallelAnimation {
            id: rollAnimation

            NumberAnimation {
                target: outgoing
                property: "y"
                to: digitRoot.restingY - digitRoot.height
                duration: 280
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                target: incoming
                property: "y"
                to: digitRoot.restingY
                duration: 280
                easing.type: Easing.OutCubic
            }

            onFinished: {
                digitRoot.previousDigit = digitRoot.digit
            }
        }
    }


    Connections {
        target: ShellState

        function onExpandedChanged() {
            if (ShellState.expanded) {
                window.hovered = false;
                clockRevealTimer.stop();
                window.clockRevealed = false;
                window.displayedPanel = ShellState.panel;
                window.contentRevealed = true;
                focusTimer.restart();
            } else {
                window.hovered = false;
                window.contentRevealed = false;
                window.clockRevealed = true;
            }
        }

        function onPanelChanged() {
            if (ShellState.expanded) {
                window.displayedPanel = ShellState.panel;
                window.contentRevealed = true;
                focusTimer.restart();
            }
        }
    }


    FocusScope {
        id: notchSurface

        y: window.floatOffset
        anchors.horizontalCenter: parent.horizontalCenter
        width: window.targetVisualWidth
        height: window.targetVisualHeight
        focus: true

        Behavior on y {
            NumberAnimation {
                duration: 320
                easing.type: Easing.InOutCubic
            }
        }

        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) {
                ShellState.close();
                event.accepted = true;
                return ;
            }
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
                window.moveFocus(true);
                event.accepted = true;
                return ;
            }
            if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
                window.moveFocus(false);
                event.accepted = true;
                return ;
            }
        }

        HoverHandler {
            enabled: !ShellState.expanded

            onHoveredChanged: {
                window.hovered = hovered;
            }
        }

        Rectangle {
            id: notchBody

            x: window.cornerWing
            y: 4
            width: parent.width - window.cornerWing * 2
            height: parent.height + 2
            radius: Theme.radius
            color: Theme.bg0
        }

        MultiEffect {
            source: notchBody
            anchors.fill: notchBody


            shadowEnabled: true
            shadowColor: "#99000000"
            shadowBlur: 0.75
            shadowOpacity: 0.65
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 9

        }





        Item {
            id: compactClockContainer

            anchors.left: notchBody.left
            anchors.right: notchBody.right
            anchors.top: notchBody.top
            height: notchBody.height

            opacity: (!ShellState.expanded && window.clockRevealed) ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 300
                    easing.type: Easing.OutCubic
                }
            }

            // One animated position for the entire clock group
            Item {
                id: clockGroup



                width: 75
                height: window.hovered
                    ? clockTime.height
                        + clockDivider.anchors.topMargin
                        + clockDivider.height
                        + clockDate.anchors.topMargin
                        + clockDate.height
                    : clockTime.height

                Behavior on height {
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.OutCubic
                    }
                }

                x: window.hovered
                    ? 18
                    : (110 - window.cornerWing * 2 - width) / 2

                anchors.verticalCenter: compactClockContainer.verticalCenter
                anchors.verticalCenterOffset: 0

                Behavior on anchors.verticalCenterOffset {
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on x {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutQuart
                    }
                }


                Row {
                    id: clockTime

                    x: window.hovered
                        ? 0
                        : (parent.width - width) / 2

                    anchors.top: parent.top



                    spacing: 0

                    Text {
                        text: Qt.formatDateTime(clock.date, "HH")
                        color: Theme.foreground
                        font.family: "JetBrains Mono"
                        font.pixelSize: window.hovered ? 20 : 15
                        font.weight: Font.DemiBold

                        Behavior on font.pixelSize {
                            NumberAnimation {
                                duration: 450
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Text {
                        text: ":"
                        color: Theme.foreground
                        font.family: "JetBrains Mono"
                        font.pixelSize: window.hovered ? 20 : 15
                        font.weight: Font.DemiBold

                        Behavior on font.pixelSize {
                            NumberAnimation {
                                duration: 450
                                easing.type: Easing.OutCubic
                            }
                        }

                        SequentialAnimation on opacity {
                            running: true
                            loops: Animation.Infinite
                            NumberAnimation {
                                to: 0
                                duration: 1200
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                to: 1
                                duration: 1200
                                easing.type: Easing.InOutSine
                            }
                        }
                    }


                    Row {
                        id: minuteText

                        spacing: 0

                        RollingDigit {
                            digit: Qt.formatDateTime(clock.date, "mm").charAt(0)
                            digitSize: window.hovered ? 20 : 15
                        }

                        RollingDigit {
                            digit: Qt.formatDateTime(clock.date, "mm").charAt(1)
                            digitSize: window.hovered ? 20 : 15
                        }
                    }

                }

                Rectangle {
                    id: clockDivider

                    anchors.top: clockTime.bottom
                    anchors.topMargin: 2
                    anchors.left: parent.left

                    width: parent.width + 45
                    height: 1

                    color: '#504d4d'
                    opacity: window.hovered ? 0 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 400
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    id: clockDate

                    anchors.top: clockDivider.bottom
                    anchors.topMargin: 3
                    anchors.left: parent.left

                    text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
                    color: Theme.muted
                    font.family: "JetBrains Mono"
                    font.pixelSize: 10

                    opacity: window.hovered ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 400
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }



        // NEW HOVER-EXPANDED DESIGN
        Item {
            id: hoverOverview

            anchors.fill: notchBody

            opacity: window.hovered && !ShellState.expanded ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutCubic
                }
            }


            // CENTER: CAVA VISUALIZER
            Item {
                id: overviewVisualizer

                visible: window.musicPlayer !== null && window.musicPlayer.isPlaying
                opacity: window.musicPlayer !== null ? 1 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 250
                        easing.type: Easing.OutCubic
                    }
                }

                anchors.left: parent.left
                anchors.leftMargin: 190
                anchors.right: overviewMusic.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter

                height: 48

                Row {
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: window.cavaBars

                        delegate: Rectangle {
                            required property var modelData

                            width: 3
                            height: Math.max(3, modelData * 0.42)

                            radius: 2
                            color: Theme.aqua

                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on height {
                                NumberAnimation {
                                    duration: 90
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }



            // RIGHT: NOTIFICATIONS, UPDATES & WORKSPACES
            Column {
                id: overviewActions

                anchors.right: parent.right
                anchors.rightMargin: 15
                anchors.verticalCenter: parent.verticalCenter

                width: 120
                spacing: 10

                // ACTION BUTTONS
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    // NOTIFICATIONS
                    Item {
                        width: 34
                        height: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: Theme.bg2

                            Text {
                                anchors.centerIn: parent
                                text: "󰂚"
                                color: Theme.foreground
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                            }
                        }

                        Rectangle {
                            visible: ShellState.notifications.length > 0
                            anchors.right: parent.right
                            anchors.top: parent.top

                            width: 15
                            height: 15
                            radius: 8
                            color: Theme.aqua

                            Text {
                                anchors.centerIn: parent
                                text: ShellState.notifications.length > 99
                                    ? "99+"
                                    : ShellState.notifications.length.toString()
                                color: Theme.bg0
                                font.pixelSize: 8
                                font.weight: Font.Bold
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor

                            onClicked: ShellState.show("notifications")
                        }
                    }

                    // SYSTEM UPDATES
                    Item {
                        width: 34
                        height: 34

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: Theme.bg2

                            Text {
                                anchors.centerIn: parent
                                text: "󰚰"
                                color: Theme.foreground
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 18
                            }
                        }

                        // Available updates badge
                        Rectangle {
                            visible: window.availableUpdates > 0
                            anchors.right: parent.right
                            anchors.top: parent.top
                            width: 15
                            height: 15
                            radius: 8
                            color: Theme.aqua

                            Text {
                                anchors.centerIn: parent
                                text: window.availableUpdates > 99
                                    ? "99+"
                                    : window.availableUpdates.toString()
                                color: Theme.bg0
                                font.pixelSize: 8
                                font.weight: Font.Bold
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor

                            onClicked: {
                                if (!updateInstallProcess.running)
                                    updateInstallProcess.running = true;
                            }
                        }
                    }
                }

                // WORKSPACE INDICATORS
                Row {
                    id: workspaceIndicators

                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 5

                    Repeater {
                        model: [1, 2, 3, 4, 5]

                        delegate: Item {
                            id: workspaceIndicator

                            required property var modelData

                            readonly property bool active:
                                Hyprland.focusedWorkspace
                                ? Hyprland.focusedWorkspace.id === modelData
                                : false

                            width: active ? 29 : 15
                            height: 15

                            Rectangle {
                                anchors.fill: parent
                                radius: 7.5

                                color: workspaceIndicator.active
                                    ? Theme.aqua
                                    : Theme.bg3

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 220
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }

                            Behavior on width {
                                NumberAnimation {
                                    duration: 300
                                    easing.type: Easing.OutCubic
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor

                                onClicked: {
                                    Hyprland.dispatch(
                                        "workspace " + workspaceIndicator.modelData
                                    )
                                }
                            }
                        }
                    }
                }
            }

        }


        Item {
            id: panelHost

            anchors.left: notchBody.left
            anchors.right: notchBody.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: window.contentPadding
            anchors.rightMargin: window.contentPadding
            anchors.topMargin: window.displayedTopPadding
            anchors.bottomMargin: window.displayedBottomPadding
            visible: opacity > 0
            opacity: window.contentRevealed ? 1 : 0
            clip: true

            ControlPanel {
                id: controlPanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "control"
            }

            LauncherPanel {
                id: launcherPanel

                width: parent.width
                visible: window.displayedPanel === "launcher"
            }

            ClipboardPanel {
                id: clipboardPanel

                width: parent.width
                visible: window.displayedPanel === "clipboard"
            }

            TodoPanel {
                id: todoPanel

                width: parent.width
                visible: window.displayedPanel === "todo"
            }

            QuickNotesPanel {
                id: quickNotesPanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "notes"
            }

            ThemePanel {
                id: themePanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "theme"
            }

            WallpaperPanel {
                id: wallpaperPanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "wallpaper"
            }

            CapturePanel {
                id: capturePanel

                width: parent.width
                visible: window.displayedPanel === "capture"
            }

            PowerPanel {
                id: powerPanel

                width: parent.width
                visible: window.displayedPanel === "power"
            }

            VolumePanel {
                id: volumePanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "volume"
            }

            MusicPanel {
                id: musicPanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "music"

                cavaBars: window.musicCavaBars
            }

            NotificationPanel {
                id: notificationPanel

                width: parent.width
                height: parent.height
                visible: window.displayedPanel === "notifications"
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: 400
                    easing.type: Easing.OutCubic
                }

            }

        }

        Behavior on width {
            NumberAnimation {
                duration: 350
                easing.type: Easing.OutCubic
            }
        }

        Behavior on height {
            enabled: !clipboardPanel.previewTransitionActive

            NumberAnimation {
                duration: 350
                easing.type: Easing.OutCubic
            }
        }

        scale: window.notchScale
        transformOrigin: Item.Top

        Behavior on scale {
            NumberAnimation {
                duration: 100
                easing.type: Easing.OutCubic
            }
        }

    }


    Process {
        id: monitorProcess

            command: ["bash", "-c", `
            read cpu user nice system idle iowait irq softirq steal rest < /proc/stat
            idle1=$((idle + iowait))
            total1=$((user + nice + system + idle + iowait + irq + softirq + steal))

            sleep 0.2

            read cpu user nice system idle iowait irq softirq steal rest < /proc/stat
            idle2=$((idle + iowait))
            total2=$((user + nice + system + idle + iowait + irq + softirq + steal))

            cpu=$(awk -v i1="$idle1" -v i2="$idle2" -v t1="$total1" -v t2="$total2" 'BEGIN {
                if (t2 == t1) print 0;
                else printf "%.0f", 100 * (1 - (i2-i1)/(t2-t1));
            }')

            ram=$(free | awk '/Mem:/ {printf "%.0f", $3/$2*100}')

            temp=$(sensors | awk '/Package id 0:/ {
                gsub(/[+°C]/,"",$4);
                print int($4);
                exit
            }')

            echo "$cpu $ram $temp"
            `]
        running: true

        stdout: StdioCollector {
            id: monitorOutput

            onStreamFinished: {
                const values = monitorOutput.text.trim().split(/\s+/);

                console.log("PARSED VALUES:", JSON.stringify(values));

                if (values.length >= 3) {
                    window.cpuUsage = parseInt(values[0], 10);
                    window.ramUsage = parseInt(values[1], 10);
                    window.cpuTemperature = parseInt(values[2], 10);

                    console.log("MONITOR UPDATED:",
                        window.cpuUsage,
                        window.ramUsage,
                        window.cpuTemperature);
                }
            }
        }
    }


    // SYSTEM UPDATE CHECKER
    Process {
        id: updateCheckProcess

        command: ["bash", "-c", `
            if ! command -v checkupdates >/dev/null 2>&1; then
                echo "ERROR"
                exit 1
            fi

            output=$(checkupdates --nocolor 2>/dev/null)
            status=$?

            if [ "$status" -eq 0 ]; then
                printf '%s\n' "$output" | sed '/^[[:space:]]*$/d' | wc -l
            elif [ "$status" -eq 2 ]; then
                echo 0
            else
                echo "ERROR"
                exit "$status"
            fi
        `]

        running: false

        stdout: StdioCollector {
            id: updateCheckOutput

            onStreamFinished: {
                const result = updateCheckOutput.text.trim();

                if (/^\d+$/.test(result)) {
                    window.availableUpdates = Number(result);
                    window.updateCheckFailed = false;
                } else {
                    window.updateCheckFailed = true;
                }

                console.log("Available updates:", result);
            }
        }
    }

    Timer {
        id: updateCheckTimer

        interval: 30 * 60 * 1000
        repeat: true
        running: true

        Component.onCompleted: {
            updateCheckProcess.running = true;
        }

        onTriggered: {
            if (!updateCheckProcess.running)
                updateCheckProcess.running = true;
        }
    }


    // SYSTEM UPDATE INSTALLER
    Process {
        id: updateInstallProcess

        command: [
            "kitty",
            "--hold",
            "sudo",
            "pacman",
            "-Syu"
        ]

        running: false
    }


    NotificationServer {
        id: notificationServer

        keepOnReload: true

        onNotification: notification => {
            notification.tracked = true;
            ShellState.addNotification(notification);

            console.log(
                "Notification received:",
                notification.appName,
                notification.summary
            );
        }
    }

    Timer {
        id: monitorTimer

        interval: 2000
        repeat: true
        running: true

        onTriggered: {
            if (!monitorProcess.running)
                monitorProcess.running = true;
        }
    }

    Process {
        id: cavaProcess

        command: [
            "cava",
            "-p",
            Quickshell.env("HOME") + "/.config/cava/quickshell-modern-notch.conf"
        ]

        running: true

        stdout: SplitParser {
            onRead: data => {
                const values = data.trim()
                    .split(";")
                    .filter(value => value.length > 0)
                    .map(Number);

                if (values.length > 0 && values.every(Number.isFinite)) {
                    window.cavaBars = values.map(value =>
                        Math.max(0, Math.min(100, value))
                    );
                }
            }
        }
    }

    // MUSIC PANEL CAVA
    property var musicCavaBars: []

    Process {
        id: musicCavaProcess

        command: [
            "cava",
            "-p",
            Quickshell.env("HOME") + "/.config/cava/quickshell-modern.conf"
        ]

        running: true

        stdout: SplitParser {
            onRead: data => {
                const values = data.trim()
                    .split(";")
                    .filter(value => value.length > 0)
                    .map(Number);

                if (values.length > 0 && values.every(Number.isFinite)) {
                    window.musicCavaBars = values.map(value =>
                        Math.max(0, Math.min(100, value))
                    );
                }
            }
        }
    }

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    HyprlandFocusGrab {
        windows: [window]
        active: ShellState.expanded && Backend.captureSelectionMode !== "region"
        onCleared: {
            if (ShellState.expanded && Backend.captureSelectionMode !== "region")
                ShellState.close();

        }
    }

    Timer {
        id: focusTimer
        interval: 35
        onTriggered: window.focusInitialControl()
    }

    Timer {
        id: clockRevealTimer

        interval: 250
        onTriggered: {
            if (!ShellState.expanded)
                window.clockRevealed = true;

        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: ShellState.expanded
        onActivated: ShellState.close()
    }

    mask: Region {
        item: notchBody
        topLeftRadius: Theme.radius
        topRightRadius: Theme.radius
        bottomLeftRadius: Theme.radius
        bottomRightRadius: Theme.radius
    }

    SequentialAnimation {
        running: true
        loops: Animation.Infinite

        NumberAnimation {
            target: window
            property: "floatOffset"
            to: -3
            duration: 1200
            easing.type: Easing.InOutSine
        }

        NumberAnimation {
            target: window
            property: "floatOffset"
            to: 0
            duration: 1200
            easing.type: Easing.InOutSine
        }
    }
}
