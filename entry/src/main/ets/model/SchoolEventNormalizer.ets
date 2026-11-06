/**
 * 学校原始数据 → CareerEvent 的标准化层。
 * 移植自上游 scripts/lib/normalize.mjs + site/lib/domain.mjs（commit 70962f6），
 * 不依赖 cheerio/Node API：HTML 清洗用正则实现，北京时间用 +08:00 固定偏移计算。
 */
import { CareerEvent, CompanyInfo, JobInfo, ParticipantInfo, EventPreviousInfo } from './EventModel';
import {
  CorporationInfoJson, DetailJson, ParticipantJson, PositionJson, TimelineItem, optString, isValidSchoolDate
} from './SchoolApiTypes';

const SCHOOL = 'https://job.dlut.edu.cn';
const DAY_MS = 24 * 60 * 60 * 1000;
const ZONE_OFFSET_MS = 8 * 60 * 60 * 1000;

export function kindOf(type: string): string {
  switch (type) {
    case '宣讲会':
      return 'talk';
    case '组团招聘':
      return 'group';
    case '双选会':
      return 'fair';
    default:
      return 'other';
  }
}

/* ---------- HTML → 纯文本 ---------- */

const HTML_ENTITIES: Record<string, string> = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ',
  'ldquo': '“', 'rdquo': '”', 'lsquo': '‘', 'rsquo': '’',
  'mdash': '—', 'ndash': '–', 'hellip': '…', 'middot': '·',
  'times': '×', 'divide': '÷', 'plusmn': '±', 'deg': '°',
  'laquo': '«', 'raquo': '»', 'copy': '©', 'reg': '®', 'trade': '™'
};

function decodeEntities(text: string): string {
  return text.replace(/&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[a-zA-Z]+);/g, (match: string, body: string): string => {
    if (body.startsWith('#x') || body.startsWith('#X')) {
      const code = parseInt(body.substring(2), 16);
      return validCodePoint(code);
    }
    if (body.startsWith('#')) {
      const code = parseInt(body.substring(1), 10);
      return validCodePoint(code);
    }
    const named = HTML_ENTITIES[body];
    return named !== undefined ? named : match;
  });
}

function validCodePoint(code: number): string {
  return code > 0 && code <= 0x10FFFF && !(code >= 0xD800 && code <= 0xDFFF)
    ? String.fromCodePoint(code) : '\uFFFD';
}

