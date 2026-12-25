import QtQuick

/**
 * The macOS Dock's magnification, as Apple describes it in US patent 7434177.
 *
 * Every edge in the row moves away from the pointer by push * sin(pi/2 * d / reach),
 * d being how far it rests from the pointer; past `reach` the push stays whole. A
 * tile between two edges grows by however much further one of them went than the
 * other: the one under the pointer to full size, its neighbours less and less, and
 * the ones beyond just step aside. `push` is what makes the tile centred on the
 * pointer come out exactly `maxScale` times its size.
 *
 * It always starts from where things rest, never from where the magnification put
 * them, so it can't feed back into itself and jitter. The pointer's own spot stays
 * put, so what is under it is what rests there.
 */
QtObject {
    id: root

    property bool active: false // the pointer is on the dock
    property real maxScale: 1
    property real tileSize: 50 // of one app, at rest
    property real tileGap: 2
    property real iconSize: 35 // in a tile, at rest
    property real pointerX: 0 // in the row
    property real reach: (tileSize + tileGap) * 2.5 // how far from the pointer tiles still grow

    readonly property real span: reach + (tileSize + iconSize) / 2 // and how far the bar swells for them

    // 0: at rest, 1: fully magnified
    property real amount: active ? 1 : 0
    Behavior on amount {
        NumberAnimation {
            duration: root.active ? 170 : 240
            easing.type: Easing.OutCubic
        }
    }

    readonly property real push: amount <= 0 || maxScale <= 1 ? 0 :
        amount * (maxScale - 1) * tileSize / 2 / Math.sin(Math.PI * tileSize / 4 / reach)

    // Where something resting at x in the row is now
    function map(x: real): real {
        if (push === 0)
            return x;
        const d = Math.max(-1, Math.min(1, (x - pointerX) / reach));
        return x + push * Math.sin(Math.PI / 2 * d);
    }

    // What rests where x is now
    function unmap(x: real): real {
        if (push === 0)
            return x;
        let low = x - push, high = x + push;
        for (let i = 0; i < 16; i++) {
            const middle = (low + high) / 2;
            if (map(middle) < x)
                low = middle;
            else
                high = middle;
        }
        return (low + high) / 2;
    }

    // How much larger than at rest an icon is that has any part of it at x in the row,
    // 0 being not at all: as high as the bar has to swell there to hold it
    function growth(x: real): real {
        if (push === 0)
            return 0;
        const d = Math.max(0, Math.abs(x - pointerX) - iconSize / 2);
        const bend = v => Math.sin(Math.PI / 2 * Math.max(-1, Math.min(1, v / reach)));
        return push * (bend(d + tileSize / 2) - bend(d - tileSize / 2)) / tileSize;
    }
}
