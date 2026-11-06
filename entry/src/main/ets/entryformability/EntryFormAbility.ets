/**
 * 服务卡片提供方：向桌面卡片提供「今日活动数 + 最近一场」数据。
 * 只读本地缓存，不发起网络请求，刷新时机由 form_config 的 updateDuration 控制。
 */
import { FormExtensionAbility, formBindingData, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { EventRepository } from '../model/EventRepository';
import { CareerEvent, EventsPayload } from '../model/EventModel';
import { formatMonthDay, formatSyncTime, isFutureEvent, shortTime, todayBeijing } from '../utils/FormatUtil';

export default class EntryFormAbility extends FormExtensionAbility {
  private buildFormData(): formBindingData.FormBindingData {
    const repo = new EventRepository(this.context);
    const cached = repo.loadCachedPayload();
    const payload: EventsPayload | null = cached ?? repo.loadBundledPayloadSync();
    let todayCount = 0;
    let nextTitle = '打开应用获取最新日程';
    let nextMeta = '';
    if (payload) {
      const today = todayBeijing();
      todayCount = payload.events.filter((e: CareerEvent): boolean =>
        e.date === today && e.availability !== 'missing').length;
      const upcoming = payload.events
        .filter((e: CareerEvent): boolean => isFutureEvent(e))
        .sort((a: CareerEvent, b: CareerEvent) => a.startAt.localeCompare(b.startAt));
      if (upcoming.length > 0) {
        const next = upcoming[0];
        nextTitle = next.title;
        const meta: string[] = [`${formatMonthDay(next.date)} ${shortTime(next.startAt)}`];
        if (next.venue.length > 0) {
          meta.push(next.venue);
        }
        nextMeta = meta.join(' · ');
      } else {
        nextTitle = '暂无近期宣讲会';
      }
    }
    const data: Record<string, string | number> = {
      'todayCount': todayCount,
      'nextTitle': nextTitle,
      'nextMeta': nextMeta,
      'syncLabel': payload && payload.lastSuccessAt.length > 0
        ? `${cached ? '更新于' : '内置数据'} ${formatSyncTime(payload.lastSuccessAt)}` : '打开应用刷新日程'
    };
    return formBindingData.createFormBindingData(data);
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    try {
      return this.buildFormData();
    } catch (e) {
      return formBindingData.createFormBindingData({});
    }
  }

  onUpdateForm(formId: string): void {
    try {
      formProvider.updateForm(formId, this.buildFormData()).catch(() => {});
    } catch (e) {
    }
  }
}
