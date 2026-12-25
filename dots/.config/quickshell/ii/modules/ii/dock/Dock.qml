import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool pinned: Config.options?.dock.pinnedOnStartup ?? false

    // A click on the dock first closes an open overview (the focus grab lets
    // go), then reaches the button: don't let it open again right away
    property real overviewClosedAt: 0
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            if (!GlobalStates.overviewOpen)
                root.overviewClosedAt = Date.now();
        }
    }
    function toggleAppDrawer() {
        if (GlobalStates.overviewOpen) {
            GlobalStates.overviewOpen = false;
        } else if (Date.now() - root.overviewClosedAt > 300) {
            GlobalStates.appDrawerOpen = true;
            GlobalStates.overviewOpen = true;
        }
    }

    Variants {
        // For each monitor
        model: Quickshell.screens

        PanelWindow {
            id: dockRoot
            // Window
            required property var modelData
            screen: modelData
            visible: !GlobalStates.screenLocked

            property bool reveal: root.pinned || (Config.options?.dock.hoverToReveal && (dockMouseArea.containsMouse || dockMagnifier.active)) || dockApps.requestDockShow || (!ToplevelManager.activeToplevel?.activated)

            anchors {
                bottom: true
                left: true
                right: true
            }

            // Magnification: the bar swells up around the icons as they grow. The dock has
            // room for that above it (headroom), which takes no clicks until they are in it.
            // It is part of every item from the window down to the icons: Qt doesn't look for
            // the pointer in what an item draws outside of its parents.
            readonly property real iconSize: 35
            readonly property real barHeight: Config.options?.dock.height ?? 70
            readonly property real iconBottomGap: (barHeight - iconSize) / 2
            readonly property real swell: iconSize + iconBottomGap * 0.5 // per 100% an icon grows: itself, and some of the gap over it
            readonly property real grownRise: swell * (dockMagnifier.maxScale - 1)
            readonly property real headroom: dockMagnifier.maxScale > 1 ? Math.max(0, Math.ceil(grownRise + 2 - Appearance.sizes.elevationMargin)) : 0
            readonly property real restTop: dockMouseArea.y + headroom // the bar, and a margin above it
            readonly property real barTop: restTop + Appearance.sizes.elevationMargin
            readonly property real grownTop: Math.min(restTop, barTop - grownRise)
            readonly property bool pointerInDock: pointer.hovered && Math.abs(pointer.point.position.x - width / 2) <= dockBackground.width / 2
            readonly property bool pointerOnDock: pointerInDock && pointer.point.position.y >= restTop
            readonly property bool pointerOnIcons: pointerInDock && pointer.point.position.y >= grownTop
            onPointerOnDockChanged: {
                if (!pointerOnDock)
                    return;
                followPointer();
                dockMagnifier.active = true;
            }
            onPointerOnIconsChanged: if (!pointerOnIcons) dockMagnifier.active = false

            DockMagnifier {
                id: dockMagnifier
                maxScale: Config.options.dock.magnification.enable ? Math.max(1, Config.options.dock.magnification.scale) : 1
                tileSize: appsButton.implicitWidth
                iconSize: dockRoot.iconSize
            }
            function followPointer() {
                dockMagnifier.pointerX = pointer.point.position.x - (width - dockRow.width) / 2;
            }
            // Once a frame, just before it is drawn: a mouse can report its place many times
            // in between. The pointer stays where it left the dock while the icons shrink back.
            Connections {
                target: dockContent.Window.window
                enabled: dockMagnifier.amount > 0 || dockMagnifier.active
                function onAfterAnimating() {
                    if (dockMagnifier.active)
                        dockRoot.followPointer();
                    dockBar.refresh();
                }
            }

            // Only the bar is glass, as high as it is now (a little ahead of it while it swells)
            BackgroundEffect.blurRegion: dockMagnifier.maxScale > 1 && Config.options.appearance.liquidGlass.enable ? paneRegion : null
            Region {
                id: paneRegion
                y: Math.floor(dockRoot.barTop - (dockMagnifier.amount > 0 ? dockRoot.grownRise * Math.min(1, dockMagnifier.amount + 0.15) + 1 : 0))
                width: dockRoot.width
                height: Math.max(1, dockRoot.height - y)
            }

            exclusiveZone: root.pinned ? implicitHeight - headroom - (Appearance.sizes.hyprlandGapsOut) - (Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut) : 0

            implicitWidth: dockBackground.implicitWidth
            WlrLayershell.namespace: "quickshell:dock"
            color: "transparent"

            readonly property real dockHeight: barHeight + Appearance.sizes.elevationMargin + Appearance.sizes.hyprlandGapsOut
            implicitHeight: dockHeight + headroom

            mask: Region {
                x: Math.floor(dockMouseArea.x)
                y: Math.floor(dockMagnifier.active ? dockRoot.grownTop : dockRoot.restTop)
                width: Math.ceil(dockMouseArea.width)
                height: Math.max(0, dockRoot.height - y)
            }

            Item {
                id: dockContent
                anchors.fill: parent

                HoverHandler {
                    id: pointer
                    onPointChanged: if (dockMagnifier.active) dockContent.Window.window.update()
                }

                MouseArea {
                    id: dockMouseArea
                    height: parent.height
                    anchors {
                        top: parent.top
                        topMargin: dockRoot.reveal ? 0 : Config.options?.dock.hoverToReveal ? (dockRoot.dockHeight - Config.options.dock.hoverRegionHeight) : (dockRoot.dockHeight + 1)
                        horizontalCenter: parent.horizontalCenter
                    }
                    implicitWidth: dockHoverRegion.implicitWidth + Appearance.sizes.elevationMargin * 2
                    hoverEnabled: true

                    Behavior on anchors.topMargin {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }

                    Item {
                        id: dockHoverRegion
                        anchors.fill: parent
                        implicitWidth: dockBackground.implicitWidth

                        Item { // Wrapper for the dock background
                            id: dockBackground
                            anchors {
                                top: parent.top
                                bottom: parent.bottom
                                horizontalCenter: parent.horizontalCenter
                            }

                            implicitWidth: dockRow.implicitWidth + 5 * 2
                            height: parent.height - Appearance.sizes.elevationMargin - Appearance.sizes.hyprlandGapsOut

                            StyledRectangularShadow {
                                target: dockVisualBackground
                            }
                            Rectangle { // The real rectangle that is visible
                                id: dockVisualBackground
                                property real margin: Appearance.sizes.elevationMargin
                                // The bar widens with the icons on it. Whole pixels: its rim is one of them.
                                readonly property real padding: 5
                                anchors.fill: parent
                                anchors.topMargin: dockRoot.headroom + Appearance.sizes.elevationMargin
                                anchors.bottomMargin: Appearance.sizes.hyprlandGapsOut
                                anchors.leftMargin: Math.round(dockMagnifier.map(-padding) + padding)
                                anchors.rightMargin: Math.round(dockRow.width + padding - dockMagnifier.map(dockRow.width + padding))
                                color: Appearance.colors.colLayer0
                                border.width: 1
                                border.color: Appearance.colors.colLayer0Border
                                radius: Appearance.rounding.large
                                visible: !dockBar.visible
                            }
                            DockBar { // The same one, swollen around the magnified icons
                                id: dockBar
                                anchors.fill: parent
                                visible: dockMagnifier.amount > 0
                                magnifier: dockMagnifier
                                rowX: dockRow.x
                                leftEdge: dockVisualBackground.x
                                rightEdge: dockVisualBackground.x + dockVisualBackground.width
                                topEdge: dockVisualBackground.y
                                bottomEdge: dockVisualBackground.y + dockVisualBackground.height
                                radius: dockVisualBackground.radius
                                swell: dockRoot.swell
                                color: dockVisualBackground.color
                                borderColor: dockVisualBackground.border.color
                            }

                            RowLayout {
                                id: dockRow
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 3
                                property real padding: 5

                                VerticalButtonGroup {
                                    id: pinGroup
                                    Layout.topMargin: dockRoot.headroom + Appearance.sizes.hyprlandGapsOut // why does this work
                                    transform: DockMagnified {
                                        magnifier: dockMagnifier
                                        restX: pinGroup.x
                                        restWidth: pinGroup.width
                                        baseline: pinGroup.height
                                    }
                                    GroupButton {
                                        // Pin button
                                        baseWidth: 35
                                        baseHeight: 35
                                        clickedWidth: baseWidth
                                        clickedHeight: baseHeight + 20
                                        buttonRadius: Appearance.rounding.normal
                                        colBackgroundHover: dockMagnifier.maxScale > 1 ? "transparent" : Appearance.colors.colLayer1Hover // growing is the hover state
                                        toggled: root.pinned
                                        onClicked: root.pinned = !root.pinned
                                        contentItem: MaterialSymbol {
                                            text: "keep"
                                            horizontalAlignment: Text.AlignHCenter
                                            iconSize: Appearance.font.pixelSize.larger
                                            renderType: dockMagnifier.amount > 0 ? Text.CurveRendering : Text.NativeRendering // sharp at any size
                                            color: root.pinned ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer0
                                        }
                                    }
                                }
                                DockSeparator {
                                    id: firstSeparator
                                    headroom: dockRoot.headroom
                                    transform: DockMagnified {
                                        magnifier: dockMagnifier
                                        restX: firstSeparator.x
                                        restWidth: firstSeparator.width
                                        grows: false
                                    }
                                }
                                DockApps {
                                    id: dockApps
                                    buttonPadding: dockRow.padding
                                    iconSize: dockRoot.iconSize
                                    headroom: dockRoot.headroom
                                    magnifier: dockMagnifier
                                }
                                DockSeparator {
                                    id: lastSeparator
                                    headroom: dockRoot.headroom
                                    transform: DockMagnified {
                                        magnifier: dockMagnifier
                                        restX: lastSeparator.x
                                        restWidth: lastSeparator.width
                                        grows: false
                                    }
                                }
                                DockButton {
                                    id: appsButton
                                    Layout.fillHeight: true
                                    rippleEnabled: dockMagnifier.maxScale <= 1
                                    colBackgroundHover: dockMagnifier.maxScale > 1 ? "transparent" : Appearance.colors.colLayer1Hover
                                    transform: DockMagnified {
                                        magnifier: dockMagnifier
                                        restX: appsButton.x
                                        restWidth: appsButton.width
                                        baseline: (appsButton.height + dockRoot.headroom + dockRoot.iconSize) / 2
                                    }
                                    onClicked: root.toggleAppDrawer() // search, with every app under it
                                    headroom: dockRoot.headroom
                                    topInset: headroom + Appearance.sizes.hyprlandGapsOut + dockRow.padding
                                    bottomInset: Appearance.sizes.hyprlandGapsOut + dockRow.padding
                                    contentItem: MaterialSymbol {
                                        anchors.fill: parent
                                        anchors.topMargin: dockRoot.headroom
                                        horizontalAlignment: Text.AlignHCenter
                                        font.pixelSize: parent.width / 2
                                        renderType: dockMagnifier.amount > 0 ? Text.CurveRendering : Text.NativeRendering
                                        text: "apps"
                                        color: Appearance.colors.colOnLayer0
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
