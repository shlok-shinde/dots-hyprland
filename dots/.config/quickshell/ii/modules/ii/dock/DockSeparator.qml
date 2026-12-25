import qs.modules.common
import QtQuick
import QtQuick.Layouts

Rectangle {
    property real headroom: 0 // above the dock, for magnified icons
    Layout.topMargin: headroom + Appearance.sizes.elevationMargin + dockRow.padding + Appearance.rounding.normal
    Layout.bottomMargin: Appearance.sizes.hyprlandGapsOut + dockRow.padding + Appearance.rounding.normal
    Layout.fillHeight: true
    implicitWidth: 1
    color: Appearance.colors.colOutlineVariant
}
