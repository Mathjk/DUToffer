/**
 * 日期/文本格式化工具。时间统一按 Asia/Shanghai（UTC+8，无夏令时）处理。
 */
import { CareerEvent } from '../model/EventModel';

const WEEKDAYS: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
const BEIJING_OFFSET_MS = 8 * 60 * 60 * 1000;

/** 以北京时间为准的今天，格式 YYYY-MM-DD */
export function todayBeijing(): string {
  return toBeijingDate(new Date());
}

export function toBeijingDate(d: Date): string {
  const bj = new Date(d.getTime() + BEIJING_OFFSET_MS);
  const m = (bj.getUTCMonth() + 1).toString().padStart(2, '0');
  const day = bj.getUTCDate().toString().padStart(2, '0');
  return `${bj.getUTCFullYear()}-${m}-${day}`;
}

export function weekdayOf(dateStr: string): string {
  const parts = dateStr.split('-');
  if (parts.length !== 3) {
    return '';
  }
  const d = new Date(Date.UTC(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])));
  return WEEKDAYS[d.getUTCDay()];
}

/** "2026-09-13" → "9月13日" */
export function formatMonthDay(dateStr: string): string {
  const parts = dateStr.split('-');
  if (parts.length !== 3) {
    return dateStr;
  }
  return `${Number(parts[1])}月${Number(parts[2])}日`;
}

/** "2026-09-13" → "9月13日 周六" */
export function formatDateLabel(dateStr: string): string {
  const wd = weekdayOf(dateStr);
  return wd.length > 0 ? `${formatMonthDay(dateStr)} ${wd}` : formatMonthDay(dateStr);
}

/** ISO "2026-09-13T10:00:00+08:00" → "10:00" */
export function shortTime(iso: string): string {
  return iso.length >= 16 ? iso.substring(11, 16) : '';
}

export function timeRange(ev: CareerEvent): string {
  const s = shortTime(ev.startAt);
  const e = shortTime(ev.endAt);
  if (s.length === 0) {
    return '';
  }
  return e.length > 0 ? `${s} - ${e}` : s;
}

/** ISO 时间 → "9月18日 20:29" 这类简短本地显示 */
export function formatSyncTime(iso: string): string {
  if (iso.length < 16) {
    return iso;
  }
  const d = new Date(iso);
  if (isNaN(d.getTime())) {
    return iso;
  }
  const bj = new Date(d.getTime() + BEIJING_OFFSET_MS);
  const m = bj.getUTCMonth() + 1;
  const day = bj.getUTCDate();
  const hh = bj.getUTCHours().toString().padStart(2, '0');
  const mm = bj.getUTCMinutes().toString().padStart(2, '0');
  return `${m}月${day}日 ${hh}:${mm}`;
}

/** 数据快照距现在的小时数（北京时间口径，仅用于过期提示） */
export function hoursSince(iso: string): number {
  const t = new Date(iso).getTime();
  if (isNaN(t)) {
    return 0;
  }
  return (Date.now() - t) / (1000 * 60 * 60);
}

export function isPastEvent(ev: CareerEvent): boolean {
  const end = ev.endAt.length > 0 ? ev.endAt : ev.startAt;
  const t = new Date(end).getTime();
  return !isNaN(t) && t < Date.now();
}

export function isFutureEvent(ev: CareerEvent): boolean {
  if (ev.availability === 'missing') {
    return false;
  }
  const t = new Date(ev.startAt).getTime();
  return !isNaN(t) && t >= Date.now();
}

export function addDays(dateStr: string, days: number): string {
  const parts = dateStr.split('-');
  if (parts.length !== 3) {
    return dateStr;
  }
  const d = new Date(Date.UTC(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2])));
  d.setUTCDate(d.getUTCDate() + days);
  const m = (d.getUTCMonth() + 1).toString().padStart(2, '0');
  const day = d.getUTCDate().toString().padStart(2, '0');
  return `${d.getUTCFullYear()}-${m}-${day}`;
}

