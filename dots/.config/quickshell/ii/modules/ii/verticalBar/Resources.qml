import qs.services
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import qs.modules.ii.bar as Bar

MouseArea {
    id: root
    property bool alwaysShowAllResources: false
    implicitHeight: columnLayout.implicitHeight
    implicitWidth: columnLayout.implicitWidth
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPressed: popover.toggle()

    ColumnLayout {
        id: columnLayout
        spacing: 10
        anchors.fill: parent

        // In the order of Settings > Bar > Resources, without the ones turned off
        Repeater {
            model: ResourceChips.order.filter(id => ResourceChips.mode(id) !== "off" && ResourceChips.reading(id).present)
            delegate: Resource {
                required property string modelData
                Layout.alignment: Qt.AlignHCenter
                iconName: ResourceChips.chip(modelData)?.icon ?? ""
                percentage: ResourceChips.reading(modelData).value
                warningThreshold: ResourceChips.threshold(modelData)
            }
        }
    }

    Bar.ResourcesPopup {
        id: popover
        anchorItem: root
    }
}
