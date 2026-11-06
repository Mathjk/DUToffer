/**
 * 系统日历写入：通过 CalendarKit 把活动直接加入系统日历（含 30 分钟提醒）。
 * 权限不足/不可用时返回 DENIED，调用方应回退到 ICS 文件导出。
 */
import { calendarManager } from '@kit.CalendarKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { CareerEvent, kindLabel } from '../model/EventModel';
import { formatDateLabel, timeRange } from './FormatUtil';

export enum CalendarWriteResult {
  OK = 'ok',
  DENIED = 'denied',
  ERROR = 'error',
  EXISTS = 'exists',
  BUSY = 'busy'
}

export class CalendarWriteOutcome {
  result: CalendarWriteResult = CalendarWriteResult.ERROR;
  added: number = 0;
  confirmedIds: string[] = [];
}

const CALENDAR_PERMISSIONS: Permissions[] = [
  'ohos.permission.READ_CALENDAR',
  'ohos.permission.WRITE_CALENDAR'
];

async function ensureCalendarPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const atManager = abilityAccessCtrl.createAtManager();
    const granted = CALENDAR_PERMISSIONS.every((p: Permissions): boolean => {
      const tokenId = context.applicationInfo.accessTokenId;
      return atManager.checkAccessTokenSync(tokenId, p) === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    });
    if (granted) {
      return true;
    }
    const result = await atManager.requestPermissionsFromUser(context, CALENDAR_PERMISSIONS);
    return result.authResults.every((r: number): boolean => r === 0);
  } catch (e) {
    return false;
  }
}

function toCalendarEvent(ev: CareerEvent): calendarManager.Event {
  const start = Date.parse(ev.startAt);
  let end = Date.parse(ev.endAt);
  if (isNaN(end) || end <= start) {
    end = start + 60 * 60 * 1000;
  }
  const location = [ev.campus, ev.building, ev.venue]
    .filter((s: string) => s.length > 0)
    .join(' ');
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
  const item: calendarManager.Event = {
    type: calendarManager.EventType.NORMAL,
    title: ev.title,
    location: { location: location },
    startTime: start,
    endTime: end,
    timeZone: 'Asia/Shanghai',
    description: descParts.join('\n'),
    reminderTime: [30],
    identifier: ev.id
  };
  return item;
}

/**
 * 把一组活动写入系统日历。返回 OK / DENIED（未授权）/ ERROR。
 */
export async function writeEventsToSystemCalendar(
  context: common.UIAbilityContext,
  events: CareerEvent[]
): Promise<CalendarWriteOutcome> {
  const out = new CalendarWriteOutcome();
  if (events.length === 0 || events.some((ev: CareerEvent): boolean => !Number.isFinite(Date.parse(ev.startAt)))) {
    return out;
  }
  const granted = await ensureCalendarPermission(context);
  if (!granted) {
    out.result = CalendarWriteResult.DENIED;
    return out;
  }
  try {
    const manager = calendarManager.getCalendarManager(context);
    const calendar = await manager.getCalendar();
    // 只取去重所需标识，不读取标题、备注等日程内容；每次操作以系统当前数据为准。
    // Native 实现不接受显式 undefined 作为第一个参数，提供覆盖有效正时间的过滤器。
    const filter = calendarManager.EventFilter.filterByTime(0, 8640000000000000);
    const existing = await calendar.getEvents(filter, ['id', 'identifier']);
    const identifiers = new Set<string>();
    existing.forEach((item: calendarManager.Event) => {
      if (item.identifier) {
        identifiers.add(item.identifier);
      }
    });
    for (const ev of events) {
      if (!identifiers.has(ev.id)) {
        await calendar.addEvent(toCalendarEvent(ev));
        identifiers.add(ev.id);
        out.added += 1;
      }
      out.confirmedIds.push(ev.id);
    }
    out.result = CalendarWriteResult.OK;
  } catch (e) {
    // 保留部分成功数量；重试会再次查询系统日历，避免重复写入。
    out.result = CalendarWriteResult.ERROR;
  }
  return out;
}
