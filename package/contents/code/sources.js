/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later

    Where each rate comes from. A pair is routed by its currencies:
      - one of them RUB: the Central Bank of Russia;
      - both in the ECB's list: the European Central Bank via Frankfurter;
      - anything else: Coinbase.
    All three give one value a day, over the period chosen in the settings.
    parse returns points [{ t: unix seconds, v: value }], oldest first.
    The widget shows the last point as the value and the first as the baseline.
*/

// The currencies the ECB publishes reference rates for (api.frankfurter.dev/v1/currencies).
const ECB = ["AUD", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EUR", "GBP", "HKD", "HUF", "IDR",
             "ILS", "INR", "ISK", "JPY", "KRW", "MXN", "MYR", "NOK", "NZD", "PHP", "PLN", "RON",
             "SEK", "SGD", "THB", "TRY", "USD", "ZAR"];

const DAY = 24 * 3600 * 1000;

// The periods offered in the settings. Fixed choices rather than any number of days: a day or two
// is one or two points of a daily rate, and the labels read as people think of a period.
const PERIODS = [
    { days: 7, label: "1 week" },
    { days: 30, label: "1 month" },
    { days: 91, label: "3 months" },
    { days: 365, label: "1 year" },
];

function periodLabel(days) {
    const p = PERIODS.find(p => p.days === days);
    return p ? p.label : days + " days";
}

const KINDS = {
    cbr: { name: "Central Bank of Russia", provider: "the Central Bank of Russia" },
    ecb: { name: "European Central Bank", provider: "the European Central Bank" },
    coinbase: { name: "Coinbase", provider: "Coinbase" },
};

// "btc-usd", "BTC/USD" or "BTC USD" -> { base: "BTC", quote: "USD" }; null if it is not a pair.
function parsePair(text) {
    const m = /^\s*([A-Za-z0-9]{2,10})\s*[-\/ ]\s*([A-Za-z0-9]{2,10})\s*$/.exec(text || "");
    if (!m || m[1].toUpperCase() === m[2].toUpperCase()) {
        return null;
    }
    return { base: m[1].toUpperCase(), quote: m[2].toUpperCase() };
}

// The source for a configured pair, or null if the text is not a pair.
function source(text) {
    const p = parsePair(text);
    if (!p) {
        return null;
    }
    const kind = p.base === "RUB" || p.quote === "RUB" ? "cbr"
        : ECB.includes(p.base) && ECB.includes(p.quote) ? "ecb"
        : "coinbase";
    return {
        symbol: p.base + "-" + p.quote,
        base: p.base,
        quote: p.quote,
        kind: kind,
        name: KINDS[kind].name,
        provider: KINDS[kind].provider,
    };
}

function isoDate(d) {
    return d.toISOString().slice(0, 10);
}

function cbrDate(d) {
    const pad = n => (n < 10 ? "0" : "") + n;
    return pad(d.getDate()) + "/" + pad(d.getMonth() + 1) + "/" + d.getFullYear();
}

// The currencies the Central Bank quotes today, with the ids its history needs (R01235 is USD).
// The English list, so the names are plain ASCII whatever the response is decoded as.
const cbrListUrl = "https://www.cbr.ru/scripts/XML_daily_eng.asp";

// <Valute ID="R01235">...<CharCode>USD</CharCode>...<Name>US Dollar</Name>
//   -> { USD: { id: "R01235", name: "US Dollar" }, ... }
function cbrListParse(body) {
    const re = /<Valute ID="(\w+)">[\s\S]*?<CharCode>([A-Z]{3})<\/CharCode>[\s\S]*?<Name>([^<]*)<\/Name>/g;
    const list = {};
    let m;
    while ((m = re.exec(body)) !== null) {
        list[m[2]] = { id: m[1], name: m[3] };
    }
    return list;
}

// Coinbase answers at most 300 candles a request, so a longer period takes several.
const COINBASE_MAX_DAYS = 299;

