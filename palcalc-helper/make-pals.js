// node make-pals.js <Pal-Windows.pak> <list.tsv> <out>  -> the picker's list: Pals with the path of the game's own picture, then passives (best first)
const fs = require('fs'), [, , pak, list, out] = process.argv, h = fs.openSync(pak), z = fs.fstatSync(h).size, n = Math.min(z, 60e6), b = Buffer.alloc(n); fs.readSync(h, b, 0, n, z - n);
const t = b.toString('latin1'), icons = new Map(); let dir = '';
for (const m of t.matchAll(/Pal\/Content\/[\w\/]*\/(?=\0)|T_(\w+?)_icon_normal\.uasset/gi)) if (m[1]) { const f = m[0].slice(0, -7), k = m[1].toLowerCase(); (icons.get(k) || icons.set(k, []).get(k)).push(dir.replace('Pal/Content/', '/Game/') + f + '.' + f); } else dir = m[0];
const rows = fs.readFileSync(list, 'utf8').trim().split(/\r?\n/).map(l => l.split('\t')), pals = [], missing = [];
for (const [kind, id, name, num, vr, work] of rows) if (kind === 'pal') { const p = icons.get(id.toLowerCase()); if (p) pals.push(['pal', id, name, p.find(x => /PalIcon\/Normal/i.test(x)) || p[0], +num >= 1 && +num <= 1000 ? num + (+vr === 1 ? 'B' : '') : '', work || '']); else missing.push(id); }
const no = new Map(rows.filter(r => r[0] === 'pal').map(r => [r[1], [+r[3] > 0 ? +r[3] : 1e6, +r[4]]])); pals.sort((a, b) => no.get(a[1])[0] - no.get(b[1])[0] || no.get(a[1])[1] - no.get(b[1])[1] || a[2].localeCompare(b[2]));   // Palpedia order, variants (012B) after their Pal, unnumbered last
const passives = rows.filter(r => r[0] === 'passive').sort((a, b) => b[3] - a[3] || a[2].localeCompare(b[2]));
fs.writeFileSync(out, [...pals, ...passives].map(r => r.join('\t')).join('\n') + '\n');
console.log(icons.size, 'pictures;', pals.length, 'Pals;', passives.length, 'passives; no picture:', missing.join(',') || 'none', '; folders:', [...new Set(pals.map(p => p[3].replace(/[^\/]*$/, '')))].join(' '));
