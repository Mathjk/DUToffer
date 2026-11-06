/** 数据层的颜色仅区分标签含义；显示色由深浅主题资源成对提供。 */
export function badgeTextColor(color: string): Resource {
  switch (color) {
    case '#0A59F7':
      return $r('app.color.accent');
    case '#177245':
      return $r('app.color.success_text');
    case '#B35300':
      return $r('app.color.warning_text');
    case '#C22E1C':
      return $r('app.color.danger_text');
    default:
      return $r('app.color.neutral_text');
  }
}

export function softBadgeColor(color: string): Resource {
  switch (color) {
    case '#0A59F7':
      return $r('app.color.accent_soft');
    case '#177245':
      return $r('app.color.success_bg');
    case '#B35300':
      return $r('app.color.warning_bg');
    case '#C22E1C':
      return $r('app.color.danger_bg');
    default:
      return $r('app.color.neutral_bg');
  }
}
