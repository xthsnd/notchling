<script lang="ts" module>
  import {
    EighthNotes, FaceSlightlySmiling, Trash, Sparkles, Inbox, CalendarDays, Settings, Pin, PinOff, X, SkipBack, SkipForward,
    Play, Pause, Copy, MicVocal, Timer, ListChecks, Check, Plus, FolderOpen, ExternalLink, Paperclip, ArrowUp, Square,
    MessageSquarePlus, File, FileText, FileImage, FileMusic, FileVideoCamera, FileArchive, Folder, Sun, CloudSun, Cloud,
    CloudFog, CloudDrizzle, CloudRain, CloudSnow, Snowflake, CloudLightning, Thermometer, Cpu, MemoryStick, Star, Coffee,
    Hand, Clipboard, Headphones, AlarmClock, Lock, Palette, Globe, Keyboard, RotateCcw, Power, CircleCheck, Circle,
    ChartColumn, PartyPopper, Laptop, Wind, Bot,
    LayoutGrid, Command, Bell, Droplet, Minus, Pipette, QrCode, ScanText, Video, Languages, StickyNote, Search, AppWindow, Equal, Ruler, Banknote,
  } from '@lucide/svelte';

  export const ICONS = {
    music: EighthNotes, smile: FaceSlightlySmiling, trash: Trash, sparkles: Sparkles, inbox: Inbox, calendar: CalendarDays,
    settings: Settings, pin: Pin, unpin: PinOff, x: X, prev: SkipBack, next: SkipForward, play: Play, pause: Pause,
    copy: Copy, lyrics: MicVocal, timer: Timer, tasks: ListChecks, check: Check, plus: Plus, reveal: FolderOpen,
    open: ExternalLink, attach: Paperclip, send: ArrowUp, stop: Square, newChat: MessageSquarePlus, file: File,
    fileText: FileText, fileImage: FileImage, fileAudio: FileMusic, fileVideo: FileVideoCamera, fileArchive: FileArchive,
    folder: Folder, sun: Sun, cloudSun: CloudSun, cloud: Cloud, fog: CloudFog, drizzle: CloudDrizzle, rain: CloudRain,
    snow: CloudSnow, snowflake: Snowflake, storm: CloudLightning, thermometer: Thermometer, cpu: Cpu, memory: MemoryStick,
    star: Star, coffee: Coffee, hand: Hand, clipboard: Clipboard, headphones: Headphones, alarm: AlarmClock, lock: Lock,
    palette: Palette, globe: Globe, keyboard: Keyboard, reset: RotateCcw, power: Power, done: CircleCheck, circle: Circle,
    stats: ChartColumn, party: PartyPopper, laptop: Laptop, wind: Wind, bot: Bot,
    tools: LayoutGrid, command: Command, bell: Bell, water: Droplet, minus: Minus, pipette: Pipette, qr: QrCode, grab: ScanText, mirror: Video,
    translate: Languages, note: StickyNote, search: Search, app: AppWindow, equal: Equal, ruler: Ruler, money: Banknote,
  };
  export type IconName = keyof typeof ICONS;
</script>

<script lang="ts">
  let { name, size = 15, stroke = 2, color, fill = false, class: cls = '' }:
    { name: IconName; size?: number; stroke?: number; color?: string; fill?: boolean; class?: string } = $props();
  const Cmp = $derived(ICONS[name]);
</script>

<Cmp {size} strokeWidth={stroke} color={color ?? 'currentColor'} fill={fill ? (color ?? 'currentColor') : 'none'} class="icon {cls}" />
