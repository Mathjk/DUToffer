import { CareerEvent } from '../model/EventModel';
import { CalendarBatchResult, EventListViewModel } from '../viewmodel/EventListViewModel';
import { CalendarWriteResult } from '../utils/CalendarExportUtil';
import { EventCard } from './EventCard';

/**
 * 收藏页：已收藏活动列表 + 导出 ICS 文件。
 */
@Component
export struct FavoritesPage {
  @Consume('vm') vm: EventListViewModel;
  @Consume('pathStack') pathStack: NavPathStack;
  @State exporting: boolean = false;

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
    } catch (e) {
    }
  }

  /** 优先直接写入系统日历；用户拒绝授权时回退为导出 ICS 文件 */
  private doExport(): void {
    if (this.exporting || this.vm.calendarWriting || this.vm.favoriteEvents.length === 0) {
      return;
    }
    this.exporting = true;
    this.vm.addFavoritesToCalendar()
      .then((res: CalendarBatchResult) => {
        if (res.result === CalendarWriteResult.OK) {
          this.exporting = false;
          this.showToast(res.added > 0 ? `已写入${res.added} 场到系统日历` : '没有需要新添加的未结束活动');
          return;
        }
        if (res.result === CalendarWriteResult.DENIED) {
          this.vm.exportFavorites()
            .then((ok: boolean) => {
              this.exporting = false;
              this.showToast(ok ? '未授权日历，已导出日历文件' : '已取消或保存失败');
            })
            .catch(() => {
              this.exporting = false;
              this.showToast('导出失败');
            });
          return;
        }
        this.exporting = false;
        this.showToast(res.added > 0 ? `已添加 ${res.added} 场，其余未完成，请重试` : '写入日历失败，请稍后重试');
      })
      .catch(() => {
        this.exporting = false;
        this.showToast('写入日历失败');
      });
  }

  @Builder
  favCard(ev: CareerEvent) {
    Column({ space: 6 }) {
      EventCard({
        event: ev,
        onTap: (item: CareerEvent) => {
          this.pathStack.pushPath({ name: 'detail', param: item });
        },
        onToggleFav: (item: CareerEvent) => {
          this.vm.toggleFavorite(item.id);
        }
      })
      Row({ space: 8 }) {
        Text('导出日历')
          .fontSize(12)
          .fontColor($r('app.color.accent'))
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor($r('app.color.accent_soft'))
          .borderRadius(14)
          .onClick(() => {
            this.vm.exportEvent(ev).then((ok: boolean) => {
              this.showToast(ok ? '已保存日历文件' : '已取消或保存失败');
            });
          })
        Text('取消收藏')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(14)
          .onClick(() => {
            this.vm.toggleFavorite(ev.id);
          })
        Blank()
      }
      .width('100%')
      .padding({ left: 4 })
    }
    .width('100%')
  }

  @Builder
  emptyFav() {
    Column({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.star'))
        .fontSize(44)
        .fontColor([$r('app.color.text_tertiary')])
      Text('还没有收藏活动')
        .fontSize(15)
        .fontColor($r('app.color.text_primary'))
      Text('在日程卡片右上角点亮星标即可收藏')
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      // 标题 + 导出
      Row() {
        Column({ space: 2 }) {
          Text('我的收藏')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.vm.favoriteEvents.length > 0
            ? `${this.vm.favoriteEvents.length} 场活动 · 仅保存在本机`
            : '收藏仅保存在本机')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        if (this.vm.favoriteEvents.length > 0) {
          Row({ space: 4 }) {
            SymbolGlyph($r('sys.symbol.download'))
              .fontSize(14)
              .fontColor([Color.White])
            Text('加入日历')
              .fontSize(13)
              .fontColor(Color.White)
          }
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .backgroundColor($r('app.color.accent_fill'))
          .borderRadius(18)
          .onClick(() => {
            this.doExport();
          })
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 8, bottom: 12 })

      // 收藏活动变更提醒
      if (this.vm.changedFavoriteIds.length > 0) {
        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
            .fontSize(14)
            .fontColor([$r('app.color.danger_text')])
          Text(`${this.vm.changedFavoriteIds.length} 场收藏活动的时间或地点有更新，点开详情确认`)
            .fontSize(12)
            .fontColor($r('app.color.danger_text'))
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .margin({ left: 16, right: 16, bottom: 8 })
        .backgroundColor($r('app.color.danger_bg'))
        .borderRadius(10)
      }

      Stack() {
        if (this.vm.favoriteEvents.length === 0) {
          this.emptyFav()
        } else {
          List() {
            ForEach(this.vm.favoriteEvents, (ev: CareerEvent) => {
              ListItem() {
                this.favCard(ev)
              }
              .padding({ left: 16, right: 16, bottom: 12 })
            }, (ev: CareerEvent) => ev.id + '@' + this.vm.dataRev)
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
