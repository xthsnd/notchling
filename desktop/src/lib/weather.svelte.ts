import type { IconName } from '../components/Icon.svelte';
// Weather from Open-Meteo (free, no key). Only the city name you type is sent.
import { tr } from './i18n.svelte';

export interface Day { date: Date; code: number; max: number; min: number }

export const weather = $state({
  place: '',
  temp: null as number | null,
  feels: null as number | null,
  code: 0,
  wind: 0,
  days: [] as Day[],
  error: '',
  fetchedAt: 0,
  key: '',
});

export async function refreshWeather(city: string, unit: 'c' | 'f', force = false) {
  city = city.trim();
  if (!city) return;
  const key = `${city}|${unit}`;
  if (!force && weather.key === key && Date.now() - weather.fetchedAt < 20 * 60_000) return;
  weather.error = '';
  try {
    const g = await fetch(`https://geocoding-api.open-meteo.com/v1/search?${new URLSearchParams({ name: city, count: '1' })}`).then((r) => r.json());
    const place = g?.results?.[0];
    if (!place) { weather.error = tr(`Can't find “${city}”.`, `Nem találom: „${city}”.`); return; }
    const p = new URLSearchParams({
      latitude: String(place.latitude), longitude: String(place.longitude),
      current: 'temperature_2m,apparent_temperature,weather_code,wind_speed_10m',
      daily: 'weather_code,temperature_2m_max,temperature_2m_min',
      timezone: 'auto', forecast_days: '4',
      temperature_unit: unit === 'f' ? 'fahrenheit' : 'celsius',
    });
    const f = await fetch(`https://api.open-meteo.com/v1/forecast?${p}`).then((r) => r.json());
    Object.assign(weather, {
      key, fetchedAt: Date.now(),
      place: [place.name, place.country_code].filter(Boolean).join(', '),
      temp: f.current.temperature_2m, feels: f.current.apparent_temperature,
      code: f.current.weather_code, wind: f.current.wind_speed_10m,
      days: f.daily.time.map((t: string, i: number) => ({
        date: new Date(t + 'T12:00:00'), code: f.daily.weather_code[i],
        max: f.daily.temperature_2m_max[i], min: f.daily.temperature_2m_min[i],
      })),
    });
  } catch {
    weather.error = tr('Weather is unavailable right now.', 'Az időjárás most nem elérhető.');
  }
}

export function weatherIcon(code: number): { name: IconName; color: string } {
  if (code === 0) return { name: 'sun', color: '#ffd43b' };
  if (code <= 2) return { name: 'cloudSun', color: '#ffe066' };
  if (code === 3) return { name: 'cloud', color: '#ced4da' };
  if (code === 45 || code === 48) return { name: 'fog', color: '#adb5bd' };
  if (code >= 51 && code <= 57) return { name: 'drizzle', color: '#74c0fc' };
  if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) return { name: 'rain', color: '#4dabf7' };
  if (code >= 71 && code <= 77) return { name: 'snow', color: '#e7f5ff' };
  if (code >= 85 && code <= 86) return { name: 'snowflake', color: '#e7f5ff' };
  if (code >= 95) return { name: 'storm', color: '#ffd43b' };
  return { name: 'thermometer', color: '#ff8787' };
}

export function weatherText(code: number): string {
  if (code === 0) return tr('Clear', 'Derült');
  if (code <= 2) return tr('Partly cloudy', 'Részben felhős');
  if (code === 3) return tr('Overcast', 'Borult');
  if (code === 45 || code === 48) return tr('Fog', 'Köd');
  if (code >= 51 && code <= 57) return tr('Drizzle', 'Szitálás');
  if (code >= 61 && code <= 67) return tr('Rain', 'Eső');
  if (code >= 71 && code <= 77) return tr('Snow', 'Havazás');
  if (code >= 80 && code <= 82) return tr('Showers', 'Zápor');
  if (code >= 85 && code <= 86) return tr('Snow showers', 'Hózápor');
  if (code >= 95) return tr('Thunderstorm', 'Zivatar');
  return '';
}

export function weatherSummary(unit: 'c' | 'f'): string {
  if (weather.temp == null) return weather.error || 'Weather not configured (the user can set a city in Settings → General).';
  const u = unit === 'f' ? '°F' : '°C';
  const days = weather.days.map((d) => `${d.date.toDateString()}: ${d.min}–${d.max}${u}, code ${d.code}`).join('; ');
  return `${weather.place}: ${weather.temp}${u} (feels ${weather.feels}${u}), ${weatherText(weather.code)}, wind ${weather.wind} km/h. Forecast: ${days}`;
}
