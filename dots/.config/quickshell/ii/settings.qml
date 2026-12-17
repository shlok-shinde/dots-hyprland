//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings
import qs.modules.common.functions as CF

ApplicationWindow {
    id: root
    property string firstRunFilePath: CF.FileUtils.trimFileProtocol(`${Directories.state}/user/first_run.txt`)
    property string firstRunFileContent: "This file is just here to confirm you've been greeted :>"
    property real contentPadding: 8
    property bool showNextTime: false
    property var pages: [
        {
            name: Translation.tr("Quick"),
            icon: "instant_mix",
            component: "modules/settings/QuickConfig.qml"
        },
        {
            name: Translation.tr("General"),
            icon: "browse",
            component: "modules/settings/GeneralConfig.qml"
        },
        {
            name: Translation.tr("Bar"),
            icon: "toast",
            iconRotation: 180,
            component: "modules/settings/BarConfig.qml"
        },
        {
            name: Translation.tr("Background"),
            icon: "texture",
            component: "modules/settings/BackgroundConfig.qml"
        },
        {
            name: Translation.tr("Interface"),
            icon: "bottom_app_bar",
            component: "modules/settings/InterfaceConfig.qml"
        },
        {
            name: Translation.tr("Services"),
            icon: "settings",
            component: "modules/settings/ServicesConfig.qml"
        },
        {
            name: Translation.tr("Shortcuts"),
            icon: "keyboard",
            component: "modules/settings/ShortcutsConfig.qml"
        },
        {
            name: Translation.tr("Default apps"),
            icon: "apps",
            component: "modules/settings/DefaultAppsConfig.qml"
        },
        {
            name: Translation.tr("Advanced"),
            icon: "construction",
            component: "modules/settings/AdvancedConfig.qml"
        },
        {
            name: Translation.tr("About"),
            icon: "info",
            component: "modules/settings/About.qml"
        }
    ]
    property int currentPage: 0
    property string query: ""
    readonly property var results: settingsSearch.search(root.query)
    property var pendingEntry: null // the search result to show once its page is open
    onCurrentPageChanged: searchField.text = "" // a page picked in the rail ends the search

    SettingsSearch {
        id: settingsSearch
        pages: root.pages
    }

    function openResult(entry) {
        if (!entry) return;
        searchField.text = "";
        searchField.focus = false;
        root.pendingEntry = entry;
        if (root.currentPage !== entry.page) root.currentPage = entry.page; // reveal() runs when the page is in
        else Qt.callLater(root.reveal);
    }

    // The control a search result names, on the open page: the first with its
    // label in its section (hidden ones skipped)
    function findTarget(page, entry) {
        const label = settingsSearch.shown(entry, entry.label);
        const section = entry.section ? settingsSearch.shown(entry, entry.section) : "";
        const props = ["text", "title", "mainText", "buttonText", "placeholderText"];
        const matches = [];
        function visit(item, inSection) {
            if (!item || item.visible === false) return;
            const here = inSection || (section !== "" && item.title === section);
            if (props.some(prop => item[prop] === label)) {
                matches.push({ item: item, here: here });
                return;
            }
            for (const child of item.children ?? []) visit(child, here);
        }
        visit(page.contentItem, section === "");
        return (matches.find(match => match.here) ?? matches[0])?.item ?? null;
    }

    // Scroll the result into view and light it up for a moment
    function reveal() {
        const entry = root.pendingEntry;
        root.pendingEntry = null;
        const page = pageLoader.item;
        if (!entry || entry.isPage || !page || !page.contentItem) return;
        let target = root.findTarget(page, entry);
        if (!target) return;
        if (entry.keys) target = target.parent; // a shortcut: its whole row
        const box = target.mapToItem(page.contentItem, 0, 0);
        const height = entry.isSection && target.children.length > 0 ? target.children[0].height : target.height;
        page.contentY = Math.max(0, Math.min(box.y - page.height * 0.25, page.contentHeight - page.height));
        highlightComponent.createObject(page.contentItem, {
            x: box.x - 10, y: box.y - 6, width: target.width + 20, height: height + 12
        });
    }

    Component {
        id: highlightComponent
        Rectangle {
            id: flash
            z: -1
            radius: Appearance.rounding.normal
            color: Appearance.colors.colPrimary
            opacity: 0
            SequentialAnimation on opacity {
                running: true
                NumberAnimation { to: 0.3; duration: 250; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 450 }
                NumberAnimation { to: 0.12; duration: 300; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0.3; duration: 300; easing.type: Easing.InOutSine }
                PauseAnimation { duration: 500 }
                NumberAnimation { to: 0; duration: 800; easing.type: Easing.InOutCubic }
                ScriptAction { script: flash.destroy() }
            }
        }
    }

    visible: true
    onClosing: Qt.quit()
    title: "illogical-impulse Settings"

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0 // Settings app always only sets one var at a time so delay isn't needed
    }

    minimumWidth: 750
    minimumHeight: 500
    width: 1100
    height: 750
    color: Appearance.m3colors.m3background

    ColumnLayout {
        anchors {
            fill: parent
            margins: contentPadding
        }

        Keys.onPressed: (event) => {
            if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_F) {
                searchField.forceActiveFocus();
                searchField.selectAll();
                event.accepted = true;
                return;
            }
            // Typing anywhere starts a search
            if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                    && event.text.length === 1 && event.text.trim() !== "" && event.text.charCodeAt(0) >= 32) {
                searchField.forceActiveFocus();
                searchField.insert(searchField.cursorPosition, event.text);
                event.accepted = true;
                return;
            }
            if (event.modifiers === Qt.ControlModifier) {
                if (event.key === Qt.Key_PageDown) {
                    root.currentPage = Math.min(root.currentPage + 1, root.pages.length - 1)
                    event.accepted = true;
                } 
                else if (event.key === Qt.Key_PageUp) {
                    root.currentPage = Math.max(root.currentPage - 1, 0)
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_Tab) {
                    root.currentPage = (root.currentPage + 1) % root.pages.length;
                    event.accepted = true;
                }
                else if (event.key === Qt.Key_Backtab) {
                    root.currentPage = (root.currentPage - 1 + root.pages.length) % root.pages.length;
                    event.accepted = true;
                }
            }
        }

        Item { // Titlebar
            visible: Config.options?.windows.showTitlebar
            Layout.fillWidth: true
            Layout.fillHeight: false
            implicitHeight: Math.max(titleText.implicitHeight, windowControlsRow.implicitHeight)
            StyledText {
                id: titleText
                anchors {
                    left: Config.options.windows.centerTitle ? undefined : parent.left
                    horizontalCenter: Config.options.windows.centerTitle ? parent.horizontalCenter : undefined
                    verticalCenter: parent.verticalCenter
                    leftMargin: 12
                }
                color: Appearance.colors.colOnLayer0
                text: Translation.tr("Settings")
                font {
                    family: Appearance.font.family.title
                    pixelSize: Appearance.font.pixelSize.title
                    variableAxes: Appearance.font.variableAxes.title
                }
            }
            RowLayout { // Window controls row
                id: windowControlsRow
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                RippleButton {
                    buttonRadius: Appearance.rounding.full
                    implicitWidth: 35
                    implicitHeight: 35
                    onClicked: root.close()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "close"
                        iconSize: 20
                    }
                }
            }
        }

        RowLayout { // Window content with navigation rail and content pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: contentPadding
            Item {
                id: navRailWrapper
                Layout.fillHeight: true
                Layout.margins: 5
                implicitWidth: navRail.expanded ? Math.max(150, navRail.implicitWidth) : fab.baseSize // as wide as its longest label
                Behavior on implicitWidth {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                NavigationRail { // Window content with navigation rail and content pane
                    id: navRail
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                    }
                    spacing: 10
                    expanded: root.width > 900
                    
                    NavigationRailExpandButton {
                        focus: root.visible
                    }

                    FloatingActionButton {
                        id: fab
                        property bool justCopied: false
                        iconText: justCopied ? "check" : "edit"
                        buttonText: justCopied ? Translation.tr("Path copied") : Translation.tr("Config file")
                        expanded: navRail.expanded
                        downAction: () => {
                            Qt.openUrlExternally(`${Directories.config}/illogical-impulse/config.json`);
                        }
                        altAction: () => {
                            Quickshell.clipboardText = CF.FileUtils.trimFileProtocol(`${Directories.config}/illogical-impulse/config.json`);
                            fab.justCopied = true;
                            revertTextTimer.restart()
                        }

                        Timer {
                            id: revertTextTimer
                            interval: 1500
                            onTriggered: {
                                fab.justCopied = false;
                            }
                        }

                        StyledToolTip {
                            text: Translation.tr("Open the shell config file\nAlternatively right-click to copy path")
                        }
                    }

                    NavigationRailTabArray {
                        currentIndex: root.currentPage
                        expanded: navRail.expanded
                        Repeater {
                            model: root.pages
                            NavigationRailButton {
                                required property var index
                                required property var modelData
                                toggled: root.currentPage === index
                                onPressed: root.currentPage = index;
                                expanded: navRail.expanded
                                buttonIcon: modelData.icon
                                buttonIconRotation: modelData.iconRotation || 0
                                buttonText: modelData.name
                                showToggledHighlight: false
                            }
                        }
                    }

                    Item {
                        Layout.fillHeight: true
                    }
                }
            }
            Rectangle { // Content container
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Appearance.m3colors.m3surfaceContainerLow
                radius: Appearance.rounding.windowRounding - root.contentPadding

                Rectangle { // Search field
                    id: searchBar
                    anchors {
                        top: parent.top
                        horizontalCenter: parent.horizontalCenter
                        topMargin: 12
                    }
                    width: Math.min(600, parent.width - 40)
                    height: 44
                    radius: Appearance.rounding.full
                    color: searchField.activeFocus ? Appearance.colors.colLayer2 : Appearance.colors.colLayer1
                    border.width: searchField.activeFocus ? 1 : 0
                    border.color: Appearance.colors.colOutlineVariant
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onPressed: searchField.forceActiveFocus()
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 16
                            rightMargin: 6
                        }
                        spacing: 8
                        MaterialSymbol {
                            text: "search"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colSubtext
                        }
                        TextField {
                            id: searchField
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            background: null
                            padding: 0
                            verticalAlignment: TextInput.AlignVCenter
                            placeholderText: Translation.tr("Search settings")
                            placeholderTextColor: Appearance.colors.colSubtext
                            color: Appearance.colors.colOnLayer1
                            selectedTextColor: Appearance.colors.colOnSecondaryContainer
                            selectionColor: Appearance.colors.colSecondaryContainer
                            renderType: Text.NativeRendering
                            font {
                                family: Appearance.font.family.main
                                pixelSize: Appearance.font.pixelSize.small
                                hintingPreference: Font.PreferFullHinting
                                variableAxes: Appearance.font.variableAxes.main
                            }
                            onTextChanged: {
                                root.query = text;
                                resultsView.currentIndex = 0;
                                resultsView.positionViewAtBeginning();
                            }
                            Keys.onPressed: (event) => {
                                if (event.key === Qt.Key_Down || (event.key === Qt.Key_Tab && root.query !== "")) {
                                    resultsView.currentIndex = Math.min(resultsView.currentIndex + 1, resultsView.count - 1);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                    resultsView.currentIndex = Math.max(resultsView.currentIndex - 1, 0);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.openResult(root.results[resultsView.currentIndex]);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    if (text.length > 0) text = "";
                                    else focus = false;
                                    event.accepted = true;
                                }
                            }
                        }
                        StyledText {
                            visible: !searchField.activeFocus && root.query === ""
                            text: "Ctrl+F"
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                            Layout.rightMargin: 10
                        }
                        RippleButton {
                            visible: root.query !== ""
                            implicitWidth: 32
                            implicitHeight: 32
                            buttonRadius: Appearance.rounding.full
                            onClicked: {
                                searchField.text = "";
                                searchField.forceActiveFocus();
                            }
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                horizontalAlignment: Text.AlignHCenter
                                text: "close"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colSubtext
                            }
                            StyledToolTip {
                                text: Translation.tr("Clear")
                            }
                        }
                    }
                }

                ListView { // Search results, in place of the page while searching
                    id: resultsView
                    visible: root.query !== ""
                    anchors {
                        top: searchBar.bottom
                        bottom: parent.bottom
                        horizontalCenter: parent.horizontalCenter
                        topMargin: 10
                    }
                    width: Math.min(620, parent.width - 20)
                    clip: true
                    spacing: 2
                    model: root.results
                    currentIndex: 0
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: StyledScrollBar {}
                    header: Item { height: 4 }
                    footer: Item { height: 20 }

                    delegate: RippleButton {
                        id: result
                        required property var modelData
                        required property int index
                        readonly property bool selected: ListView.isCurrentItem
                        width: ListView.view.width
                        implicitHeight: resultRow.implicitHeight + 16
                        buttonRadius: Appearance.rounding.normal
                        colBackground: selected ? Appearance.colors.colLayer1Hover : CF.ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                        onClicked: root.openResult(modelData)
                        onHoveredChanged: if (hovered) resultsView.currentIndex = index

                        contentItem: RowLayout {
                            id: resultRow
                            anchors {
                                fill: parent
                                leftMargin: 14
                                rightMargin: 14
                            }
                            spacing: 14
                            MaterialSymbol {
                                text: result.modelData.icon || root.pages[result.modelData.page].icon
                                rotation: !result.modelData.icon ? (root.pages[result.modelData.page].iconRotation || 0) : 0
                                iconSize: Appearance.font.pixelSize.hugeass
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: settingsSearch.shown(result.modelData, result.modelData.label)
                                    color: Appearance.colors.colOnLayer1
                                    font.pixelSize: Appearance.font.pixelSize.normal
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: result.modelData.isPage ? Translation.tr("Page") : settingsSearch.breadcrumb(result.modelData)
                                    color: Appearance.colors.colSubtext
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                            }
                            Rectangle { // a shortcut's keys
                                visible: !!result.modelData.keys
                                implicitWidth: keysText.implicitWidth + 20
                                implicitHeight: keysText.implicitHeight + 8
                                radius: Appearance.rounding.full
                                color: Appearance.colors.colSecondaryContainer
                                StyledText {
                                    id: keysText
                                    anchors.centerIn: parent
                                    text: result.modelData.keys ? (ShortcutSettings.label(ShortcutSettings.effectiveKeys(result.modelData.keys)) || Translation.tr("Off")) : ""
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnSecondaryContainer
                                }
                            }
                            MaterialSymbol {
                                text: "arrow_forward"
                                opacity: result.selected ? 1 : 0
                                iconSize: Appearance.font.pixelSize.larger
                                color: Appearance.colors.colSubtext
                                Behavior on opacity {
                                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                                }
                            }
                        }
                    }
                }

                ColumnLayout { // Nothing found
                    visible: root.query !== "" && root.results.length === 0
                    anchors.centerIn: parent
                    spacing: 8
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: "search_off"
                        iconSize: 48
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Translation.tr("No settings match “%1”").arg(root.query.trim())
                        color: Appearance.colors.colSubtext
                    }
                }

                Item { // The page, under the search field
                    id: pageArea
                    anchors {
                        fill: parent
                        topMargin: searchBar.anchors.topMargin + searchBar.height + 6
                    }
                    visible: root.query === ""

                    Loader {
                        id: pageLoader
                        anchors.fill: parent
                        opacity: 1.0

                        active: Config.ready
                        Component.onCompleted: {
                            source = root.pages[0].component
                        }

                        Connections {
                            target: root
                            function onCurrentPageChanged() {
                                switchAnim.complete();
                                switchAnim.start();
                            }
                        }

                        SequentialAnimation {
                            id: switchAnim
                            onFinished: if (root.pendingEntry) root.reveal()

                            NumberAnimation {
                                target: pageLoader
                                properties: "opacity"
                                from: 1
                                to: 0
                                duration: 100
                                easing.type: Appearance.animation.elementMoveExit.type
                                easing.bezierCurve: Appearance.animationCurves.emphasizedFirstHalf
                            }
                            ParallelAnimation {
                                PropertyAction {
                                    target: pageLoader
                                    property: "source"
                                    value: root.pages[root.currentPage].component
                                }
                                PropertyAction {
                                    target: pageLoader
                                    property: "anchors.topMargin"
                                    value: 20
                                }
                            }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: pageLoader
                                    properties: "opacity"
                                    from: 0
                                    to: 1
                                    duration: 200
                                    easing.type: Appearance.animation.elementMoveEnter.type
                                    easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                                }
                                NumberAnimation {
                                    target: pageLoader
                                    properties: "anchors.topMargin"
                                    to: 0
                                    duration: 200
                                    easing.type: Appearance.animation.elementMoveEnter.type
                                    easing.bezierCurve: Appearance.animationCurves.emphasizedLastHalf
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
