/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

// A line of the points over a fading fill, and a dashed line at the first point's value:
// above it the rate went up over the period, below it down. Faint vertical lines mark the
// ticks; with showLabels, their dates are written under the chart.
Canvas {
    id: canvas

    property var points: []
    property color color: "green"
    // The time range across the width, unix seconds: the same for every chart, so ticks line up.
    property real start: 0
    property real end: 1
    property var ticks: []          // [{ t, short, full, group }], see axis.js
    property bool showLabels: false
    property color labelColor: "gray"
    property font labelFont

    readonly property real lineWidth: 1.5
    readonly property real dash: 4
    // Room between two labels; a label that would come closer to the one before is skipped.
    readonly property real labelGap: 6
    readonly property real labelPixels: fontProbe.fontInfo.pixelSize
    readonly property real labelStrip: showLabels ? labelPixels + 4 : 0

    Text {
        id: fontProbe
        visible: false
        font: canvas.labelFont
        text: "0"
    }

    onPointsChanged: requestPaint()
    onColorChanged: requestPaint()
    onStartChanged: requestPaint()
    onEndChanged: requestPaint()
    onTicksChanged: requestPaint()
    onShowLabelsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const chartHeight = height - labelStrip;
        const x = t => (t - start) / (end - start) * width;
        const faded = (c, a) => Qt.rgba(c.r, c.g, c.b, a);

        // Tick lines, except at the very edges, where they would only frame the chart.
        ctx.beginPath();
        for (const tick of ticks) {
            const xt = Math.round(x(tick.t)) + 0.5;
            if (xt > 1 && xt < width - 1) {
                ctx.moveTo(xt, 0);
                ctx.lineTo(xt, chartHeight);
            }
        }
        ctx.lineWidth = 1;
        ctx.strokeStyle = faded(labelColor, 0.15);
        ctx.stroke();

        if (showLabels) {
            ctx.font = labelPixels + "px \"" + labelFont.family + "\"";
            ctx.fillStyle = labelColor;
            ctx.textBaseline = "bottom";
            let right = -Infinity;
            let group = null;
            for (const tick of ticks) {
                const label = tick.group !== group ? tick.full : tick.short;
                const w = ctx.measureText(label).width;
                const left = Math.max(0, Math.min(x(tick.t) - w / 2, width - w));
                if (left >= right + labelGap) {
                    ctx.fillText(label, left, height);
                    right = left + w;
                    group = tick.group;
                }
            }
        }

        if (!points || points.length < 2) {
            return;
        }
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
        const y = v => pad + (hi - v) / (hi - lo) * (chartHeight - 2 * pad);
        const first = points[0], last = points[points.length - 1];

        // Fill under the line.
        ctx.beginPath();
        ctx.moveTo(x(first.t), chartHeight);
        for (const p of points) {
            ctx.lineTo(x(p.t), y(p.v));
        }
        ctx.lineTo(x(last.t), chartHeight);
        ctx.closePath();
        const fill = ctx.createLinearGradient(0, 0, 0, chartHeight);
        fill.addColorStop(0, faded(color, 0.45));
        fill.addColorStop(1, faded(color, 0.02));
        ctx.fillStyle = fill;
        ctx.fill();

        // The line.
        ctx.beginPath();
        ctx.moveTo(x(first.t), y(first.v));
        for (const p of points) {
            ctx.lineTo(x(p.t), y(p.v));
        }
        ctx.lineWidth = lineWidth;
        ctx.lineJoin = "round";
        ctx.strokeStyle = color;
        ctx.stroke();

        // The dashed baseline.
        const yb = Math.round(y(first.v)) + 0.5;
        ctx.beginPath();
        for (let xd = 0; xd < width; xd += 2 * dash) {
            ctx.moveTo(xd, yb);
            ctx.lineTo(Math.min(xd + dash, width), yb);
        }
        ctx.lineWidth = 1;
        ctx.strokeStyle = faded(color, 0.8);
        ctx.stroke();
    }
}