// The URLs for a source's history over the last `days` days, oldest part first;
// empty if the provider does not quote the currency. cbrList is needed only for kind "cbr".
function urls(src, now, days, cbrList) {
    const from = now - days * DAY;
    if (src.kind === "cbr") {
        const currency = cbrList[src.base === "RUB" ? src.quote : src.base];
        if (!currency) {
            return [];
        }
        // The range ends tomorrow: the Central Bank publishes tomorrow's rate in the afternoon.
        return ["https://www.cbr.ru/scripts/XML_dynamic.asp?date_req1=" + cbrDate(new Date(from))
            + "&date_req2=" + cbrDate(new Date(now + DAY)) + "&VAL_NM_RQ=" + currency.id];
    }
    if (src.kind === "ecb") {
        return ["https://api.frankfurter.dev/v1/" + isoDate(new Date(from)) + "..?from=" + src.base + "&to=" + src.quote];
    }
    const list = [];
    for (let start = from; start < now; start += COINBASE_MAX_DAYS * DAY) {
        const end = Math.min(start + COINBASE_MAX_DAYS * DAY, now);
        list.push("https://api.exchange.coinbase.com/products/" + src.symbol + "/candles?granularity=86400"
            + "&start=" + new Date(start).toISOString() + "&end=" + new Date(end).toISOString());
    }
    return list;
}

// bodies: the responses to urls(), in the same order.
function parse(src, bodies, now) {
    if (src.kind === "cbr") {
        // <Record Date="13.11.2026" Id="R01235">...<VunitRate>82,9803</VunitRate></Record>
        const re = /<Record Date="(\d\d)\.(\d\d)\.(\d{4})"[^>]*>[\s\S]*?<VunitRate>([\d,]+)<\/VunitRate>/g;
        const points = [];
        let m;
        while ((m = re.exec(bodies[0])) !== null) {
            const v = parseFloat(m[4].replace(",", "."));
            points.push({ t: Date.UTC(+m[3], +m[2] - 1, +m[1]) / 1000, v: src.base === "RUB" ? 1 / v : v });
        }
        return points;
    }
    if (src.kind === "ecb") {
        // { "rates": { "2026-11-13": { "USD": 1.1052 }, ... } }
        const rates = JSON.parse(bodies[0]).rates;
        return Object.keys(rates).sort().map(d => ({ t: Date.parse(d) / 1000, v: rates[d][src.quote] }));
    }
    // Daily candles, newest first, as [day start, low, high, open, close, volume]; today's is
    // still open and its close is the latest price. Parts can share a boundary day: keep one.
    const byDay = {};
    for (const body of bodies) {
        for (const c of JSON.parse(body)) {
            byDay[c[0]] = c;
        }
    }
    const candles = Object.keys(byDay).map(Number).sort((a, b) => a - b).map(t => byDay[t]);
    if (candles.length === 0) {
        return [];
    }
    // Start from the first day's open, so the baseline is the price when the period began.
    const points = [{ t: candles[0][0], v: candles[0][3] }];
    for (const c of candles) {
        points.push({ t: Math.min(c[0] + DAY / 1000, now / 1000), v: c[4] });
    }
    return points;
}

// Digits after the point: none for large prices like BTC 47,684, two for USD-RUB 82.79,
// four for rates under 10 like EUR-USD 1.0812, where the hundredths barely move.
function decimals(v) {
    return v >= 1000 ? 0 : v >= 10 ? 2 : 4;
}

function changeDecimals(v) {
    return v >= 10 ? 2 : 4;
}

// The catalogue: every pair the sources offer, for the settings page to search.

const ecbNamesUrl = "https://api.frankfurter.dev/v1/currencies";
const coinbaseProductsUrl = "https://api.exchange.coinbase.com/products";
const coinbaseNamesUrl = "https://api.exchange.coinbase.com/currencies";

// { "EUR": "Euro", ... }
function ecbNamesParse(body) {
    return JSON.parse(body);
}

// The products Coinbase trades now, as "BASE-QUOTE"; delisted ones stay in the list, disabled.
function coinbaseProductsParse(body) {
    return JSON.parse(body).filter(p => p.status === "online" && !p.trading_disabled)
        .map(p => p.base_currency + "-" + p.quote_currency);
}

