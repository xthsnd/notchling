// Run: npm test  (same cases as Tests/quickparse.swift)
import test from 'node:test';
import assert from 'node:assert/strict';
import * as q from '../src/lib/quickparse.ts';
process.env.TZ = 'UTC';
const m = (s: string, c = false) => { const v = q.math(s, c); return v === null ? 'nil' : q.formatNumber(v); };
const u = (s: string) => { const r = q.unit(s, false); return r ? `${q.formatNumber(r.result)} ${r.to}` : 'nil'; };
const c = (s: string) => { const r = q.currency(s, 'HUF', false); return r ? `${r.amount} ${r.from}>${r.to}` : 'nil'; };
const now = new Date(1_800_000_000_000); // 2027-01-15 08:00 UTC
const t = (s: string) => { const r = q.time(s, now); return r ? `${Math.trunc((+r.date - +now) / 60000)}|${r.rest}` : 'nil'; };
const table = (name: string, f: (s: string) => string, cases: Record<string, string>) =>
  test(name, () => { for (const [k, v] of Object.entries(cases)) assert.equal(f(k), v, k); });

table('math', m, { '2+2*3': '8', '12*(3+4)^2': '588', '100+20%': '120', '15% of 80': '12', '-3^2': '-9', '2^-1': '0.5', '1,000*2': '2000',
  '3 x 4': '12', '0.1+0.2': '0.3', '1/0': 'nil', '42': 'nil', '2+': 'nil', '2+2=': '4' });
test('decimal comma', () => assert.equal(m('1,5*2', true), '3'));
table('units', u, { '5 ft in m': '1.524 m', '5ft': '1.524 m', '100 f to c': '37.7778 °C', '10 kg lb': '22.0462 lb', '10 in in cm': '25.4 cm',
  '90 km/h to mph': '55.9234 mph', '5 kg in m': 'nil', '20 usd in eur': 'nil', '-40 c': '-40 °F' });
table('currency', c, { '20 usd in eur': '20 USD>EUR', $20: '20 USD>HUF', '5000 huf': '5000 HUF>EUR', '5 ft': 'nil', '5000 ft in eur': '5000 HUF>EUR', '20 apples': 'nil' });
table('time', t, { '20m call mom': '20|call mom', 'to call mom in 20 min': '20|call mom', '1h 30m pizza': '90|pizza', '20 perc múlva kávé': '20|kávé',
  '2 óra múlva hívás': '120|hívás', '18:30 dinner': '630|dinner', 'dinner at 6pm': '600|dinner', '7:00 gym': '1380|gym', 'tomorrow 9:00 gym': '1500|gym',
  'holnap 9:00-kor edzés': '1500|edzés', 'buy 3 melons': 'nil', '25:00 x': 'nil' });
test('commands and links', () => {
  assert.deepEqual(q.command('remind me 20m tea'), ['remind', '20m tea']);
  assert.deepEqual(q.command('todo: milk'), ['task', 'milk']);
  assert.equal(q.command('notebook'), null);
  assert.equal(q.link('github.com/a'), 'https://github.com/a');
  assert.equal(q.link('3.5'), null);
});
