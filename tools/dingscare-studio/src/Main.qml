pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Fusion
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Window
import dingscare_studio

ApplicationWindow {
    id: app
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property real availW: Screen.desktopAvailableWidth / dpr
    readonly property real availH: Screen.desktopAvailableHeight / dpr
    readonly property bool compact: availH < 820
    width: Math.min(1120, availW - 32)
    height: Math.min(860, availH - 70)
    minimumWidth: 860
    minimumHeight: 620
    visible: true
    title: "DingScare Studio"
    color: "#0e1114"

    property int tab: 0
    property bool developerMode: false
    readonly property var studio: Backend
    readonly property color cBg: "#0e1114"
    readonly property color cSurface: "#171c22"
    readonly property color cSurface2: "#12171c"
    readonly property color cLine: "#2a323b"
    readonly property color cText: "#e8e4dc"
    readonly property color cMuted: "#8b939c"
    readonly property color cAccent: "#e0524a"
    readonly property color cGreen: "#7dc47f"

    Component.onCompleted: studio.refresh()

    function localPath(url) {
        var value = url.toString()
        if (value.indexOf("file:///") === 0) value = value.substring(8)
        else if (value.indexOf("file://") === 0) value = value.substring(7)
        return decodeURIComponent(value)
    }

    function slugify(path) {
        var base = path.split(/[\\/]/).pop()
        base = base.replace(/\.[^.]+$/, "").toLowerCase()
        base = base.replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
        return base.length ? base : "clip"
    }

    function useMedia(url) {
        var path = localPath(url)
        mediaField.text = path
        if (idField.autoValue) idField.text = "custom." + slugify(path)
    }

    component StudioButton: Button {
        id: control
        property bool primary: false
        property bool danger: false
        property string tip: ""
        implicitHeight: 34
        hoverEnabled: true
        leftPadding: 14
        rightPadding: 14
        enabled: !studio.busy
        contentItem: Text {
            text: control.text
            color: control.primary ? "#11151a" : (control.danger ? "#ff9a91" : "#dfe3e8")
            font.pixelSize: 13
            font.weight: control.primary ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        background: Rectangle {
            radius: 7
            color: control.primary
                ? (control.down ? "#b8443d" : control.hovered ? "#ef6259" : "#e0524a")
                : (control.down ? "#232b34" : control.hovered ? "#20272f" : "#171d23")
            border.width: 1
            border.color: control.primary ? "#e0524a" : (control.danger ? "#6d3a38" : "#2f3842")
            opacity: control.enabled ? 1.0 : 0.45
        }
    }

    component StudioField: TextField {
        id: control
        property bool autoValue: false
        property string tip: ""
        implicitHeight: 34
        hoverEnabled: true
        color: "#e8e4dc"
        placeholderTextColor: "#66707a"
        selectByMouse: true
        leftPadding: 10
        rightPadding: 10
        font.pixelSize: 13
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        background: Rectangle {
            radius: 6
            color: "#10151a"
            border.width: 1
            border.color: control.activeFocus ? "#e0524a" : "#2a323b"
        }
    }

    component StudioCheck: CheckBox {
        id: control
        property string tip: ""
        implicitHeight: 28
        hoverEnabled: true
        contentItem: Text {
            text: control.text
            color: "#c6ccd4"
            font.pixelSize: 13
            leftPadding: control.indicator.width + 8
            verticalAlignment: Text.AlignVCenter
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        indicator: Rectangle {
            x: 0
            y: (control.height - 18) / 2
            width: 18
            height: 18
            radius: 4
            color: control.checked ? "#e0524a" : "#10151a"
            border.width: 1
            border.color: control.checked ? "#e0524a" : "#39434e"
            Text {
                anchors.centerIn: parent
                text: "✓"
                visible: control.checked
                color: "#11151a"
                font.pixelSize: 12
                font.bold: true
            }
        }
    }

    component StudioCombo: ComboBox {
        id: control
        property string tip: ""
        implicitHeight: 34
        implicitWidth: 110
        hoverEnabled: true
        font.pixelSize: 13
        contentItem: Text {
            leftPadding: 10
            rightPadding: 24
            text: control.displayText
            color: "#e8e4dc"
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: "#10151a"
            border.width: 1
            border.color: control.activeFocus ? "#e0524a" : "#2a323b"
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        indicator: Text {
            x: control.width - width - 10
            y: (control.height - height) / 2
            text: "▾"
            color: "#8b939c"
        }
        delegate: ItemDelegate {
            id: sizeDelegate
            required property string modelData
            width: control.width
            contentItem: Text {
                text: sizeDelegate.modelData
                color: "#e8e4dc"
                font.pixelSize: 13
                leftPadding: 10
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle { color: sizeDelegate.hovered ? "#232b34" : "#10151a" }
        }
        popup: Popup {
            y: control.height + 2
            width: control.width
            implicitHeight: contentItem.implicitHeight + 8
            padding: 4
            contentItem: ListView {
                clip: true
                implicitHeight: contentHeight
                model: control.popup.visible ? control.delegateModel : null
                currentIndex: control.highlightedIndex
            }
            background: Rectangle {
                radius: 6
                color: "#10151a"
                border.width: 1
                border.color: "#2a323b"
            }
        }
    }

    Rectangle {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: app.compact ? 58 : 72
        color: app.cSurface
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: app.cLine }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            spacing: 12

            ColumnLayout {
                spacing: 0
                Text {
                    text: "DINGSCARE"
                    color: app.cAccent
                    font.pixelSize: 20
                    font.bold: true
                    font.letterSpacing: 1.5
                }
                Text {
                    text: "STUDIO · Forever 1.60.1"
                    color: app.cMuted
                    font.pixelSize: 10
                    font.letterSpacing: 1.2
                }
            }

            Item { Layout.fillWidth: true }

            ColumnLayout {
                spacing: 0
                Text {
                    text: "Repository"
                    color: app.cMuted
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignRight
                    Layout.alignment: Qt.AlignRight
                }
                Text {
                    text: studio.repoRoot
                    color: "#b6bec7"
                    font.pixelSize: 11
                    font.family: "Consolas"
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 520
                    horizontalAlignment: Text.AlignRight
                    Layout.alignment: Qt.AlignRight
                }
            }

            StudioCheck {
                text: "Developer"
                tip: "Show the Release tab for building CurseForge-style zips."
                onToggled: {
                    app.developerMode = checked
                    if (!checked && app.tab > 2) app.tab = 0
                }
            }

            BusyIndicator {
                running: studio.busy
                visible: studio.busy
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
            }
        }
    }

    Rectangle {
        id: nav
        anchors { left: parent.left; right: parent.right; top: header.bottom }
        height: app.compact ? 40 : 46
        color: app.cBg
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: app.cLine }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: app.developerMode ? ["Build flipbook", "Library", "Maintenance", "Release"] : ["Build flipbook", "Library", "Maintenance"]
                delegate: Item {
                    id: navItem
                    required property int index
                    required property string modelData
                    width: navLabel.implicitWidth + 30
                    height: app.compact ? 40 : 46
                    Text {
                        id: navLabel
                        anchors.centerIn: parent
                        text: navItem.modelData
                        color: app.tab === navItem.index ? app.cText : app.cMuted
                        font.pixelSize: 13
                        font.weight: app.tab === navItem.index ? Font.DemiBold : Font.Normal
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 2
                        color: app.cAccent
                        visible: app.tab === navItem.index
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: app.tab = navItem.index
                    }
                }
            }
        }
    }

    StackLayout {
        id: pages
        anchors {
            left: parent.left
            right: parent.right
            top: nav.bottom
            bottom: logPanel.top
        }
        currentIndex: app.tab

        // ---------------------------------------------------------------- Build
        Item {
            id: buildPage
            property alias mediaField: mediaField
            property alias idField: idField
            property alias soundField: soundField
            property alias autoDeploy: autoDeploy
            property alias sizeBox: sizeBox
            property alias preview: preview

            Rectangle {
                id: buildCard
                anchors.fill: parent
                anchors.margins: 18
                radius: 10
                color: app.cSurface
                border.width: 1
                border.color: app.cLine

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 18

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 12

                        Text {
                            text: "Add a flipbook"
                            color: app.cText
                            font.pixelSize: 17
                            font.bold: true
                        }
                        Text {
                            text: "GIF frames or a video become one power-of-two sheet in DingScare_UserMedia/Assets.lua."
                            color: app.cMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        Text { text: "Source GIF or video"; color: app.cMuted; font.pixelSize: 11 }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            StudioField {
                                id: mediaField
                                Layout.fillWidth: true
                                placeholderText: "Drop a file here or browse"
                                tip: "Animated GIF or video. Frames are tiled into a 2048px sheet."
                            }
                            StudioButton {
                                text: "Browse"
                                tip: "Choose a GIF or video."
                                onClicked: mediaDialog.open()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "Asset id"; color: app.cMuted; font.pixelSize: 11 }
                                StudioField {
                                    id: idField
                                    Layout.fillWidth: true
                                    autoValue: true
                                    placeholderText: "custom.my-scare"
                                    tip: "Unique asset id written to DingScare_UserMedia/Assets.lua. Auto-fills from the file until edited."
                                    onTextEdited: autoValue = false
                                }
                            }
                            ColumnLayout {
                                spacing: 4
                                Text { text: "Frame size"; color: app.cMuted; font.pixelSize: 11 }
                                StudioCombo {
                                    id: sizeBox
                                    model: ["128", "256", "512"]
                                    currentIndex: 1
                                    tip: "Square frame size. 256 fits 64 frames in a 2048px sheet."
                                }
                            }
                        }

                        Text { text: "Sound path"; color: app.cMuted; font.pixelSize: 11 }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            StudioField {
                                id: soundField
                                Layout.fillWidth: true
                                text: "Interface\\AddOns\\DingScare\\media\\placeholder\\scare1.ogg"
                                tip: "In-game sound path or FileDataID played with this scare."
                            }
                            StudioButton {
                                text: "Browse"
                                tip: "Choose an ogg or mp3 from disk; the in-game path still needs to point at it."
                                onClicked: soundDialog.open()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            StudioCheck {
                                id: autoDeploy
                                text: "Deploy after building"
                                checked: true
                                tip: "Run tools/deploy.ps1 into the live Forever AddOns folder after the sheet and pack are written."
                            }
                            Item { Layout.fillWidth: true }
                            StudioButton {
                                text: studio.busy ? "Working…" : "Build flipbook"
                                primary: true
                                implicitWidth: 160
                                tip: "Build the sheet, rewrite the UserMedia pack, and optionally deploy."
                                onClicked: studio.build(
                                    mediaField.text,
                                    idField.text,
                                    parseInt(sizeBox.currentText),
                                    soundField.text,
                                    autoDeploy.checked
                                )
                            }
                        }

                        Item { Layout.fillHeight: true }
                    }

                    Rectangle {
                        Layout.preferredWidth: 260
                        Layout.preferredHeight: 260
                        Layout.alignment: Qt.AlignVCenter
                        radius: 8
                        color: app.cSurface2
                        border.width: 1
                        border.color: app.cLine

                        Image {
                            id: preview
                            anchors.fill: parent
                            anchors.margins: 10
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            source: studio.sheetPath.length
                                ? "file:///" + studio.sheetPath.replace(/\\/g, "/")
                                : ""
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: preview.status !== Image.Ready
                            text: "Sheet preview"
                            color: app.cMuted
                            font.pixelSize: 12
                        }
                    }
                }
            }

            DropArea {
                anchors.fill: buildCard
                onDropped: (drop) => {
                    if (drop.urls.length > 0) app.useMedia(drop.urls[0])
                }
            }
        }

        // -------------------------------------------------------------- Library
        Item {
            Layout.fillWidth: true
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: "Scares"
                        color: app.cText
                        font.pixelSize: 18
                        font.bold: true
                    }
                    Text {
                        text: studio.scares.length ? studio.scares.split("\n").length + " registered" : "none registered"
                        color: app.cMuted
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    StudioButton {
                        text: "Refresh"
                        tip: "Re-read DefaultPack.lua and the UserMedia pack."
                        onClicked: studio.refresh()
                    }
                    StudioButton {
                        text: "Deploy"
                        tip: "Copy the addon into the live Forever folder."
                        onClicked: studio.deploy(purgeCheck.checked)
                    }
                    StudioCheck {
                        id: purgeCheck
                        text: "Purge stale files"
                        tip: "Delete files in the destination that no longer exist in the repo."
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: app.cSurface
                    border.width: 1
                    border.color: app.cLine
                    clip: true

                    ListView {
                        id: scareList
                        anchors.fill: parent
                        anchors.margins: 6
                        model: studio.scares.length ? studio.scares.split("\n") : []
                        spacing: 2
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                        delegate: Rectangle {
                            id: scareRow
                            required property string modelData
                            readonly property var parts: modelData.split("\t")
                            width: scareList.width
                            height: 46
                            radius: 6
                            color: rowHover.hovered ? "#1e252d" : "transparent"

                            HoverHandler { id: rowHover }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 10
                                Text {
                                    text: scareRow.parts[0]
                                    color: "#dfe3e8"
                                    font.family: "Consolas"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    width: 132
                                    height: 22
                                    radius: 4
                                    color: "#1d242b"
                                    border.width: 1
                                    border.color: "#2f3842"
                                    Text {
                                        anchors.centerIn: parent
                                        text: (scareRow.parts[1] || "asset") + " · " + (scareRow.parts[2] || "")
                                        color: app.cMuted
                                        font.pixelSize: 10
                                    }
                                }
                                StudioButton {
                                    text: "Remove"
                                    danger: true
                                    tip: "Delete this pack block. Custom sheets are deleted when unused; built-in placeholder media stays."
                                    onClicked: {
                                        removeDialog.target = scareRow.parts[0]
                                        removeDialog.open()
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: scareList.count === 0
                            text: "No custom scares yet. Build one on the first tab."
                            color: app.cMuted
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------- Maintenance
        Item {
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                Text {
                    text: "Maintenance"
                    color: app.cText
                    font.pixelSize: 18
                    font.bold: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    radius: 10
                    color: app.cSurface
                    border.width: 1
                    border.color: app.cLine
                    implicitHeight: 170

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 10

                        Text {
                            text: "Deploy and verify"
                            color: app.cText
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "Deploy runs tools/deploy.ps1 against the live Forever folder. Tests run the Lua spec suite and luacheck."
                            color: app.cMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                        RowLayout {
                            spacing: 10
                            StudioCheck {
                                id: purgeMain
                                text: "Purge stale files"
                                tip: "Mirror the addon folder, deleting files that no longer exist in the repo."
                            }
                            StudioButton {
                                text: "Deploy"
                                tip: "Copy the addon into the live Forever AddOns folder."
                                onClicked: studio.deploy(purgeMain.checked)
                            }
                            StudioButton {
                                text: "Run tests"
                                tip: "Run the Lua spec suite and luacheck."
                                onClicked: studio.run_tests()
                            }
                            StudioButton {
                                text: "Open repo folder"
                                tip: "Open the repository root in Explorer."
                                onClicked: Qt.openUrlExternally("file:///" + studio.repoRoot.replace(/\\/g, "/"))
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }

                Text {
                    text: "Built with Rust and Qt Bridge. Deploy and /reload are still required for the game to see changes."
                    color: app.cMuted
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }

                Item { Layout.fillHeight: true }
            }
        }
        // --------------------------------------------------------------- Release
        Item {
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                Text {
                    text: "Release packaging"
                    color: app.cText
                    font.pixelSize: 18
                    font.bold: true
                }

                Rectangle {
                    Layout.fillWidth: true
                    radius: 10
                    color: app.cSurface
                    border.width: 1
                    border.color: app.cLine
                    implicitHeight: 270

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 10

                        Text {
                            text: "CurseForge-ready zips"
                            color: app.cText
                            font.pixelSize: 14
                            font.bold: true
                        }
                        Text {
                            text: "Writes dist/DingScare-<version>.zip and, when present, dist/DingScare_UserMedia-<version>.zip. The Version field is written to ## Version: in DingScare.toc before packaging, so the TOC and both filenames match. The archive root is the addon folder; UserMedia’s pack and media are included as currently curated."
                            color: app.cMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                        RowLayout {
                            spacing: 10
                            Text {
                                text: "Version"
                                color: app.cMuted
                                font.pixelSize: 11
                            }
                            StudioField {
                                id: releaseVersionField
                                text: studio.version
                                Layout.preferredWidth: 180
                                tip: "Written to ## Version: in DingScare.toc and used in both zip names. Reload the app to refresh from the TOC."
                            }
                            StudioButton {
                                text: "Reload from TOC"
                                tip: "Re-read ## Version: from DingScare.toc and replace the field."
                                onClicked: {
                                    studio.refresh()
                                    releaseVersionField.text = studio.version
                                }
                            }
                        }
                        RowLayout {
                            spacing: 10
                            StudioButton {
                                text: "Build release zips"
                                primary: true
                                tip: "Write dist/DingScare-<version>.zip and, when present, the UserMedia zip."
                                onClicked: studio.package_release(releaseVersionField.text)
                            }
                            StudioButton {
                                text: "Open dist folder"
                                tip: "Open the folder that receives the release zips."
                                onClicked: Qt.openUrlExternally("file:///" + studio.repoRoot.replace(/\\/g, "/") + "/dist")
                            }
                        }
                        Text {
                            text: "CurseForge still needs the project uploaded under the Forever game version. The zips are the build artifact; upload is manual."
                            color: app.cMuted
                            font.pixelSize: 11
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }
    }

    Rectangle {
        id: logPanel
        anchors { left: parent.left; right: parent.right; bottom: footer.top }
        height: app.compact ? 112 : 206
        color: app.cSurface2
        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: app.cLine }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "OUTPUT"
                    color: app.cMuted
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                }
                Item { Layout.fillWidth: true }
                StudioButton {
                    text: "Clear"
                    implicitHeight: 24
                    tip: "Clear the output pane."
                    onClicked: studio.clear_log()
                }
            }

            ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                TextArea {
                    id: logArea
                    text: studio.log
                    readOnly: true
                    wrapMode: TextArea.Wrap
                    color: "#b9c2cb"
                    selectedTextColor: "#10151a"
                    selectionColor: "#e0524a"
                    font.family: "Consolas"
                    font.pixelSize: 11
                    background: Rectangle { color: "#0a0e11"; radius: 6 }
                    onTextChanged: cursorPosition = length
                }
            }
        }
    }

    Rectangle {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 28
        color: app.cSurface
        Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: app.cLine }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Text {
                text: studio.status
                color: studio.status.indexOf("Failed") === 0 ? "#ff9a91" : "#aeb7c0"
                font.pixelSize: 11
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: "Rust · Qt Bridge"
                color: "#5f6a74"
                font.pixelSize: 10
            }
        }
    }

    FileDialog {
        id: mediaDialog
        title: "Choose a GIF or video"
        nameFilters: ["GIF (*.gif)", "Videos (*.mp4 *.webm *.mov *.avi *.mkv)", "All files (*)"]
        onAccepted: app.useMedia(selectedFile)
    }

    FileDialog {
        id: soundDialog
        title: "Choose a sound"
        nameFilters: ["Audio (*.ogg *.mp3)", "All files (*)"]
        onAccepted: soundField.text = app.localPath(selectedFile)
    }

    Dialog {
        id: removeDialog
        property string target: ""
        width: 460
        modal: true
        title: "Remove scare"
        standardButtons: Dialog.Cancel | Dialog.Ok
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            color: app.cSurface
            radius: 10
            border.width: 1
            border.color: app.cLine
        }
        contentItem: Text {
            text: "Remove " + removeDialog.target + "?\nIts block is deleted from the pack. Custom flipbook sheets are deleted too; bundled placeholder media stays. Deploy afterwards."
            color: app.cText
            font.pixelSize: 12
            wrapMode: Text.Wrap
            padding: 16
        }
        onAccepted: studio.remove(removeDialog.target)
    }
}
