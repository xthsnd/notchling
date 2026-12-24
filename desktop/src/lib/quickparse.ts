// Pure text parsing for the quick bar. Mirrors Sources/Notchling/QuickParse.swift.

// ---------- numbers ----------
export function parseNumber(raw: string, decimalComma: boolean): number | null {
  let s = raw.replace(/[\s\u00a0]/g, '');
  if (s.includes(',') && s.includes('.')) s = s.replace(/,/g, '');
  else if (!decimalComma && /^\d{1,3}(,\d{3})+$/.test(s)) s = s.replace(/,/g, '');
  else s = s.replace(/,/g, '.');
  return /^-?(\d+\.?\d*|\.\d+)$/.test(s) ? Number(s) : null;
}

export function formatNumber(v: number): string {
  if (!isFinite(v)) return '–';
  const a = Math.abs(v);
  if (v !== 0 && (a < 0.0001 || a >= 1e15)) return String(Number(v.toPrecision(6)));
  let s = v.toFixed(a >= 1000 ? 2 : a >= 1 ? 4 : 6);
  if (s.includes('.')) s = s.replace(/0+$/, '').replace(/\.$/, '');
  return s === '-0' ? '0' : s;
}

// ---------- math ----------
/** Evaluates `12*(3+4)^2`, `100+20%`, `15% of 80`. Null unless it is a full expression with an operator. */
export function math(input: string, decimalComma: boolean): number | null {
  const s = input.toLowerCase().trim().replace(/=$/, '')
    .replace(/%\s*(of|-a az|-a a|-a)\s+/g, '%*')
    .replace(/(?<=[\d)\s])x(?=[\d(\s])/g, '*')
    .replace(/×/g, '*').replace(/÷/g, '/').replace(/−/g, '-').replace(/\*\*/g, '^');
  if (!/^[\d\s.,+\-*/^%()]+$/.test(s) || !/\d.*[+\-*/^%]/.test(s)) return null;
  const c = s.replace(/ /g, '');
  let pos = 0, depth = 0;
  type T = { v: number; pct: boolean } | null;
  const eat = (ch: string) => (c[pos] === ch ? (pos++, true) : false);

  function expression(): number | null {
    const first = term();
    if (!first) return null;
    let left = first.v;
    while (c[pos] === '+' || c[pos] === '-') {
      const op = c[pos++];
      const r = term();
      if (!r) return null;
      const x = r.pct ? left * r.v : r.v; // "100 + 20%" means 20% of 100
      left = op === '+' ? left + x : left - x;
    }
    return left;
  }
  function term(): T {
    let left = unary();
    if (!left) return null;
    while (c[pos] === '*' || c[pos] === '/') {
      const op = c[pos++];
      const r = unary();
      if (!r) return null;
      left = { v: op === '*' ? left.v * r.v : left.v / r.v, pct: false };
    }
    return left;
  }
  function unary(): T {
    if (++depth > 100) return null;
    try {
      if (eat('-')) { const u = unary(); return u && { v: -u.v, pct: u.pct }; }
      if (eat('+')) return unary();
      let base = atom();
      if (base === null) return null;
      if (eat('^')) { const e = unary(); if (!e) return null; base = Math.pow(base, e.v); }
      return eat('%') ? { v: base / 100, pct: true } : { v: base, pct: false };
    } finally { depth--; }
  }
  function atom(): number | null {
    if (eat('(')) { const v = expression(); return v !== null && eat(')') ? v : null; }
    const start = pos;
    while (pos < c.length && /[\d.,]/.test(c[pos])) pos++;
    return pos > start ? parseNumber(c.slice(start, pos), decimalComma) : null;
  }
  const v = expression();
  return v !== null && pos === c.length && isFinite(v) ? v : null;
}

