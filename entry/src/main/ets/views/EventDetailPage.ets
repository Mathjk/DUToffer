import { badgeTextColor, softBadgeColor } from '../utils/ColorUtil';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';
import { pasteboard } from '@kit.BasicServicesKit';
import { CareerEvent, JobInfo, ParticipantInfo, changeLabel, kindColor, kindLabel } from '../model/EventModel';
import { EventListViewModel } from '../viewmodel/EventListViewModel';
import { CalendarWriteResult } from '../utils/CalendarExportUtil';
import {
  EventStatus, buildShareText, eventStatus, formatDateLabel, statusColor, statusLabel, timeRange
} from '../utils/FormatUtil';

/**
 * 活动详情页（NavDestination）。
 * 由日程/收藏列表 pushPath({name:'detail', param: CareerEvent}) 进入。
 */
@Component
export struct EventDetailPage {
  event: CareerEvent = new CareerEvent();
  @Consume('vm') vm: EventListViewModel;
  @State noteDraft: string = '';
  @State participantLimit: number = 20;

  aboutToAppear(): void {
    this.noteDraft = this.vm.getNote(this.event.id);
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (e) {
    }
  }

  private openSource(): void {
    if (this.event.sourceUrl.length === 0) {
      return;
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ctx.openLink(this.event.sourceUrl, { appLinkingOnly: false });
    } catch (e) {
    }
  }

  private doExport(): void {
    this.vm.exportEvent(this.event)
      .then((ok: boolean) => {
        this.showToast(ok ? '已保存日历文件' : '已取消或保存失败');
      })
      .catch(() => {
        this.showToast('导出失败');
      });
  }

  /** 优先写入系统日历（提前 30 分钟提醒）；拒绝授权时回退为导出 ICS 文件 */
  private addToCalendar(): void {
    if (this.vm.calendarWriting) {
      return;
    }
    this.vm.addToCalendar(this.event)
      .then((res: CalendarWriteResult) => {
        if (res === CalendarWriteResult.OK) {
          this.showToast('已写入系统日历，开始前 30 分钟提醒');
        } else if (res === CalendarWriteResult.EXISTS) {
          this.showToast('已核实，该活动仍在系统日历中');
        } else if (res === CalendarWriteResult.BUSY) {
          this.showToast('日历操作进行中，请稍候');
        } else if (res === CalendarWriteResult.DENIED) {
          this.doExport();
        } else {
          this.showToast('写入日历失败，可尝试导出日历文件');
        }
      })
      .catch(() => {
        this.showToast('写入日历失败');
      });
  }

