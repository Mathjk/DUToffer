/**
 * 数据模型层：大工就业网活动数据快照的实体定义。
 * 数据源：App 直连 https://job.dlut.edu.cn 公开接口采集生成。
 */

export class CompanyInfo {
  nature: string = '';
  scale: string = '';
  website: string = '';
  introduction: string = '';
}

export class JobInfo {
  title: string = '';
  education: string = '';
  majors: string = '';
  city: string = '';
  headcount: string = '';
  description: string = '';
}

export class CareerEvent {
  id: string = '';
  kind: string = 'talk';
  title: string = '';
  company: string = '';
  startAt: string = '';
  endAt: string = '';
  date: string = '';
  venue: string = '';
  campus: string = '';
  building: string = '';
  sourceUrl: string = '';
  companyInfo: CompanyInfo = new CompanyInfo();
  jobs: JobInfo[] = [];
  participants: ParticipantInfo[] = [];
  description: string = '';
  detailStatus: string = '';
  availability: string = 'listed';
  firstSeenAt: string = '';
  lastSeenAt: string = '';
  changes: string[] = [];
  previous: EventPreviousInfo | null = null;
}

export class ParticipantInfo {
  name: string = '';
  standNo: string = '';
  description: string = '';
  positionCount: string = '';
}

export class EventPreviousInfo {
  startAt: string = '';
  endAt: string = '';
  venue: string = '';
}

interface ParticipantInfoJson {
  name?: string;
  standNo?: string;
  description?: string;
  positionCount?: string;
}

export interface EventsWindow {
  start: string;
  end: string;
}

export class EventsPayload {
  generatedAt: string = '';
  lastSuccessAt: string = '';
  windowStart: string = '';
  windowEnd: string = '';
  sourceLabel: string = '';
  sourceUrl: string = '';
  syncStatus: string = '';
  fetchedCount: number = 0;
  detailFailures: number = 0;
  detailSkipped: number = 0;
  events: CareerEvent[] = [];
}

interface CompanyInfoJson {
  nature?: string;
  scale?: string;
  website?: string;
  introduction?: string;
}

interface JobInfoJson {
  title?: string;
  education?: string;
  majors?: string;
  city?: string;
  headcount?: string;
  description?: string;
}

interface CareerEventJson {
  id?: string;
  kind?: string;
  title?: string;
  company?: string;
  startAt?: string;
  endAt?: string;
  date?: string;
  venue?: string;
  campus?: string;
  building?: string;
  sourceUrl?: string;
  companyInfo?: CompanyInfoJson;
  jobs?: JobInfoJson[];
  participants?: (string | ParticipantInfoJson)[];
  description?: string;
  detailStatus?: string;
  availability?: string;
  firstSeenAt?: string;
  lastSeenAt?: string;
  changes?: string[];
  previous?: EventPreviousInfo;
}

interface SourceJson {
  url?: string;
  label?: string;
}

interface SyncJson {
  status?: string;
  fetchedCount?: number;
  detailFailures?: number;
  detailSkipped?: number;
}

interface EventsJson {
  schemaVersion?: number | string;
  generatedAt?: string;
  lastSuccessAt?: string;
  window?: EventsWindow;
  source?: SourceJson;
  sync?: SyncJson;
  events?: CareerEventJson[];
}

function mapEvent(raw: CareerEventJson): CareerEvent {
  const ev = new CareerEvent();
  ev.id = raw.id ?? '';
  ev.kind = raw.kind ?? 'talk';
  ev.title = raw.title ?? '';
  ev.company = raw.company ?? '';
  ev.startAt = raw.startAt ?? '';
  ev.endAt = raw.endAt ?? '';
  ev.date = raw.date ?? '';
  ev.venue = raw.venue ?? '';
  ev.campus = raw.campus ?? '';
  ev.building = raw.building ?? '';
  ev.sourceUrl = raw.sourceUrl ?? '';
  if (raw.companyInfo) {
    ev.companyInfo.nature = raw.companyInfo.nature ?? '';
    ev.companyInfo.scale = raw.companyInfo.scale ?? '';
    ev.companyInfo.website = raw.companyInfo.website ?? '';
    ev.companyInfo.introduction = raw.companyInfo.introduction ?? '';
  }
  if (raw.jobs) {
    ev.jobs = raw.jobs.map((j: JobInfoJson): JobInfo => {
      const job = new JobInfo();
      job.title = j.title ?? '';
      job.education = j.education ?? '';
      job.majors = j.majors ?? '';
      job.city = j.city ?? '';
      job.headcount = j.headcount ?? '';
      job.description = j.description ?? '';
      return job;
    });
  }
  if (raw.participants) {
    ev.participants = raw.participants.filter((p: string | ParticipantInfoJson): boolean => p !== null)
      .map((p: string | ParticipantInfoJson): ParticipantInfo => {
        const item = new ParticipantInfo();
        if (typeof p === 'string') {
          item.name = p;
        } else {
          item.name = p.name ?? '';
          item.standNo = p.standNo ?? '';
          item.description = p.description ?? '';
          item.positionCount = p.positionCount ?? '';
        }
        return item;
      });
  }
  ev.description = raw.description ?? '';
  ev.detailStatus = raw.detailStatus ?? '';
  ev.availability = raw.availability ?? 'listed';
  ev.firstSeenAt = raw.firstSeenAt ?? '';
  ev.lastSeenAt = raw.lastSeenAt ?? '';
  if (raw.previous) {
    ev.previous = new EventPreviousInfo();
    ev.previous.startAt = raw.previous.startAt ?? '';
    ev.previous.endAt = raw.previous.endAt ?? '';
    ev.previous.venue = raw.previous.venue ?? '';
  }
  if (raw.changes) {
    ev.changes = raw.changes.map((c: string): string => c);
  }
  return ev;
}

