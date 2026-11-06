/**
 * 学校就业网公开接口（job.dlut.edu.cn）的原始响应类型。
 * 仅描述 JSON 结构，不做业务判断；解析容错统一走 optXxx 辅助函数。
 */

/** 列表项（/f/recruitmentFair/ajax_timeline -> data.list[]） */
export interface TimelineItemJson {
  id?: string | number;
  title?: string;
  /** 宣讲会 / 组团招聘 / 双选会 */
  type?: string;
  fairType?: string;
  /** YYYY-MM-DD */
  startTimeFormat?: string;
  endTimeFormat?: string;
  /** HH:mm */
  startTimexs?: string;
  field?: string;
  holdPlace?: string;
  /** 毫秒时间戳（number）或字符串 */
  startTime?: number | string;
  endTime?: number | string;
  url?: string;
  link?: string;
  holdTimeExport?: string;
}

export interface TimelineDataJson {
  count?: number | string;
  totalPage?: number | string;
  pageNo?: number | string;
  list?: TimelineItemJson[];
}

export interface TimelineResponseJson {
  state?: number | string;
  msg?: string;
  data?: TimelineDataJson;
}

/** 详情里的公司信息块 */
export interface CorporationInfoJson {
  name?: string;
  corporationNatureValue?: string;
  corporationScaleValue?: string;
  officialWebsite?: string;
  corporationinfoIntroduction?: string;
  introduction?: string;
  logoUrl?: string;
  url?: string;
  industryValue?: string;
}

/** 详情里的职位项 */
export interface PositionJson {
  positionName?: string;
  title?: string;
  studentType?: string;
  education?: string;
  majorName?: string;
  majors?: string;
  cityName?: string;
  city?: string;
  demandNumber?: string | number;
  headcount?: string | number;
  positionDescription?: string;
  description?: string;
}

/** 组团详情参会单位 / 双选会参会单位 */
export interface ParticipantJson {
  corporationinfo?: CorporationInfoJson;
  corporationName?: string;
  corporationinfoName?: string;
  name?: string;
  content?: string;
  description?: string;
  standNo?: string | number;
  positionNum?: string | number;
}

/**
 * 三类详情的公共字段集合。三种 detail 对象的字段此处并集描述，
 * 用可选字段覆盖：宣讲会(corporationName/recruitmentFairPositionList/studentType/majorName)、
 * 组团招聘(groupCorporationList)、双选会(bilateralchosefairList/realPlace/scale)。
 */
export interface DetailJson {
  id?: string | number;
  title?: string;
  corporationName?: string;
  content?: string;
  startTime?: number | string;
  endTime?: number | string;
  place?: string;
  realPlace?: string;
  campus?: string;
  fieldExport?: string;
  studentType?: string;
  majorName?: string;
  url?: string;
  corporationinfo?: CorporationInfoJson;
  recruitmentFairPositionList?: PositionJson[];
  groupCorporationList?: ParticipantJson[];
  bilateralchosefairList?: ParticipantJson[];
}

/** 详情响应：object.<route> 为详情主体 */
export interface DetailResponseJson {
  state?: number | string;
  msg?: string;
  object?: DetailObjectJson;
}

export interface DetailObjectJson {
  recruitmentFair?: DetailJson;
  bilateralchosefairGroup?: DetailJson;
  bilateralchosefair?: DetailJson;
}

/** 已解析的列表项（字段收敛为确定类型） */
export class TimelineItem {
  id: string = '';
  title: string = '';
  type: string = '';
  startTimeFormat: string = '';
  endTimeFormat: string = '';
  startTimexs: string = '';
  venue: string = '';
  /** 毫秒时间戳；无效时为 null */
  startTimeMs: number | null = null;
  endTimeMs: number | null = null;
  url: string = '';
}

export function optString(value: string | number | undefined | null): string {
  if (value === undefined || value === null) {
    return '';
  }
  return String(value);
}

export function optNumber(value: number | string | undefined | null): number | null {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value;
  }
  if (typeof value === 'string' && value.trim().length > 0) {
    const n = Number(value);
    return Number.isFinite(n) ? n : null;
  }
  return null;
}

/** 列表原始项 → TimelineItem；字段不合格时返回 null（由调用方判为非法页） */
export function parseTimelineItem(raw: TimelineItemJson): TimelineItem | null {
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw) ||
    (typeof raw.id !== 'string' && typeof raw.id !== 'number') ||
    (typeof raw.id === 'number' && !Number.isSafeInteger(raw.id))) {
    return null;
  }
  const id = optString(raw.id).trim();
  const type = optString(raw.type).trim();
  const date = optString(raw.startTimeFormat).trim();
  if (id.length === 0 || type.length === 0 || !isValidSchoolDate(date)) {
    return null;
  }
  const item = new TimelineItem();
  item.id = id;
  item.title = optString(raw.title);
  item.type = type;
  item.startTimeFormat = date;
  item.endTimeFormat = optString(raw.endTimeFormat);
  item.startTimexs = optString(raw.startTimexs);
  item.venue = optString(raw.holdPlace).length > 0 ? optString(raw.holdPlace) : optString(raw.field);
  item.startTimeMs = optNumber(raw.startTime);
  item.endTimeMs = optNumber(raw.endTime);
  item.url = optString(raw.url);
  return item;
}

export function isValidSchoolDate(value: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return false;
  }
  const ms = Date.parse(value + 'T00:00:00Z');
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === value;
}
