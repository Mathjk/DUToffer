/**
 * 学校就业网 API 请求层。
 * - POST application/x-www-form-urlencoded
 * - 列表分页完整性校验：页码回显、count/totalPage 一致性、缺页/重复检测
 * - 有限重试（最多 3 次），仅网络错误/超时/5xx 可重试
 * - 任何不完整/异常响应都不会被当作成功
 */
import { http } from '@kit.NetworkKit';
import {
  DetailJson, DetailObjectJson, DetailResponseJson, TimelineItem, TimelineItemJson,
  TimelineResponseJson, optNumber, parseTimelineItem, isValidSchoolDate
} from './SchoolApiTypes';

const BASE_URL = 'https://job.dlut.edu.cn';
const TIMELINE_PATH = '/f/recruitmentFair/ajax_timeline';
const CONNECT_TIMEOUT = 10000;
const READ_TIMEOUT = 25000;
const MAX_ATTEMPTS = 3;
const PAGE_SIZE = 100;
/** 分页防御上限：正常情况下 totalPage 远小于它，异常元数据时防止死循环 */
const MAX_PAGES = 50;

export class SchoolApiError extends Error {
  /** 本次失败是否值得重试（网络/超时/5xx/限流） */
  retryable: boolean = false;
  /** 校验类失败：响应结构非法，重试无意义 */
  invalid: boolean = false;
}

class DetailRoute {
  path: string;
  paramKey: string;
  objectKey: string;

  constructor(path: string, paramKey: string, objectKey: string) {
    this.path = path;
    this.paramKey = paramKey;
    this.objectKey = objectKey;
  }
}

const DETAIL_ROUTES: Record<string, DetailRoute> = {
  '宣讲会': new DetailRoute('/f/recruitmentFair/ajax_show', 'recruitmentFairId', 'recruitmentFair'),
  // 空中宣讲会与线下宣讲会共用详情接口，保留现有活动 ID 的分类前缀。
  '空宣': new DetailRoute('/f/recruitmentFair/ajax_show', 'recruitmentFairId', 'recruitmentFair'),
  '组团招聘': new DetailRoute('/f/bilateralchosefairGroup/ajax_show', 'bilateralchosefairGroupId', 'bilateralchosefairGroup'),
  '双选会': new DetailRoute('/f/bilateralchosefair/ajax_show', 'bilateralchosefairId', 'bilateralchosefair')
};

export class ListingResult {
  list: TimelineItem[] = [];
  count: number = 0;
}

function encodeForm(params: Record<string, string>): string {
  const parts: string[] = [];
  Object.keys(params).forEach((k: string) => {
    parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(params[k]));
  });
  return parts.join('&');
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve: Function) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

export class SchoolApiClient {
  private deadline: number = 0;
  private cancelled: boolean = false;
  private requests: http.HttpRequest[] = [];

  beginCollection(): void {
    this.cancelled = false;
    this.deadline = Date.now() + 120000;
  }

  hasTimeRemaining(): boolean {
    return !this.cancelled && (this.deadline === 0 || Date.now() < this.deadline);
  }

  cancel(): void {
    this.cancelled = true;
    const pending = this.requests.slice();
    this.requests = [];
    pending.forEach((request: http.HttpRequest) => {
      try {
        request.destroy();
      } catch (e) {
        // 即使系统取消失败，仓库仍会阻止本轮结果写回缓存。
      }
    });
  }

  /** 底层 POST：返回已解析 JSON；失败抛 SchoolApiError */
  async post(path: string, params: Record<string, string>): Promise<Object> {
    let lastError: SchoolApiError | null = null;
    for (let attempt = 0; attempt < MAX_ATTEMPTS; attempt++) {
      if (!this.hasTimeRemaining()) {
        throw new SchoolApiError('Collection cancelled or time budget exhausted');
      }
      if (attempt > 0) {
        await sleep(1000 * attempt);
      }
      try {
        return await this.postOnce(path, params);
      } catch (e) {
        const err = e as SchoolApiError;
        lastError = err;
        if (!err.retryable || attempt === MAX_ATTEMPTS - 1) {
          throw err;
        }
      }
    }
    throw lastError ?? new SchoolApiError('request failed');
  }

  private async postOnce(path: string, params: Record<string, string>): Promise<Object> {
    if (!this.hasTimeRemaining()) {
      throw new SchoolApiError('Collection time budget exhausted');
    }
    const remaining = this.deadline === 0 ? READ_TIMEOUT : Math.max(1, this.deadline - Date.now());
    const req = http.createHttp();
    this.requests.push(req);
    try {
      const res = await req.request(BASE_URL + path, {
        method: http.RequestMethod.POST,
        header: { 'content-type': 'application/x-www-form-urlencoded; charset=UTF-8' },
        extraData: encodeForm(params),
        connectTimeout: Math.min(CONNECT_TIMEOUT, remaining),
        readTimeout: Math.min(READ_TIMEOUT, remaining)
      });
      if (this.cancelled) {
        throw new SchoolApiError('Collection cancelled');
      }
      if (res.responseCode !== 200) {
        const err = new SchoolApiError('HTTP ' + res.responseCode.toString() + ' at ' + path);
        err.retryable = res.responseCode >= 500 || res.responseCode === 408;
        if (res.responseCode === 429) {
          this.deadline = Date.now();
        }
        throw err;
      }
      if (typeof res.result !== 'string') {
        const err = new SchoolApiError('Non-text response at ' + path);
        err.invalid = true;
        throw err;
      }
      try {
        return JSON.parse(res.result) as Object;
      } catch (e) {
        const err = new SchoolApiError('Malformed JSON at ' + path);
        err.invalid = true;
        throw err;
      }
    } catch (e) {
      if (e instanceof SchoolApiError) {
        throw e;
      }
      const err = new SchoolApiError('Network error at ' + path + ': ' + (e as Error).message);
      err.retryable = true;
      throw err;
    } finally {
      const index = this.requests.indexOf(req);
      if (index >= 0) {
        this.requests.splice(index, 1);
        req.destroy();
      }
    }
  }