/** 活动进行状态 */
export enum EventStatus {
  ENDED = 'ended',
  LIVE = 'live',
  SOON = 'soon',
  FUTURE = 'future'
}

const SOON_WINDOW_MS = 60 * 60 * 1000;

export function eventStatus(ev: CareerEvent): EventStatus {
  const now = Date.now();
  const start = new Date(ev.startAt).getTime();
  const end = new Date(ev.endAt.length > 0 ? ev.endAt : ev.startAt).getTime();
  if (!isNaN(end) && end < now) {
    return EventStatus.ENDED;
  }
  if (!isNaN(start) && start <= now) {
    return EventStatus.LIVE;
  }
  if (!isNaN(start) && start - now <= SOON_WINDOW_MS) {
    return EventStatus.SOON;
  }
  return EventStatus.FUTURE;
}

export function statusLabel(status: EventStatus): string {
  switch (status) {
    case EventStatus.LIVE:
      return '进行中';
    case EventStatus.SOON:
      return '即将开始';
    case EventStatus.ENDED:
      return '已结束';
    default:
      return '';
  }
}

export function statusColor(status: EventStatus): string {
  switch (status) {
    case EventStatus.LIVE:
      return '#177245';
    case EventStatus.SOON:
      return '#0A59F7';
    default:
      return '#5D6B7A';
  }
}

/** 分享文案 */
export function buildShareText(ev: CareerEvent): string {
  const lines: string[] = [];
  lines.push(`【DUToffer】${ev.title}`);
  if (ev.company.length > 0) {
    lines.push(`单位：${ev.company}`);
  }
  const range = timeRange(ev);
  lines.push(`时间：${formatDateLabel(ev.date)}${range.length > 0 ? ' ' + range : ''}`);
  const place = [ev.campus, ev.building, ev.venue]
    .filter((s: string) => s.length > 0)
    .join(' ');
  if (place.length > 0) {
    lines.push(`地点：${place}`);
  }
  if (ev.sourceUrl.length > 0) {
    lines.push(`原文：${ev.sourceUrl}`);
  }
  return lines.join('\n');
}

/** 月历格子 */
export interface MonthDay {
  date: string;
  day: number;
  inMonth: boolean;
}

/** 生成某月的 42 格日历（周日开头），month 为 1-12 */
export function monthDays(year: number, month: number): MonthDay[] {
  const first = new Date(Date.UTC(year, month - 1, 1));
  const startWeekday = first.getUTCDay();
  const daysInMonth = new Date(Date.UTC(year, month, 0)).getUTCDate();
  const cells: MonthDay[] = [];
  for (let i = 0; i < 42; i++) {
    const dayNum = i - startWeekday + 1;
    if (dayNum >= 1 && dayNum <= daysInMonth) {
      const m = month.toString().padStart(2, '0');
      const d = dayNum.toString().padStart(2, '0');
      cells.push({ date: `${year}-${m}-${d}`, day: dayNum, inMonth: true });
    } else {
      cells.push({ date: '', day: 0, inMonth: false });
    }
  }
  return cells;
}

/** "2026-09" 形式的年月，便于加减月 */
export function monthKey(year: number, month: number): string {
  return `${year}-${month.toString().padStart(2, '0')}`;
}

/** 收藏活动的时间地点签名，用于检测上游数据变更 */
export function eventSignature(ev: CareerEvent): string {
  return [ev.date, ev.startAt, ev.endAt, ev.campus, ev.building, ev.venue].join('|');
}

/** 筛选中代表线上活动的虚拟地点名 */
export const ONLINE_VENUE_LABEL = '线上/直播';

const ONLINE_VENUE_RE = /https?:|www\.|\.(com|cn|net|org|me|cc)\b|腾讯会议|钉钉|zoom|瞩目|雨课堂|腾讯课堂|直播|线上|会议号|入会|点击链接/i;

