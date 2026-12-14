/*
    SPDX-FileCopyrightText: 2026 Nikolai Poriadin
    SPDX-License-Identifier: GPL-2.0-or-later

    The dates marked on the charts' time axis, chosen by the period: the two ends of a week,
    the Mondays of a month, the first day of each month of a longer period.
    start and end are unix seconds. Returns [{ t, short, full, group }]: Qt date formats for the
    label, and the month or year it falls in. The chart writes full on the first label it draws in
    a group and short on the rest, so the month or year is named once even if labels are skipped.
*/

function ticks(days, start, end) {
    const groupOf = (d, byYear) => byYear ? d.getFullYear() : d.getFullYear() * 12 + d.getMonth();
    const out = [];
    if (days <= 7) {
        for (const t of [start, end]) {
            out.push({ t: t, short: "d MMM", full: "d MMM", group: groupOf(new Date(t * 1000), false) });
        }
        return out;
    }
    if (days <= 31) {
        const d = new Date(start * 1000);
        d.setHours(0, 0, 0, 0);
        while (d.getDay() !== 1 || d.getTime() / 1000 <= start) {
            d.setDate(d.getDate() + 1);
        }
        for (; d.getTime() / 1000 <= end; d.setDate(d.getDate() + 7)) {
            out.push({ t: d.getTime() / 1000, short: "d", full: "d MMM", group: groupOf(d, false) });
        }
        return out;
    }
    const s = new Date(start * 1000);
    for (let d = new Date(s.getFullYear(), s.getMonth() + 1, 1); d.getTime() / 1000 <= end;
         d = new Date(d.getFullYear(), d.getMonth() + 1, 1)) {
        out.push({ t: d.getTime() / 1000, short: "MMM", full: "yyyy", group: groupOf(d, true) });
    }
    return out;
}
