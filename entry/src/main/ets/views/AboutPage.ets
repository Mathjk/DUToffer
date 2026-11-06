import { common } from '@kit.AbilityKit';
import { EventListViewModel, RefreshResult } from '../viewmodel/EventListViewModel';
import { formatDateLabel, formatSyncTime } from '../utils/FormatUtil';
import { openHostedPrivacy } from '../utils/PrivacyUtil';

const SITE_URL = 'https://dunn1127.github.io/dlut-career-calendar/';
const REPO_URL = 'https://github.com/Dunn1127/dlut-career-calendar';
const JOB_URL = 'https://job.dlut.edu.cn';

/**
 * 关于页：应用信息、数据来源、刷新与外部链接。
 */
@Component
export struct AboutPage {
  @Consume('vm') vm: EventListViewModel;
  @State openingPrivacy: boolean = false;

  private async openPrivacy(): Promise<void> {
    if (this.openingPrivacy) {
      return;
    }
    this.openingPrivacy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (!await openHostedPrivacy(context)) {
        this.showPrivacyError();
      }
    } catch (e) {
      this.showPrivacyError();
    } finally {
      this.openingPrivacy = false;
    }
  }

  private showPrivacyError(): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: '暂时无法打开隐私政策，请稍后重试'
      });
    } catch (e) {
      // 系统提示不可用时不影响页面使用。
    }
  }

  private doRefresh(): void {
    if (this.vm.isRefreshing) {
      return;
    }
    this.vm.refresh()
      .then((result: RefreshResult) => {
        this.showRefreshMessage(this.vm.refreshMessage(result));
      })
      .catch(() => {
        this.showRefreshMessage('刷新失败，请稍后重试');
      });
  }

  private showRefreshMessage(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 1800 });
    } catch (e) {
      // 提示不可用不改变数据同步结果。
    }
  }

  private openUrl(url: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.openLink(url, { appLinkingOnly: false }).catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: '打开失败，请检查浏览器设置' });
      });
    } catch (e) {
    }
  }

  /** 在 builder 内部读取 vm，保证刷新后数值即时更新 */
  private infoValue(kind: string): string {
    switch (kind) {
      case 'source':
        return this.vm.sourceLabel.length > 0 ? this.vm.sourceLabel : '大连理工大学就业信息网';
      case 'window':
        return this.vm.windowStart.length > 0
          ? `${formatDateLabel(this.vm.windowStart)} ~ ${formatDateLabel(this.vm.windowEnd)}` : '-';
      case 'sync':
        return this.vm.lastSuccessAt.length > 0 ? formatSyncTime(this.vm.lastSuccessAt) : '尚未同步';
      default:
        return `${this.vm.events.length} 场`;
    }
  }

  @Builder
  infoRow(label: string, kind: string) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
      Blank()
      Text(this.infoValue(kind))
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
        .margin({ left: 16 })
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  linkRow(label: string, desc: string, url: string) {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(label)
          .fontSize(14)
          .fontColor($r('app.color.text_primary'))
        Text(desc)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.text_tertiary')])
    }
    .width('100%')
    .padding({ top: 14, bottom: 14 })
    .onClick(() => {
      this.openUrl(url);
    })
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        // 应用信息
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar_badge_clock_fill'))
            .fontSize(56)
            .fontColor([$r('app.color.accent')])
          Text('DUToffer')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text('DUToffer · HarmonyOS v1.0.0')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .padding({ top: 28, bottom: 28 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)

        // 数据信息
        Column() {
          Text('数据')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .textAlign(TextAlign.Start)
            .padding({ top: 14, bottom: 2 })
          this.infoRow('数据来源', 'source')
          this.infoRow('日程窗口', 'window')
          this.infoRow('最近同步', 'sync')
          this.infoRow('活动数量', 'count')
          Row({ space: 6 }) {
            if (this.vm.isRefreshing) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color(Color.White)
              Text('刷新中…')
                .fontSize(14)
                .fontColor(Color.White)
            } else {
              SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                .fontSize(14)
                .fontColor([Color.White])
              Text('立即刷新数据')
                .fontSize(14)
                .fontColor(Color.White)
            }
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .padding({ top: 10, bottom: 10 })
          .margin({ top: 4, bottom: 14 })
          .backgroundColor($r('app.color.accent_fill'))
          .borderRadius(20)
          .onClick(() => {
            this.doRefresh();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)

        // 隐私与数据：说明 + 单一托管政策入口。
        Column({ space: 10 }) {
          Text('隐私与数据')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
          Text('收藏和备注保存在本机；联网用于获取公开活动。仅在你主动添加活动时申请日历权限。')
            .fontSize(12)
            .lineHeight(20)
            .fontColor($r('app.color.text_secondary'))
            .width('100%')
          Button() {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.shield_checkered'))
                .fontSize(18)
                .fontColor([$r('app.color.accent')])
              Text(this.openingPrivacy ? '正在打开…' : '隐私政策')
                .fontSize(14)
                .fontColor($r('app.color.accent'))
            }
          }
          .width('100%')
          .height(44)
          .borderRadius(12)
          .backgroundColor($r('app.color.accent_soft'))
          .accessibilityText('打开隐私政策')
          .onClick(() => { this.openPrivacy(); })
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)

        // 链接
        Column() {
          this.linkRow('大连理工大学就业信息网', 'job.dlut.edu.cn · 学校原文', JOB_URL)
          this.linkRow('网页版 大工宣讲日历', 'dunn1127.github.io', SITE_URL)
          this.linkRow('原项目源码', 'github.com/Dunn1127/dlut-career-calendar', REPO_URL)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)

        // 说明
        Column({ space: 8 }) {
          Text('说明')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .textAlign(TextAlign.Start)
          Text('· 日程信息来自学校就业网公开数据，上游通常每天更新，打开应用或手动刷新获取最新快照；\n· 收藏、备注仅保存在本机，应用不参与系统备份恢复；已写入系统日历或导出的文件需单独删除；\n· 「加入日历」直接把活动写入系统日历并提前 30 分钟提醒，活动后续变更不会自动同步，请以学校原文为准；\n· 桌面长按可添加服务卡片，展示最近同步日程和数据时间，点击卡片打开应用刷新。')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .lineHeight(20)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
        .width('100%')
        .padding(16)
        .backgroundColor($r('app.color.card_bg'))
        .borderRadius(14)

        Text('非官方社区工具 · 与大连理工大学无隶属关系')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .padding({ top: 4, bottom: 20 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