/** 判断地点文本是否为线上会议/直播链接等虚拟地点 */
export function isOnlineVenue(name: string): boolean {
  return ONLINE_VENUE_RE.test(name);
}

/** 城市名归一化：「江苏省无锡市」→「无锡市」、「上海市嘉定区」→「上海市」 */
export function normalizeCity(raw: string): string {
  const m = raw.match(/[^省]*?市/);
  return m ? m[0] : raw;
}

/** 省份-城市拆分结果；province 为空串表示原文未带省份前缀 */
export interface CityParts {
  province: string;
  city: string;
}

const MUNICIPALITIES: string[] = ['北京市', '上海市', '天津市', '重庆市'];

const PROVINCE_SHORT: Record<string, string> = {
  '内蒙古自治区': '内蒙古',
  '广西壮族自治区': '广西',
  '西藏自治区': '西藏',
  '宁夏回族自治区': '宁夏',
  '新疆维吾尔自治区': '新疆'
};

const PROVINCE_RE = /^(.+?(?:省|自治区))(.*)$/;

/** 省份 → 常见城市提示表（用于无省前缀的城市名归省） */
const PROVINCE_CITIES: Record<string, string> = {
  '北京市': '北京市',
  '上海市': '上海市',
  '天津市': '天津市',
  '重庆市': '重庆市',
  '河北省': '石家庄市 唐山市 秦皇岛市 邯郸市 邢台市 保定市 张家口市 承德市 沧州市 廊坊市 衡水市 雄安',
  '山西省': '太原市 大同市 阳泉市 长治市 晋城市 朔州市 晋中市 运城市 忻州市 临汾市 吕梁市',
  '内蒙古': '呼和浩特市 包头市 乌海市 赤峰市 通辽市 鄂尔多斯市 呼伦贝尔市 巴彦淖尔市 乌兰察布市',
  '辽宁省': '沈阳市 大连市 鞍山市 抚顺市 本溪市 丹东市 锦州市 营口市 阜新市 辽阳市 盘锦市 铁岭市 朝阳市 葫芦岛市',
  '吉林省': '长春市 吉林市 四平市 辽源市 通化市 白山市 松原市 白城市 延边',
  '黑龙江省': '哈尔滨市 齐齐哈尔市 鸡西市 鹤岗市 双鸭山市 大庆市 伊春市 佳木斯市 七台河市 牡丹江市 黑河市 绥化市',
  '江苏省': '南京市 无锡市 徐州市 常州市 苏州市 南通市 连云港市 淮安市 盐城市 扬州市 镇江市 泰州市 宿迁市 昆山市 常熟市 张家港市 太仓市 江阴市 宜兴市',
  '浙江省': '杭州市 宁波市 温州市 嘉兴市 湖州市 绍兴市 金华市 衢州市 舟山市 台州市 丽水市 义乌市 慈溪市 余姚市 诸暨市 海宁市 桐乡市',
  '安徽省': '合肥市 芜湖市 蚌埠市 淮南市 马鞍山市 淮北市 铜陵市 安庆市 黄山市 滁州市 阜阳市 宿州市 六安市 亳州市 池州市 宣城市',
  '福建省': '福州市 厦门市 莆田市 三明市 泉州市 漳州市 南平市 龙岩市 宁德市 晋江市',
  '江西省': '南昌市 景德镇市 萍乡市 九江市 新余市 鹰潭市 赣州市 吉安市 宜春市 抚州市 上饶市',
  '山东省': '济南市 青岛市 淄博市 枣庄市 东营市 烟台市 潍坊市 济宁市 泰安市 威海市 日照市 临沂市 德州市 聊城市 滨州市 菏泽市 龙口市 荣成市',
  '河南省': '郑州市 开封市 洛阳市 平顶山市 安阳市 鹤壁市 新乡市 焦作市 濮阳市 许昌市 漯河市 三门峡市 南阳市 商丘市 信阳市 周口市 驻马店市',
  '湖北省': '武汉市 黄石市 十堰市 宜昌市 襄阳市 鄂州市 荆门市 孝感市 荆州市 黄冈市 咸宁市 随州市',
  '湖南省': '长沙市 株洲市 湘潭市 衡阳市 邵阳市 岳阳市 常德市 张家界市 益阳市 郴州市 永州市 怀化市 娄底市',
  '广东省': '广州市 深圳市 珠海市 汕头市 佛山市 韶关市 湛江市 肇庆市 江门市 茂名市 惠州市 梅州市 汕尾市 河源市 阳江市 清远市 东莞市 中山市 潮州市 揭阳市 云浮市',
  '广西': '南宁市 柳州市 桂林市 梧州市 北海市 防城港市 钦州市 贵港市 玉林市 百色市 贺州市 河池市 来宾市 崇左市',
  '海南省': '海口市 三亚市 三沙市 儋州市',
  '四川省': '成都市 自贡市 攀枝花市 泸州市 德阳市 绵阳市 广元市 遂宁市 内江市 乐山市 南充市 眉山市 宜宾市 广安市 达州市 雅安市 巴中市 资阳市',
  '贵州省': '贵阳市 六盘水市 遵义市 安顺市 毕节市 铜仁市',
  '云南省': '昆明市 曲靖市 玉溪市 保山市 昭通市 丽江市 普洱市 临沧市 大理市 楚雄市',
  '西藏': '拉萨市 日喀则市 昌都市 林芝市 山南市 那曲市',
  '陕西省': '西安市 铜川市 宝鸡市 咸阳市 渭南市 延安市 汉中市 榆林市 安康市 商洛市',
  '甘肃省': '兰州市 嘉峪关市 金昌市 白银市 天水市 武威市 张掖市 平凉市 酒泉市 庆阳市 定西市 陇南市',
  '青海省': '西宁市 海东市',
  '宁夏': '银川市 石嘴山市 吴忠市 固原市 中卫市',
  '新疆': '乌鲁木齐市 克拉玛依市 吐鲁番市 哈密市 昌吉市 石河子市',
  '台湾省': '台北市 新竹市 高雄市 台中市 台南市',
  '香港': '香港',
  '澳门': '澳门'
};