// ---------- units ----------
type Unit = [names: string[], kind: string, factor: number, symbol: string];
const UNITS: Unit[] = [
  [['mm'], 'len', 0.001, 'mm'], [['cm'], 'len', 0.01, 'cm'], [['m', 'meter', 'meters', 'méter'], 'len', 1, 'm'],
  [['km'], 'len', 1000, 'km'], [['in', 'inch', 'inches', '"', 'hüvelyk'], 'len', 0.0254, 'in'],
  [['ft', 'feet', 'foot', 'láb'], 'len', 0.3048, 'ft'], [['yd', 'yard', 'yards'], 'len', 0.9144, 'yd'],
  [['mi', 'mile', 'miles', 'mérföld'], 'len', 1609.344, 'mi'],
  [['g', 'gram', 'grams'], 'mass', 1, 'g'], [['dkg', 'dag', 'deka'], 'mass', 10, 'dkg'], [['kg', 'kilo', 'kilos'], 'mass', 1000, 'kg'],
  [['t', 'ton', 'tons', 'tonna'], 'mass', 1e6, 't'], [['lb', 'lbs', 'pound', 'pounds', 'font'], 'mass', 453.59237, 'lb'],
  [['oz', 'uncia'], 'mass', 28.349523125, 'oz'],
  [['ml'], 'vol', 0.001, 'ml'], [['cl'], 'vol', 0.01, 'cl'], [['dl'], 'vol', 0.1, 'dl'], [['l', 'liter', 'liters', 'litre'], 'vol', 1, 'l'],
  [['gal', 'gallon', 'gallons'], 'vol', 3.785411784, 'gal'], [['cup', 'cups', 'csésze'], 'vol', 0.2365882365, 'cup'],
  [['tbsp', 'ek'], 'vol', 0.01478676478, 'tbsp'], [['tsp', 'tk'], 'vol', 0.00492892159, 'tsp'], [['pt', 'pint'], 'vol', 0.473176473, 'pt'],
  [['km/h', 'kmh', 'kph'], 'speed', 1 / 3.6, 'km/h'], [['mph'], 'speed', 0.44704, 'mph'], [['m/s'], 'speed', 1, 'm/s'],
  [['kn', 'knot', 'knots', 'csomó'], 'speed', 0.514444, 'kn'],
  [['kb'], 'data', 1e3, 'kB'], [['mb'], 'data', 1e6, 'MB'], [['gb'], 'data', 1e9, 'GB'], [['tb'], 'data', 1e12, 'TB'],
  [['kib'], 'data', 1024, 'KiB'], [['mib'], 'data', 1048576, 'MiB'], [['gib'], 'data', 1073741824, 'GiB'],
  [['m2', 'm²', 'sqm'], 'area', 1, 'm²'], [['ft2', 'ft²', 'sqft'], 'area', 0.09290304, 'ft²'],
  [['ha', 'hectare', 'hektár'], 'area', 10000, 'ha'], [['acre', 'acres'], 'area', 4046.8564224, 'acre'], [['km2', 'km²'], 'area', 1e6, 'km²'],
  [['s', 'sec', 'seconds'], 'time', 1, 's'], [['min', 'mins', 'minutes', 'perc'], 'time', 60, 'min'], [['h', 'hour', 'hours', 'óra'], 'time', 3600, 'h'],
  [['day', 'days', 'nap'], 'time', 86400, 'day'], [['week', 'weeks', 'hét'], 'time', 604800, 'week'],
  [['c', '°c', 'celsius'], 'temp', 0, '°C'], [['f', '°f', 'fahrenheit'], 'temp', 0, '°F'], [['k', 'kelvin'], 'temp', 0, 'K'],
];
const DEFAULTS: Record<string, string> = {
  in: 'cm', ft: 'm', yd: 'm', mi: 'km', cm: 'in', m: 'ft', km: 'mi', lb: 'kg', oz: 'g', kg: 'lb', g: 'oz', dkg: 'g',
  gal: 'l', cup: 'ml', tbsp: 'ml', tsp: 'ml', pt: 'ml', l: 'gal', mph: 'km/h', 'km/h': 'mph', '°F': '°C', '°C': '°F', kn: 'km/h',
  'ft²': 'm²', 'm²': 'ft²', acre: 'ha', ha: 'acre', TB: 'GB', GB: 'MB', h: 'min', day: 'h', week: 'day',
};

function split(input: string, decimalComma: boolean): [number, string, string | undefined] | null {
  const m = /^\s*(-?\d[\d\s.,]*?)\s*([^\d\s.,]\S*)(?:\s+(?:in|to|as|ban|ben|=|->|→)\s+(\S+)|\s*(?:=|->|→)\s*(\S+)|\s+(\S+))?\s*$/.exec(input);
  if (!m) return null;
  const n = parseNumber(m[1], decimalComma);
  return n === null ? null : [n, m[2].toLowerCase(), (m[3] ?? m[4] ?? m[5])?.toLowerCase()];
}

export interface Conversion { value: number; from: string; result: number; to: string }
export function unit(input: string, decimalComma: boolean): Conversion | null {
  const s = split(input, decimalComma);
  if (!s) return null;
  const [n, fromName, toName] = s;
  const from = UNITS.find((u) => u[0].includes(fromName));
  if (!from) return null;
  const wanted = toName ?? DEFAULTS[from[3]]?.toLowerCase();
  const to = wanted && UNITS.find((u) => u[0].includes(wanted) || u[3].toLowerCase() === wanted);
  if (!to || to[1] !== from[1] || to[3] === from[3]) return null;
  let result: number;
  if (from[1] === 'temp') {
    const c = from[3] === '°F' ? (n - 32) / 1.8 : from[3] === 'K' ? n - 273.15 : n;
    result = to[3] === '°F' ? c * 1.8 + 32 : to[3] === 'K' ? c + 273.15 : c;
  } else result = (n * from[2]) / to[2];
  return { value: n, from: from[3], result, to: to[3] };
}

// ---------- currency ----------
const CURRENCIES = new Set(('AUD BRL CAD CHF CNY CZK DKK EUR GBP HKD HUF IDR ILS INR ISK JPY KRW MXN MYR NOK NZD PHP PLN RON SEK SGD THB TRY USD ZAR').split(' '));
const ALIASES: Record<string, string> = {
  $: 'USD', '€': 'EUR', '£': 'GBP', '¥': 'JPY', ft: 'HUF', forint: 'HUF', euro: 'EUR', euró: 'EUR',
  dollar: 'USD', dollars: 'USD', dollár: 'USD', font: 'GBP', zł: 'PLN', lej: 'RON',
};
const code = (s: string) => ALIASES[s] ?? (CURRENCIES.has(s.toUpperCase()) ? s.toUpperCase() : null);

