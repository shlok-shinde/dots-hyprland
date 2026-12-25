import QtQuick
import QtQuick.Shapes

/**
 * The dock's bar while it is magnified: its top edge swells over the icons that
 * grow, like liquid drawn up by them, and comes back down to the flat bar where
 * they are at rest. The glass is cut from this shape, so its rim and what it
 * bends follow the swell.
 *
 * Coordinates are the dock row's, moved right by `rowX`.
 */
Shape {
    id: root
    required property DockMagnifier magnifier
    property real rowX: 0
    property real leftEdge: 0
    property real rightEdge: 0
    property real topEdge: 0 // of the flat bar
    property real bottomEdge: 0
    property real radius: 0
    property real swell: 0 // how much higher it is over an icon twice its size
    property color color
    property color borderColor

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        fillColor: root.color
        strokeColor: root.borderColor
        strokeWidth: root.borderColor.a > 0 ? 1 : -1
        PathSvg {
            id: edge
        }
    }

    // Called once a frame, when everything it depends on is in place. That is after the
    // window laid its items out: without doing it again the bar would trail the icons.
    function refresh() {
        edge.path = outline();
        ensurePolished();
    }

    function outline(): string {
        const inset = borderColor.a > 0 ? 0.5 : 0; // a border is drawn inside, like a Rectangle's
        const l = leftEdge + inset, r = rightEdge - inset, t = topEdge + inset, b = bottomEdge - inset;
        const rad = Math.min(radius, (b - t) / 2);
        const k = rad * 0.4477; // where a quarter circle's handles are

        // The top edge between the corners: a smooth curve through points that rest
        // evenly spaced where it swells, and just a line where it doesn't
        const from = magnifier.unmap(l + rad - rowX), to = magnifier.unmap(r - rad - rowX);
        const start = Math.max(from, magnifier.pointerX - magnifier.span), end = Math.min(to, magnifier.pointerX + magnifier.span);
        const n = Math.max(1, Math.ceil((end - start) / 18)), step = (end - start) / n;
        const xs = [], ys = [];
        for (let i = -1; i <= n + 1; i++) {
            xs.push(rowX + magnifier.map(start + i * step));
            ys.push(t - swell * magnifier.growth(start + i * step));
        }
        const dx = i => (xs[i + 2] - xs[i]) / 6, dy = i => (ys[i + 2] - ys[i]) / 6; // to the handles of point i

        // Corners: round, leaning with the slope the top edge arrives at
        const first = start > from ? 0 : dy(0) / dx(0), last = end < to ? 0 : dy(n) / dx(n);
        const firstY = start > from ? t : ys[1], lastY = end < to ? t : ys[n + 1];
        const leftY = firstY - first * rad, rightY = lastY + last * rad;
        let p = `M${l},${b - rad}L${l},${leftY + rad}C${l},${leftY + k} ${l + k},${leftY + first * k} ${l + rad},${firstY}L${xs[1]},${ys[1]}`;
        for (let i = 0; i < n; i++)
            p += `C${xs[i + 1] + dx(i)},${ys[i + 1] + dy(i)} ${xs[i + 2] - dx(i + 1)},${ys[i + 2] - dy(i + 1)} ${xs[i + 2]},${ys[i + 2]}`;
        p += `L${r - rad},${lastY}C${r - k},${rightY - last * k} ${r},${rightY + k} ${r},${rightY + rad}L${r},${b - rad}`;
        p += `C${r},${b - k} ${r - k},${b} ${r - rad},${b}L${l + rad},${b}C${l + k},${b} ${l},${b - k} ${l},${b - rad}Z`;
        return p;
    }
}