  private shareEvent(): void {
    const text = buildShareText(this.event);
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const record: systemShare.SharedRecord = {
        utd: uniformTypeDescriptor.UniformDataType.TEXT,
        content: text,
        title: this.event.title
      };
      const data = new systemShare.SharedData(record);
      const controller = new systemShare.ShareController(data);
      controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      }).catch(() => {
        this.copyShareText(text);
      });
    } catch (e) {
      this.copyShareText(text);
    }
  }

  private copyShareText(text: string): void {
    try {
      const pb = pasteboard.getSystemPasteboard();
      pb.setDataSync(pasteboard.createData(uniformTypeDescriptor.UniformDataType.PLAIN_TEXT, text));
      this.showToast('已复制活动信息，可粘贴分享');
    } catch (e) {
    }
  }

  private saveNote(): void {
    this.vm.setNote(this.event.id, this.noteDraft);
    this.showToast('备注已保存');
  }

  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .width(72)
      Text(value.length > 0 ? value : '以原文为准')
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
  }

  @Builder
  jobCard(job: JobInfo, index: number) {
    Column({ space: 8 }) {
      Row() {
        Text(job.title.length > 0 ? job.title : `岗位 ${index + 1}`)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
        if (job.headcount.length > 0) {
          Text(`${job.headcount}人`)
            .fontSize(11)
            .fontColor($r('app.color.accent'))
            .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            .backgroundColor($r('app.color.accent_soft'))
            .borderRadius(6)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (job.education.length > 0 || job.city.length > 0) {
        Text([job.education, job.city].filter((s: string) => s.length > 0).join(' · '))
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      if (job.majors.length > 0) {
        Text(job.majors)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .textAlign(TextAlign.Start)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
  }

  private isFav(): boolean {
    return this.vm.favoriteIds.indexOf(this.event.id) >= 0;
  }

  private inCalendar(): boolean {
    return this.vm.calWrittenIds.indexOf(this.event.id) >= 0;
  }

  /** 底部操作图标/文案：builder 内部读取 vm，保证状态即时刷新 */
  private actionIcon(kind: string): Resource {
    switch (kind) {
      case 'fav':
        return this.isFav() ? $r('sys.symbol.star_fill') : $r('sys.symbol.star');
      case 'cal':
        return this.inCalendar()
          ? $r('sys.symbol.calendar_badge_checkmark') : $r('sys.symbol.calendar_badge_plus');
      case 'share':
        return $r('sys.symbol.share');
      default:
        return $r('sys.symbol.doc_text');
    }
  }

  private actionLabel(kind: string): string {
    switch (kind) {
      case 'fav':
        return this.isFav() ? '已收藏' : '收藏';
      case 'cal':
        return this.vm.calendarWriting ? '处理中…' : this.inCalendar() ? '检查日历' : '加入日历';
      case 'share':
        return '分享';
      default:
        return '查看原文';
    }
  }

  private onAction(kind: string): void {
    switch (kind) {
      case 'fav':
        this.vm.toggleFavorite(this.event.id);
        break;
      case 'cal':
        this.addToCalendar();
        break;
      case 'share':
        this.shareEvent();
        break;
      default:
        this.openSource();
    }
  }

  @Builder
  bottomAction(kind: string) {
    Column({ space: 4 }) {
      SymbolGlyph(this.actionIcon(kind))
        .fontSize(22)
        .fontColor([this.isFav() && kind === 'fav' ? $r('app.color.accent') : $r('app.color.text_secondary')])
      Text(this.actionLabel(kind))
        .fontSize(11)
        .fontColor(this.isFav() && kind === 'fav' ? $r('app.color.accent') : $r('app.color.text_secondary'))
    }
    .justifyContent(FlexAlign.Center)
    .layoutWeight(1)
    .height('100%')
    .onClick(() => {
      this.onAction(kind);
    })
  }

  build() {
    NavDestination() {
      Column() {
        Scroll() {
          Column({ space: 14 }) {
            // 收藏活动变更提醒
            if (this.vm.changedFavoriteIds.indexOf(this.event.id) >= 0) {
              Row({ space: 6 }) {
                SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
                  .fontSize(14)
                  .fontColor([$r('app.color.danger_text')])
                Text('这场收藏活动的时间或地点有更新，请核对')
                  .fontSize(12)
                  .fontColor($r('app.color.danger_text'))
                  .layoutWeight(1)
                Text('知道了')
                  .fontSize(12)
                  .fontColor($r('app.color.accent'))
                  .padding({ left: 8 })
                  .onClick(() => {
                    this.vm.acknowledgeChange(this.event.id);
                  })
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor($r('app.color.danger_bg'))
              .borderRadius(10)
            }

            // 标题卡
            Column({ space: 10 }) {
              Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                Text(kindLabel(this.event.kind))
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(badgeTextColor(kindColor(this.event.kind)))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(softBadgeColor(kindColor(this.event.kind)))
                  .borderRadius(8)
                  .flexShrink(0)
                  .margin({ right: 6, bottom: 6 })
                ForEach(this.event.changes, (c: string) => {
                  Text(changeLabel(c))
                    .fontSize(11)
                    .fontColor($r('app.color.warning_text'))
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor($r('app.color.warning_bg'))
                    .borderRadius(6)
                    .flexShrink(0)
                    .margin({ right: 6, bottom: 6 })
                }, (c: string) => c)
                if (this.event.availability === 'missing') {
                  Text('已下架')
                    .fontSize(11)
                    .fontColor($r('app.color.neutral_text'))
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor($r('app.color.neutral_bg'))
                    .borderRadius(6)
                    .flexShrink(0)
                    .margin({ right: 6, bottom: 6 })
                }
                if (eventStatus(this.event) !== EventStatus.FUTURE) {
                  Text(statusLabel(eventStatus(this.event)))
                    .fontSize(11)
                    .fontColor(badgeTextColor(statusColor(eventStatus(this.event))))
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(softBadgeColor(statusColor(eventStatus(this.event))))
                    .borderRadius(6)
                    .flexShrink(0)
                    .margin({ right: 6, bottom: 6 })
                }
              }
              .width('100%')

              Text(this.event.title)
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.text_primary'))
                .width('100%')
                .textAlign(TextAlign.Start)
                .textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)

              if (this.event.company.length > 0) {
                Text(this.event.company)
                  .fontSize(14)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
              }
            }
            .width('100%')
            .padding(16)
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(14)

            // 时间地点
            Column() {
              this.infoRow('日期', formatDateLabel(this.event.date))
              this.infoRow('时间', timeRange(this.event))
              this.infoRow('校区', this.event.campus)
              this.infoRow('楼宇', this.event.building)
              this.infoRow('地点', this.event.venue)
            }
            .width('100%')
            .padding({ left: 16, right: 16 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(14)

            // 单位信息
            if (this.event.companyInfo.nature.length > 0 ||
              this.event.companyInfo.scale.length > 0 ||
              this.event.companyInfo.introduction.length > 0) {
              Column({ space: 8 }) {
                Text('单位信息')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text([this.event.companyInfo.nature, this.event.companyInfo.scale]
                  .filter((s: string) => s.length > 0).join(' · '))
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .width('100%')
                  .textAlign(TextAlign.Start)
                if (this.event.companyInfo.introduction.length > 0) {
                  Text(this.event.companyInfo.introduction)
                    .fontSize(13)
                    .fontColor($r('app.color.text_secondary'))
                    .lineHeight(19)
                    .width('100%')
                    .textAlign(TextAlign.Start)
                    .textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }

            if (this.event.participants.length > 0) {
              Column({ space: 12 }) {
                Text(`参会单位 · ${this.event.participants.length}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                ForEach(this.event.participants.slice(0, this.participantLimit), (item: ParticipantInfo) => {
                  Column({ space: 5 }) {
                    Text(item.name)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_primary'))
                      .width('100%')
                    if (item.standNo.length > 0 || item.positionCount.length > 0) {
                      Text([item.standNo.length > 0 ? `展位：${item.standNo}` : '',
                        item.positionCount.length > 0 ? `岗位：${item.positionCount}` : ''].filter((s: string) => s.length > 0).join(' · '))
                        .fontSize(12)
                        .fontColor($r('app.color.text_secondary'))
                        .width('100%')
                    }
                    if (item.description.length > 0) {
                      Text(item.description)
                        .fontSize(12)
                        .fontColor($r('app.color.text_secondary'))
                        .maxLines(3)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                  }
                  .width('100%')
                }, (item: ParticipantInfo, index: number) => item.name + '|' + item.standNo + '|' + index.toString())
                if (this.participantLimit < this.event.participants.length) {
                  Button(`显示更多（剩余 ${this.event.participants.length - this.participantLimit} 家）`)
                    .fontSize(13)
                    .fontColor($r('app.color.accent'))
                    .backgroundColor($r('app.color.accent_soft'))
                    .onClick(() => { this.participantLimit += 20; })
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }

            // 招聘岗位
            if (this.event.jobs.length > 0) {
              Column() {
                Text(`招聘岗位 · ${this.event.jobs.length}`)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .padding({ top: 14 })
                ForEach(this.event.jobs, (job: JobInfo, index: number) => {
                  Column() {
                    this.jobCard(job, index)
                    if (index < this.event.jobs.length - 1) {
                      Divider()
                        .color($r('app.color.divider'))
                        .strokeWidth(0.5)
                    }
                  }
                }, (job: JobInfo, index: number) => index.toString() + job.title)
              }
              .width('100%')
              .padding({ left: 16, right: 16, bottom: 4 })
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }

            // 详细描述
            if (this.event.description.length > 0) {
              Column({ space: 8 }) {
                Text('详细介绍')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                  .textAlign(TextAlign.Start)
                Text(this.event.description)
                  .fontSize(13)
                  .fontColor($r('app.color.text_secondary'))
                  .lineHeight(20)
                  .width('100%')
                  .textAlign(TextAlign.Start)
                  .textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }

            // 我的备注（仅收藏的活动）
            if (this.vm.favoriteIds.indexOf(this.event.id) >= 0) {
              Column({ space: 8 }) {
                Row() {
                  Text('我的备注')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_primary'))
                  Blank()
                  Text('保存')
                    .fontSize(13)
                    .fontColor($r('app.color.accent'))
                    .padding({ left: 10, right: 4, top: 4, bottom: 4 })
                    .onClick(() => {
                      this.saveNote();
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                TextArea({ placeholder: '记录注意事项：带几份简历、着装要求、笔试准备等',
                  text: $$this.noteDraft })
                  .fontSize(13)
                  .fontColor($r('app.color.text_primary'))
                  .placeholderColor($r('app.color.text_tertiary'))
                  .backgroundColor($r('app.color.page_bg'))
                  .borderRadius(10)
                  .height(84)
                  .width('100%')
              }
              .width('100%')
              .padding(16)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }

            Text('信息以学校就业网原文为准')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .padding({ top: 4, bottom: 20 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12 })
        }
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .layoutWeight(1)

        // 底部操作区
        Row() {
          this.bottomAction('fav')
          this.bottomAction('cal')
          this.bottomAction('share')
          this.bottomAction('open')
        }
        .width('100%')
        .height(64)
        .backgroundColor($r('app.color.card_bg'))
        .border({ width: { top: 0.5 }, color: $r('app.color.divider') })
      }
      .width('100%')
      .height('100%')
    }
    .title('活动详情')
    .backgroundColor($r('app.color.page_bg'))
  }
}
