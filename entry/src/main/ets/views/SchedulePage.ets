import { CareerEvent, EventKind, kindLabel } from '../model/EventModel';
import { DateChip, EventGroup, EventListViewModel, LoadState, RefreshResult } from '../viewmodel/EventListViewModel';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  MonthDay, formatDateLabel, formatMonthDay, formatSyncTime, monthDays, monthKey, todayBeijing,
  weekdayOf
} from '../utils/FormatUtil';
import { EventCard } from './EventCard';

class SheetOption {
  label: string = '';
  value: string = '';
}

const WEEKDAY_HEADS: string[] = ['日', '一', '二', '三', '四', '五', '六'];
/** 刷新头兜底复位时间：大于 ViewModel 的 150s 刷新预算，仅用于极端情况下防止一直转圈 */
const REFRESH_WATCHDOG_MS = 170 * 1000;
const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'CareerEvent';

/**
 * 日程页：PDFer 风格的文档列表式布局。
 * 顶部标题 + 圆角搜索框 + 日期条 + 筛选 chips + 按日期分组的卡片列表。
 */
@Component
export struct SchedulePage {
  @Consume('vm') vm: EventListViewModel;
  @Consume('pathStack') pathStack: NavPathStack;
  @State @Watch('onRefreshingStateChanged') refreshing: boolean = false;
  @State showSheet: boolean = false;
  @State sheetKind: string = '';
  @State sheetProvince: string = '';
  @State calYear: number = 0;
  @State calMonth: number = 0;
  @State showPast: boolean = false;
  private dateScroller: Scroller = new Scroller();
  private didInitScroll: boolean = false;
  private refreshWatchdog: number = -1;