/** 按标签边界提取文本，处理属性中的 >、未闭合隐藏元素和嵌套表单。 */
function stripHtml(value: string): string {
  const token = /<!--[\s\S]*?(?:-->|$)|<\/?[a-zA-Z][\w:-]*\b(?:[^<>"']|"[^"]*"|'[^']*')*>/g;
  let out = '';
  let cursor = 0;
  let ignored = '';
  let depth = 0;
  let match: RegExpExecArray | null;
  while ((match = token.exec(value)) !== null) {
    if (ignored.length === 0) {
      out += value.substring(cursor, match.index);
    }
    cursor = match.index + match[0].length;
    const tag = /^<(\/)?([a-zA-Z][\w:-]*)/.exec(match[0]);
    if (tag === null) {
      continue;
    }
    const name = tag[2].toLowerCase();
    const closing = tag[1] === '/';
    if (ignored.length > 0) {
      if (name === ignored) {
        if (closing) {
          depth -= 1;
          if (depth === 0) { ignored = ''; }
        } else if (ignored === 'form' || ignored === 'svg') {
          depth += 1;
        }
      }
      continue;
    }
    if (!closing && /^(script|style|noscript|svg|iframe|form)$/.test(name)) {
      ignored = name;
      depth = 1;
    } else if (/^(br|p|div|li|tr|h[1-6])$/.test(name)) {
      out += '\n';
    }
  }
  if (ignored.length === 0) { out += value.substring(cursor); }
  return out;
}

/**
 * HTML 富文本 → 纯文本。
 * 保留上游的主要清洗规则：先移除 script/style 等元素整体，再把块级标签换成换行，
 * 去掉剩余标签，解码实体，最后清洗联系方式与空白。
 */
export function plainText(value: string | number | undefined | null): string {
  if (value === undefined || value === null) {
    return '';
  }
  let text = String(value);
  if (text.indexOf('<') < 0 && text.indexOf('&') < 0) {
    text = decodeEntities(text);
  } else {
    // 移除会携带脚本/样式/表单的整块元素
    text = stripHtml(text);
    text = decodeEntities(text);
  }
  return text
    .replace(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/gi, '')
    .replace(/(?:\+?86[\s-]?)?1[3-9]\d{9}\b/g, '')
    .replace(/\b0\d{2,3}[\s-]?\d{7,8}\b/g, '')
    .replace(/(?:联系人|联系老师|联系人姓名|联系电话|联系邮箱|电子邮箱)[：:]?[^\n。；;]*/g, '')
    .replace(/[^\S\n]+/g, ' ')
    .replace(/ *\n */g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

/* ---------- 时间处理（北京时间，固定 +08:00，无夏令时） ---------- */

/** 毫秒时间戳 → 北京时间 ISO 字符串（YYYY-MM-DDTHH:mm:ss+08:00，与详情字段格式一致） */
function msToIso(ms: number): string {
  return new Date(ms + ZONE_OFFSET_MS).toISOString().slice(0, 19) + '+08:00';
}

/**
 * 学校时间字段 → ISO 字符串。
 * 支持：number(毫秒) / "YYYY-MM-DD HH:mm[:ss]"(按北京时间) / 已带时区的 ISO。
 * 无时区信息的其它格式一律视为无效返回 null。
 */
export function parseInstant(value: number | string | undefined | null): string | null {
  if (typeof value === 'number' && Number.isFinite(value)) {
    const parsed = new Date(value);
    return Number.isFinite(parsed.getTime()) ? msToIso(value) : null;
  }
  if (typeof value !== 'string' || value.trim().length === 0) {
    return null;
  }
  const input = value.trim();
  if (/^\d{4}-\d{2}-\d{2}/.test(input) && !isValidSchoolDate(input.substring(0, 10))) {
    return null;
  }
  const local = /^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2})(?::(\d{2}))?$/.exec(input);
  const zoned = local !== null
    ? `${local[1]}T${local[2]}:${local.length > 3 && local[3] !== undefined ? local[3] : '00'}+08:00`
    : input;
  if (!/(?:Z|[+-]\d{2}:\d{2})$/i.test(zoned)) {
    return null;
  }
  if (!Number.isFinite(Date.parse(zoned)) ) {
    return null;
  }
  // 与上游一致：保留 +08:00 原格式输出（旧快照同格式，保证变更检测按字符串相等）
  return zoned;
}

/** ISO 时间戳 → 北京时间 YYYY-MM-DD */
export function shanghaiDate(isoInstant: string): string {
  const ms = Date.parse(isoInstant);
  if (!Number.isFinite(ms)) {
    throw new Error('Invalid instant');
  }
  return new Date(ms + ZONE_OFFSET_MS).toISOString().slice(0, 10);
}

/** YYYY-MM-DD ± n 天（UTC 日期运算，天然处理跨月/跨年/闰日） */
export function addDays(dateString: string, days: number): string {
  if (!isValidSchoolDate(dateString) || !Number.isInteger(days)) {
    throw new Error('Invalid date');
  }
  const ms = Date.parse(dateString + 'T00:00:00Z');
  if (!Number.isFinite(ms)) {
    throw new Error('Invalid date');
  }
  return new Date(ms + days * DAY_MS).toISOString().slice(0, 10);
}

export interface DateWindow {
  start: string;
  end: string;
}

/** 展示窗口：今天(北京) -5 天 ~ +15 天，与上游一致 */
export function dateWindow(today?: string): DateWindow {
  const t = today !== undefined ? today : shanghaiDate(new Date().toISOString());
  const w: DateWindow = { start: addDays(t, -5), end: addDays(t, 15) };
  return w;
}

/* ---------- 字段清洗 ---------- */

function safeUrl(value: string | undefined | null, schoolOnly: boolean): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    return '';
  }
  let href = value.trim();
  if (href.startsWith('/')) {
    href = SCHOOL + href;
  }
  const m = /^(https?):\/\/([^/?#]+)([^?#]*)([^#]*)(.*)$/i.exec(href);
  if (m === null) {
    return '';
  }
  const authority = m[2];
  if (authority.indexOf('@') >= 0) {
    return '';
  }
  if (schoolOnly) {
    const host = authority.split(':')[0].toLowerCase();
    if (host !== 'job.dlut.edu.cn') {
      return '';
    }
  }
  return href;
}

function buildingFrom(venue: string): string {
  const m = /^(.{2,28}?(?:[0-9一二三四五六七八九十]号楼|[A-Z]座|教学楼|大厦|体育馆|图书馆))/.exec(venue);
  return m !== null ? m[1] : '';
}

function cleanedJob(job: PositionJson): JobInfo {
  const out = new JobInfo();
  out.title = plainText(job.positionName !== undefined ? job.positionName : job.title);
  out.education = plainText(job.studentType !== undefined ? job.studentType : job.education);
  out.majors = plainText(job.majorName !== undefined ? job.majorName : job.majors);
  out.city = plainText(job.cityName !== undefined ? job.cityName : job.city);
  out.headcount = plainText(job.demandNumber !== undefined ? optString(job.demandNumber) : optString(job.headcount));
  out.description = plainText(job.positionDescription !== undefined ? job.positionDescription : job.description);
  return out;
}

/** 保存参会单位的名称、展位、说明和岗位数。 */
function cleanedParticipant(person: ParticipantJson): ParticipantInfo {
  const info = person.corporationinfo;
  let name = '';
  if (info !== undefined && optString(info.name).length > 0) {
    name = optString(info.name);
  } else if (optString(person.corporationName).length > 0) {
    name = optString(person.corporationName);
  } else if (optString(person.corporationinfoName).length > 0) {
    name = optString(person.corporationinfoName);
  } else {
    name = optString(person.name);
  }
  name = plainText(name);
  const out = new ParticipantInfo();
  out.name = name;
  out.standNo = plainText(person.standNo);
  out.positionCount = plainText(person.positionNum);
  out.description = plainText(person.content ?? person.description ?? info?.corporationinfoIntroduction);
  return out;
}

function collectParticipants(detail: DetailJson): ParticipantInfo[] {
  const out: ParticipantInfo[] = [];
  const push = (list: ParticipantJson[] | undefined): void => {
    if (!Array.isArray(list)) {
      return;
    }
    list.forEach((p: ParticipantJson) => {
      if (p === null || typeof p !== 'object') { return; }
      const item = cleanedParticipant(p);
      if (item.name.length > 0 && !out.some((existing: ParticipantInfo): boolean =>
        existing.name === item.name && existing.standNo === item.standNo)) {
        out.push(item);
      }
    });
  };
  push(detail.groupCorporationList);
  push(detail.bilateralchosefairList);
  return out;
}

const VALID_CHANGES: string[] = ['new', 'time', 'venue'];

export class PreviousInfo {
  startAt: string = '';
  endAt: string = '';
  venue: string = '';
}

/**
 * 列表项 + 详情 → CareerEvent。
 * detail 为 null（详情拉取失败）时回退 old 的详情字段并标记 detailStatus。
 */
export function normalizeEvent(item: TimelineItem, detail: DetailJson | null,
  old: CareerEvent | null, now: string): CareerEvent {
  const kind = kindOf(item.type);
  const info: CorporationInfoJson | undefined = detail?.corporationinfo;
  const startAt = parseInstant(detail?.startTime) ??
    (item.startTimeMs !== null ? msToIso(item.startTimeMs) : null) ??
    (item.startTimexs.length > 0 ? parseInstant(item.startTimeFormat + ' ' + item.startTimexs) : null) ??
    (detail === null && old?.date === item.startTimeFormat ? parseInstant(old.startAt) : null);
  const endAt = parseInstant(detail?.endTime) ??
    (item.endTimeMs !== null ? msToIso(item.endTimeMs) : null) ??
    (detail === null && old?.date === item.startTimeFormat ? parseInstant(old.endAt) : null);
  const date = startAt !== null ? shanghaiDate(startAt) : item.startTimeFormat;
  const venue = plainText(
    detail !== null
      ? (optString(detail.place).length > 0 ? detail.place : optString(detail.realPlace).length > 0 ? detail.realPlace : item.venue)
      : item.venue);
  const hasOldDetail = old !== null && old.detailStatus !== 'unavailable';
  const ev = new CareerEvent();
  ev.id = `${kind}:${item.id}`;
  ev.kind = kind;
  ev.title = plainText(item.title.length > 0 ? item.title : optString(detail?.title));
  ev.startAt = startAt ?? '';
  ev.endAt = endAt ?? '';
  // 等价时刻保持旧字符串，避免 Z 与 +08:00 的格式变化触发收藏变更提醒。
  if (old && startAt && Date.parse(old.startAt) === Date.parse(startAt)) { ev.startAt = old.startAt; }
  if (old && endAt && Date.parse(old.endAt) === Date.parse(endAt)) { ev.endAt = old.endAt; }
  ev.date = date;
  ev.venue = venue;
  ev.campus = plainText(detail !== null ? detail.campus : old?.campus);
  ev.building = buildingFrom(venue);
  ev.sourceUrl = safeUrl(item.url, true);
  if (detail !== null) {
    ev.company = plainText(optString(detail.corporationName).length > 0
      ? detail.corporationName : info?.name);
    ev.companyInfo = new CompanyInfo();
    ev.companyInfo.nature = plainText(info?.corporationNatureValue);
    ev.companyInfo.scale = plainText(info?.corporationScaleValue);
    ev.companyInfo.website = safeUrl(info?.officialWebsite, false);
    ev.companyInfo.introduction = plainText(info?.corporationinfoIntroduction);
    if (Array.isArray(detail.recruitmentFairPositionList)) {
      ev.jobs = detail.recruitmentFairPositionList.map((j: PositionJson): JobInfo => cleanedJob(j));
    }
    ev.participants = collectParticipants(detail);
    ev.description = plainText(detail.content);
    ev.detailStatus = 'ok';
  } else if (hasOldDetail && old !== null) {
    ev.company = plainText(old.company);
    ev.companyInfo = old.companyInfo;
    ev.jobs = old.jobs;
    ev.participants = old.participants;
    ev.description = old.description;
    ev.detailStatus = 'stale';
  } else {
    ev.detailStatus = 'unavailable';
  }
  // 变更识别：沿用上规则，保留 new 标记直到窗口期结束
  const oldChanges: string[] = old !== null
    ? old.changes.filter((c: string) => VALID_CHANGES.indexOf(c) >= 0)
    : [];
  const changes: string[] = old !== null ? oldChanges.filter((c: string) => c !== 'new') : ['new'];
  if (old !== null) {
    ev.previous = old.previous;
    if ((old.startAt !== ev.startAt || old.endAt !== ev.endAt || old.venue !== ev.venue) && ev.previous === null) {
      ev.previous = new EventPreviousInfo();
      ev.previous.startAt = old.startAt;
      ev.previous.endAt = old.endAt;
      ev.previous.venue = old.venue;
    }
    if (old.startAt !== ev.startAt || old.endAt !== ev.endAt) {
      if (changes.indexOf('time') < 0) {
        changes.push('time');
      }
    }
    if (old.venue !== ev.venue) {
      if (changes.indexOf('venue') < 0) {
        changes.push('venue');
      }
    }
    if (oldChanges.indexOf('new') >= 0) {
      changes.unshift('new');
    }
  }
  ev.changes = changes;
  ev.availability = 'listed';
  ev.firstSeenAt = old !== null && old.firstSeenAt.length > 0 ? old.firstSeenAt : now;
  ev.lastSeenAt = now;
  return ev;
}
