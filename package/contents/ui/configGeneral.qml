/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

import "../code/sources.js" as Sources

KCM.SimpleKCM {
    id: page

    // The same limit as main.qml's maxPairs.
    readonly property int maxPairs: 8
    // More results than this is a list nobody reads; a few more words narrow it down.
    readonly property int maxResults: 50

    property var cfg_pairs: []
    property var cfg_pairsDefault: []
    property int cfg_periodDays
    property int cfg_periodDaysDefault

    // The catalogue of every pair the sources offer, loaded when the page opens.
    property var entries: []
    property bool loading: true
    property var failed: []  // providers whose list did not load

    readonly property var result: Sources.search(entries, searchField.text, maxResults)

    function isAdded(symbol) {
        return cfg_pairs.some(p => {
            const s = Sources.source(p);
            return s !== null && s.symbol === symbol;
        });
    }

    // Always assign a new array, so the change is noticed and saved.
    function add(symbol) {
        if (cfg_pairs.length < maxPairs && !isAdded(symbol)) {
            cfg_pairs = cfg_pairs.concat([symbol]);
        }
    }
    function removeAt(i) {
        const list = cfg_pairs.slice();
        list.splice(i, 1);
        cfg_pairs = list;
    }
    function move(i, delta) {
        const j = i + delta;
        if (j < 0 || j >= cfg_pairs.length) {
            return;
        }
        const list = cfg_pairs.slice();
        const item = list[i];
        list[i] = list[j];
        list[j] = item;
        cfg_pairs = list;
    }

    // Loads the four lists at once; builds the catalogue from those that loaded when all have answered.
    function loadCatalog() {
        const lists = [
            { key: "cbr", url: Sources.cbrListUrl, parse: Sources.cbrListParse, provider: "the Central Bank of Russia" },
            { key: "ecb", url: Sources.ecbNamesUrl, parse: Sources.ecbNamesParse, provider: "the European Central Bank" },
            { key: "coinbase", url: Sources.coinbaseProductsUrl, parse: Sources.coinbaseProductsParse, provider: "Coinbase" },
            // Only names for Coinbase's codes; without them its pairs are still listed.
            { key: "coinbaseNames", url: Sources.coinbaseNamesUrl, parse: Sources.coinbaseNamesParse, provider: "" },
        ];
        const got = {};
        const failedNow = [];
        let pending = lists.length;
        for (const list of lists) {
            const xhr = new XMLHttpRequest();
            xhr.onreadystatechange = () => {
                if (xhr.readyState !== XMLHttpRequest.DONE) {
                    return;
                }
                got[list.key] = null;
                if (xhr.status === 200) {
                    try {
                        got[list.key] = list.parse(xhr.responseText);
                    } catch (e) {
                        console.warn("rates-widget:", list.url, e);
                    }
                }
                if (got[list.key] === null && list.provider !== "") {
                    failedNow.push(list.provider);
                }
                pending--;
                if (pending === 0) {
                    entries = Sources.catalog(got.cbr, got.ecb, got.coinbase, got.coinbaseNames);
                    failed = failedNow;
                    loading = false;
                }
            };
            xhr.open("GET", list.url);
            xhr.send();
        }
    }

    Component.onCompleted: loadCatalog()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            QQC2.Label {
                text: i18n("Chart period:")
            }
            QQC2.ComboBox {
                model: Sources.PERIODS.map(p => p.label)
                currentIndex: Sources.PERIODS.findIndex(p => p.days === page.cfg_periodDays)
                onActivated: index => page.cfg_periodDays = Sources.PERIODS[index].days
            }
        }

        Kirigami.Heading {
            Layout.topMargin: Kirigami.Units.largeSpacing
            level: 4
            text: i18n("On the widget (%1 of %2)", page.cfg_pairs.length, page.maxPairs)
        }

        QQC2.Label {
            visible: page.cfg_pairs.length === 0
            text: i18n("None yet: search for a pair below.")
            opacity: 0.6
        }

        Repeater {
            model: page.cfg_pairs

            delegate: RowLayout {
                id: pairRow

                required property int index
                required property string modelData
                readonly property var src: Sources.source(modelData)

                Layout.fillWidth: true

                QQC2.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                    text: pairRow.src ? pairRow.src.symbol : pairRow.modelData
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    text: pairRow.src ? pairRow.src.name : i18n("Not a currency pair")
                    opacity: 0.6
                    elide: Text.ElideRight
                }
                QQC2.ToolButton {
                    icon.name: "arrow-up"
                    enabled: pairRow.index > 0
                    onClicked: page.move(pairRow.index, -1)
                    QQC2.ToolTip.text: i18n("Move up")
                    QQC2.ToolTip.visible: hovered
                }
                QQC2.ToolButton {
                    icon.name: "arrow-down"
                    enabled: pairRow.index < page.cfg_pairs.length - 1
                    onClicked: page.move(pairRow.index, 1)
                    QQC2.ToolTip.text: i18n("Move down")
                    QQC2.ToolTip.visible: hovered
                }
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: page.removeAt(pairRow.index)
                    QQC2.ToolTip.text: i18n("Remove")
                    QQC2.ToolTip.visible: hovered
                }
            }
        }

        Kirigami.Heading {
            Layout.topMargin: Kirigami.Units.largeSpacing
            level: 4
            text: i18n("Add a pair")
        }

        Kirigami.SearchField {
            id: searchField
            objectName: "searchField"
            Layout.fillWidth: true
            placeholderText: i18n("A code or a name, such as BTC, yuan or euro ruble")
        }

        RowLayout {
            visible: page.loading
            QQC2.BusyIndicator {
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: Kirigami.Units.iconSizes.medium
                running: page.loading
            }
            QQC2.Label {
                text: i18n("Loading the list of pairs…")
            }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !page.loading && page.failed.length > 0
            type: Kirigami.MessageType.Warning
            text: i18n("Could not load the pairs from %1, so they are missing below. Open the settings again later to retry.",
                       page.failed.join(", "))
        }

        Repeater {
            model: page.result.matches

            delegate: RowLayout {
                id: resultRow

                required property var modelData
                readonly property bool added: page.isAdded(modelData.symbol)

                Layout.fillWidth: true

                QQC2.Label {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                    text: resultRow.modelData.symbol
                    font.weight: Font.DemiBold
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    QQC2.Label {
                        Layout.fillWidth: true
                        text: resultRow.modelData.label
                        elide: Text.ElideRight
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        text: resultRow.modelData.sourceName
                        opacity: 0.6
                        elide: Text.ElideRight
                    }
                }
                QQC2.Button {
                    icon.name: resultRow.added ? "dialog-ok" : "list-add"
                    text: resultRow.added ? i18n("Added") : i18n("Add")
                    enabled: !resultRow.added && page.cfg_pairs.length < page.maxPairs
                    onClicked: page.add(resultRow.modelData.symbol)
                }
            }
        }

        QQC2.Label {
            Layout.fillWidth: true
            visible: !page.loading && searchField.text.trim() !== "" && page.result.total === 0
            text: i18n("No pair matches “%1”. The sources do not offer it.", searchField.text.trim())
            wrapMode: Text.Wrap
        }

        QQC2.Label {
            Layout.fillWidth: true
            visible: page.result.total > page.maxResults
            text: i18n("Showing %1 of %2. Add a word to narrow it down.", page.maxResults, page.result.total)
            opacity: 0.6
        }

        QQC2.Label {
            Layout.fillWidth: true
            visible: !page.loading && searchField.text.trim() === ""
            text: i18n("%1 pairs available.", page.entries.length)
            opacity: 0.6
        }

        QQC2.Label {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            wrapMode: Text.Wrap
            opacity: 0.6
            text: i18n("A pair with RUB shows the Central Bank of Russia's daily rate. A pair of two other major currencies, such as EUR-USD, shows the European Central Bank's daily rate. Anything else, such as ETH-USD, comes from Coinbase.")
        }
    }
}
