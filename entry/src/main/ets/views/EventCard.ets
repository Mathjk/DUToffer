import { badgeTextColor, softBadgeColor } from '../utils/ColorUtil';
import { CareerEvent, changeLabel, kindColor, kindLabel } from '../model/EventModel';
import { EventListViewModel } from '../viewmodel/EventListViewModel';
import {
  EventStatus, eventStatus, formatDateLabel, statusColor, statusLabel, timeRange
} from '../utils/FormatUtil';

/**
 * 日程卡片：类型徽标+ 标题 + 单位 + 时间地点 + 收藏星标。
 * 收藏/变更/备注状态在组件内直接读 vm，保证状态变化即时刷新。
 */
@Component
export struct EventCard {
  @Prop event: CareerEvent = new CareerEvent();
  @Consume('vm') vm: EventListViewModel;
  onTap: (ev: CareerEvent) => void = () => {};
  onToggleFav: (ev: CareerEvent) => void = () => {};

  private status(): EventStatus {
    return eventStatus(this.event);
  }

  private isFav(): boolean {
    return this.vm.favoriteIds.indexOf(this.event.id) >= 0;
  }

  private changed(): boolean {
    return this.vm.changedFavoriteIds.indexOf(this.event.id) >= 0;
  }

  private note(): string {
    return this.vm.noteMap[this.event.id] ?? '';
  }

  @Builder
  metaItem(icon: Resource, text: string) {
    Row({ space: 4 }) {
      SymbolGlyph(icon)
        .fontSize(14)
        .fontColor([$r('app.color.text_tertiary')])
      Text(text)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(VerticalAlign.Center)
    .margin({ right: 12, top: 2 })
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        // 标签只使用收藏按钮之外的空间，窄栏中按内容自然换行。
        Flex({ wrap: FlexWrap.Wrap }) {
          Text(kindLabel(this.event.kind))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(badgeTextColor(kindColor(this.event.kind)))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(softBadgeColor(kindColor(this.event.kind)))
            .borderRadius(6)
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
          if (this.status() !== EventStatus.FUTURE) {
            Text(statusLabel(this.status()))
              .fontSize(11)
              .fontColor(badgeTextColor(statusColor(this.status())))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor(softBadgeColor(statusColor(this.status())))
              .borderRadius(6)
              .flexShrink(0)
              .margin({ right: 6, bottom: 6 })
          }
          if (this.changed()) {
            Text('有更新')
              .fontSize(11)
              .fontColor($r('app.color.danger_text'))
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .backgroundColor($r('app.color.danger_bg'))
              .borderRadius(6)
              .flexShrink(0)
              .margin({ right: 6, bottom: 6 })
          }
        }
        .layoutWeight(1)
        SymbolGlyph(this.isFav() ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
          .fontSize(20)
          .width(32)
          .height(32)
          .fontColor([this.isFav() ? $r('app.color.favorite') : $r('app.color.text_tertiary')])
          .onClick(() => {
            this.onToggleFav(this.event);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Text(this.event.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Start)

      if (this.event.company.length > 0) {
        Text(this.event.company)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      Flex({ wrap: FlexWrap.Wrap }) {
        this.metaItem($r('sys.symbol.calendar'), formatDateLabel(this.event.date))
        this.metaItem($r('sys.symbol.clock'), timeRange(this.event))
        if (this.event.venue.length > 0) {
          this.metaItem($r('sys.symbol.building'), this.event.venue)
        }
        if (this.event.campus.length > 0) {
          Text(this.event.campus)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor($r('app.color.badge_bg'))
            .borderRadius(4)
            .margin({ left: 4 })
        }
      }

      if (this.note().length > 0) {
        Row({ space: 4 }) {
          SymbolGlyph($r('sys.symbol.pencil_line'))
            .fontSize(12)
            .fontColor([$r('app.color.accent')])
          Text(this.note())
            .fontSize(12)
            .fontColor($r('app.color.accent'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 5, bottom: 5 })
        .backgroundColor($r('app.color.accent_soft'))
        .borderRadius(8)
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(14)
    .shadow({ radius: 8, color: '#0A000000', offsetY: 2 })
    .onClick(() => {
      this.onTap(this.event);
    })
  }
}