  /**
   * 拉取完整分页列表。任何一页缺失/元数据变化/记录非法都会整体抛错，
   * 调用方只能拿到「完整」的列表。
   */
  async fetchAllListings(windowStart: string): Promise<ListingResult> {
    if (!isValidSchoolDate(windowStart)) {
      const err = new SchoolApiError('Invalid window start');
      err.invalid = true;
      throw err;
    }
    const all: TimelineItem[] = [];
    let expectedCount: number | null = null;
    let totalPages: number | null = null;
    let pageNo = 1;
    while (totalPages === null || pageNo <= totalPages) {
      if (pageNo > MAX_PAGES) {
        const err = new SchoolApiError('Timeline exceeds max page guard');
        err.invalid = true;
        throw err;
      }
      const params: Record<string, string> = {};
      params['pageNo'] = pageNo.toString();
      params['pageSize'] = PAGE_SIZE.toString();
      params['fairDate'] = windowStart;
      params['title'] = '';
      const payload = await this.post(TIMELINE_PATH, params);
      const resp = payload as TimelineResponseJson;
      const data = resp.data;
      const pageCount = optNumber(data?.count);
      const pageTotal = optNumber(data?.totalPage);
      const pageNoEcho = optNumber(data?.pageNo);
      if (optNumber(resp.state) !== 1 || data === undefined || data === null ||
        !Array.isArray(data.list) || pageCount === null || pageTotal === null ||
        pageNoEcho === null || pageNoEcho !== pageNo) {
        const err = new SchoolApiError('Invalid timeline page ' + pageNo.toString());
        err.invalid = true;
        throw err;
      }
      if (!Number.isInteger(pageCount) || !Number.isInteger(pageTotal) ||
        pageTotal > MAX_PAGES || pageCount > MAX_PAGES * PAGE_SIZE) {
        throw new SchoolApiError('Invalid or excessive timeline totals');
      }
      if (expectedCount === null) {
        expectedCount = pageCount;
        totalPages = pageTotal;
        if (expectedCount < 0 || totalPages < 0 || (totalPages === 0 && expectedCount !== 0)) {
          const err = new SchoolApiError('Invalid timeline totals');
          err.invalid = true;
          throw err;
        }
      } else if (expectedCount !== pageCount || totalPages !== pageTotal) {
        const err = new SchoolApiError('Timeline pages changed during pagination');
        err.invalid = true;
        throw err;
      }
      for (const raw of data.list) {
        const item = parseTimelineItem(raw);
        if (item === null) {
          const err = new SchoolApiError('Invalid timeline event');
          err.invalid = true;
          throw err;
        }
        all.push(item);
      }
      pageNo += 1;
    }
    if (all.length !== expectedCount) {
      const err = new SchoolApiError('Incomplete timeline: expected ' +
        (expectedCount ?? 0).toString() + ', got ' + all.length.toString());
      err.invalid = true;
      throw err;
    }
    const seen = new Set<string>();
    for (const item of all) {
      const key = item.type + ':' + item.id;
      if (seen.has(key)) {
        const err = new SchoolApiError('Duplicate timeline event ' + key);
        err.invalid = true;
        throw err;
      }
      seen.add(key);
    }
    const result = new ListingResult();
    result.list = all;
    result.count = expectedCount ?? 0;
    return result;
  }

  /** 拉取单个活动详情；未知类型或响应非法抛错 */
  async fetchDetail(item: TimelineItem): Promise<DetailJson> {
    const route = DETAIL_ROUTES[item.type];
    if (route === undefined) {
      const err = new SchoolApiError('Unknown detail route for ' + item.type);
      err.invalid = true;
      throw err;
    }
    const params: Record<string, string> = {};
    params[route.paramKey] = item.id;
    const payload = await this.post(route.path, params);
    const resp = payload as DetailResponseJson;
    const detail = this.pickDetail(resp.object, route.objectKey);
    if (optNumber(resp.state) !== 1 || detail === null) {
      const err = new SchoolApiError('Invalid detail response for ' + item.type + ':' + item.id);
      err.invalid = true;
      throw err;
    }
    return detail;
  }

  private pickDetail(obj: DetailObjectJson | undefined, key: string): DetailJson | null {
    if (obj === undefined || obj === null) {
      return null;
    }
    let detail: DetailJson | undefined;
    if (key === 'recruitmentFair') {
      detail = obj.recruitmentFair;
    } else if (key === 'bilateralchosefairGroup') {
      detail = obj.bilateralchosefairGroup;
    } else if (key === 'bilateralchosefair') {
      detail = obj.bilateralchosefair;
    }
    if (detail === undefined || detail === null || typeof detail !== 'object' || Array.isArray(detail)) {
      return null;
    }
    return detail;
  }
}
