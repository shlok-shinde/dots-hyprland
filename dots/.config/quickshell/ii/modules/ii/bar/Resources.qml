import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool alwaysShowAllResources: false
    implicitWidth: rowLayout.implicitWidth + rowLayout.anchors.leftMargin + rowLayout.anchors.rightMargin
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: popover.toggle()

    readonly property bool mediaPlaying: MprisController.activePlayer?.trackTitle?.length > 0
    function chipShown(id) {
        return ResourceChips.shownInBar(id, root.mediaPlaying, root.alwaysShowAllResources);
    }

    RowLayout {
        id: rowLayout

        spacing: 0
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4

        // In the order and with the rules of Settings > Bar > Resources
        Repeater {
            model: ResourceChips.order
            delegate: Resource {
                required property string modelData
                readonly property var reading: ResourceChips.reading(modelData)
                readonly property bool first: ResourceChips.order.find(id => root.chipShown(id)) === modelData
                iconName: ResourceChips.chip(modelData)?.icon ?? ""
                percentage: reading.value
                displayText: reading.text ?? ""
                shown: root.chipShown(modelData)
                Layout.leftMargin: shown && !first ? 6 : 0
                warningThreshold: ResourceChips.threshold(modelData)
            }
        }
    }

    ResourcesPopup {
        id: popover
        anchorItem: root
    }
}
