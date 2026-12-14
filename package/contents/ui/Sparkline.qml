/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

// A line of the points over a fading fill, and a dashed line at the first
// point's value: above it the rate went up over the period, below it down.
Canvas {
    id: canvas

    property var points: []
    property color color: "green"

    readonly property real lineWidth: 1.5
    readonly property real dash: 4

    onPointsChanged: requestPaint()
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (!points || points.length < 2) {
            return;
        }

        const t0 = points[0].t;
        const t1 = points[points.length - 1].t;
        let lo = points[0].v, hi = points[0].v;
        for (const p of points) {
            lo = Math.min(lo, p.v);
            hi = Math.max(hi, p.v);
        }
        if (hi === lo) {
            hi += 1;
            lo -= 1;
        }

        const pad = lineWidth;
        const x = t => (t - t0) / (t1 - t0) * width;
        const y = v => pad + (hi - v) / (hi - lo) * (height - 2 * pad);

        // Fill under the line.
        ctx.beginPath();
        ctx.moveTo(x(points[0].t), height);
        for (const p of points) {
            ctx.lineTo(x(p.t), y(p.v));
        }
        ctx.lineTo(x(t1), height);
        ctx.closePath();
        const fill = ctx.createLinearGradient(0, 0, 0, height);
        fill.addColorStop(0, Qt.rgba(color.r, color.g, color.b, 0.45));
        fill.addColorStop(1, Qt.rgba(color.r, color.g, color.b, 0.02));
        ctx.fillStyle = fill;
        ctx.fill();

        // The line.
        ctx.beginPath();
        ctx.moveTo(x(points[0].t), y(points[0].v));
        for (const p of points) {
            ctx.lineTo(x(p.t), y(p.v));
        }
        ctx.lineWidth = lineWidth;
        ctx.lineJoin = "round";
        ctx.strokeStyle = color;
        ctx.stroke();

        // The dashed baseline.
        const yb = Math.round(y(points[0].v)) + 0.5;
        ctx.beginPath();
        for (let xd = 0; xd < width; xd += 2 * dash) {
            ctx.moveTo(xd, yb);
            ctx.lineTo(Math.min(xd + dash, width), yb);
        }
        ctx.lineWidth = 1;
        ctx.strokeStyle = Qt.rgba(color.r, color.g, color.b, 0.8);
        ctx.stroke();
    }
}