export function parseEventsPayload(text: string): EventsPayload {
  const payload = new EventsPayload();
  const raw = JSON.parse(text) as EventsJson;
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw) ||
    Number(raw.schemaVersion) !== 1 || !Array.isArray(raw.events)) {
    throw new Error('Invalid event snapshot');
  }
  payload.generatedAt = raw.generatedAt ?? '';
  payload.lastSuccessAt = raw.lastSuccessAt ?? '';
  payload.windowStart = raw.window?.start ?? '';
  payload.windowEnd = raw.window?.end ?? '';
  payload.sourceLabel = raw.source?.label ?? '';
  payload.sourceUrl = raw.source?.url ?? '';
  payload.syncStatus = raw.sync?.status ?? '';
  payload.fetchedCount = raw.sync?.fetchedCount ?? 0;
  payload.detailFailures = raw.sync?.detailFailures ?? 0;
  payload.detailSkipped = raw.sync?.detailSkipped ?? 0;
  if (raw.events) {
    payload.events = raw.events
      .map((e: CareerEventJson): CareerEvent => mapEvent(e))
      .filter((e: CareerEvent): boolean => e.id.length > 0);
  }
  return payload;
}

/** 把内存中的 EventsPayload 序列化为快照 JSON（与上游 events.json schema 一致） */
export function serializeEventsPayload(payload: EventsPayload): string {
  const events: Record<string, Object>[] = payload.events.map((ev: CareerEvent): Record<string, Object> => {
    const jobs: Record<string, Object>[] = ev.jobs.map((j: JobInfo): Record<string, Object> => {
      const o: Record<string, Object> = {
        'title': j.title, 'education': j.education, 'majors': j.majors,
        'city': j.city, 'headcount': j.headcount, 'description': j.description
      };
      return o;
    });
    const info: Record<string, Object> = {
      'nature': ev.companyInfo.nature, 'scale': ev.companyInfo.scale,
      'website': ev.companyInfo.website, 'introduction': ev.companyInfo.introduction
    };
    const o: Record<string, Object> = {
      'id': ev.id, 'kind': ev.kind, 'title': ev.title, 'company': ev.company,
      'startAt': ev.startAt, 'endAt': ev.endAt, 'date': ev.date,
      'venue': ev.venue, 'campus': ev.campus, 'building': ev.building,
      'sourceUrl': ev.sourceUrl, 'companyInfo': info, 'jobs': jobs,
      'participants': ev.participants, 'description': ev.description,
      'detailStatus': ev.detailStatus, 'availability': ev.availability,
      'firstSeenAt': ev.firstSeenAt, 'lastSeenAt': ev.lastSeenAt,
      'changes': ev.changes
    };
    if (ev.previous !== null) { o['previous'] = ev.previous; }
    return o;
  });
  const window: Record<string, Object> = { 'start': payload.windowStart, 'end': payload.windowEnd };
  const source: Record<string, Object> = { 'url': payload.sourceUrl, 'label': payload.sourceLabel };
  const sync: Record<string, Object> = {
    'status': payload.syncStatus, 'fetchedCount': payload.fetchedCount,
    'detailFailures': payload.detailFailures, 'detailSkipped': payload.detailSkipped
  };
  const root: Record<string, Object> = {
    'schemaVersion': 1,
    'generatedAt': payload.generatedAt,
    'lastSuccessAt': payload.lastSuccessAt,
    'window': window,
    'source': source,
    'sync': sync,
    'events': events
  };
  return JSON.stringify(root);
}

/** 活动类型 */
export enum EventKind {
  ALL = 'all',
  TALK = 'talk',
  GROUP = 'group',
  FAIR = 'fair',
  OTHER = 'other'
}

export function kindLabel(kind: string): string {
  switch (kind) {
    case EventKind.TALK:
      return '宣讲会';
    case EventKind.GROUP:
      return '组团招聘';
    case EventKind.FAIR:
      return '双选会';
    default:
      return '其他';
  }
}

export function kindColor(kind: string): string {
  switch (kind) {
    case EventKind.TALK:
      return '#0A59F7';
    case EventKind.GROUP:
      return '#177245';
    case EventKind.FAIR:
      return '#B35300';
    default:
      return '#5D6B7A';
  }
}

export function changeLabel(change: string): string {
  switch (change) {
    case 'new':
      return '新增';
    case 'time':
      return '时间调整';
    case 'venue':
      return '地点调整';
    default:
      return change;
  }
}
