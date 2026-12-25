import QtQuick

/**
 * Moves and grows one thing in the dock with its DockMagnifier. It grows up from
 * `baseline`, so everything keeps standing on the same line.
 */
Matrix4x4 {
    id: root
    required property DockMagnifier magnifier
    property real restX: 0 // in the row
    property real restWidth: 0
    property real baseline: 0 // y in the item
    property bool grows: true // false: only step aside, like a separator

    readonly property real left: magnifier.map(restX)
    readonly property real right: magnifier.map(restX + restWidth)
    readonly property real factor: grows && restWidth > 0 ? (right - left) / restWidth : 1
    readonly property real shift: grows ? left - restX : Math.round((left + right - restWidth) / 2 - restX)

    matrix: Qt.matrix4x4(
        factor, 0, 0, shift,
        0, factor, 0, baseline * (1 - factor),
        0, 0, 1, 0,
        0, 0, 0, 1)
}