// [{ "id": "BTC", "name": "Bitcoin", ... }] -> { BTC: "Bitcoin", ... }
function coinbaseNamesParse(body) {
    const names = {};
    for (const c of JSON.parse(body)) {
        names[c.id] = c.name;
    }
    return names;
}

// Each argument is what the matching parse function returned, or null if that list did not load:
// its pairs are then missing from the catalogue.
// Returns [{ symbol, label: "Bitcoin / United States Dollar", sourceName, search }], sorted by symbol.
function catalog(cbrList, ecbNames, coinbasePairs, coinbaseNames) {
    // Every name a code goes by, so a search for "yuan" or "renminbi" both find CNY.
    // The first one is shown: the ECB's, then the Central Bank's, then Coinbase's.
    const names = { RUB: ["Russian Ruble"] };
    const addName = (code, name) => {
        names[code] = names[code] || [];
        if (name && !names[code].includes(name)) {
            names[code].push(name);
        }
    };
    for (const code in ecbNames || {}) {
        addName(code, ecbNames[code]);
    }
    for (const code in cbrList || {}) {
        addName(code, cbrList[code].name);
    }
    for (const code in coinbaseNames || {}) {
        addName(code, coinbaseNames[code]);
    }

    const symbols = new Set();
    for (const code in cbrList || {}) {
        symbols.add(code + "-RUB");
        symbols.add("RUB-" + code);
    }
    const ecbCodes = Object.keys(ecbNames || {});
    for (const a of ecbCodes) {
        for (const b of ecbCodes) {
            if (a !== b) {
                symbols.add(a + "-" + b);
            }
        }
    }
    // A Coinbase product routed elsewhere is offered by that source instead, if at all.
    for (const p of coinbasePairs || []) {
        const src = source(p);
        if (src && src.kind === "coinbase") {
            symbols.add(src.symbol);
        }
    }

    const nameOf = code => (names[code] && names[code][0]) || code;
    const entries = [];
    for (const sym of symbols) {
        const src = source(sym);
        entries.push({
            symbol: src.symbol,
            base: src.base,
            quote: src.quote,
            label: nameOf(src.base) + " / " + nameOf(src.quote),
            sourceName: src.name,
            search: [src.symbol].concat(names[src.base] || [], names[src.quote] || [], [src.provider])
                .join(" ").toLowerCase(),
        });
    }
    entries.sort((x, y) => (x.symbol < y.symbol ? -1 : x.symbol > y.symbol ? 1 : 0));
    return entries;
}

// The currencies most pairs are wanted against: a pair of them is listed before one of
// AUD-CNY or 00-USD, so "yuan" starts with CNY-RUB and "usd" with BTC-USD.
const MAJOR = ["USD", "EUR", "RUB", "BTC", "ETH"];

// The entries matching every word of the query, best first: those naming a code exactly
// ("usd" puts BTC-USD before BTC-USDT), then those with more major currencies, then by symbol.
// Returns { matches: the first `limit`, total }.
function search(entries, query, limit) {
    const words = query.toLowerCase().split(/[\s\-\/]+/).filter(w => w !== "");
    if (words.length === 0) {
        return { matches: [], total: 0 };
    }
    const found = [];
    for (const e of entries) {
        if (words.every(w => e.search.includes(w))) {
            const exact = words.filter(w => w === e.base.toLowerCase() || w === e.quote.toLowerCase()).length;
            const major = (MAJOR.includes(e.base) ? 1 : 0) + (MAJOR.includes(e.quote) ? 1 : 0);
            found.push({ entry: e, rank: exact * 10 + major });
        }
    }
    found.sort((x, y) => y.rank - x.rank
        || (x.entry.symbol < y.entry.symbol ? -1 : x.entry.symbol > y.entry.symbol ? 1 : 0));
    return { matches: found.slice(0, limit).map(f => f.entry), total: found.length };
}
