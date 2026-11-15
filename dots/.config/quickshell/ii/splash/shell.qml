//@ pragma Env QS_NO_RELOAD_POPUP=1

// Nothing Liquid: what the screen shows from the moment Hyprland is up until the
// shell has drawn its panels: the wallpaper and three dots, over everything.
// Without it that stretch is a black screen, then panels appearing one by one,
// and reads as a crash.
//
// A config of its own, started by hypr/hyprland/execs.lua just before the shell
// (qs -p .../ii/splash): a single file with nothing to scan, so it is up long
// before the shell. The shell's shell.qml sends `splash done` once its panels
// are created; this fades out and quits. It also leaves by itself after 30 s,
// so a shell that doesn't start never keeps the screen covered.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    property bool leaving: false
    property string wallpaper: ""

    function leave() {
        leaving = true
    }

    IpcHandler {
        target: "splash"
        function done(): void { root.leave() }
    }

    Timer {
        interval: 30000
        running: true
        onTriggered: root.leave()
    }

    // The wallpaper the shell will show: its path, or for a video its still frame
    FileView {
        path: `${Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")}/illogical-impulse/config.json`
        onLoaded: {
            try {
                const background = JSON.parse(text()).background ?? {}
                const path = background.wallpaperPath ?? ""
                const still = /\.(mp4|webm|mkv|avi|mov)$/i.test(path) ? (background.thumbnailPath ?? "") : path
                root.wallpaper = still.length > 0 ? `file://${still}` : ""
            } catch (e) {
                root.wallpaper = ""
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window
            required property var modelData
            screen: modelData

            WlrLayershell.namespace: "quickshell:splash"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            Item {
                id: cover
                anchors.fill: parent
                opacity: root.leaving ? 0 : 1
                Behavior on opacity {
                    NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                }
                onOpacityChanged: if (root.leaving && opacity === 0) Qt.quit()

                Rectangle {
                    anchors.fill: parent
                    color: "#0b0b0c"
                }

                Image {
                    anchors.fill: parent
                    source: root.wallpaper
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: window.width
                    sourceSize.height: window.height
                    asynchronous: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: 180 }
                    }
                }

                // Three dots in a dark pill, each brightening in turn
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(parent.height * 0.12)
                    width: dots.implicitWidth + 48
                    height: 48
                    radius: height / 2
                    color: "#b3101012"
                    border.width: 1
                    border.color: "#33ffffff"

                    Row {
                        id: dots
                        anchors.centerIn: parent
                        spacing: 12

                        Repeater {
                            model: 3

                            Rectangle {
                                id: dot
                                required property int index
                                width: 10
                                height: 10
                                radius: 5
                                color: "white"
                                opacity: 0.25

                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    PauseAnimation { duration: dot.index * 180 }
                                    NumberAnimation { to: 1; duration: 320; easing.type: Easing.OutCubic }
                                    NumberAnimation { to: 0.25; duration: 480; easing.type: Easing.InOutCubic }
                                    PauseAnimation { duration: (2 - dot.index) * 180 + 240 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
