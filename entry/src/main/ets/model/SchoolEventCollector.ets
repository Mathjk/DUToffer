/**
 * 采集编排：列表完整性 → 窗口过滤 → 详情并发拉取(上限2) → 标准化 → 合并旧数据。
 * 输出结构化的 CollectResult，由 EventRepository 决定是否可以提交快照。
 *
 * 关键语义（移植上游 collect.mjs 并按计划强化）：
 * - 列表不完整直接抛错，不产生任何「消失」标记
 * - 详情失败：保留旧详情(detailStatus=stale)，无旧详情时退化为列表信息(unavailable)
 * - 详情失败数超过上限后跳过后续详情请求，全部走旧数据回退
 * - 窗口外旧活动仅当其 id 在 keepIds（收藏）中时保留，availability 不变
 */
import { CareerEvent } from './EventModel';
import { SchoolApiClient } from './SchoolApiClient';
import { DateWindow, dateWindow, kindOf, normalizeEvent } from './SchoolEventNormalizer';
import { DetailJson, TimelineItem } from './SchoolApiTypes';

const DETAIL_CONCURRENCY = 2;
const MAX_DETAIL_FAILURES = 12;

export class CollectResult {
  events: CareerEvent[] = [];
  window: DateWindow = { start: '', end: '' };
  generatedAt: string = '';
  /** 列表总数（含窗口外，仅统计意义） */
  fetchedCount: number = 0;
  detailFailures: number = 0;
  detailSkipped: number = 0;
  /** 本次采集整体状态：ok / partial（部分详情失败已回退） */
  syncStatus: string = 'ok';
}

export class SchoolEventCollector {
  private client: SchoolApiClient = new SchoolApiClient();

  cancel(): void {
    this.client.cancel();
  }

  /**
   * 执行一次完整采集。
   * @param oldEvents 上一份快照的事件列表（用于详情回退/变更识别/missing 标记）
   * @param keepIds   窗口外也要保留的旧活动 id（收藏等）
   * @throws 列表不完整或全部失败时抛错，调用方保留旧快照
   */
  async collect(oldEvents: CareerEvent[], keepIds: string[]): Promise<CollectResult> {
    this.client.beginCollection();
    const now = new Date().toISOString();
    const window = dateWindow();
    const listing = await this.client.fetchAllListings(window.start);
    const inWindow: TimelineItem[] = listing.list.filter((item: TimelineItem): boolean =>
      item.startTimeFormat >= window.start && item.startTimeFormat <= window.end);

    const oldById = new Map<string, CareerEvent>();
    oldEvents.forEach((ev: CareerEvent) => {
      oldById.set(ev.id, ev);
    });

    const result = new CollectResult();
    result.window = window;
    result.fetchedCount = listing.count;

    const events: CareerEvent[] = new Array(inWindow.length);
    let detailFailures = 0;
    let detailSkipped = 0;
    let cursor = 0;
    const workerCount = Math.min(DETAIL_CONCURRENCY, inWindow.length);
    const workers: Promise<void>[] = [];
    for (let w = 0; w < workerCount; w++) {
      workers.push((async (): Promise<void> => {
        while (cursor < inWindow.length) {
          const index = cursor;
          cursor += 1;
          const item = inWindow[index];
          let detail: DetailJson | null = null;
          if (detailFailures >= MAX_DETAIL_FAILURES || !this.client.hasTimeRemaining()) {
            detailFailures += 1;
            detailSkipped += 1;
          } else {
            try {
              detail = await this.client.fetchDetail(item);
            } catch (e) {
              detailFailures += 1;
            }
          }
          const id = `${kindOf(item.type)}:${item.id}`;
          events[index] = normalizeEvent(item, detail, oldById.get(id) ?? null, now);
          oldById.delete(id);
        }
      })());
    }
    await Promise.all(workers);
    result.detailFailures = detailFailures;
    result.detailSkipped = detailSkipped;

    // 列表完整拉取成功后，才能安全地把窗口内未出现的旧活动标记为 missing
    oldById.forEach((old: CareerEvent) => {
      if (old.date >= window.start && old.date <= window.end) {
        const copy = this.copyEvent(old);
        copy.availability = 'missing';
        events.push(copy);
      } else if (keepIds.indexOf(old.id) >= 0) {
        events.push(this.copyEvent(old));
      }
    });

    events.sort((a: CareerEvent, b: CareerEvent): number => {
      const byDate = a.date.localeCompare(b.date);
      if (byDate !== 0) {
        return byDate;
      }
      const byStart = a.startAt.localeCompare(b.startAt);
      if (byStart !== 0) {
        return byStart;
      }
      return a.title.localeCompare(b.title);
    });

    result.events = events;
    result.generatedAt = new Date().toISOString();
    result.syncStatus = detailFailures > 0 ? 'partial' : 'ok';
    return result;
  }

  private copyEvent(ev: CareerEvent): CareerEvent {
    const copy = new CareerEvent();
    copy.id = ev.id;
    copy.kind = ev.kind;
    copy.title = ev.title;
    copy.company = ev.company;
    copy.startAt = ev.startAt;
    copy.endAt = ev.endAt;
    copy.date = ev.date;
    copy.venue = ev.venue;
    copy.campus = ev.campus;
    copy.building = ev.building;
    copy.sourceUrl = ev.sourceUrl;
    copy.companyInfo = ev.companyInfo;
    copy.jobs = ev.jobs;
    copy.participants = ev.participants;
    copy.description = ev.description;
    copy.detailStatus = ev.detailStatus;
    copy.availability = ev.availability;
    copy.firstSeenAt = ev.firstSeenAt;
    copy.lastSeenAt = ev.lastSeenAt;
    copy.changes = ev.changes.slice();
    copy.previous = ev.previous;
    return copy;
  }
}
