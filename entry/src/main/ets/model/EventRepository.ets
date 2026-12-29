/**
 * 数据仓库：直连学校就业网采集数据、本地快照缓存与收藏持久化。
 * - 每次刷新由 SchoolEventCollector 现场采集（列表 + 详情），不依赖第三方快照站
 * - 采集不完整/失败时保留旧缓存；快照写盘用「临时文件 + rename」原子替换
 * - 收藏 ID、备注、变更签名、日历标记保存在 preferences，键名不变
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { EventsPayload, parseEventsPayload, serializeEventsPayload } from './EventModel';
import { SchoolEventCollector } from './SchoolEventCollector';

const CACHE_FILE = 'events_cache.json';
const PREF_NAME = 'dlut_career_prefs';
const KEY_VERSION = 'data_version';
const KEY_FAVORITES = 'favorite_ids';
const KEY_FAV_SIGS = 'fav_signatures';
const KEY_NOTES = 'fav_notes';
const KEY_CAL_IDS = 'calendar_ids';
const SOURCE_URL = 'https://job.dlut.edu.cn/';
const SOURCE_LABEL = '大连理工大学就业信息网';
/** 单次采集的硬上限，须大于 SchoolApiClient 的 120s 预算，只作为兜底 */
const COLLECT_TIMEOUT_MS = 150 * 1000;

export class LoadResult {
  payload: EventsPayload = new EventsPayload();
  fromCache: boolean = false;
  networkFailed: boolean = false;
  /** 采集成功但部分详情失败，已回退旧详情/列表信息 */
  partial: boolean = false;
}

class CollectionAttempt {
  active: boolean = true;
  collector: SchoolEventCollector;

  constructor(collector: SchoolEventCollector) {
    this.collector = collector;
  }
}

export class EventRepository {
  private context: common.Context;
  private prefs: preferences.Preferences | null = null;
  private collector: SchoolEventCollector = new SchoolEventCollector();
  private refreshing: Promise<LoadResult> | null = null;

  constructor(context: common.Context) {
    this.context = context;
  }

  private get cachePath(): string {
    return this.context.filesDir + '/' + CACHE_FILE;
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (!this.prefs) {
      this.prefs = await preferences.getPreferences(this.context, PREF_NAME);
    }
    return this.prefs;
  }

  /** 卡片初始回调需要同步读取缓存。 */
  loadCachedPayload(): EventsPayload | null {
    return this.readCacheSync();
  }

  async loadCachedPayloadAsync(): Promise<EventsPayload | null> {
    try {
      const text: string = await fs.readText(this.cachePath);
      return parseEventsPayload(text);
    } catch (e) {
      return null;
    }
  }

  /** 卡片初始回调要求同步返回，首次安装无缓存时使用包内快照。 */
  loadBundledPayloadSync(): EventsPayload | null {
    try {
      const bytes = this.context.resourceManager.getRawFileContentSync('data/events.json');
      return parseEventsPayload(util.TextDecoder.create('utf-8').decodeToString(bytes));
    } catch (e) {
      return null;
    }
  }

  /** 读取打进包内的数据快照（resources/rawfile/data/events.json），用于首次安装无缓存时秒开 */
  async loadBundledPayload(): Promise<EventsPayload | null> {
    try {
      const bytes = await this.context.resourceManager.getRawFileContent('data/events.json');
      const text = util.TextDecoder.create('utf-8').decodeToString(bytes);
      return parseEventsPayload(text);
    } catch (e) {
      return null;
    }
  }

