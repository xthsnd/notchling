export type Lang = 'en' | 'hu';

export const loc = $state<{ lang: Lang }>({ lang: (localStorage.getItem('lang') as Lang) || 'en' });

export function setLang(l: Lang) {
  loc.lang = l;
  localStorage.setItem('lang', l);
}

/** English first, Hungarian second. */
export function tr(en: string, hu: string): string {
  return loc.lang === 'hu' ? hu : en;
}