export function currency(input: string, home: string, decimalComma: boolean): { amount: number; from: string; to: string } | null {
  const s = split(input.replace(/^\s*([$€£¥])\s*([\d.,\s]*\d)/, '$2 $1'), decimalComma);
  if (!s) return null;
  const from = code(s[1]);
  if (!from) return null;
  if (s[2]) {
    const to = code(s[2]);
    return to && to !== from ? { amount: s[0], from, to } : null;
  }
  if (s[1] === 'ft' || s[1] === 'font') return null; // a bare "5 ft" is a length
  return { amount: s[0], from, to: from === home ? (home === 'EUR' ? 'USD' : 'EUR') : home };
}

// ---------- times ----------
const HOUR = '(?:hours?|hrs?|h|óra|ora)', MINUTE = '(?:minutes?|mins?|min|m|perc)';
const BEFORE = '(?<![\\p{L}\\d:.,])(?:in\\s+)?', AFTER = '(?:\\s*(?:múlva|mulva))?(?![\\p{L}\\d])';
const RE_HOURS = new RegExp(`${BEFORE}(\\d+(?:[.,]\\d+)?)\\s*${HOUR}(?:\\s*(\\d+)\\s*${MINUTE})?${AFTER}`, 'iu');
const RE_MINUTES = new RegExp(`${BEFORE}(\\d+(?:[.,]\\d+)?)\\s*${MINUTE}${AFTER}`, 'iu');
const RE_CLOCK = /(?<![\p{L}\d:.,])(?:at\s+)?(\d{1,2}):(\d{2})\s*(am|pm)?(?:-?kor)?(?![\p{L}\d])/iu;
const RE_AMPM = /(?<![\p{L}\d:.,])(?:at\s+)?(\d{1,2})()\s*(am|pm)(?![\p{L}\d])/iu;
const RE_TOMORROW = /(?<!\p{L})(tomorrow|holnap)(?!\p{L})/iu;

/** Finds "20m", "1h 30m", "2 óra múlva", "18:30", "6pm", "tomorrow 9:00" and returns the rest of the text. */
export function time(input: string, now = new Date()): { date: Date; rest: string } | null {
  const rest = (m: RegExpExecArray) => (input.slice(0, m.index) + ' ' + input.slice(m.index + m[0].length))
    .replace(RE_TOMORROW, ' ').replace(/\s+/g, ' ').trim().replace(/^(to|that|hogy)\s+/i, '').replace(/^[ ,:-]+|[ ,:-]+$/g, '');
  const num = (s?: string) => (s ? Number(s.replace(',', '.')) : 0);

  let m = RE_HOURS.exec(input), secs = m ? num(m[1]) * 3600 + num(m[2]) * 60 : 0;
  if (!m) { m = RE_MINUTES.exec(input); secs = m ? num(m[1]) * 60 : 0; }
  if (m) return secs > 0 && secs <= 366 * 86400 ? { date: new Date(now.getTime() + secs * 1000), rest: rest(m) } : null;

  m = RE_CLOCK.exec(input) ?? RE_AMPM.exec(input);
  if (!m) return null;
  let h = Number(m[1]);
  const min = Number(m[2] || 0), ap = m[3]?.toLowerCase();
  if (ap) { if (h < 1 || h > 12) return null; h = (h % 12) + (ap === 'pm' ? 12 : 0); }
  if (h > 23 || min > 59) return null;
  const date = new Date(now);
  date.setHours(h, min, 0, 0);
  if (RE_TOMORROW.test(input) || date <= now) date.setDate(date.getDate() + 1);
  return { date, rest: rest(m) };
}

// ---------- commands ----------
export type Command = 'timer' | 'remind' | 'task' | 'note' | 'qr';
const COMMANDS: [Command, RegExp][] = [
  ['timer', /^\s*(timer|időzítő|idozito)(\s+|:\s*|$)/i],
  ['remind', /^\s*(remind me|remind|reminder|emlékeztess|emlekeztess|emlékeztető)(\s+|:\s*|$)/i],
  ['task', /^\s*(todo|task|feladat|teendő)(\s+|:\s*|$)/i],
  ['note', /^\s*(note|jegyzet)(\s+|:\s*|$)/i],
  ['qr', /^\s*(qr)(\s+|:\s*|$)/i],
];
export function command(input: string): [Command, string] | null {
  for (const [c, re] of COMMANDS) {
    const m = re.exec(input);
    if (m) return [c, input.slice(m[0].length).trim()];
  }
  return null;
}

export function link(input: string): string | null {
  const s = input.trim();
  if (/^https?:\/\/\S+$/i.test(s)) return s;
  return /^([a-z0-9-]+\.)+[a-z]{2,}(\/\S*)?$/i.test(s) ? 'https://' + s : null;
}