  private readCacheSync(): EventsPayload | null {
    try {
      if (!fs.accessSync(this.cachePath)) {
        return null;
      }
      const file = fs.openSync(this.cachePath, fs.OpenMode.READ_ONLY);
      let text = '';
      try {
        const stat = fs.statSync(file.fd);
        const buf = new ArrayBuffer(stat.size);
        fs.readSync(file.fd, buf);
        text = util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buf));
      } finally {
        fs.closeSync(file);
      }
      return parseEventsPayload(text);
    } catch (e) {
      return null;
    }
  }

  /** 原子写快照：先写临时文件再 rename，写盘失败不破坏旧缓存 */
  private writeCacheAtomic(text: string): void {
    const tmpPath = this.cachePath + '.tmp';
    try {
      const file = fs.openSync(tmpPath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, text);
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(tmpPath, this.cachePath);
    } catch (e) {
      try {
        if (fs.accessSync(tmpPath)) {
          fs.unlinkSync(tmpPath);
        }
      } catch (e2) {
        // 清理失败也无碍
      }
      throw new Error('Snapshot write failed: ' + (e as Error).message);
    }
  }

  /**
   * 刷新数据：现场采集学校接口 → 校验 → 原子替换快照。
   * 单飞行：并发调用复用同一次采集；失败回退旧缓存。
   * 采集长期无响应时主动收尾并清空单飞行标记，避免后续刷新永远复用同一个卡死的 Promise。
   */
  async loadEvents(): Promise<LoadResult> {
    if (this.refreshing !== null) {
      return this.refreshing;
    }
    const collection = new CollectionAttempt(this.collector);
    const attempt: Promise<LoadResult> = this.withCollectionTimeout(this.doLoadEvents(collection), collection);
    this.refreshing = attempt;
    try {
      return await attempt;
    } finally {
      if (this.refreshing === attempt) {
        this.refreshing = null;
      }
    }
  }

  private withCollectionTimeout(promise: Promise<LoadResult>, collection: CollectionAttempt): Promise<LoadResult> {
    return new Promise<LoadResult>((resolve: Function, reject: Function) => {
      let settled: boolean = false;
      const timer: number = setTimeout(() => {
        if (settled) {
          return;
        }
        settled = true;
        collection.active = false;
        collection.collector.cancel();
        // 超时后的下一轮使用独立的采集器，不能重置上一轮请求的截止时间。
        this.collector = new SchoolEventCollector();
        reject(new Error('Collection timed out after ' + COLLECT_TIMEOUT_MS.toString() + 'ms'));
      }, COLLECT_TIMEOUT_MS);
      promise.then((result: LoadResult) => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timer);
        resolve(result);
      }).catch((error: Error) => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timer);
        reject(error);
      });
    });
  }

  private async doLoadEvents(collection: CollectionAttempt): Promise<LoadResult> {
    const previous: EventsPayload | null = await this.loadCachedPayloadAsync() ?? await this.loadBundledPayload();
    const favoriteIds = await this.loadFavorites();
    try {
      if (!collection.active) {
        throw new Error('Collection cancelled');
      }
      const collected = await collection.collector.collect(previous?.events ?? [], favoriteIds);
      if (!collection.active) {
        throw new Error('Collection cancelled before snapshot commit');
      }
      const payload = new EventsPayload();
      payload.generatedAt = collected.generatedAt;
      payload.lastSuccessAt = collected.generatedAt;
      payload.windowStart = collected.window.start;
      payload.windowEnd = collected.window.end;
      payload.sourceLabel = SOURCE_LABEL;
      payload.sourceUrl = SOURCE_URL;
      payload.syncStatus = collected.syncStatus;
      payload.fetchedCount = collected.fetchedCount;
      payload.detailFailures = collected.detailFailures;
      payload.detailSkipped = collected.detailSkipped;
      payload.events = collected.events;

      // 序列化通过后才提交快照；写盘失败时数据仍返回给 UI，但保留旧缓存文件
      const text = serializeEventsPayload(payload);
      let persisted = false;
      try {
        this.writeCacheAtomic(text);
        persisted = true;
      } catch (e) {
        // 写盘失败：返回内存数据，旧快照原样保留
      }
      if (persisted) {
        try {
          const store = await this.getPrefs();
          await store.put(KEY_VERSION, collected.generatedAt);
          await store.flush();
        } catch (e) {
          // 版本标记失败不影响主流程
        }
      }
      const result = new LoadResult();
      result.payload = payload;
      result.fromCache = false;
      result.partial = collected.syncStatus !== 'ok';
      return result;
    } catch (e) {
      if (!collection.active) {
        throw new Error('Collection cancelled');
      }
      // 采集整体失败（含列表不完整）：旧缓存优先
      if (previous !== null) {
        const result = new LoadResult();
        result.payload = previous;
        result.fromCache = true;
        result.networkFailed = true;
        return result;
      }
      const bundled = await this.loadBundledPayload();
      if (bundled !== null) {
        const result = new LoadResult();
        result.payload = bundled;
        result.fromCache = true;
        result.networkFailed = true;
        return result;
      }
      throw new Error('宣讲数据加载失败，请检查网络后重试');
    }
  }

  async loadFavorites(): Promise<string[]> {
    const store = await this.getPrefs();
    const raw = (await store.get(KEY_FAVORITES, '[]')) as string;
    try {
      const ids = JSON.parse(raw) as string[];
      return ids.filter((id: string): boolean => typeof id === 'string');
    } catch (e) {
      return [];
    }
  }

  async saveFavorites(ids: string[]): Promise<void> {
    const store = await this.getPrefs();
    await store.put(KEY_FAVORITES, JSON.stringify(ids));
    await store.flush();
  }

  /** 收藏活动的时间地点签名（用于检测上游变更） */
  async loadFavSignatures(): Promise<Record<string, string>> {
    const store = await this.getPrefs();
    const raw = (await store.get(KEY_FAV_SIGS, '{}')) as string;
    try {
      return JSON.parse(raw) as Record<string, string>;
    } catch (e) {
      return {};
    }
  }

  async saveFavSignatures(sigs: Record<string, string>): Promise<void> {
    const store = await this.getPrefs();
    await store.put(KEY_FAV_SIGS, JSON.stringify(sigs));
    await store.flush();
  }

  /** 收藏备注，key 为活动 id */
  async loadNotes(): Promise<Record<string, string>> {
    const store = await this.getPrefs();
    const raw = (await store.get(KEY_NOTES, '{}')) as string;
    try {
      return JSON.parse(raw) as Record<string, string>;
    } catch (e) {
      return {};
    }
  }

  async saveNote(id: string, note: string): Promise<void> {
    const store = await this.getPrefs();
    const notes = await this.loadNotes();
    const next: Record<string, string> = {};
    Object.keys(notes).forEach((k: string) => {
      if (k !== id) {
        next[k] = notes[k];
      }
    });
    if (note.length > 0) {
      next[id] = note;
    }
    await store.put(KEY_NOTES, JSON.stringify(next));
    await store.flush();
  }

  /** 已写入系统日历的活动 id 列表 */
  async loadCalendarIds(): Promise<string[]> {
    const store = await this.getPrefs();
    const raw = (await store.get(KEY_CAL_IDS, '[]')) as string;
    try {
      const ids = JSON.parse(raw) as string[];
      return ids.filter((id: string): boolean => typeof id === 'string');
    } catch (e) {
      return [];
    }
  }

  async markCalendarWritten(ids: string[]): Promise<void> {
    const store = await this.getPrefs();
    const existing = await this.loadCalendarIds();
    ids.forEach((id: string) => {
      if (existing.indexOf(id) < 0) {
        existing.push(id);
      }
    });
    await store.put(KEY_CAL_IDS, JSON.stringify(existing));
    await store.flush();
  }
}
