pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Fusion
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Dialogs
import QtQuick.Window
import dingscare_studio

ApplicationWindow {
    id: app
    // desktopAvailable* is already in device-independent pixels; dividing by the ratio shrank the window twice on scaled displays.
    readonly property real availW: Screen.desktopAvailableWidth
    readonly property real availH: Screen.desktopAvailableHeight
    readonly property bool compact: availH < 820
    // Set from Rust before the component completes when --screenshot-size is used.
    property int screenshotWidth: 0
    property int screenshotHeight: 0
    // Set from Rust by --screenshot-tab; -1 keeps the default tab.
    property int screenshotTab: -1
    // Set from Rust by --screenshot-dialog; -1 opens no dialog.
    property int screenshotDialog: -1
    width: screenshotWidth > 0 ? screenshotWidth : Math.max(320, Math.min(1120, availW - 32))
    height: screenshotHeight > 0 ? screenshotHeight : Math.max(240, Math.min(860, availH - 70))
    minimumWidth: screenshotWidth > 0 ? Math.min(860, screenshotWidth) : 860
    minimumHeight: screenshotHeight > 0 ? Math.min(620, screenshotHeight) : 620
    visible: true
    title: "DingScare Studio"
    color: app.cBg

    property int tab: 0
    property bool developerMode: false
    readonly property var studio: Backend
    readonly property var soundOptions: studio.sounds.length ? studio.sounds.split("\n") : []
    // Color tokens. No hex literal appears outside this block.
    readonly property color cBg: "#0e1114"
    readonly property color cSurface: "#171c22"
    readonly property color cSurface2: "#12171c"
    readonly property color cField: "#10151a"
    readonly property color cLog: "#0a0e11"
    readonly property color cRaised: "#1d242b"
    readonly property color cPressed: "#232b34"
    readonly property color cLine: "#2a323b"
    readonly property color cLineStrong: "#39434e"
    readonly property color cText: "#e8e4dc"
    readonly property color cTextDim: "#b6bec7"
    readonly property color cMuted: "#8b939c"
    readonly property color cPlaceholder: "#7c868f"
    readonly property color cAccent: "#e0524a"
    readonly property color cAccentHover: "#ef6259"
    readonly property color cAccentDown: "#d15c54"
    readonly property color cOnAccent: "#11151a"
    readonly property color cDanger: "#ff9a91"
    readonly property color cDangerLine: "#6d3a38"
    readonly property color cWarn: "#ffb4a8"
    readonly property color cSuccess: "#7dc47f"

    Component.onCompleted: {
        if (screenshotTab >= 5)
            developerMode = true
        if (screenshotTab >= 0)
            tab = screenshotTab
        studio.refresh()
        // A window launched by the single-file launcher can come up behind the foreground lock.
        app.requestActivate()
        if (screenshotDialog >= 0)
            openEditDialogForScreenshot()
    }

    // Follows the preview process so a finished sound returns its row to "Preview".
    Timer {
        interval: 300
        repeat: true
        running: studio.previewing.length > 0
        onTriggered: studio.poll_preview()
    }

    onTabChanged: if (tab !== 1) studio.stop_preview()
    onClosing: studio.stop_preview()

    // The sheet belongs to the source it was built from; a different file previews itself.
    property string sheetSource: ""
    property string searchQuery: ""
    readonly property var scareRows: {
        var rows = studio.scares.length ? studio.scares.split("\n") : []
        var query = searchQuery.trim().toLowerCase()
        if (query.length === 0)
            return rows
        return rows.filter(function (row) {
            return row.toLowerCase().indexOf(query) !== -1
        })
    }

    function previewUrl(path) {
        return path.length ? "file:///" + path.replace(/\\/g, "/") : ""
    }

    function isGif(path) {
        return /\.gif$/i.test(path)
    }

    function localPaths(urls) {
        var paths = []
        for (var index = 0; index < urls.length; index++)
            paths.push(localPath(urls[index]))
        return paths.join("\n")
    }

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

    function useImageMedia(url) {
        var path = localPath(url)
        imageField.text = path
        if (imageIdField.autoValue) imageIdField.text = "custom." + slugify(path)
    }

    function useFlipbookMedia(url) {
        var path = localPath(url)
        flipbookMediaField.text = path
        if (flipbookIdField.autoValue) flipbookIdField.text = "custom." + slugify(path)
    }

    function openEditDialogForScreenshot() {
        var rows = studio.scares.length ? studio.scares.split("\n") : []
        var parts = rows.length
            ? rows[0].split("\t")
            : ["custom.example-scare", "image", "user", "", "", "0.5", "0.5", "0.4", "0.4"]
        editDialog.target = parts[0]
        editDialog.soundPath = parts[3] || ""
        editDurationField.text = parts[4] || ""
        editXField.text = parts[5] || ""
        editYField.text = parts[6] || ""
        editWidthField.text = parts[7] || ""
        editHeightField.text = parts[8] || ""
        editDialog.open()
    }

    function soundPath(box) {
        if (box.currentIndex < 0) return ""
        var parts = box.displayText.split("\t")
        return parts.length > 1 ? parts[1] : ""
    }

    function soundIndex(path) {
        if (!path) return -1
        for (var index = 0; index < soundOptions.length; index++) {
            var parts = soundOptions[index].split("\t")
            if (parts.length > 1 && parts[1] === path) return index
        }
        return -1
    }

    function soundLabel(path) {
        if (!path) return "No sound"
        var parts = path.split(/[\\/]/)
        return parts[parts.length - 1] || path
    }

    // The backend stores the discovery error in repoRoot, so a non-path value means the packs could not be read.
    readonly property bool repoError: studio.repoRoot.length > 0 && !/^[A-Za-z]:[\\/]/.test(studio.repoRoot)

    // Classifies the status line by content, not by its prefix.
    readonly property string statusKind: {
        var text = studio.status ? studio.status.toLowerCase() : ""
        if (text.indexOf("fail") !== -1 || text.indexOf("error") !== -1 || text.indexOf("could not") !== -1)
            return "danger"
        if (text.length === 0 || text.indexOf("ready") === 0)
            return "muted"
        return "ok"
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
            color: !control.enabled
                ? app.cMuted
                : (control.primary ? app.cOnAccent : (control.danger ? app.cDanger : app.cTextDim))
            font.pixelSize: 13
            font.weight: control.primary ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        background: Rectangle {
            radius: 6
            color: control.primary
                ? (control.down ? app.cAccentDown : control.hovered ? app.cAccentHover : app.cAccent)
                : (control.down ? app.cField : control.hovered ? app.cPressed : app.cRaised)
            border.width: control.activeFocus ? 2 : 1
            border.color: control.activeFocus
                ? (control.primary ? app.cText : app.cAccent)
                : (control.primary ? app.cAccent : (control.danger ? app.cDangerLine : app.cLineStrong))
            opacity: control.enabled ? 1.0 : 0.45
        }
    }

    component StudioField: TextField {
        id: control
        property bool autoValue: false
        property bool numeric: false
        property bool invalid: false
        property string tip: ""
        implicitHeight: 34
        enabled: !app.studio.busy
        hoverEnabled: true
        color: control.enabled ? app.cText : app.cMuted
        placeholderTextColor: app.cPlaceholder
        selectedTextColor: app.cOnAccent
        selectionColor: app.cAccent
        selectByMouse: true
        leftPadding: 10
        rightPadding: 10
        font.pixelSize: 13
        font.family: control.numeric ? "Consolas" : Qt.application.font.family
        horizontalAlignment: control.numeric ? Text.AlignRight : Text.AlignLeft
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        background: Rectangle {
            radius: 6
            color: app.cField
            border.width: control.activeFocus || control.invalid ? 2 : 1
            border.color: control.invalid
                ? app.cDanger
                : (control.activeFocus ? app.cAccent : (control.hovered ? app.cMuted : app.cLineStrong))
            opacity: control.enabled ? 1.0 : 0.5
        }
    }

    component StudioCheck: CheckBox {
        id: control
        property string tip: ""
        property bool jobLocked: true
        implicitHeight: 32
        hoverEnabled: true
        enabled: !(app.studio.busy && control.jobLocked)
        contentItem: Text {
            text: control.text
            color: !control.enabled
                ? app.cMuted
                : (control.hovered || control.checked ? app.cText : app.cTextDim)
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
            color: control.checked ? app.cAccent : app.cField
            border.width: control.activeFocus ? 2 : 1
            border.color: control.activeFocus
                ? app.cText
                : (control.checked ? app.cAccent : (control.hovered ? app.cMuted : app.cLineStrong))
            opacity: control.enabled ? 1.0 : 0.5
            Shape {
                anchors.centerIn: parent
                width: 10
                height: 8
                visible: control.checked
                ShapePath {
                    strokeColor: app.cOnAccent
                    strokeWidth: 2
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathPolyline { path: [Qt.point(1, 4.5), Qt.point(4, 7), Qt.point(9.5, 1.5)] }
                }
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
            color: control.enabled ? app.cText : app.cMuted
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 6
            color: app.cField
            border.width: control.activeFocus ? 2 : 1
            border.color: control.activeFocus
                ? app.cAccent
                : (control.hovered ? app.cMuted : app.cLineStrong)
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        indicator: Shape {
            x: control.width - width - 10
            y: (control.height - height) / 2
            width: 9
            height: 6
            ShapePath {
                fillColor: control.enabled ? app.cMuted : app.cLineStrong
                strokeWidth: 0
                PathPolyline { path: [Qt.point(0, 0), Qt.point(9, 0), Qt.point(4.5, 6), Qt.point(0, 0)] }
            }
        }
        delegate: ItemDelegate {
            id: sizeDelegate
            required property string modelData
            width: control.width
            contentItem: Text {
                text: sizeDelegate.modelData
                color: app.cText
                font.pixelSize: 13
                leftPadding: 10
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle { color: sizeDelegate.hovered ? app.cRaised : app.cField }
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
                color: app.cField
                border.width: 1
                border.color: app.cLineStrong
            }
        }
    }

    component SoundCombo: ComboBox {
        id: control
        property string tip: ""
        property bool autoSelect: true
        property string assignedPath: ""
        property string unassignedText: "No managed sounds"
        implicitHeight: 34
        implicitWidth: 220
        enabled: count > 0 && !app.studio.busy
        hoverEnabled: true
        font.pixelSize: 13
        model: app.soundOptions
        function syncAssigned() {
            currentIndex = app.soundIndex(assignedPath)
        }
        onAssignedPathChanged: if (!autoSelect) syncAssigned()
        onCountChanged: {
            if (autoSelect) {
                if (currentIndex < 0 && count > 0) currentIndex = 0
            } else {
                syncAssigned()
            }
        }
        Component.onCompleted: {
            if (autoSelect) {
                if (currentIndex < 0 && count > 0) currentIndex = 0
            } else {
                syncAssigned()
            }
        }
        contentItem: Text {
            leftPadding: 10
            rightPadding: 24
            text: control.count > 0 && control.currentIndex >= 0
                ? control.displayText.split("\t")[0]
                : control.unassignedText
            color: control.enabled ? app.cText : app.cMuted
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        background: Rectangle {
            radius: 6
            color: app.cField
            border.width: control.activeFocus ? 2 : 1
            border.color: control.activeFocus
                ? app.cAccent
                : (control.hovered ? app.cMuted : app.cLineStrong)
        }
        ToolTip.visible: control.tip.length > 0 && control.hovered
        ToolTip.text: control.tip
        ToolTip.delay: 600
        indicator: Shape {
            x: control.width - width - 10
            y: (control.height - height) / 2
            width: 9
            height: 6
            ShapePath {
                fillColor: control.enabled ? app.cMuted : app.cLineStrong
                strokeWidth: 0
                PathPolyline { path: [Qt.point(0, 0), Qt.point(9, 0), Qt.point(4.5, 6), Qt.point(0, 0)] }
            }
        }
        delegate: ItemDelegate {
            id: soundDelegate
            required property string modelData
            width: control.width
            contentItem: Text {
                text: modelData.split("\t")[0]
                color: app.cText
                font.pixelSize: 13
                leftPadding: 10
                verticalAlignment: Text.AlignVCenter
            }
            background: Rectangle { color: soundDelegate.hovered ? app.cRaised : app.cField }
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
                color: app.cField
                border.width: 1
                border.color: app.cLineStrong
            }
        }
    }

    component StudioScrollBar: ScrollBar {
        id: control
        policy: ScrollBar.AsNeeded
        width: 8
        padding: 1
        background: Rectangle {
            implicitWidth: 6
            radius: 3
            color: app.cSurface2
            opacity: 0.7
        }
        contentItem: Rectangle {
            implicitWidth: 6
            radius: 3
            color: control.pressed
                ? app.cTextDim
                : (control.hovered ? app.cMuted : app.cLineStrong)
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
                    font.pixelSize: 12
                    font.letterSpacing: 1.2
                }
            }

            Item { Layout.fillWidth: true }

            ColumnLayout {
                spacing: 0
                Text {
                    text: "Repository"
                    color: app.cMuted
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignRight
                    Layout.alignment: Qt.AlignRight
                }
                Text {
                    text: app.repoError ? "not found" : studio.repoRoot
                    color: app.repoError ? app.cDanger : app.cTextDim
                    font.pixelSize: 12
                    font.family: app.repoError ? Qt.application.font.family : "Consolas"
                    elide: Text.ElideMiddle
                    Layout.maximumWidth: 520
                    horizontalAlignment: Text.AlignRight
                    Layout.alignment: Qt.AlignRight
                }
            }

            StudioCheck {
                text: "Developer"
                jobLocked: false
                tip: "Show the Release tab for building CurseForge-style zips."
                onToggled: {
                    app.developerMode = checked
                    if (!checked && app.tab > 4) app.tab = 0
                }
            }

            Rectangle {
                visible: studio.busy
                Layout.preferredWidth: 8
                Layout.preferredHeight: 8
                radius: 2
                color: app.cAccent
                SequentialAnimation on opacity {
                    running: studio.busy
                    loops: Animation.Infinite
                    NumberAnimation { from: 1.0; to: 0.25; duration: 600; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.25; to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                }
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
                model: app.developerMode
                    ? ["Image", "Audio", "Flipbook", "Library", "Maintenance", "Release"]
                    : ["Image", "Audio", "Flipbook", "Library", "Maintenance"]
                delegate: Item {
                    id: navItem
                    required property int index
                    required property string modelData
                    width: navLabel.implicitWidth + 30
                    height: app.compact ? 40 : 46
                    activeFocusOnTab: true
                    Keys.onSpacePressed: app.tab = navItem.index
                    Keys.onReturnPressed: app.tab = navItem.index
                    Keys.onEnterPressed: app.tab = navItem.index
                    HoverHandler { id: navHover }
                    Text {
                        id: navLabel
                        anchors.centerIn: parent
                        text: navItem.modelData
                        color: app.tab === navItem.index || navItem.activeFocus || navHover.hovered ? app.cText : app.cMuted
                        opacity: app.studio.busy ? 0.5 : 1.0
                        font.pixelSize: 13
                        font.weight: app.tab === navItem.index ? Font.DemiBold : Font.Normal
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 2
                        color: navItem.activeFocus
                            ? app.cText
                            : (app.tab === navItem.index
                                ? app.cAccent
                                : (navHover.hovered ? app.cLineStrong : "transparent"))
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            navItem.forceActiveFocus()
                            app.tab = navItem.index
                        }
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

        // ----------------------------------------------------------------- Image
        Item {
            id: imagePage

            Rectangle {
                id: imageCard
                anchors.fill: parent
                anchors.margins: 16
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
                            text: "Add an image scare"
                            color: app.cText
                            font.pixelSize: 16
                            font.bold: true
                        }
                        Text {
                            text: "The image is copied under DingScare_UserMedia/media/images and registered as an image scare."
                            color: app.cMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        Text { text: "Image file"; color: app.cMuted; font.pixelSize: 12 }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            StudioField {
                                id: imageField
                                Layout.fillWidth: true
                                placeholderText: "Drop a PNG or JPEG here or browse"
                                tip: "PNG or JPEG copied into the UserMedia image pack."
                            }
                            StudioButton {
                                text: "Browse"
                                tip: "Choose a PNG or JPEG."
                                onClicked: imageDialog.open()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { text: "Asset id"; color: app.cMuted; font.pixelSize: 12 }
                                StudioField {
                                    id: imageIdField
                                    Layout.fillWidth: true
                                    autoValue: true
                                    placeholderText: "custom.my-image"
                                    tip: "Unique id written to DingScare_UserMedia/Assets.lua."
                                    onTextEdited: autoValue = false
                                }
                            }
                            ColumnLayout {
                                spacing: 4
                                Text { text: "Duration (s)"; color: app.cMuted; font.pixelSize: 12 }
                                StudioField {
                                    id: imageDurationField
                                    Layout.preferredWidth: 100
                                    numeric: true
                                    text: "1.0"
                                    tip: "How long the image stays on screen, from 0.1 to 10 seconds."
                                }
                            }
                        }

                        Text { text: "Sound"; color: app.cMuted; font.pixelSize: 12 }
                        SoundCombo {
                            id: imageSoundBox
                            Layout.fillWidth: true
                            tip: "A reusable sound imported on the Audio tab."
                        }
                        Text {
                            visible: app.soundOptions.length === 0
                            text: "Import an OGG or MP3 on the Audio tab first."
                            color: app.cWarn
                            font.pixelSize: 12
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            StudioCheck {
                                id: imageAutoDeploy
                                text: "Deploy after creating"
                                checked: true
                                tip: "Run tools/deploy.ps1 after the image and pack are written."
                            }
                            Item { Layout.fillWidth: true }
                            StudioButton {
                                text: studio.busy ? "Working…" : "Create image scare"
                                primary: true
                                implicitWidth: 180
                                tip: "Copy the image, register the scare, and optionally deploy."
                                onClicked: studio.create_image(
                                    imageField.text,
                                    imageIdField.text,
                                    parseFloat(imageDurationField.text),
                                    app.soundPath(imageSoundBox),
                                    imageAutoDeploy.checked
                                )
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 300
                        Layout.minimumWidth: 240
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignVCenter
                        radius: 10
                        color: app.cSurface2
                        border.width: 1
                        border.color: app.cLine

                        Image {
                            id: imagePreview
                            anchors.fill: parent
                            anchors.margins: 10
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            source: imageField.text.length
                                ? "file:///" + imageField.text.replace(/\\/g, "/")
                                : ""
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: imagePreview.status !== Image.Ready
                            text: "Awaiting media"
                            color: app.cMuted
                            font.pixelSize: 12
                        }
                    }
                }
            }

            DropArea {
                anchors.fill: imageCard
                onDropped: (drop) => {
                    if (drop.urls.length > 0) app.useImageMedia(drop.urls[0])
                }
            }
        }

        // ----------------------------------------------------------------- Audio
        Item {
            id: audioPage
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: "Managed sounds"
                        color: app.cText
                        font.pixelSize: 16
                        font.bold: true
                    }
                    Text {
                        text: app.soundOptions.length ? app.soundOptions.length + " available" : "none imported"
                        color: app.cMuted
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    StudioButton {
                        text: studio.busy ? "Working…" : "Import audio"
                        primary: true
                        tip: "Copy one or more OGG or MP3 files into DingScare_UserMedia/media/sounds."
                        onClicked: audioDialog.open()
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
                        id: soundList
                        anchors.fill: parent
                        anchors.margins: 6
                        model: app.soundOptions
                        spacing: 2
                        ScrollBar.vertical: StudioScrollBar { }

                        delegate: Rectangle {
                            id: soundRow
                            required property string modelData
                            readonly property var parts: modelData.split("\t")
                            width: soundList.width
                            height: 48
                            radius: 6
                            color: soundHover.hovered ? app.cRaised : "transparent"

                            HoverHandler { id: soundHover }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 2
                                radius: 1
                                color: app.cAccent
                                opacity: studio.previewing === soundRow.parts[0] ? 1 : 0
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 10
                                Text {
                                    text: soundRow.parts[0]
                                    color: app.cTextDim
                                    font.family: "Consolas"
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: soundRow.parts[1] || ""
                                    color: app.cMuted
                                    font.pixelSize: 12
                                    elide: Text.ElideMiddle
                                    Layout.maximumWidth: 300
                                }
                                StudioButton {
                                    text: studio.previewing === soundRow.parts[0] ? "Stop" : "Preview"
                                    enabled: !studio.busy && studio.canPreview
                                    tip: "Play this sound with ffplay from PATH."
                                    onClicked: studio.preview_sound(soundRow.parts[0])
                                }
                                StudioButton {
                                    text: studio.busy ? "Removing…" : "Remove"
                                    danger: true
                                    tip: "Delete this sound. Sounds still used by a scare are refused."
                                    onClicked: studio.delete_sound(soundRow.parts[0])
                                }
                            }
                        }

                        Column {
                            width: Math.min(soundList.width - 40, 560)
                            anchors.centerIn: parent
                            spacing: 6
                            visible: soundList.count === 0
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: app.repoError
                                    ? "Cannot read the managed sounds."
                                    : (studio.busy ? "Reading managed sounds…" : "No managed sounds yet.")
                                color: app.repoError ? app.cDanger : (studio.busy ? app.cMuted : app.cTextDim)
                                font.pixelSize: 13
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: app.repoError
                                width: parent.width
                                text: studio.repoRoot
                                color: app.cMuted
                                font.family: "Consolas"
                                font.pixelSize: 12
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !studio.busy && !app.repoError
                                text: "Import an OGG or MP3 to register one."
                                color: app.cMuted
                                font.pixelSize: 12
                            }
                        }
                    }

                    DropArea {
                        anchors.fill: parent
                        onDropped: (drop) => {
                            if (drop.urls.length > 0) studio.import_sounds(app.localPaths(drop.urls))
                        }
                    }
                }

                Text {
                    text: "Sounds are copied into DingScare_UserMedia/media/sounds. Image and Flipbook scares select from this list."
                    color: app.cMuted
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }

        // -------------------------------------------------------------- Flipbook
        Item {
            id: flipbookPage

            Rectangle {
                id: flipbookCard
                anchors.fill: parent
                anchors.margins: 16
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
                            font.pixelSize: 16
                            font.bold: true
                        }
                        Text {
                            text: "GIF frames or a video become one power-of-two sheet in DingScare_UserMedia/Assets.lua."
                            color: app.cMuted
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }

                        Text { text: "Source GIF or video"; color: app.cMuted; font.pixelSize: 12 }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            StudioField {
                                id: flipbookMediaField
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
                                Text { text: "Asset id"; color: app.cMuted; font.pixelSize: 12 }
                                StudioField {
                                    id: flipbookIdField
                                    Layout.fillWidth: true
                                    autoValue: true
                                    placeholderText: "custom.my-scare"
                                    tip: "Unique asset id written to DingScare_UserMedia/Assets.lua. Auto-fills from the file until edited."
                                    onTextEdited: autoValue = false
                                }
                            }
                            ColumnLayout {
                                spacing: 4
                                Text { text: "Frame size"; color: app.cMuted; font.pixelSize: 12 }
                                StudioCombo {
                                    id: flipbookSizeBox
                                    model: ["128", "256", "512"]
                                    currentIndex: 1
                                    tip: "Square frame size. 256 fits 64 frames in a 2048px sheet."
                                }
                            }
                        }

                        Text { text: "Sound"; color: app.cMuted; font.pixelSize: 12 }
                        SoundCombo {
                            id: flipbookSoundBox
                            Layout.fillWidth: true
                            tip: "A reusable sound imported on the Audio tab."
                        }
                        Text {
                            visible: app.soundOptions.length === 0
                            text: "Import an OGG or MP3 on the Audio tab first."
                            color: app.cWarn
                            font.pixelSize: 12
                        }

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            StudioCheck {
                                id: flipbookAutoDeploy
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
                                onClicked: {
                                    app.sheetSource = flipbookMediaField.text
                                    studio.build(
                                        flipbookMediaField.text,
                                        flipbookIdField.text,
                                        parseInt(flipbookSizeBox.currentText),
                                        app.soundPath(flipbookSoundBox),
                                        flipbookAutoDeploy.checked
                                    )
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 300
                        Layout.minimumWidth: 240
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignVCenter
                        radius: 10
                        color: app.cSurface2
                        border.width: 1
                        border.color: app.cLine

                        Image {
                            id: flipbookPreview
                            anchors.fill: parent
                            anchors.margins: 10
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            readonly property bool showsSheet: studio.sheetPath.length > 0
                                && flipbookMediaField.text === app.sheetSource
                            source: showsSheet
                                ? app.previewUrl(studio.sheetPath)
                                : (app.isGif(flipbookMediaField.text)
                                    ? app.previewUrl(flipbookMediaField.text)
                                    : "")
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: flipbookPreview.status !== Image.Ready
                            text: flipbookPreview.showsSheet ? "Awaiting sheet" : "Awaiting source"
                            color: app.cMuted
                            font.pixelSize: 12
                        }
                    }
                }
            }

            DropArea {
                anchors.fill: flipbookCard
                onDropped: (drop) => {
                    if (drop.urls.length > 0) app.useFlipbookMedia(drop.urls[0])
                }
            }
        }

        // -------------------------------------------------------------- Library
        Item {
            Layout.fillWidth: true
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: "Scares"
                        color: app.cText
                        font.pixelSize: 16
                        font.bold: true
                    }
                    Text {
                        text: {
                            var total = studio.scares.length ? studio.scares.split("\n").length : 0
                            if (app.searchQuery.length === 0)
                                return total ? total + " registered" : "none registered"
                            return app.scareRows.length + " of " + total
                        }
                        color: app.cMuted
                        font.pixelSize: 12
                    }
                    Item { Layout.fillWidth: true }
                    StudioField {
                        Layout.preferredWidth: 220
                        placeholderText: "Search scares"
                        tip: "Filter by asset id, kind, or sound."
                        onTextChanged: app.searchQuery = text
                    }
                    StudioButton {
                        text: studio.busy ? "Reading…" : "Refresh"
                        tip: "Re-read DefaultPack.lua and the UserMedia pack."
                        onClicked: studio.refresh()
                    }
                    StudioButton {
                        text: studio.busy ? "Working…" : "Deploy"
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
                        model: app.scareRows
                        spacing: 2
                        ScrollBar.vertical: StudioScrollBar { }

                        delegate: Rectangle {
                            id: scareRow
                            required property string modelData
                            readonly property var parts: modelData.split("\t")
                            width: scareList.width
                            height: 48
                            radius: 6
                            color: rowHover.hovered ? app.cRaised : "transparent"

                            HoverHandler { id: rowHover }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 2
                                radius: 1
                                color: app.cAccent
                                opacity: rowHover.hovered ? 1 : 0
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 10
                                Text {
                                    text: scareRow.parts[0]
                                    color: app.cTextDim
                                    font.family: "Consolas"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                Text {
                                    text: app.soundLabel(scareRow.parts[3])
                                    color: app.cMuted
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                    Layout.preferredWidth: 150
                                }
                                Rectangle {
                                    Layout.preferredWidth: 96
                                    Layout.preferredHeight: 22
                                    radius: 4
                                    color: app.cRaised
                                    border.width: 1
                                    border.color: app.cLineStrong
                                    Text {
                                        anchors.centerIn: parent
                                        text: (scareRow.parts[1] || "asset").toUpperCase()
                                        color: app.cTextDim
                                        font.pixelSize: 12
                                        font.letterSpacing: 1
                                    }
                                }
                                Rectangle {
                                    visible: scareRow.parts[2] === "built-in"
                                    Layout.preferredWidth: 82
                                    Layout.preferredHeight: 22
                                    radius: 4
                                    color: "transparent"
                                    border.width: 1
                                    border.color: app.cAccent
                                    Text {
                                        anchors.centerIn: parent
                                        text: "BUILT-IN"
                                        color: app.cAccent
                                        font.pixelSize: 12
                                        font.letterSpacing: 1
                                    }
                                }
                                StudioButton {
                                    text: "Edit"
                                    tip: "Edit this scare's sound, duration, and default geometry."
                                    onClicked: {
                                        editDialog.target = scareRow.parts[0]
                                        editDialog.soundPath = scareRow.parts[3] || ""
                                        editDurationField.text = scareRow.parts[4] || ""
                                        editXField.text = scareRow.parts[5] || ""
                                        editYField.text = scareRow.parts[6] || ""
                                        editWidthField.text = scareRow.parts[7] || ""
                                        editHeightField.text = scareRow.parts[8] || ""
                                        editDialog.open()
                                    }
                                }
                                StudioButton {
                                    text: "Remove"
                                    danger: true
                                    tip: "Delete this pack block. Custom sheets and images are deleted when unused; other media stays."
                                    onClicked: {
                                        removeDialog.target = scareRow.parts[0]
                                        removeDialog.open()
                                    }
                                }
                            }
                        }

                        Column {
                            width: Math.min(scareList.width - 40, 560)
                            anchors.centerIn: parent
                            spacing: 6
                            visible: scareList.count === 0
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: app.repoError
                                    ? "Cannot read the addon packs."
                                    : (studio.busy
                                        ? "Reading packs…"
                                        : (app.searchQuery.length ? "No scares match." : "No scares registered yet."))
                                color: app.repoError ? app.cDanger : (studio.busy ? app.cMuted : app.cTextDim)
                                font.pixelSize: 13
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: app.repoError
                                width: parent.width
                                text: studio.repoRoot
                                color: app.cMuted
                                font.family: "Consolas"
                                font.pixelSize: 12
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !studio.busy && !app.repoError && app.searchQuery.length === 0
                                text: "Create one on the Image or Flipbook tab."
                                color: app.cMuted
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------- Maintenance
        Item {
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 14

                Text {
                    text: "Maintenance"
                    color: app.cText
                    font.pixelSize: 16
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
                        anchors.margins: 16
                        spacing: 10

                        Text {
                            text: "Deploy and verify"
                            color: app.cText
                            font.pixelSize: 13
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
                                text: studio.busy ? "Working…" : "Deploy"
                                tip: "Copy the addon into the live Forever AddOns folder."
                                onClicked: studio.deploy(purgeMain.checked)
                            }
                            StudioButton {
                                text: studio.busy ? "Running…" : "Run tests"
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
                    font.pixelSize: 12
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
                anchors.margins: 16
                spacing: 14

                Text {
                    text: "Release packaging"
                    color: app.cText
                    font.pixelSize: 16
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
                        anchors.margins: 16
                        spacing: 10

                        Text {
                            text: "CurseForge-ready zips"
                            color: app.cText
                            font.pixelSize: 13
                            font.bold: true
                        }
                        Text {
                            text: "Writes dist/DingScare-<version>.zip, dist/DingScare_UserMedia-<version>.zip and, when the portable studio is built, dist/DingScareStudio-<version>.zip. The Version field is written to ## Version: in DingScare.toc before packaging, so the TOC and the filenames match. The archive root is the addon folder; UserMedia’s pack and media are included as currently curated; the studio zip holds DingScareStudio.exe alone."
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
                                font.pixelSize: 12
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
                                text: studio.busy ? "Working…" : "Build release zips"
                                primary: true
                                tip: "Write dist/DingScare-<version>.zip, the UserMedia zip, and the portable studio zip."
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
                            font.pixelSize: 12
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
                    font.pixelSize: 12
                    font.letterSpacing: 1.2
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
                ScrollBar.vertical: StudioScrollBar { }

                TextArea {
                    id: logArea
                    text: studio.log
                    readOnly: true
                    wrapMode: TextArea.Wrap
                    color: app.cTextDim
                    selectedTextColor: app.cOnAccent
                    selectionColor: app.cAccent
                    font.family: "Consolas"
                    font.pixelSize: 12
                    background: Rectangle {
                        color: app.cLog
                        radius: 6
                        border.width: logArea.activeFocus ? 2 : 0
                        border.color: app.cAccent
                    }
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
            spacing: 8
            Rectangle {
                Layout.preferredWidth: 6
                Layout.preferredHeight: 6
                radius: 2
                color: app.statusKind === "danger"
                    ? app.cDanger
                    : (app.statusKind === "ok" ? app.cSuccess : app.cMuted)
            }
            Text {
                text: studio.status
                color: app.statusKind === "danger"
                    ? app.cDanger
                    : (app.statusKind === "ok" ? app.cTextDim : app.cMuted)
                font.pixelSize: 12
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: "Rust · Qt Bridge"
                color: app.cMuted
                font.pixelSize: 12
            }
        }
    }

    FileDialog {
        id: mediaDialog
        title: "Choose a GIF or video"
        nameFilters: ["GIF (*.gif)", "Videos (*.mp4 *.webm *.mov *.avi *.mkv)", "All files (*)"]
        onAccepted: app.useFlipbookMedia(selectedFile)
    }

    FileDialog {
        id: imageDialog
        title: "Choose an image"
        nameFilters: ["Images (*.png *.jpg *.jpeg)", "All files (*)"]
        onAccepted: app.useImageMedia(selectedFile)
    }

    FileDialog {
        id: audioDialog
        title: "Import sounds"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Audio (*.ogg *.mp3)", "All files (*)"]
        onAccepted: studio.import_sounds(app.localPaths(selectedFiles))
    }

    Dialog {
        id: editDialog
        property string target: ""
        property string soundPath: ""
        width: 560
        modal: true
        title: "Edit scare"
        anchors.centerIn: Overlay.overlay
        onOpened: {
            editSoundBox.currentIndex = app.soundIndex(editDialog.soundPath)
            editSilent.checked = editDialog.soundPath.length > 0
                && editDialog.soundPath === studio.silencePath
        }
        background: Rectangle {
            color: app.cSurface
            radius: 10
            border.width: 1
            border.color: app.cLine
        }
        header: Rectangle {
            color: app.cSurface
            implicitHeight: 44
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: editDialog.title
                color: app.cText
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: app.cLine
            }
        }
        contentItem: ColumnLayout {
            width: 520
            spacing: 9

            Text {
                text: editDialog.target
                color: app.cText
                font.family: "Consolas"
                font.pixelSize: 13
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Text {
                text: "Sound"
                color: app.cMuted
                font.pixelSize: 12
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                SoundCombo {
                    id: editSoundBox
                    Layout.fillWidth: true
                    autoSelect: false
                    assignedPath: editDialog.soundPath
                    unassignedText: app.soundLabel(editDialog.soundPath)
                    enabled: count > 0 && !app.studio.busy && !editSilent.checked
                    tip: "A managed sound from the Audio tab."
                }
                StudioCheck {
                    id: editSilent
                    text: "Silent"
                    enabled: studio.canSilence
                    tip: "Assign silence.ogg, a 1 second silent clip. The addon still sees a sound."
                    onToggled: {
                        if (checked) {
                            studio.ensure_silence()
                        } else {
                            editSoundBox.currentIndex = app.soundIndex(editDialog.soundPath)
                        }
                    }
                }
            }
            Text {
                visible: editSilent.checked
                text: "Assigns silence.ogg, written into the sounds folder on first use."
                color: app.cMuted
                font.pixelSize: 12
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Text {
                text: "Duration (seconds; blank uses the default)"
                color: app.cMuted
                font.pixelSize: 12
            }
            StudioField {
                id: editDurationField
                Layout.fillWidth: true
                placeholderText: "Default"
                tip: "Images: seconds on screen. Flipbooks: animation length."
            }
            Text {
                text: "Default geometry (screen fractions; blank uses the addon defaults)"
                color: app.cMuted
                font.pixelSize: 12
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 4
                columnSpacing: 10
                rowSpacing: 6
                Text { text: "X"; color: app.cMuted; font.pixelSize: 12 }
                Text { text: "Y"; color: app.cMuted; font.pixelSize: 12 }
                Text { text: "Width"; color: app.cMuted; font.pixelSize: 12 }
                Text { text: "Height"; color: app.cMuted; font.pixelSize: 12 }
                StudioField {
                    id: editXField
                    Layout.fillWidth: true
                    numeric: true
                    placeholderText: "0.5"
                    tip: "Center X, 0 left to 1 right."
                }
                StudioField {
                    id: editYField
                    Layout.fillWidth: true
                    numeric: true
                    placeholderText: "0.5"
                    tip: "Center Y, 0 top to 1 bottom."
                }
                StudioField {
                    id: editWidthField
                    Layout.fillWidth: true
                    numeric: true
                    placeholderText: "0.4"
                    tip: "Width as a screen fraction, above 0."
                }
                StudioField {
                    id: editHeightField
                    Layout.fillWidth: true
                    numeric: true
                    placeholderText: "0.4"
                    tip: "Height as a screen fraction, above 0."
                }
            }
            Text {
                text: "These are pack defaults. The in-game editor still owns per-character overrides."
                color: app.cMuted
                font.pixelSize: 12
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
        footer: Item {
            implicitHeight: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 8
                Item { Layout.fillWidth: true }
                StudioButton {
                    text: "Cancel"
                    onClicked: editDialog.reject()
                }
                StudioButton {
                    text: studio.busy ? "Saving…" : "Save"
                    primary: true
                    onClicked: editDialog.accept()
                }
            }
        }
        onAccepted: studio.save_scare(
            editDialog.target,
            editSilent.checked ? studio.silencePath : (app.soundPath(editSoundBox) || editDialog.soundPath),
            editDurationField.text,
            editXField.text,
            editYField.text,
            editWidthField.text,
            editHeightField.text
        )
    }

    Dialog {
        id: removeDialog
        property string target: ""
        width: 460
        modal: true
        title: "Remove scare"
        anchors.centerIn: Overlay.overlay
        background: Rectangle {
            color: app.cSurface
            radius: 10
            border.width: 1
            border.color: app.cLine
        }
        header: Rectangle {
            color: app.cSurface
            implicitHeight: 44
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: removeDialog.title
                color: app.cText
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: app.cLine
            }
        }
        contentItem: Text {
            text: "Remove " + removeDialog.target + "?\nIts block is deleted from the pack. Custom flipbook sheets and images are deleted when unused; other media stays. Deploy afterwards."
            color: app.cText
            font.pixelSize: 12
            wrapMode: Text.Wrap
            padding: 16
        }
        footer: Item {
            implicitHeight: 52
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 8
                Item { Layout.fillWidth: true }
                StudioButton {
                    text: "Cancel"
                    onClicked: removeDialog.reject()
                }
                StudioButton {
                    text: studio.busy ? "Removing…" : "Remove"
                    danger: true
                    onClicked: removeDialog.accept()
                }
            }
        }
        onAccepted: studio.remove(removeDialog.target)
    }
}
