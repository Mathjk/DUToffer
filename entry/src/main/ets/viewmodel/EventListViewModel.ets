/**
 * 视图模型：日程列表的 UI 状态与业务逻辑。
 * 数据来源经 EventRepository，View 只与本类交互。
 */
import { common } from '@kit.AbilityKit';
import { formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { CareerEvent, EventKind, EventsPayload, ParticipantInfo } from '../model/EventModel';
import { EventRepository } from '../model/EventRepository';
import { buildIcs, exportIcsToUserFile } from '../utils/IcsUtil';
import { CalendarWriteOutcome, CalendarWriteResult, writeEventsToSystemCalendar } from '../utils/CalendarExportUtil';
import {
  CityParts, EventStatus, eventSignature, eventStatus, hintProvince, hoursSince, isFutureEvent,
  isOnlineVenue, normalizeCity, ONLINE_VENUE_LABEL, splitCityToken, todayBeijing
} from '../utils/FormatUtil';

export enum LoadState {
  IDLE = 'idle',
  LOADING = 'loading',
  SUCCESS = 'success',
  ERROR = 'error'
}

export enum RefreshResult {
  UPDATED = 'updated',
  OFFLINE = 'offline',
  FAILED = 'failed',
  BUSY = 'busy',
  COOLDOWN = 'cooldown',
  INITIALIZING = 'initializing',
  /** 列表完整但部分详情失败，已回退旧详情 */
  PARTIAL = 'partial'
}

export class DateChip {
  date: string = '';
  monthDay: string = '';
  weekday: string = '';
  count: number = 0;
  isToday: boolean = false;
}

export class EventGroup {
  date: string = '';
  label: string = '';
  items: CareerEvent[] = [];
}

export class CalendarBatchResult {
  result: CalendarWriteResult = CalendarWriteResult.ERROR;
  added: number = 0;
}

const STALE_HOURS = 26;
const REFRESH_COOLDOWN_MS = 10 * 60 * 1000;
/** 手动刷新最小间隔：一次全量采集包含 200+ 详情请求，避免连点造成请求风暴 */
const MANUAL_REFRESH_MIN_MS = 60 * 1000;
const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'CareerEvent';
const WEEKDAYS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

@Observed
export class EventListViewModel {
  loadState: LoadState = LoadState.IDLE;
  errorMessage: string = '';
  events: CareerEvent[] = [];
  windowStart: string = '';
  windowEnd: string = '';
  lastSuccessAt: string = '';
  sourceLabel: string = '';
  sourceUrl: string = '';
  syncStatus: string = '';
  isFromCache: boolean = false;
  isOffline: boolean = false;
  isStale: boolean = false;
  /** 最近一次刷新为部分成功（详情拉取不完整，已回退旧数据） */
  isPartial: boolean = false;
  partialDetailCount: number = 0;
  refreshRetryAt: number = 0;

  keyword: string = '';
  kindFilter: string = EventKind.ALL;
  campusFilter: string = '';
  buildingFilter: string = '';
  eduFilter: string = '';
  natureFilter: string = '';
  cityFilter: string = '';
  selectedDate: string = '';
  favoriteIds: string[] = [];
  changedFavoriteIds: string[] = [];
  noteMap: Record<string, string> = {};
  calWrittenIds: string[] = [];
  calendarWriting: boolean = false;
  /** 数据代次：每次成功刷新自增，列表项 key 携带它可让同 id 活动内容更新后重建 */
  dataRev: number = 0;

  private repo: EventRepository | null = null;
  private context: common.UIAbilityContext | null = null;
  private initialDatePicked: boolean = false;
  private lastRefreshAt: number = 0;
  private lastCompletedAt: number = 0;
  private refreshTask: Promise<RefreshResult> | null = null;
  private initializing: boolean = false;

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.repo) {
      return;
    }
    this.context = context;
    this.repo = new EventRepository(context);
    this.initializing = true;
    try {
      // 先用本地数据秒开首屏：上次缓存优先，首次安装回退到包内置快照，不等网络
      const quick: EventsPayload | null = await this.repo.loadCachedPayloadAsync() ?? await this.repo.loadBundledPayload();
      if (quick) {
        this.applyPayload(quick, true);
      }
      // 偏好数据并行加载
      const loads = await Promise.all([
        this.repo.loadFavorites(),
        this.repo.loadNotes(),
        this.repo.loadCalendarIds()
      ]);
      this.favoriteIds = loads[0];
      this.noteMap = loads[1];
      this.calWrittenIds = loads[2];
      if (this.events.length > 0) {
        await this.updateFavSignatures();
      }
    } catch (e) {
      this.errorMessage = '本地数据读取失败，请刷新重试';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'init failed: %{public}s', (e as Error).message);
    } finally {
      this.initializing = false;
    }
    // 后台刷新最新数据（强制，不受冷却限制）
    await this.refresh(true);
  }

  private applyPayload(payload: EventsPayload, fromCache: boolean): void {
    this.events = payload.events;
    this.windowStart = payload.windowStart;
    this.windowEnd = payload.windowEnd;
    this.lastSuccessAt = payload.lastSuccessAt;
    this.sourceLabel = payload.sourceLabel;
    this.sourceUrl = payload.sourceUrl;
    this.syncStatus = payload.syncStatus;
    this.isFromCache = fromCache;
    this.isStale = this.lastSuccessAt.length > 0 && hoursSince(this.lastSuccessAt) > STALE_HOURS;
    this.isPartial = payload.syncStatus === 'partial';
    this.partialDetailCount = payload.detailFailures;
    this.loadState = LoadState.SUCCESS;
    this.errorMessage = '';
    this.dataRev += 1;
    this.fixInvalidFilters();
    this.pickInitialDate();
  }

  async refresh(force: boolean = false): Promise<RefreshResult> {
    if (this.refreshTask !== null) {
      // 前台恢复、两个页面和下拉刷新共同等待这一轮的真实结果。
      return this.refreshTask;
    }
    if (!this.repo || this.initializing) {
      return RefreshResult.INITIALIZING;
    }
    const hadData = this.events.length > 0;
    if (!force && hadData && !this.isOffline && this.lastCompletedAt > 0 &&
      Date.now() - this.lastCompletedAt < MANUAL_REFRESH_MIN_MS) {
      this.refreshRetryAt = this.lastCompletedAt + MANUAL_REFRESH_MIN_MS;
      return RefreshResult.COOLDOWN;
    }
    this.lastRefreshAt = Date.now();
    this.refreshRetryAt = 0;
    this.loadState = LoadState.LOADING;
    const attempt = this.performRefresh(force, hadData);
    this.refreshTask = attempt;
    try {
      return await attempt;
    } finally {
      if (this.refreshTask === attempt) {
        this.refreshTask = null;
      }
    }
  }

  get isRefreshing(): boolean {
    return this.loadState === LoadState.LOADING;
  }

  refreshMessage(result: RefreshResult): string {
    switch (result) {
      case RefreshResult.UPDATED:
        return '已检查并同步最新数据';
      case RefreshResult.PARTIAL:
        return this.partialDetailCount > 0
          ? `列表已更新，${this.partialDetailCount} 场详情暂未更新，已保留可用内容`
          : '列表已更新，部分详情暂未更新，已保留可用内容';
      case RefreshResult.COOLDOWN:
        return `刚完成同步，请 ${Math.max(1, Math.ceil((this.refreshRetryAt - Date.now()) / 1000))} 秒后再试`;
      case RefreshResult.INITIALIZING:
        return '数据正在准备，请稍后重试';
      case RefreshResult.BUSY:
        return '正在刷新，请稍候';
      case RefreshResult.OFFLINE:
        return '暂时无法更新，当前显示本地数据';
      default:
        return '刷新失败，请稍后重试';
    }
  }

  private async performRefresh(force: boolean, hadData: boolean): Promise<RefreshResult> {
    const startedAt = Date.now();
    try {
      // 由仓库统一负责超时、取消和快照提交，避免两层同期限的计时器相互竞争。
      const result = await this.repo!.loadEvents();
      this.applyPayload(result.payload, result.fromCache);
      this.isOffline = result.networkFailed;
      if (!result.networkFailed) {
        this.lastCompletedAt = Date.now();
      }
      // 辅助操作失败不能把已成功获取的数据误判为断网。
      this.updateFavSignatures().catch(() => {});
      if (this.context) {
        formProvider.reloadAllForms(this.context).catch(() => {});
      }
      const outcome = result.networkFailed ? RefreshResult.OFFLINE
        : (result.partial ? RefreshResult.PARTIAL : RefreshResult.UPDATED);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'refresh ok force=%{public}s ms=%{public}d result=%{public}s',
        force.toString(), Date.now() - startedAt, outcome);
      return outcome;
    } catch (e) {
      this.loadState = hadData ? LoadState.SUCCESS : LoadState.ERROR;
      this.isOffline = true;
      this.errorMessage = '数据加载失败，请检查网络后重试';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'refresh failed force=%{public}s ms=%{public}d msg=%{public}s',
        force.toString(), Date.now() - startedAt, (e as Error).message);
      return hadData ? RefreshResult.OFFLINE : RefreshResult.FAILED;
    } finally {
      // 兜底：任何路径都不能把 loadState 留在 LOADING
      if (this.loadState === LoadState.LOADING) {
        this.loadState = hadData ? LoadState.SUCCESS : LoadState.ERROR;
      }
    }
  }

  /** 回前台/定时触发：冷却期内的重复刷新请求直接跳过 */
  async refreshIfNeeded(): Promise<void> {
    if (this.initializing || this.refreshTask !== null ||
      Date.now() - this.lastRefreshAt < REFRESH_COOLDOWN_MS) {
      return;
    }
    await this.refresh();
  }

  /** 首次加载后默认选中今天（若今天无场次则选最近一个有活动的未来日期） */
  private pickInitialDate(): void {
    if (this.initialDatePicked || this.selectedDate.length > 0) {
      this.initialDatePicked = true;
      return;
    }
    const today = this.today;
    const counts = this.dateCounts;
    const start = this.windowStart > today ? this.windowStart : today;
    const end = this.windowEnd;
    if (start > end) {
      return;
    }
    this.initialDatePicked = true;
    const s = new Date(start + 'T00:00:00Z');
    const e = new Date(end + 'T00:00:00Z');
    for (let d = new Date(s); d <= e; d.setUTCDate(d.getUTCDate() + 1)) {
      const m = (d.getUTCMonth() + 1).toString().padStart(2, '0');
      const day = d.getUTCDate().toString().padStart(2, '0');
      const date = `${d.getUTCFullYear()}-${m}-${day}`;
      if (date === today || (counts.get(date) ?? 0) > 0) {
        this.selectedDate = date;
        return;
      }
    }
  }

  private fixInvalidFilters(): void {
    if (this.selectedDate.length > 0 &&
      (this.selectedDate < this.windowStart || this.selectedDate > this.windowEnd)) {
      this.selectedDate = '';
    }
    if (this.campusFilter.length > 0 && this.campusOptions.indexOf(this.campusFilter) < 0) {
      this.campusFilter = '';
    }
    if (this.buildingFilter.length > 0 && this.buildingOptions.indexOf(this.buildingFilter) < 0) {
      this.buildingFilter = '';
    }
    if (this.eduFilter.length > 0 && this.eduOptions.indexOf(this.eduFilter) < 0) {
      this.eduFilter = '';
    }
    if (this.natureFilter.length > 0 && this.natureOptions.indexOf(this.natureFilter) < 0) {
      this.natureFilter = '';
    }
    if (this.cityFilter.length > 0 && this.cityOptions.indexOf(this.cityFilter) < 0) {
      this.cityFilter = '';
    }
  }

  /** 刷新后对比收藏活动的时间地点签名，找出被上游修改过的 */
  private async updateFavSignatures(): Promise<void> {
    if (!this.repo) {
      return;
    }
    const sigs = await this.repo.loadFavSignatures();
    const changed: string[] = [];
    let dirty = false;
    this.favoriteIds.forEach((id: string) => {
      const ev = this.events.find((e: CareerEvent): boolean => e.id === id);
      if (!ev) {
        return;
      }
      const sig = eventSignature(ev);
      const old = sigs[id];
      if (old === undefined || old.length === 0) {
        sigs[id] = sig;
        dirty = true;
      } else if (old !== sig) {
        changed.push(id);
      }
    });
    this.changedFavoriteIds = changed;
    if (dirty) {
      await this.repo.saveFavSignatures(sigs);
    }
  }

  /** 用户已知晓该收藏活动的变更，更新存档签名 */
  async acknowledgeChange(id: string): Promise<void> {
    const idx = this.changedFavoriteIds.indexOf(id);
    const ev = this.events.find((e: CareerEvent): boolean => e.id === id);
    if (idx < 0 || !ev || !this.repo) {
      return;
    }
    const sigs = await this.repo.loadFavSignatures();
    sigs[id] = eventSignature(ev);
    await this.repo.saveFavSignatures(sigs);
    const next = this.changedFavoriteIds.slice();
    next.splice(idx, 1);
    this.changedFavoriteIds = next;
  }

  isFavorite(id: string): boolean {
    return this.favoriteIds.indexOf(id) >= 0;
  }

  toggleFavorite(id: string): void {
    const idx = this.favoriteIds.indexOf(id);
    if (idx >= 0) {
      const next = this.favoriteIds.slice();
      next.splice(idx, 1);
      this.favoriteIds = next;
    } else {
      this.favoriteIds = this.favoriteIds.concat([id]);
    }
    this.repo?.saveFavorites(this.favoriteIds);
    this.syncFavoriteSignature(id, idx < 0);
  }

  private async syncFavoriteSignature(id: string, added: boolean): Promise<void> {
    if (!this.repo) {
      return;
    }
    const sigs = await this.repo.loadFavSignatures();
    if (added) {
      const ev = this.events.find((e: CareerEvent): boolean => e.id === id);
      if (ev) {
        sigs[id] = eventSignature(ev);
      }
      await this.repo.saveFavSignatures(sigs);
      return;
    }
    const next: Record<string, string> = {};
    Object.keys(sigs).forEach((k: string) => {
      if (k !== id) {
        next[k] = sigs[k];
      }
    });
    const ci = this.changedFavoriteIds.indexOf(id);
    if (ci >= 0) {
      const nextChanged = this.changedFavoriteIds.slice();
      nextChanged.splice(ci, 1);
      this.changedFavoriteIds = nextChanged;
    }
    await this.repo.saveFavSignatures(next);
  }

  get today(): string {
    return todayBeijing();
  }

  get campusOptions(): string[] {
    const set = new Set<string>();
    this.events.forEach((ev: CareerEvent) => {
      if (ev.campus.length > 0) {
        set.add(ev.campus);
      }
    });
    return Array.from(set);
  }

  get buildingOptions(): string[] {
    const set = new Set<string>();
    let hasOnline = false;
    this.events.forEach((ev: CareerEvent) => {
      const name = ev.building.length > 0 ? ev.building : ev.venue;
      if (name.length === 0) {
        return;
      }
      if (isOnlineVenue(name)) {
        hasOnline = true;
      } else {
        set.add(name);
      }
    });
    const list = Array.from(set).sort((a: string, b: string) => a.localeCompare(b, 'zh'));
    if (hasOnline) {
      list.push(ONLINE_VENUE_LABEL);
    }
    return list;
  }

  get eduOptions(): string[] {
    const set = new Set<string>();
    this.events.forEach((ev: CareerEvent) => {
      ev.jobs.forEach((j) => {
        j.education.split(/[,，、/]/).forEach((t: string) => {
          const s = t.trim();
          if (s.length > 0) {
            set.add(s);
          }
        });
      });
    });
    return Array.from(set);
  }

  get natureOptions(): string[] {
    const set = new Set<string>();
    this.events.forEach((ev: CareerEvent) => {
      if (ev.companyInfo.nature.length > 0) {
        set.add(ev.companyInfo.nature);
      }
    });
    return Array.from(set);
  }

  get cityOptions(): string[] {
    const set = new Set<string>();
    this.events.forEach((ev: CareerEvent) => {
      ev.jobs.forEach((j) => {
        j.city.split(/[,，、;；]/).forEach((t: string) => {
          const s = normalizeCity(t.trim());
          if (s.length > 0) {
            set.add(s);
          }
        });
      });
    });
    return Array.from(set).sort((a: string, b: string) => a.localeCompare(b, 'zh'));
  }

  private pcCache: Map<string, string[]> = new Map();
  private pcRev: number = -1;

  /** 省份 → 城市列表。省份来源：原文前缀 > 数据中学习的映射 > 内置提示表 > 其他 */
  get provinceCityMap(): Map<string, string[]> {
    if (this.pcRev === this.dataRev) {
      return this.pcCache;
    }
    const learned = new Map<string, string>();
    const tokens: CityParts[] = [];
    this.events.forEach((ev: CareerEvent) => {
      ev.jobs.forEach((j) => {
        j.city.split(/[,，、;；]/).forEach((t: string) => {
          const p = splitCityToken(t);
          if (p === null) {
            return;
          }
          tokens.push(p);
          if (p.province.length > 0 && learned.get(p.city) === undefined) {
            learned.set(p.city, p.province);
          }
        });
      });
    });
    const map = new Map<string, string[]>();
    tokens.forEach((p: CityParts) => {
      let prov = p.province;
      if (prov.length === 0) {
        const hit = learned.get(p.city);
        prov = hit !== undefined ? hit : '';
      }
      if (prov.length === 0) {
        prov = hintProvince(p.city);
      }
      if (prov.length === 0) {
        prov = '其他';
      }
      const arr = map.get(prov);
      if (arr === undefined) {
        map.set(prov, [p.city]);
      } else if (arr.indexOf(p.city) < 0) {
        arr.push(p.city);
      }
    });
    const out = new Map<string, string[]>();
    Array.from(map.keys())
      .sort((a: string, b: string) => {
        // 「其他」兜底组固定沉底，其余按拼音排序
        if (a === '其他') {
          return 1;
        }
        if (b === '其他') {
          return -1;
        }
        return a.localeCompare(b, 'zh');
      })
      .forEach((prov: string) => {
        const arr = map.get(prov);
        if (arr !== undefined) {
          out.set(prov, arr.sort((a: string, b: string) => a.localeCompare(b, 'zh')));
        }
      });
    this.pcCache = out;
    this.pcRev = this.dataRev;
    return out;
  }

  /** 省份列表（「全国」为固定置顶项，不在此列表中） */
  get provinceOptions(): string[] {
    return Array.from(this.provinceCityMap.keys())
      .filter((p: string) => p !== '全国');
  }

  /** 「全国」是否为可选的固定项 */
  get hasNationwide(): boolean {
    return this.provinceCityMap.get('全国') !== undefined;
  }

  citiesOfProvince(province: string): string[] {
    const arr = this.provinceCityMap.get(province);
    return arr !== undefined ? arr : [];
  }

  /** 城市所属的省份（用于打开面板时定位到对应省份） */
  provinceOfCity(city: string): string {
    let found = '';
    this.provinceCityMap.forEach((cities: string[], prov: string) => {
      if (found.length === 0 && cities.indexOf(city) >= 0) {
        found = prov;
      }
    });
    return found;
  }

  /** 各日期的活动数量（日期条/月历场次数），随当前筛选条件联动 */
  get dateCounts(): Map<string, number> {
    const kw = this.keyword.trim().toLowerCase();
    const counts = new Map<string, number>();
    this.events.forEach((ev: CareerEvent) => {
      if (ev.date.length > 0 && this.matchesNonDateFilters(ev, kw)) {
        counts.set(ev.date, (counts.get(ev.date) ?? 0) + 1);
      }
    });
    return counts;
  }

  private buildChip(date: string, counts: Map<string, number>, today: string, d: Date): DateChip {
    const chip = new DateChip();
    chip.date = date;
    chip.monthDay = `${d.getUTCMonth() + 1}/${d.getUTCDate()}`;
    chip.weekday = date === today ? '今天' : '周' + WEEKDAYS[d.getUTCDay()];
    chip.count = counts.get(date) ?? 0;
    chip.isToday = date === today;
    return chip;
  }

  private chipsInRange(start: string, end: string): DateChip[] {
    const chips: DateChip[] = [];
    if (start.length === 0 || end.length === 0 || start > end) {
      return chips;
    }
    const counts = this.dateCounts;
    const today = this.today;
    const s = new Date(start + 'T00:00:00Z');
    const e = new Date(end + 'T00:00:00Z');
    for (let d = new Date(s); d <= e; d.setUTCDate(d.getUTCDate() + 1)) {
      const m = (d.getUTCMonth() + 1).toString().padStart(2, '0');
      const day = d.getUTCDate().toString().padStart(2, '0');
      chips.push(this.buildChip(`${d.getUTCFullYear()}-${m}-${day}`, counts, today, d));
    }
    return chips;
  }

  /** 今天及以后的日期条（默认展示） */
  get dateChips(): DateChip[] {
    const today = this.today;
    const start = this.windowStart > today ? this.windowStart : today;
    return this.chipsInRange(start, this.windowEnd);
  }

  /** 今天之前的日期（需手动展开） */
  get pastChips(): DateChip[] {
    return this.chipsInRange(this.windowStart, this.chipYesterday());
  }

  private chipYesterday(): string {
    const t = new Date(this.today + 'T00:00:00Z');
    t.setUTCDate(t.getUTCDate() - 1);
    const m = (t.getUTCMonth() + 1).toString().padStart(2, '0');
    const day = t.getUTCDate().toString().padStart(2, '0');
    return `${t.getUTCFullYear()}-${m}-${day}`;
  }

  private matchesKeyword(ev: CareerEvent, kw: string): boolean {
    if (ev.title.toLowerCase().includes(kw) ||
      ev.company.toLowerCase().includes(kw) ||
      ev.venue.toLowerCase().includes(kw) ||
      ev.campus.toLowerCase().includes(kw) ||
      ev.building.toLowerCase().includes(kw)) {
      return true;
    }
    if (ev.participants.some((p: ParticipantInfo) => p.name.toLowerCase().includes(kw) || p.standNo.toLowerCase().includes(kw))) {
      return true;
    }
    return ev.jobs.some((j) =>
      j.title.toLowerCase().includes(kw) ||
      j.majors.toLowerCase().includes(kw) ||
      j.city.toLowerCase().includes(kw));
  }

  /** 除「日期」以外的全部筛选条件（类型/校区/地点/学历/性质/城市/关键词） */
  private matchesNonDateFilters(ev: CareerEvent, kw: string): boolean {
    if (this.kindFilter !== EventKind.ALL && ev.kind !== this.kindFilter) {
      return false;
    }
    if (this.campusFilter.length > 0 && ev.campus !== this.campusFilter) {
      return false;
    }
    if (this.buildingFilter.length > 0) {
      const place = ev.building.length > 0 ? ev.building : ev.venue;
      if (this.buildingFilter === ONLINE_VENUE_LABEL) {
        if (!isOnlineVenue(place)) {
          return false;
        }
      } else if (place !== this.buildingFilter) {
        return false;
      }
    }
    if (this.eduFilter.length > 0 &&
      !ev.jobs.some((j) => j.education.indexOf(this.eduFilter) >= 0)) {
      return false;
    }
    if (this.natureFilter.length > 0 && ev.companyInfo.nature !== this.natureFilter) {
      return false;
    }
    if (this.cityFilter.length > 0 &&
      !ev.jobs.some((j) => j.city.indexOf(this.cityFilter) >= 0)) {
      return false;
    }
    if (kw.length > 0 && !this.matchesKeyword(ev, kw)) {
      return false;
    }
    return true;
  }

  get filteredEvents(): CareerEvent[] {
    const kw = this.keyword.trim().toLowerCase();
    return this.events.filter((ev: CareerEvent): boolean => {
      if (this.selectedDate.length > 0 && ev.date !== this.selectedDate) {
        return false;
      }
      return this.matchesNonDateFilters(ev, kw);
    });
  }

  /** 按日期分组，供列表分组显示 */
  get filteredGroups(): EventGroup[] {
    const map = new Map<string, CareerEvent[]>();
    this.filteredEvents.forEach((ev: CareerEvent) => {
      const key = ev.date.length > 0 ? ev.date : '日期待定';
      const list = map.get(key);
      if (list) {
        list.push(ev);
      } else {
        map.set(key, [ev]);
      }
    });
    const groups: EventGroup[] = [];
    const today = this.today;
    map.forEach((items: CareerEvent[], date: string) => {
      const g = new EventGroup();
      g.date = date;
      g.items = items;
      groups.push(g);
    });
    groups.forEach((g: EventGroup) => {
      g.items.sort((a: CareerEvent, b: CareerEvent) => {
        if (g.date === today) {
          const ea = eventStatus(a) === EventStatus.ENDED ? 1 : 0;
          const eb = eventStatus(b) === EventStatus.ENDED ? 1 : 0;
          if (ea !== eb) {
            return ea - eb;
          }
        }
        return a.startAt.localeCompare(b.startAt);
      });
    });
    groups.sort((a: EventGroup, b: EventGroup) => {
      const aPending = a.date === '日期待定';
      const bPending = b.date === '日期待定';
      if (aPending !== bPending) {
        return aPending ? 1 : -1;
      }
      if (aPending) {
        return 0;
      }
      const aFuture = a.date >= today ? 0 : 1;
      const bFuture = b.date >= today ? 0 : 1;
      if (aFuture !== bFuture) {
        return aFuture - bFuture;
      }
      // 今天及以后升序；过去日期最近的在前
      return aFuture === 0 ? a.date.localeCompare(b.date) : b.date.localeCompare(a.date);
    });
    return groups;
  }

  /** 收藏排序分组：进行中=0，未开始=1，已结束=2 */
  private static favRank(ev: CareerEvent): number {
    const s = eventStatus(ev);
    if (s === EventStatus.LIVE) {
      return 0;
    }
    if (s === EventStatus.ENDED) {
      return 2;
    }
    return 1;
  }

  /** 收藏列表：进行中 → 未开始 → 已结束；组内按开始时间升序 */
  get favoriteEvents(): CareerEvent[] {
    return this.events
      .filter((ev: CareerEvent) => this.isFavorite(ev.id))
      .sort((a: CareerEvent, b: CareerEvent) => {
        const ra = EventListViewModel.favRank(a);
        const rb = EventListViewModel.favRank(b);
        return ra !== rb ? ra - rb : a.startAt.localeCompare(b.startAt);
      });
  }

  get futureFavoriteEvents(): CareerEvent[] {
    return this.favoriteEvents.filter((ev: CareerEvent) => isFutureEvent(ev));
  }

  hasActiveFilter(): boolean {
    return this.kindFilter !== EventKind.ALL ||
      this.campusFilter.length > 0 ||
      this.buildingFilter.length > 0 ||
      this.eduFilter.length > 0 ||
      this.natureFilter.length > 0 ||
      this.cityFilter.length > 0 ||
      this.selectedDate.length > 0;
  }

  resetFilters(): void {
    this.kindFilter = EventKind.ALL;
    this.campusFilter = '';
    this.buildingFilter = '';
    this.eduFilter = '';
    this.natureFilter = '';
    this.cityFilter = '';
    this.selectedDate = '';
  }

  /** 收藏备注（build 中请直接读 this.noteMap[id] 以获得状态跟踪） */
  getNote(id: string): string {
    return this.noteMap[id] ?? '';
  }

  setNote(id: string, note: string): void {
    const text = note.trim();
    const next: Record<string, string> = {};
    Object.keys(this.noteMap).forEach((k: string) => {
      if (k !== id) {
        next[k] = this.noteMap[k];
      }
    });
    if (text.length > 0) {
      next[id] = text;
    }
    this.noteMap = next;
    this.repo?.saveNote(id, text);
  }

  /** 是否已写入系统日历 */
  isInCalendar(id: string): boolean {
    return this.calWrittenIds.indexOf(id) >= 0;
  }

  /** 单场活动写入系统日历；DENIED 时调用方回退 ICS 导出 */
  async addToCalendar(ev: CareerEvent): Promise<CalendarWriteResult> {
    const out = await this.writeCalendar([ev]);
    return out.result === CalendarWriteResult.OK && out.added === 0
      ? CalendarWriteResult.EXISTS : out.result;
  }

  private async writeCalendar(events: CareerEvent[]): Promise<CalendarWriteOutcome> {
    const out = new CalendarWriteOutcome();
    if (this.calendarWriting) {
      out.result = CalendarWriteResult.BUSY;
      return out;
    }
    if (!this.context) {
      return out;
    }
    this.calendarWriting = true;
    try {
      const result = await writeEventsToSystemCalendar(this.context, events);
      const ids = this.calWrittenIds.slice();
      result.confirmedIds.forEach((id: string) => {
        if (ids.indexOf(id) < 0) {
          ids.push(id);
        }
      });
      this.calWrittenIds = ids;
      // 历史标记仅用于按钮提示，持久化失败不改变已经成功的系统日历结果。
      this.repo?.markCalendarWritten(result.confirmedIds).catch(() => {});
      return result;
    } catch (e) {
      return out;
    } finally {
      this.calendarWriting = false;
    }
  }

  /** 收藏活动批量写入系统日历（跳过已写入的） */
  async addFavoritesToCalendar(): Promise<CalendarBatchResult> {
    const out = new CalendarBatchResult();
    if (!this.context) {
      return out;
    }
    const targets = this.favoriteEvents.filter((ev: CareerEvent): boolean =>
      isFutureEvent(ev));
    if (targets.length === 0) {
      out.result = CalendarWriteResult.OK;
      return out;
    }
    const res = await this.writeCalendar(targets);
    out.result = res.result;
    out.added = res.added;
    return out;
  }

  /** 导出单场活动 ICS，返回是否成功 */
  async exportEvent(ev: CareerEvent): Promise<boolean> {
    if (!this.context) {
      return false;
    }
    const ics = buildIcs([ev]);
    const name = `宣讲会-${ev.date}.ics`;
    return exportIcsToUserFile(this.context, ics, name);
  }

  /** 导出未来收藏 ICS */
  async exportFavorites(): Promise<boolean> {
    if (!this.context) {
      return false;
    }
    const list = this.favoriteEvents;
    if (list.length === 0) {
      return false;
    }
    const ics = buildIcs(list);
    return exportIcsToUserFile(this.context, ics, 'DUToffer-收藏.ics');
  }
}
