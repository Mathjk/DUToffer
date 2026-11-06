/**
 * 桌面服务卡片（2x2）：今日场次 + 最近一场宣讲会。
 * 点击卡片打开应用。
 */
const cardStorage = new LocalStorage();

@Entry(cardStorage)
@Component
struct WidgetCard {
  @LocalStorageProp('todayCount') todayCount: number = 0;
  @LocalStorageProp('nextTitle') nextTitle: string = '打开应用获取日程';
  @LocalStorageProp('nextMeta') nextMeta: string = '';
  @LocalStorageProp('syncLabel') syncLabel: string = '打开应用刷新日程';

  build() {
    Column({ space: 8 }) {
      Row() {
        Text('DUToffer')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        SymbolGlyph($r('sys.symbol.calendar_badge_clock_fill'))
          .fontSize(20)
          .fontColor([$r('app.color.accent')])
      }
      .width('100%')

      Text(this.todayCount > 0 ? `今天 ${this.todayCount} 场` : '今天无活动')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.accent'))
        .width('100%')

      Blank()

      Text(this.nextTitle)
        .fontSize(12)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (this.nextMeta.length > 0) {
        Text(this.nextMeta)
          .fontSize(10)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      Text(this.syncLabel)
        .fontSize(10)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .backgroundColor($r('app.color.card_bg'))
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility'
      });
    })
  }
}