function buildCityHints(): Record<string, string> {
  const out: Record<string, string> = {};
  Object.keys(PROVINCE_CITIES).forEach((prov: string) => {
    PROVINCE_CITIES[prov].split(' ').forEach((city: string) => {
      out[city] = prov;
    });
  });
  return out;
}

const CITY_PROVINCE_HINTS: Record<string, string> = buildCityHints();

/** 城市 → 省份提示；查不到返回空串 */
export function hintProvince(city: string): string {
  const hit = CITY_PROVINCE_HINTS[city];
  if (hit !== undefined) {
    return hit;
  }
  if (city.length > 0 && city.charAt(city.length - 1) !== '市') {
    const withSuffix = CITY_PROVINCE_HINTS[city + '市'];
    return withSuffix !== undefined ? withSuffix : '';
  }
  return '';
}

/** 把单个城市文本拆成 (省, 市)；原文无省前缀时 province 为空串 */
export function splitCityToken(raw: string): CityParts | null {
  const t = raw.trim();
  if (t.length === 0) {
    return null;
  }
  // 「全国(多地)」等写法归为「全国」直辖项，不进「其他」
  if (t.indexOf('全国') === 0) {
    return { province: '全国', city: '全国' };
  }
  for (let i = 0; i < MUNICIPALITIES.length; i++) {
    const m = MUNICIPALITIES[i];
    if (t.indexOf(m) === 0) {
      return { province: m, city: m };
    }
  }
  let province = '';
  let rest = t;
  const pm = t.match(PROVINCE_RE);
  if (pm !== null) {
    const short = PROVINCE_SHORT[pm[1]];
    province = short !== undefined ? short : pm[1];
    rest = pm[2];
  }
  const city = normalizeCity(rest);
  if (city.length === 0) {
    return null;
  }
  return { province, city };
}
