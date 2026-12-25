import qs.services
import qs.modules.common
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland

DockButton {
    id: root
    property var appToplevel
    property var appListRoot
    property int lastFocused: -1
    property real iconSize: 35
    required property DockMagnifier magnifier
    property real restX: 0 // in the dock's row
    readonly property bool magnifies: magnifier.maxScale > 1
    property real countDotWidth: 10
    property real countDotHeight: 4
    property bool appIsActive: appToplevel.toplevels.find(t => (t.activated == true)) !== undefined

    readonly property bool isSeparator: appToplevel.appId === "SEPARATOR"
    property var desktopEntry: DesktopEntries.heuristicLookup(appToplevel.appId)
    enabled: !isSeparator
    implicitWidth: isSeparator ? 1 : implicitHeight - topInset - bottomInset

    // Liquid Glass controls give a little under the finger and spring back,
    // with the compositor's click glow lighting them from the press point
    scale: root.down ? 1.06 : 1
    Behavior on scale {
        SpringAnimation { spring: 5; damping: 0.32; epsilon: 0.002 }
    }

    // Growing under the pointer takes the place of a hover background
    colBackgroundHover: magnifies ? "transparent" : Appearance.colors.colLayer1Hover
    rippleEnabled: !magnifies
    transform: DockMagnified {
        id: magnified
        magnifier: root.magnifier
        restX: root.restX
        restWidth: root.width
        baseline: Math.round((root.height + root.headroom + root.iconSize) / 2)
        grows: !root.isSeparator
    }

    Connections {
        target: DesktopEntries

        function onApplicationsChanged() {
            root.desktopEntry = DesktopEntries.heuristicLookup(appToplevel.appId);
        }
    }

    Loader {
        active: isSeparator
        anchors {
            fill: parent
            topMargin: root.headroom + dockVisualBackground.margin + dockRow.padding + Appearance.rounding.normal
            bottomMargin: dockVisualBackground.margin + dockRow.padding + Appearance.rounding.normal
        }
        sourceComponent: DockSeparator {}
    }

    Loader {
        anchors.fill: parent
        active: appToplevel.toplevels.length > 0
        sourceComponent: MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onEntered: {
                appListRoot.lastHoveredButton = root
                appListRoot.buttonHovered = true
                lastFocused = appToplevel.toplevels.length - 1
            }
            onExited: {
                if (appListRoot.lastHoveredButton === root) {
                    appListRoot.buttonHovered = false
                }
            }
        }
    }

    // Global rect of this icon, where the genie pours this app's windows.
    function globalIconRect() {
        const win = root.QsWindow.window;
        const screen = win?.screen;
        if (!win || !screen)
            return null;
        // as it is now: at rest, or magnified
        const height = root.height - root.headroom;
        const p = root.mapToItem(null, root.width * 0.15, root.headroom + height * 0.15);
        const q = root.mapToItem(null, root.width * 0.85, root.headroom + height * 0.85);
        // the dock is anchored to the bottom edge across the whole screen width
        return {
            x: screen.x + p.x,
            y: screen.y + screen.height - win.height + p.y,
            w: q.x - p.x,
            h: q.y - p.y
        };
    }
    readonly property var iconRectProvider: () => root.globalIconRect()
    Component.onCompleted: if (!isSeparator) Genie.registerIcon(appToplevel.appId, iconRectProvider)
    Component.onDestruction: if (!isSeparator) Genie.unregisterIcon(appToplevel.appId, iconRectProvider)

    onClicked: {
        lastFocused = (lastFocused + 1) % Math.max(1, appToplevel.toplevels.length);
        Genie.clickApp(appToplevel, root.desktopEntry, root.globalIconRect(), lastFocused);
    }

    middleClickAction: () => {
        Genie.launch(root.desktopEntry, appToplevel.appId, root.globalIconRect());
    }

    altAction: () => {
        TaskbarApps.togglePin(appToplevel.appId);
    }

    contentItem: Loader {
        active: !isSeparator
        sourceComponent: Item {
            anchors.centerIn: parent

            Item {
                id: icon
                anchors.centerIn: parent
                width: root.iconSize
                height: root.iconSize

                Item {
                    // Drawn at a size that is still sharp when magnified. A power of two, from
                    // the corner: at rest every pixel is whole ones of it, as crisp as before.
                    readonly property real detail: root.magnifier.maxScale <= 1 ? 1 : root.magnifier.maxScale <= 2 ? 2 : 4
                    width: root.iconSize * detail
                    height: root.iconSize * detail
                    scale: 1 / detail
                    transformOrigin: Item.TopLeft

                    IconImage {
                        id: iconImage
                        anchors.fill: parent
                        mipmap: parent.detail > 1
                        source: Quickshell.iconPath(AppSearch.guessIcon(appToplevel.appId), "image-missing")
                    }

                    Loader {
                        active: Config.options.dock.monochromeIcons
                        anchors.fill: parent
                        sourceComponent: Item {
                            Desaturate {
                                id: desaturatedIcon
                                visible: false // There's already color overlay
                                anchors.fill: parent
                                source: iconImage
                                desaturation: 0.8
                            }
                            ColorOverlay {
                                anchors.fill: desaturatedIcon
                                source: desaturatedIcon
                                color: ColorUtils.transparentize(Appearance.colors.colPrimary, 0.9)
                            }
                        }
                    }
                }
            }

            RowLayout {
                spacing: 3
                // The dots stay on the bar, at their own size
                scale: 1 / magnified.factor
                transformOrigin: Item.Top
                anchors {
                    top: icon.bottom
                    topMargin: 2 / magnified.factor
                    horizontalCenter: parent.horizontalCenter
                }
                Repeater {
                    model: Math.min(appToplevel.toplevels.length, 3)
                    delegate: Rectangle {
                        required property int index
                        radius: Appearance.rounding.full
                        implicitWidth: (appToplevel.toplevels.length <= 3) ? 
                            root.countDotWidth : root.countDotHeight // Circles when too many
                        implicitHeight: root.countDotHeight
                        color: appIsActive ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.4)
                    }
                }
            }
        }
    }
}