  /** 刷新头进入刷新态后启动兜底计时，超过预算仍未收起就强制复位 */
  onRefreshingStateChanged(): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'refreshing changed -> %{public}s', this.refreshing.toString());
    if (this.refreshWatchdog >= 0) {
      clearTimeout(this.refreshWatchdog);
      this.refreshWatchdog = -1;
    }
    if (!this.refreshing) {
      return;
    }
    this.refreshWatchdog = setTimeout(() => {
      this.refreshWatchdog = -1;
      if (this.refreshing) {
        this.refreshing = false;
      }
    }, REFRESH_WATCHDOG_MS);
  }

  aboutToDisappear(): void {
    if (this.refreshWatchdog >= 0) {
      clearTimeout(this.refreshWatchdog);
      this.refreshWatchdog = -1;
    }
  }

  /** 分组 key 含成员 id 序列，保证组内活动变化时重建分组 */
  private groupKey(group: EventGroup): string {
    const ids: string[] = group.items.map((ev: CareerEvent) => ev.id);
    return group.date + '|' + ids.join(',') + '@' + this.vm.dataRev.toString();
  }

  private openSheet(kind: string): void {
    this.sheetKind = kind;
    this.sheetProvince = '';
    if (kind === 'city' && this.vm.cityFilter.length > 0) {
      const prov = this.vm.provinceOfCity(this.vm.cityFilter);
      // 直辖项（全国/直辖市）不钻进单行二级页
      this.sheetProvince = prov !== this.vm.cityFilter ? prov : '';
    }
    this.showSheet = true;
  }

  /**
   * 手动刷新（右上角按钮）。不复用 Refresh 组件的 refreshing 状态：
   * 由外部把 refreshing 置 true 会让 Refresh 再次进入刷新态并回调 onRefreshing，
   * 与本次刷新叠加后刷新头状态会错乱甚至一直转圈。
   */
  private manualRefresh(): void {
    if (this.vm.isRefreshing) {
      return;
    }
    this.vm.refresh()
      .then((result: RefreshResult) => {
        this.showRefreshResult(result);
      })
      .catch(() => {
        this.showRefreshResult(RefreshResult.FAILED);
      });
  }

  private showRefreshResult(result: RefreshResult): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: this.vm.refreshMessage(result), duration: 1800 });
    } catch (e) {
      // 页面提示失败不影响同步结果与加载状态复位。
    }
  }

  private openCalendar(): void {
    const today = todayBeijing();
    const parts = today.split('-');
    this.calYear = Number(parts[0]);
    this.calMonth = Number(parts[1]);
    if (this.vm.selectedDate.length >= 7) {
      this.calYear = Number(this.vm.selectedDate.substring(0, 4));
      this.calMonth = Number(this.vm.selectedDate.substring(5, 7));
    }
    this.sheetKind = 'calendar';
    this.showSheet = true;
  }

  private shiftMonth(delta: number): void {
    let m = this.calMonth + delta;
    let y = this.calYear;
    if (m < 1) {
      m = 12;
      y -= 1;
    } else if (m > 12) {
      m = 1;
      y += 1;
    }
    this.calYear = y;
    this.calMonth = m;
  }

  private sheetTitle(): string {
    switch (this.sheetKind) {
      case 'campus':
        return '选择校区';
      case 'building':
        return '选择地点';
      case 'edu':
        return '学历要求';
      case 'nature':
        return '单位性质';
      case 'city':
        return '工作城市';
      default:
        return '活动类型';
    }
  }

  private sheetOptions(): SheetOption[] {
    const options: SheetOption[] = [];
    if (this.sheetKind === 'kind') {
      const all: SheetOption = { label: '全部类型', value: EventKind.ALL };
      options.push(all);
      const kinds: string[] = [EventKind.TALK, EventKind.GROUP, EventKind.FAIR, EventKind.OTHER];
      kinds.forEach((k: string) => {
        const o: SheetOption = { label: kindLabel(k), value: k };
        options.push(o);
      });
      return options;
    }
    let allLabel = '全部地点';
    let values: string[] = this.vm.buildingOptions;
    if (this.sheetKind === 'campus') {
      allLabel = '全部校区';
      values = this.vm.campusOptions;
    } else if (this.sheetKind === 'edu') {
      allLabel = '不限学历';
      values = this.vm.eduOptions;
    } else if (this.sheetKind === 'nature') {
      allLabel = '不限性质';
      values = this.vm.natureOptions;
    } else if (this.sheetKind === 'city') {
      allLabel = '不限城市';
      values = this.vm.cityOptions;
    }
    const all: SheetOption = { label: allLabel, value: '' };
    options.push(all);
    values.forEach((v: string) => {
      const o: SheetOption = { label: v, value: v };
      options.push(o);
    });
    return options;
  }

  private currentValue(): string {
    switch (this.sheetKind) {
      case 'kind':
        return this.vm.kindFilter;
      case 'campus':
        return this.vm.campusFilter;
      case 'edu':
        return this.vm.eduFilter;
      case 'nature':
        return this.vm.natureFilter;
      case 'city':
        return this.vm.cityFilter;
      default:
        return this.vm.buildingFilter;
    }
  }

  private selectOption(value: string): void {
    switch (this.sheetKind) {
      case 'kind':
        this.vm.kindFilter = value;
        break;
      case 'campus':
        this.vm.campusFilter = value;
        break;
      case 'edu':
        this.vm.eduFilter = value;
        break;
      case 'nature':
        this.vm.natureFilter = value;
        break;
      case 'city':
        this.vm.cityFilter = value;
        break;
      default:
        this.vm.buildingFilter = value;
    }
    this.showSheet = false;
  }

  @Builder
  sheetContent() {
    if (this.sheetKind === 'calendar') {
      this.calendarSheet()
    } else if (this.sheetKind === 'city') {
      this.citySheet()
    } else {
      this.filterSheet()
    }
  }

  /** 省份是否可直接选中（直辖市/全国等单城市组） */
  private provDirectSelect(prov: string): boolean {
    const cities = this.vm.citiesOfProvince(prov);
    return cities.length === 1 && cities[0] === prov;
  }

  /** 城市两级选择面板：省份列表 → 城市列表 */
  @Builder
  citySheet() {
    Column() {
      Row() {
        Row({ space: 2 }) {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(15)
            .fontColor([$r('app.color.accent')])
          Text('省份')
            .fontSize(13)
            .fontColor($r('app.color.accent'))
        }
        .width(64)
        .opacity(this.sheetProvince.length > 0 ? 1 : 0)
        .onClick(() => {
          if (this.sheetProvince.length > 0) {
            this.sheetProvince = '';
          }
        })
        Text(this.sheetProvince.length > 0 ? this.sheetProvince : '工作城市')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Row().width(64)
      }
      .width('100%')
      .margin({ top: 8, bottom: 12 })

      List() {
        if (this.sheetProvince.length === 0) {
          ListItem() {
            Row() {
              Text('不限城市')
                .fontSize(15)
                .fontColor(this.vm.cityFilter.length === 0
                  ? $r('app.color.accent') : $r('app.color.text_primary'))
              Blank()
              if (this.vm.cityFilter.length === 0) {
                SymbolGlyph($r('sys.symbol.checkmark'))
                  .fontSize(18)
                  .fontColor([$r('app.color.accent')])
              }
            }
            .width('100%')
            .padding({ left: 4, right: 4, top: 14, bottom: 14 })
          }
          .onClick(() => {
            this.vm.cityFilter = '';
            this.showSheet = false;
          })
          if (this.vm.hasNationwide) {
            ListItem() {
              Row() {
                Text('全国')
                  .fontSize(15)
                  .fontColor(this.vm.cityFilter === '全国'
                    ? $r('app.color.accent') : $r('app.color.text_primary'))
                Blank()
                if (this.vm.cityFilter === '全国') {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(18)
                    .fontColor([$r('app.color.accent')])
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 14, bottom: 14 })
            }
            .onClick(() => {
              this.vm.cityFilter = '全国';
              this.showSheet = false;
            })
          }
          ForEach(this.vm.provinceOptions, (prov: string) => {
            ListItem() {
              Row() {
                Text(prov)
                  .fontSize(15)
                  .fontColor(prov === this.vm.cityFilter
                    ? $r('app.color.accent') : $r('app.color.text_primary'))
                Blank()
                if (this.provDirectSelect(prov)) {
                  if (prov === this.vm.cityFilter) {
                    SymbolGlyph($r('sys.symbol.checkmark'))
                      .fontSize(18)
                      .fontColor([$r('app.color.accent')])
                  }
                } else {
                  Text(`${this.vm.citiesOfProvince(prov).length}个`)
                    .fontSize(12)
                    .fontColor($r('app.color.text_tertiary'))
                  SymbolGlyph($r('sys.symbol.chevron_right'))
                    .fontSize(14)
                    .fontColor([$r('app.color.text_tertiary')])
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 14, bottom: 14 })
            }
            .onClick(() => {
              if (this.provDirectSelect(prov)) {
                this.vm.cityFilter = prov;
                this.showSheet = false;
              } else {
                this.sheetProvince = prov;
              }
            })
          }, (prov: string) => prov)
        } else {
          ForEach(this.vm.citiesOfProvince(this.sheetProvince), (city: string) => {
            ListItem() {
              Row() {
                Text(city)
                  .fontSize(15)
                  .fontColor(city === this.vm.cityFilter
                    ? $r('app.color.accent') : $r('app.color.text_primary'))
                Blank()
                if (city === this.vm.cityFilter) {
                  SymbolGlyph($r('sys.symbol.checkmark'))
                    .fontSize(18)
                    .fontColor([$r('app.color.accent')])
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 14, bottom: 14 })
            }
            .onClick(() => {
              this.vm.cityFilter = city;
              this.showSheet = false;
            })
          }, (city: string) => city)
        }
      }
      .width('100%')
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  @Builder
  calendarSheet() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_left'))
          .fontSize(18)
          .fontColor([$r('app.color.text_secondary')])
          .padding(8)
          .onClick(() => {
            this.shiftMonth(-1);
          })
        Text(`${this.calYear}年${this.calMonth}月`)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        if (this.vm.selectedDate.length > 0) {
          Text('清除日期')
            .fontSize(12)
            .fontColor($r('app.color.accent'))
            .padding(8)
            .onClick(() => {
              this.vm.selectedDate = '';
              this.showSheet = false;
            })
        }
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(18)
          .fontColor([$r('app.color.text_secondary')])
          .padding(8)
          .onClick(() => {
            this.shiftMonth(1);
          })
      }
      .width('100%')
      .margin({ bottom: 10 })

      Row() {
        ForEach(WEEKDAY_HEADS, (w: string) => {
          Text(w)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
        }, (w: string) => w)
      }
      .width('100%')
      .margin({ bottom: 6 })

      Grid() {
        ForEach(monthDays(this.calYear, this.calMonth), (cell: MonthDay) => {
          GridItem() {
            Column({ space: 2 }) {
              Text(cell.inMonth ? cell.day.toString() : '')
                .fontSize(13)
                .fontColor(this.calDayColor(cell))
              Text(this.calCountText(cell))
                .fontSize(8)
                .fontColor(this.vm.selectedDate === cell.date ? $r('app.color.accent') : $r('app.color.text_tertiary'))
            }
            .width('100%')
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.calCellBg(cell))
            .border({ width: 1, color: cell.inMonth && this.vm.selectedDate === cell.date
              ? $r('app.color.accent') : Color.Transparent })
            .borderRadius(10)
            .onClick(() => {
              if (!cell.inMonth) {
                return;
              }
              this.vm.selectedDate = this.vm.selectedDate === cell.date ? '' : cell.date;
              this.showSheet = false;
            })
          }
        }, (cell: MonthDay, index: number) => index.toString() + cell.date)
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .columnsGap(4)
      .rowsGap(4)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  private calCellBg(cell: MonthDay): ResourceColor {
    if (!cell.inMonth) {
      return Color.Transparent;
    }
    if (this.vm.selectedDate === cell.date) {
      return $r('app.color.accent_soft');
    }
    if (cell.date === todayBeijing()) {
      return $r('app.color.accent_soft');
    }
    return Color.Transparent;
  }

  private calDayColor(cell: MonthDay): ResourceColor {
    if (!cell.inMonth) {
      return Color.Transparent;
    }
    if (this.vm.selectedDate === cell.date) {
      return $r('app.color.accent');
    }
    if (cell.date === todayBeijing()) {
      return $r('app.color.accent');
    }
    return $r('app.color.text_primary');
  }

  private calCountText(cell: MonthDay): string {
    if (!cell.inMonth) {
      return '';
    }
    const count = this.vm.dateCounts.get(cell.date) ?? 0;
    return count > 0 ? `${count}场` : '';
  }

  @Builder
  filterSheet() {
    Column() {
      Text(this.sheetTitle())
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 8, bottom: 12 })
      List() {
        ForEach(this.sheetOptions(), (opt: SheetOption) => {
          ListItem() {
            Row() {
              Text(opt.label)
                .fontSize(15)
                .fontColor(opt.value === this.currentValue()
                  ? $r('app.color.accent') : $r('app.color.text_primary'))
              Blank()
              if (opt.value === this.currentValue()) {
                SymbolGlyph($r('sys.symbol.checkmark'))
                  .fontSize(18)
                  .fontColor([$r('app.color.accent')])
              }
            }
            .width('100%')
            .padding({ left: 4, right: 4, top: 14, bottom: 14 })
          }
          .onClick(() => {
            this.selectOption(opt.value);
          })
        }, (opt: SheetOption) => opt.label + opt.value)
      }
      .width('100%')
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20 })
  }

  /** 筛选 chip 显示文案：在 builder 内部读取 vm 以获得状态跟踪 */
  private chipLabel(kind: string): string {
    switch (kind) {
      case 'kind':
        return this.vm.kindFilter === EventKind.ALL ? '类型' : kindLabel(this.vm.kindFilter);
      case 'campus':
        return this.vm.campusFilter.length > 0 ? this.vm.campusFilter : '校区';
      case 'building':
        return this.vm.buildingFilter.length > 0 ? this.vm.buildingFilter : '地点';
      case 'edu':
        return this.vm.eduFilter.length > 0 ? this.vm.eduFilter : '学历';
      case 'nature':
        return this.vm.natureFilter.length > 0 ? this.vm.natureFilter : '性质';
      default:
        return this.vm.cityFilter.length > 0 ? this.vm.cityFilter : '城市';
    }
  }

  private chipActive(kind: string): boolean {
    switch (kind) {
      case 'kind':
        return this.vm.kindFilter !== EventKind.ALL;
      case 'campus':
        return this.vm.campusFilter.length > 0;
      case 'building':
        return this.vm.buildingFilter.length > 0;
      case 'edu':
        return this.vm.eduFilter.length > 0;
      case 'nature':
        return this.vm.natureFilter.length > 0;
      default:
        return this.vm.cityFilter.length > 0;
    }
  }

  @Builder
  filterChip(kind: string) {
    Row({ space: 3 }) {
      Text(this.chipLabel(kind))
        .fontSize(12)
        .fontColor(this.chipActive(kind) ? $r('app.color.accent') : $r('app.color.text_secondary'))
        .maxLines(1)
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(10)
        .fontColor([this.chipActive(kind) ? $r('app.color.accent') : $r('app.color.text_tertiary')])
    }
    .padding({ left: 12, right: 10, top: 7, bottom: 7 })
    .backgroundColor(this.chipActive(kind) ? $r('app.color.accent_soft') : $r('app.color.card_bg'))
    .borderRadius(16)
    .onClick(() => {
      this.openSheet(kind);
    })
  }

  @Builder
  dateChip(chip: DateChip) {
    Column({ space: 2 }) {
      Text(chip.weekday)
        .fontSize(10)
        .fontColor(this.chipWeekdayColor(chip))
      Text(chip.monthDay)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.chipTextColor(chip))
      Text(chip.count > 0 ? `${chip.count}场` : ' ')
        .fontSize(9)
        .fontColor(this.chipTextColor(chip))
    }
    .width(52)
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(this.chipBg(chip))
    .border({ width: 1, color: this.vm.selectedDate === chip.date ? $r('app.color.accent') : Color.Transparent })
    .borderRadius(10)
    .onClick(() => {
      this.vm.selectedDate = this.vm.selectedDate === chip.date ? '' : chip.date;
    })
  }

  private chipBg(chip: DateChip): ResourceColor {
    if (this.vm.selectedDate === chip.date) {
      return $r('app.color.accent_soft');
    }
    return $r('app.color.card_bg');
  }

  private chipTextColor(chip: DateChip): ResourceColor {
    if (this.vm.selectedDate === chip.date) {
      return $r('app.color.accent');
    }
    if (chip.count === 0) {
      return $r('app.color.text_tertiary');
    }
    return $r('app.color.text_primary');
  }

  private chipWeekdayColor(chip: DateChip): ResourceColor {
    if (this.vm.selectedDate === chip.date) {
      return $r('app.color.accent');
    }
    if (chip.isToday) {
      return $r('app.color.accent');
    }
    return $r('app.color.text_tertiary');
  }

  @Builder
  groupHeader(group: EventGroup) {
    Row({ space: 6 }) {
      Text(group.date === '日期待定' ? '日期待定' : formatDateLabel(group.date))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
      Text(`${group.items.length}场`)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
      Blank()
      if (group.date === todayBeijing()) {
        Text('今天')
          .fontSize(11)
          .fontColor($r('app.color.accent'))
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.accent_soft'))
          .borderRadius(8)
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 4, bottom: 8 })
    .backgroundColor($r('app.color.page_bg'))
  }

  @Builder
  statusBanner() {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.info_circle'))
        .fontSize(14)
        .fontColor([$r('app.color.warning_text')])
      Text(this.vm.isOffline
        ? '暂时无法更新，当前显示本地数据'
        : (this.vm.isPartial ? `活动列表已更新，${this.vm.partialDetailCount} 场详情暂未更新`
          : '数据超过26小时未更新，可能不是最新'))
        .fontSize(12)
        .fontColor($r('app.color.warning_text'))
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .margin({ left: 16, right: 16, bottom: 8 })
    .backgroundColor($r('app.color.warning_bg'))
    .borderRadius(10)
  }

  @Builder
  emptyContent() {
    Column({ space: 12 }) {
      if (this.vm.loadState === LoadState.LOADING) {
        LoadingProgress()
          .width(36)
          .height(36)
          .color($r('app.color.accent'))
        Text('正在读取最新日程…')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
      } else if (this.vm.loadState === LoadState.ERROR) {
        SymbolGlyph($r('sys.symbol.wifi_slash'))
          .fontSize(40)
          .fontColor([$r('app.color.text_tertiary')])
        Text(this.vm.errorMessage)
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
        Button('重新加载')
          .fontSize(14)
          .height(36)
          .padding({ left: 24, right: 24 })
          .onClick(() => {
            this.vm.refresh();
          })
      } else {
        SymbolGlyph($r('sys.symbol.calendar'))
          .fontSize(40)
          .fontColor([$r('app.color.text_tertiary')])
        Text('没有符合条件的活动')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
        if (this.vm.hasActiveFilter() || this.vm.keyword.length > 0) {
          Text('重置筛选条件')
            .fontSize(13)
            .fontColor($r('app.color.accent'))
            .onClick(() => {
              this.vm.keyword = '';
              this.vm.resetFilters();
            })
        }
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 列表内顶部控制区：日期条 + 筛选 chips + 过期横幅（随列表滚动，下拉即可刷新） */
  @Builder
  topControls() {
    Column({ space: 8 }) {
      // 日期条：更早(收起过去) + 全部 + [过去日期] + 今天及以后
      Scroll(this.dateScroller) {
        Row({ space: 8 }) {
          if (this.vm.pastChips.length > 0) {
            Column({ space: 2 }) {
              Text('更早')
                .fontSize(10)
                .fontColor(this.showPast ? $r('app.color.accent') : $r('app.color.text_tertiary'))
              Text(`${this.vm.pastChips.length}天`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.showPast ? $r('app.color.accent') : $r('app.color.text_primary'))
              Text(' ')
                .fontSize(9)
            }
            .width(52)
            .padding({ top: 6, bottom: 6 })
            .backgroundColor(this.showPast ? $r('app.color.accent_soft') : $r('app.color.card_bg'))
            .border({ width: 1, color: this.showPast ? $r('app.color.accent') : Color.Transparent })
            .borderRadius(10)
            .onClick(() => {
              this.showPast = !this.showPast;
              if (this.showPast) {
                this.dateScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: true });
              }
            })
          }
          Column({ space: 2 }) {
            Text('全部')
              .fontSize(10)
              .fontColor(this.vm.selectedDate === '' ? $r('app.color.accent') : $r('app.color.text_tertiary'))
            Text('日程')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.vm.selectedDate === '' ? $r('app.color.accent') : $r('app.color.text_primary'))
            Text(' ')
              .fontSize(9)
          }
          .width(52)
          .padding({ top: 6, bottom: 6 })
          .backgroundColor(this.vm.selectedDate === '' ? $r('app.color.accent_soft') : $r('app.color.card_bg'))
          .border({ width: 1, color: this.vm.selectedDate === '' ? $r('app.color.accent') : Color.Transparent })
          .borderRadius(10)
          .onClick(() => {
            this.vm.selectedDate = '';
          })
          if (this.showPast) {
            ForEach(this.vm.pastChips, (chip: DateChip) => {
              this.dateChip(chip)
            }, (chip: DateChip) => chip.date + '|' + chip.count)
          }
          ForEach(this.vm.dateChips, (chip: DateChip) => {
            this.dateChip(chip)
          }, (chip: DateChip) => chip.date + '|' + chip.count + '|' + (chip.isToday ? '1' : '0'))
        }
        .padding({ left: 16, right: 16 })
        .onAreaChange(() => {
          if (!this.didInitScroll) {
            this.didInitScroll = true;
            this.scrollToTodayChip();
          }
        })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')

      // 筛选 chips（横向滚动容纳更多维度）
      Scroll() {
        Row({ space: 8 }) {
          this.filterChip('kind')
          this.filterChip('campus')
          this.filterChip('building')
          this.filterChip('edu')
          this.filterChip('nature')
          this.filterChip('city')
          if (this.vm.hasActiveFilter()) {
            Text('重置')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .padding({ left: 10, right: 10, top: 7, bottom: 7 })
              .onClick(() => {
                this.vm.resetFilters();
              })
          }
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')

      if (this.vm.isOffline || this.vm.isStale || this.vm.isPartial) {
        this.statusBanner()
      }
    }
    .width('100%')
    .padding({ bottom: 8 })
  }

  /** 把日期条滚到「今天」的位置 */
  private scrollToTodayChip(): void {
    const prefix = (this.vm.pastChips.length > 0 ? 1 : 0)
      + 1
      + (this.showPast ? this.vm.pastChips.length : 0);
    this.dateScroller.scrollTo({ xOffset: prefix * 60, yOffset: 0 });
  }

  @Builder
  emptyListHint() {
    Column({ space: 10 }) {
      Text('没有符合条件的活动')
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
      if (this.vm.hasActiveFilter() || this.vm.keyword.length > 0) {
        Text('重置筛选条件')
          .fontSize(13)
          .fontColor($r('app.color.accent'))
          .onClick(() => {
            this.vm.keyword = '';
            this.vm.resetFilters();
          })
      }
    }
    .width('100%')
    .padding({ top: 60 })
  }

  @Builder
  eventList() {
    Refresh({ refreshing: $$this.refreshing }) {
      List() {
        ListItem() {
          this.topControls()
        }
        if (this.vm.filteredGroups.length === 0) {
          ListItem() {
            this.emptyListHint()
          }
        }
        ForEach(this.vm.filteredGroups, (group: EventGroup) => {
          ListItemGroup({ header: this.groupHeader(group) }) {
            ForEach(group.items, (ev: CareerEvent) => {
              ListItem() {
                EventCard({
                  event: ev,
                  onTap: (item: CareerEvent) => {
                    this.pathStack.pushPath({ name: 'detail', param: item });
                  },
                  onToggleFav: (item: CareerEvent) => {
                    this.vm.toggleFavorite(item.id);
                  }
                })
              }
              .padding({ left: 16, right: 16, bottom: 10 })
            }, (ev: CareerEvent) => ev.id + '@' + this.vm.dataRev)
          }
        }, (group: EventGroup) => this.groupKey(group))
      }
      .width('100%')
      .height('100%')
      .sticky(StickyStyle.Header)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .onStateChange((state: RefreshStatus) => {
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Refresh onStateChange state=%{public}d refreshing=%{public}s',
        state, this.refreshing.toString());
    })
    .onRefreshing(() => {
      this.vm.refresh()
        .then((result: RefreshResult) => { this.showRefreshResult(result); })
        .catch(() => {
          this.showRefreshResult(RefreshResult.FAILED);
        })
        .finally(() => {
          this.refreshing = false;
        });
    })
  }

  build() {
    Column() {
      // 顶部标题区
      Row() {
        Column({ space: 2 }) {
          Text('DUToffer')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          Text(this.vm.lastSuccessAt.length > 0
            ? `数据来自大工就业网 · 更新于 ${formatSyncTime(this.vm.lastSuccessAt)}`
            : '数据来自大工就业网 · 打开应用刷新')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        SymbolGlyph($r('sys.symbol.calendar'))
          .fontSize(20)
          .fontColor([$r('app.color.text_secondary')])
          .padding(6)
          .onClick(() => {
            this.openCalendar();
          })
        if (this.vm.isRefreshing) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color($r('app.color.text_secondary'))
        } else {
          SymbolGlyph($r('sys.symbol.arrow_clockwise'))
            .fontSize(20)
            .fontColor([$r('app.color.text_secondary')])
            .padding(6)
            .onClick(() => {
              this.manualRefresh();
            })
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 8, bottom: 10 })

      // 搜索框
      Row() {
        Search({ placeholder: '搜索企业、岗位、专业或城市' })
          .height(38)
          .width('100%')
          .fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_secondary'))
          .searchIcon({ color: $r('app.color.text_secondary') })
          .cancelButton({ style: CancelButtonStyle.INPUT, icon: { color: $r('app.color.text_secondary') } })
          .caretStyle({ color: $r('app.color.accent') })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(19)
          .onChange((value: string) => {
            this.vm.keyword = value;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 10 })

      // 列表区（日期条、筛选、横幅均在列表内，整页下拉可刷新）
      Stack() {
        if (this.vm.events.length === 0) {
          this.emptyContent()
        } else {
          this.eventList()
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
    .bindSheet($$this.showSheet, this.sheetContent(), {
      detents: [SheetSize.MEDIUM],
      preferType: SheetType.BOTTOM,
      dragBar: true,
      backgroundColor: $r('app.color.card_bg')
    })
  }
}
