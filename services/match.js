.pragma library

// The launcher's way of matching what's typed against a name, shared by
// its apps (Apps.matchOf) and `mine pick`'s lines (LauncherPick), so both
// find the same things in the same order. Both take lower-case text and a
// lower-case, trimmed query that isn't empty.

// A word starts after one of these (the same set Apps used to split on).
const separator = /[\s\-_.]/;

// 120 the whole name, 100 its start, 85 a word's start, 65 anywhere in
// it; 0 not in it.
function nameScore(text, q) {
    if (text === q)
        return 120;
    if (text.startsWith(q))
        return 100;
    let at = text.indexOf(q);
    if (at < 0)
        return 0;
    // Words never hold a separator, so a query with one can't start a word.
    if (!separator.test(q)) {
        for (; at >= 0; at = text.indexOf(q, at + 1))
            if (at > 0 && separator.test(text[at - 1]))
                return 85;
    }
    return 65;
}

// Letters in order (f-x for firefox): 1-10, tighter is better; 0 if not.
// A plain loop over the letters, twice as quick (10 000 lines of `mine
// pick`), unless the query has a letter in two halves (an emoji).
const twoHalves = /[\uD800-\uDFFF]/;
function fuzzy(text, q) {
    let at = 0, first = -1, last = -1;
    if (twoHalves.test(q)) {
        for (const ch of q) {
            at = text.indexOf(ch, at);
            if (at < 0)
                return 0;
            if (first < 0)
                first = at;
            last = at;
            at++;
        }
    } else {
        for (let k = 0; k < q.length; k++) {
            at = text.indexOf(q[k], at);
            if (at < 0)
                return 0;
            if (first < 0)
                first = at;
            last = at;
            at++;
        }
    }
    return Math.max(1, 10 - (last - first + 1 - q.length));
}
