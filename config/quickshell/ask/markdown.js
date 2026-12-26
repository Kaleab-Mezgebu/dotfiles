.pragma library
// Turns Claude's Markdown into the small set of HTML that Qt draws well.
// Everything is escaped first, so an answer can never load images or run its own HTML.

function esc(s) {
    return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

// Splits an answer into prose and code: [{ kind: "text" | "code", body, lang }]
function blocks(src) {
    let out = [], prose = [], code = null, fence = "", indent = 0, lang = "";
    const flush = () => {
        let body = prose.join("\n").trim();
        if (body) out.push({ kind: "text", body: body, lang: "" });
        prose = [];
    };
    for (const line of src.split("\n")) {
        const m = line.match(/^(\s*)(`{3,}|~{3,})\s*([^\s`]*)[^`]*$/);
        if (code === null && m) {
            flush();
            code = []; fence = m[2]; indent = m[1].length; lang = m[3];
        } else if (code !== null && m && !m[3] && m[2][0] === fence[0] && m[2].length >= fence.length) {
            out.push({ kind: "code", body: code.join("\n"), lang: lang });
            code = null;
        } else if (code !== null) {
            let cut = 0;                // code inside a list is indented with it
            while (cut < indent && line[cut] === " ") cut++;
            code.push(line.slice(cut));
        } else {
            prose.push(line);
        }
    }
    if (code !== null) out.push({ kind: "code", body: code.join("\n"), lang: lang });
    flush();
    return out;
}

// While an answer is still arriving, close or hide half-written formatting
function settle(src) {
    if ((src.match(/^\s*(```|~~~)/gm) || []).length % 2) return src;
    const at = src.lastIndexOf("\n") + 1;
    let last = src.slice(at);
    last = last.replace(/!?\[([^\]]*)(\]\([^)]*|\])?$/, "$1").replace(/(^|\s)(\*{1,3}|_{1,2}|`+)$/, "$1");
    if ((last.match(/`/g) || []).length % 2) last += "`";
    else if ((last.match(/\*\*/g) || []).length % 2) last = last.replace(/\*$/, m => last.endsWith("**") ? m : "") + "**";
    return src.slice(0, at) + last;
}

function link(url, c) {
    return '<a href="' + esc(url) + '" style="color:' + c.link + '; text-decoration:none">';
}

