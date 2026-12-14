/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "../code/sources.js" as Sources
import "../code/axis.js" as Axis

PlasmoidItem {
    id: root

    // More rows than this make the widget a list to scroll, which a glance widget should not be.
    readonly property int maxPairs: 8

    readonly property var sources: Array.from(Plasmoid.configuration.pairs)
        .map(Sources.source).filter(s => s !== null).slice(0, maxPairs)
    readonly property int days: Plasmoid.configuration.periodDays

    // People glance at this a few times a week; the daily rates change once a day and
    // Coinbase's last daily candle catches up on each fetch, so hourly keeps it current enough.
    readonly property int refreshSeconds: 3600

    // Keyed by symbol, so a pair keeps its data when others are added or moved.
    property var series: ({})     // points, oldest first
    property var errors: ({})     // why there are no points, shown in place of the source name
    property var fetchedAt: ({})  // ms of the last fetch started; 0 or missing means due now

    // The Central Bank's currencies and their ids, loaded once before its first history request.
    property var cbrList: null
    property bool cbrListLoading: false

    // The time range every chart spans, unix seconds, so their ticks line up: the period up to
    // now, stretched to take in all points (a Coinbase day starts at midnight, before the period;
    // the Central Bank publishes tomorrow's rate today).
    readonly property var range: {
        let start = (Date.now() - days * 24 * 3600 * 1000) / 1000;
        let end = Date.now() / 1000;
        for (const sym in series) {
            const p = series[sym];
            start = Math.min(start, p[0].t);
            end = Math.max(end, p[p.length - 1].t);
        }
        return { start: start, end: end };
    }

    readonly property var ticks: Axis.ticks(days, range.start, range.end).map(tick => ({
        t: tick.t,
        short: Qt.locale().toString(new Date(tick.t * 1000), tick.short),
        full: Qt.locale().toString(new Date(tick.t * 1000), tick.full),
        group: tick.group,
    }))

    onSourcesChanged: fetchDue()

    // Another period makes every series out of date: start again.
    onDaysChanged: {
        series = {};
        errors = {};
        fetchedAt = {};
        fetchDue();
    }

    function request(url, done) {
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                done(xhr.status, xhr.responseText);
            }
        };
        xhr.open("GET", url);
        xhr.send();
    }

    // Requests all the URLs at once; calls done(status, bodies) when all have answered,
    // with the first status that is not 200, or 200 and the bodies in order.
    function requestAll(urls, done) {
        const bodies = [];
        let status = 200;
        let pending = urls.length;
        urls.forEach((url, i) => {
            request(url, (s, body) => {
                bodies[i] = body;
                if (s !== 200 && status === 200) {
                    status = s;
                }
                if (--pending === 0) {
                    done(status, bodies);
                }
            });
        });
    }

    function setIn(name, key, value) {
        const next = Object.assign({}, root[name]);
        next[key] = value;
        root[name] = next;
    }

    function loadCbrList() {
        if (cbrListLoading) {
            return;
        }
        cbrListLoading = true;
        request(Sources.cbrListUrl, (status, body) => {
            cbrListLoading = false;
            if (status === 200) {
                cbrList = Sources.cbrListParse(body);
                fetchDue();
            }
        });
    }

    function fetch(src) {
        const sym = src.symbol;
        if (src.kind === "cbr" && cbrList === null) {
            loadCbrList();
            return;
        }
        const now = Date.now();
        const days = root.days;
        fetchedAt[sym] = now;
        const urls = Sources.urls(src, now, days, cbrList);
        if (urls.length === 0) {
            setIn("errors", sym, "Not available from " + src.provider);
            return;
        }
        requestAll(urls, (status, bodies) => {
            if (days !== root.days) {
                return;  // the period changed while this was on its way
            }
            if (status === 400 || status === 404) {
                setIn("errors", sym, "Not available from " + src.provider);
                return;
            }
            let points = [];
            try {
                points = status === 200 ? Sources.parse(src, bodies, now) : [];
            } catch (e) {
                console.warn("rates-widget:", sym, e);
            }
            if (points.length >= 2) {
                setIn("series", sym, points);
                setIn("errors", sym, "");
            } else {
                // Network down or a bad answer: keep what is shown and try again on the next tick.
                console.warn("rates-widget:", sym, "HTTP", status);
                fetchedAt[sym] = 0;
            }
        });
    }

    function fetchDue() {
        const now = Date.now();
        for (const src of sources) {
            if (now - (fetchedAt[src.symbol] || 0) >= refreshSeconds * 1000) {
                fetch(src);
            }
        }
    }

    function format(v, decimals) {
        return Number(v).toLocaleString(Qt.locale(), "f", decimals);
    }

    // Ticks every minute to retry a failed fetch soon; fetchDue skips anything fetched in the hour.
    Timer {
        interval: 60 * 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.fetchDue()
    }

    preferredRepresentation: fullRepresentation

    fullRepresentation: ColumnLayout {
        id: rowsView

        // The widest name, symbol and price of all rows. Every row gives its name and price
        // columns these widths, so the charts between them line up and so do their tick lines.
        property real nameWidth: 0
        property real symbolWidth: 0
        property real priceWidth: 0

        function measure() {
            let name = 0, symbol = 0, price = 0;
            for (let i = 0; i < rows.count; i++) {
                const item = rows.itemAt(i);
                if (item) {
                    name = Math.max(name, item.nameImplicitWidth);
                    symbol = Math.max(symbol, item.symbolImplicitWidth);
                    price = Math.max(price, item.priceImplicitWidth);
                }
            }
            nameWidth = name;
            symbolWidth = symbol;
            priceWidth = price;
        }

        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        spacing: 0
        // Plasma can still make the widget narrower than its minimum; cut off rather than spill over.
        clip: true

        PlasmaComponents.Label {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            visible: root.sources.length === 0
            text: "Add currency pairs in the widget's settings."
            wrapMode: Text.Wrap
            opacity: 0.6
        }

        Repeater {
            id: rows
            model: root.sources
            onItemAdded: Qt.callLater(rowsView.measure)
            onItemRemoved: Qt.callLater(rowsView.measure)

            delegate: ColumnLayout {
                id: row

                required property int index
                required property var modelData
                readonly property var points: root.series[modelData.symbol] || []
                readonly property string error: root.errors[modelData.symbol] || ""
                readonly property bool loaded: points.length >= 2
                readonly property real last: loaded ? points[points.length - 1].v : 0
                readonly property real change: loaded ? last - points[0].v : 0
                readonly property bool up: change >= 0
                readonly property color tint: !loaded ? Kirigami.Theme.disabledTextColor
                    : up ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.negativeTextColor

                readonly property real nameImplicitWidth: nameColumn.implicitWidth
                readonly property real symbolImplicitWidth: symbolRow.implicitWidth
                readonly property real priceImplicitWidth: priceColumn.implicitWidth
                onNameImplicitWidthChanged: Qt.callLater(rowsView.measure)
                onSymbolImplicitWidthChanged: Qt.callLater(rowsView.measure)
                onPriceImplicitWidthChanged: Qt.callLater(rowsView.measure)

                // The rows share the widget's height, each centred in its share, so a widget taller
                // than its rows gets even spacing rather than a gap at the bottom.
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: row.index > 0
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing * 2

                    // The chart takes any spare width, so a wider widget has wider charts with more
                    // dates under them. When space is short the source name is cut and the chart
                    // narrows; the symbol and the price always show in full.
                    ColumnLayout {
                        id: nameColumn
                        // A layout fills by default when a child does, as the name label does to
                        // elide; that would split the spare width between this column and the chart.
                        Layout.fillWidth: false
                        Layout.minimumWidth: rowsView.symbolWidth
                        Layout.preferredWidth: rowsView.nameWidth
                        spacing: 0

                        RowLayout {
                            id: symbolRow
                            spacing: Kirigami.Units.smallSpacing

                            PlasmaComponents.Label {
                                text: row.up ? "▲" : "▼"
                                color: row.tint
                                visible: row.loaded
                            }
                            PlasmaComponents.Label {
                                text: row.modelData.symbol
                                font.weight: Font.DemiBold
                                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                            }
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: row.error || row.modelData.name
                            color: row.error ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                            opacity: row.error ? 1 : 0.6
                            elide: Text.ElideRight
                        }
                    }

                    // All charts share one time axis, so its dates are written once, under the last.
                    Sparkline {
                        Layout.fillWidth: true
                        Layout.minimumWidth: Kirigami.Units.gridUnit * 2
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                        Layout.preferredHeight: Kirigami.Units.gridUnit * 2.25 + labelStrip
                        points: row.points
                        color: row.tint
                        start: root.range.start
                        end: root.range.end
                        ticks: root.ticks
                        showLabels: row.index === root.sources.length - 1
                        labelColor: Kirigami.Theme.disabledTextColor
                        labelFont: Kirigami.Theme.smallFont
                    }

                    ColumnLayout {
                        id: priceColumn
                        Layout.minimumWidth: rowsView.priceWidth
                        Layout.preferredWidth: rowsView.priceWidth
                        spacing: 0

                        PlasmaComponents.Label {
                            Layout.alignment: Qt.AlignRight
                            text: row.loaded ? root.format(row.last, Sources.decimals(row.last)) : "—"
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                        }
                        PlasmaComponents.Label {
                            Layout.alignment: Qt.AlignRight
                            text: row.loaded ? (row.up ? "+" : "-")
                                + root.format(Math.abs(row.change), Sources.changeDecimals(row.last)) : ""
                            color: row.tint
                        }
                    }
                }
            }
        }
    }
}
