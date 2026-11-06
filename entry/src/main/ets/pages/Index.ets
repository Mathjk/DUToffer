import { common } from '@kit.AbilityKit';
import { CareerEvent } from '../model/EventModel';
import { EventListViewModel } from '../viewmodel/EventListViewModel';
import { SchedulePage } from '../views/SchedulePage';
import { FavoritesPage } from '../views/FavoritesPage';
import { AboutPage } from '../views/AboutPage';
import { EventDetailPage } from '../views/EventDetailPage';

@Entry
@Component
struct Index {
  @Provide('pathStack') pathStack: NavPathStack = new NavPathStack();
  @Provide('vm') vm: EventListViewModel = new EventListViewModel();
  @State currentTab: number = 0;

  aboutToAppear(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.vm.init(ctx);
  }

  /** 回到前台时按冷却窗口刷新（默认 10 分钟内不重复采集） */
  onPageShow(): void {
    this.vm.refreshIfNeeded().catch(() => {});
  }

  @Builder
  navMap(name: string, param: Object) {
    if (name === 'detail') {
      EventDetailPage({ event: param as CareerEvent })
    }
  }

  @Builder
  tabBar(index: number, label: string, icon: Resource, iconOn: Resource) {
    Column({ space: 3 }) {
      SymbolGlyph(this.currentTab === index ? iconOn : icon)
        .fontSize(22)
        .fontColor([this.currentTab === index ? $r('app.color.accent') : $r('app.color.text_tertiary')])
      Text(label)
        .fontSize(10)
        .fontColor(this.currentTab === index ? $r('app.color.accent') : $r('app.color.text_tertiary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Navigation(this.pathStack) {
      Tabs({ barPosition: BarPosition.End }) {
        TabContent() {
          SchedulePage()
        }
        .tabBar(this.tabBar(0, '日程', $r('sys.symbol.calendar'), $r('sys.symbol.calendar_fill')))
        TabContent() {
          FavoritesPage()
        }
        .tabBar(this.tabBar(1, '收藏', $r('sys.symbol.star'), $r('sys.symbol.star_fill')))
        TabContent() {
          AboutPage()
        }
        .tabBar(this.tabBar(2, '我的', $r('sys.symbol.person'), $r('sys.symbol.person_fill')))
      }
      .scrollable(false)
      .barHeight(60)
      .barBackgroundColor($r('app.color.card_bg'))
      .onChange((index: number) => {
        this.currentTab = index;
      })
    }
    .navDestination(this.navMap)
    .hideTitleBar(true)
    .mode(NavigationMode.Auto)
  }
}