function inline(s, c) {
    const kept = [];
    const keep = html => { kept.push(html); return "\u0001" + (kept.length - 1) + "\u0002"; };
    s = s.replace(/[\u0001\u0002]/g, "");
    s = s.replace(/(`+)(.+?)\1(?!`)/g, (m, t, body) => keep(
        '<span style="font-family:\'JetBrains Mono\'; font-size:12px; background-color:' + c.code + '">&nbsp;'
        + esc(body.trim()).replace(/ /g, "&nbsp;") + '&nbsp;</span>'));
    s = s.replace(/\\([\\`*_{}\[\]()#+\-.!|~>$])/g, (m, ch) => keep(esc(ch)));
    s = s.replace(/!?\[([^\]]+)\]\(\s*<?((?:[^\s()<>]|\([^\s()]*\))+)>?(?:\s+"[^"]*")?\s*\)/g, (m, label, url) =>
        /^https?:\/\//i.test(url) ? keep(link(url, c)) + label + keep("</a>") : label);
    s = s.replace(/https?:\/\/[^\s<>"'\]\u0001\u0002]+/g, url => {
        const tail = (url.match(/[.,;:!?)*_]+$/) || [""])[0];
        url = url.slice(0, url.length - tail.length);
        return keep(link(url, c) + esc(url.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, "")) + "</a>") + tail;
    });
    s = esc(s);
    s = s.replace(/\*\*(?=\S)(.+?)\*\*/g, '<span style="font-weight:600; color:' + c.strong + '">$1</span>')
         .replace(/(^|[^\w])__(?=\S)(.+?)__(?!\w)/g, '$1<span style="font-weight:600; color:' + c.strong + '">$2</span>')
         .replace(/(^|[^*\w])\*(?=[^\s*])([^*]+?)\*(?![\w*])/g, "$1<i>$2</i>")
         .replace(/(^|[^\w])_(?=[^\s_])([^_]+?)_(?!\w)/g, "$1<i>$2</i>")
         .replace(/~~(?=\S)(.+?)~~/g, "<s>$1</s>");
    return s.replace(/\u0001(\d+)\u0002/g, (m, i) => kept[+i]);
}

function para(html, extra) {
    return '<p style="margin:0px; line-height:140%;' + (extra || "") + '">' + html + "</p>";
}

function cells(row) {
    // Qt's JavaScript has no lookbehind, so escaped pipes step aside while splitting
    return row.trim().replace(/\\\|/g, "\u0003").replace(/^\||\|$/g, "").split("|").map(x => x.trim().replace(/\u0003/g, "|"));
}

function html(src, c) {
    const lines = src.split("\n");
    const isItem = l => /^\s*([-*+]|\d{1,3}[.)])\s+\S/.test(l);
    const isRule = l => /^\s*([-*_])(\s*\1){2,}\s*$/.test(l);
    const isTable = i => /\|/.test(lines[i]) && /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$/.test(lines[i + 1] || "") && /\|/.test(lines[i + 1]);
    const parts = [];                   // { html, tight }: tight parts sit closer together
    let i = 0;
    while (i < lines.length) {
        const line = lines[i];
        let m;
        if (!line.trim()) { i++; continue; }
        if (isRule(line)) { i++; continue; }        // spacing already separates sections
        if ((m = line.match(/^\s*#{1,6}\s+(.*?)\s*#*$/))) {
            parts.push({ html: para(inline(m[1], c), "font-weight:600; font-size:15px; color:" + c.strong), tight: false });
            i++;
        } else if (isTable(i)) {
            const head = cells(line), rows = [];
            for (i += 2; i < lines.length && /\|/.test(lines[i]); i++) rows.push(cells(lines[i]));
            const cell = (t, style) => '<td style="padding:5px 14px 5px 0px;' + style + '">' + inline(t, c) + "</td>";
            parts.push({ html: '<table cellspacing="0" cellpadding="0" style="border-collapse:collapse">'
                + "<tr>" + head.map(t => cell(t, "font-weight:600; color:" + c.strong + "; border-bottom:1px solid " + c.line)).join("") + "</tr>"
                + rows.map(r => "<tr>" + head.map((h, n) => cell(r[n] || "", "border-bottom:1px solid " + c.line)).join("") + "</tr>").join("")
                + "</table>", tight: false });
        } else if (isItem(line)) {
            m = line.match(/^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$/);
            let text = m[3];
            for (i++; i < lines.length && /^\s+\S/.test(lines[i]) && !isItem(lines[i]); i++) text += " " + lines[i].trim();
            const depth = Math.min(3, Math.floor(m[1].replace(/\t/g, "    ").length / 2));
            const number = /\d/.test(m[2]);
            const mark = number ? m[2].replace(")", ".") : depth ? "◦" : "•";
            text = text.replace(/^\[[ xX]\]\s+/, t => /x/i.test(t) ? "✓ " : "○ ");
            parts.push({ html: '<table cellspacing="0" cellpadding="0"><tr><td width="' + (depth * 18 + (number ? 24 : 16)) + '">'
                + para(mark, "color:" + c.mark + "; margin-left:" + depth * 18 + "px") + "</td><td>" + para(inline(text, c)) + "</td></tr></table>",
                tight: true });
        } else {
            const quote = /^\s*>/.test(line);
            const text = [];
            for (; i < lines.length && lines[i].trim() && (/^\s*>/.test(lines[i]) === quote)
                   && (!text.length || !(isItem(lines[i]) || isTable(i) || /^\s*#{1,6}\s/.test(lines[i]))); i++) {
                const l = quote ? lines[i].replace(/^\s*>\s?/, "") : lines[i];
                text.push(inline(l.trim(), c) + (/(  |\\)$/.test(l) ? "<br>" : " "));
            }
            parts.push({ html: para(text.join(""), quote ? "margin-left:12px; color:" + c.mark : ""), tight: false });
        }
    }
    let out = "";
    parts.forEach((p, n) => {
        if (n) out += '<p style="margin:0px; font-size:1px; line-height:' + (p.tight && parts[n - 1].tight ? 4 : 9) + 'px; -qt-block-indent:0">&nbsp;</p>';
        out += p.html;
    });
    return out;
}
