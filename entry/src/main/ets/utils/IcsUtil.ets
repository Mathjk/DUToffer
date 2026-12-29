/**
 * ICS 日历文件生成与导出。
 * 与原网站保持一致：Asia/Shanghai 时区、稳定 UID、提前 30 分钟提醒。
 */
import { picker } from '@kit.CoreFileKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { CareerEvent, kindLabel } from '../model/EventModel';
import { formatDateLabel, timeRange } from './FormatUtil';

function escapeIcsText(text: string): string {
  return text
    .replace(/\\/g, '\\\\')
    .replace(/;/g, '\\;')
    .replace(/,/g, '\\,')
    .replace(/\r\n/g, '\\n')
    .replace(/\n/g, '\\n');
}

/** "2026-09-13T10:00:00+08:00" → "20260913T100000"（本地时间，配合 TZID 使用） */
function toIcsLocal(iso: string, cursor: Date): string {
  const ms = Date.parse(iso);
  if (!Number.isFinite(ms)) { throw new Error('Invalid calendar time'); }
  cursor.setTime(ms + 8 * 60 * 60 * 1000);
  return cursor.toISOString().slice(0, 19).replace(/[-:]/g, '');
}

function nowStamp(): string {
  const d = new Date();
  const p = (n: number): string => n.toString().padStart(2, '0');
  return `${d.getUTCFullYear()}${p(d.getUTCMonth() + 1)}${p(d.getUTCDate())}` +
    `T${p(d.getUTCHours())}${p(d.getUTCMinutes())}${p(d.getUTCSeconds())}Z`;
}

function buildVEvent(ev: CareerEvent, stamp: string, cursor: Date): string {
  const lines: string[] = [];
  lines.push('BEGIN:VEVENT');
  lines.push(`UID:${ev.id}@dlut-career-calendar`);
  lines.push(`DTSTAMP:${stamp}`);
  lines.push(`DTSTART;TZID=Asia/Shanghai:${toIcsLocal(ev.startAt, cursor)}`);
  if (ev.endAt.length > 0) {
    lines.push(`DTEND;TZID=Asia/Shanghai:${toIcsLocal(ev.endAt, cursor)}`);
  }
  lines.push(`SUMMARY:${escapeIcsText(ev.title)}`);
  const location = [ev.campus, ev.venue].filter((s) => s.length > 0).join(' ');
  if (location.length > 0) {
    lines.push(`LOCATION:${escapeIcsText(location)}`);
  }
  const descParts: string[] = [];
  if (ev.company.length > 0) {
    descParts.push(`单位：${ev.company}`);
  }
  descParts.push(`类型：${kindLabel(ev.kind)}`);
  const range = timeRange(ev);
  if (range.length > 0) {
    descParts.push(`时间：${formatDateLabel(ev.date)} ${range}`);
  }
  if (ev.sourceUrl.length > 0) {
    descParts.push(`原文：${ev.sourceUrl}`);
  }
  lines.push(`DESCRIPTION:${escapeIcsText(descParts.join('\\n'))}`);
  if (ev.sourceUrl.length > 0) {
    lines.push(`URL:${ev.sourceUrl}`);
  }
  lines.push('BEGIN:VALARM');
  lines.push('TRIGGER:-PT30M');
  lines.push('ACTION:DISPLAY');
  lines.push(`DESCRIPTION:${escapeIcsText(ev.title)}`);
  lines.push('END:VALARM');
  lines.push('END:VEVENT');
  return lines.join('\r\n');
}

export function buildIcs(events: CareerEvent[]): string {
  const stamp = nowStamp();
  const cursor = new Date(0);
  const lines: string[] = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//dlut-career-calendar//harmonyos//CN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:DUToffer',
    'X-WR-TIMEZONE:Asia/Shanghai'
  ];
  events.forEach((ev: CareerEvent) => {
    lines.push(buildVEvent(ev, stamp, cursor));
  });
  lines.push('END:VCALENDAR');
  return lines.join('\r\n') + '\r\n';
}

/**
 * 弹出系统文件保存窗口，把 ICS 内容写到用户选择的位置。
 * 返回是否保存成功；用户取消返回 false。
 */
export async function exportIcsToUserFile(
  context: common.UIAbilityContext,
  icsContent: string,
  fileName: string
): Promise<boolean> {
  try {
    const savePicker = new picker.DocumentViewPicker(context);
    const uris = await savePicker.save({ newFileNames: [fileName] });
    if (!uris || uris.length === 0) {
      return false;
    }
    const file: fs.File = await fs.open(uris[0],
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      await fs.write(file.fd, icsContent);
    } finally {
      await fs.close(file);
    }
    return true;
  } catch (e) {
    return false;
  }
}
