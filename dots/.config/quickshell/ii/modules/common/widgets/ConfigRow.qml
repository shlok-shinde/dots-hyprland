import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root
    property bool uniform: false
    spacing: 4
    uniformCellSizes: uniform

    // Groups side by side (a label over its buttons) start at the same height:
    // centred, the one whose buttons wrap onto more lines sat higher than its
    // neighbours. Single controls (a switch beside a spin box) stay centred.
    Component.onCompleted: {
        for (const child of children) {
            if (child instanceof ColumnLayout)
                child.Layout.alignment = Qt.AlignTop
        }
    }
}
