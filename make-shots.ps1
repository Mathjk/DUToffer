Add-Type -AssemblyName System.Drawing

$W = 1080; $H = 1920
$out = (Join-Path $PSScriptRoot 'artifacts/store')

$Accent    = [System.Drawing.Color]::FromArgb(10, 89, 247)
$AccentSoft= [System.Drawing.Color]::FromArgb(228, 237, 255)
$PageBg    = [System.Drawing.Color]::FromArgb(242, 243, 245)
$Ink       = [System.Drawing.Color]::FromArgb(22, 30, 48)
$Gray      = [System.Drawing.Color]::FromArgb(110, 122, 145)
$Line      = [System.Drawing.Color]::FromArgb(235, 238, 243)
$Green     = [System.Drawing.Color]::FromArgb(36, 160, 105)
$GreenSoft = [System.Drawing.Color]::FromArgb(224, 245, 234)
$Red       = [System.Drawing.Color]::FromArgb(230, 62, 66)
$RedSoft   = [System.Drawing.Color]::FromArgb(253, 232, 232)
$Yellow    = [System.Drawing.Color]::FromArgb(240, 165, 20)
$CardShadow= [System.Drawing.Color]::FromArgb(18, 60, 90, 140)

function RR([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    if ($r -le 0) { $p.AddRectangle((New-Object System.Drawing.RectangleF $x, $y, $w, $h)); return $p }
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Font([float]$px, $style = 'Regular') {
    return New-Object System.Drawing.Font ('Microsoft YaHei', $px, [System.Drawing.FontStyle]::$style, [System.Drawing.GraphicsUnit]::Pixel)
}

function FillRR($g, $x, $y, $w, $h, $r, $color) {
    $b = New-Object System.Drawing.SolidBrush $color
    $p = RR $x $y $w $h $r
    $g.FillPath($b, $p)
    $p.Dispose(); $b.Dispose()
}

function Text($g, [string]$s, [float]$x, [float]$y, $font, $color, $align = 'Near') {
    $b = New-Object System.Drawing.SolidBrush $color
    $f = New-Object System.Drawing.StringFormat
    $f.Alignment = $align
    if ($align -eq 'Center') {
        $g.DrawString($s, $font, $b, (New-Object System.Drawing.RectangleF 0, $y, 1080, 400), $f)
    } else {
        $g.DrawString($s, $font, $b, $x, $y)
    }
    $b.Dispose(); $f.Dispose()
}

function Pill($g, [string]$s, [float]$x, [float]$y, $bgColor, $fgColor) {
    $font = Font 21 'Bold'
    $sz = $g.MeasureString($s, $font)
    $w = $sz.Width + 32; $h = 42
    FillRR $g $x $y $w $h 21 $bgColor
    $b = New-Object System.Drawing.SolidBrush $fgColor
    $g.DrawString($s, $font, $b, ($x + 16), ($y + ($h - $sz.Height) / 2))
    $b.Dispose(); $font.Dispose()
    return $x + $w
}

# screen bounds: bezel(110,320,860,1500) screen(124,334,832,1472)
function Phone($g) {
    FillRR $g 110 320 860 1500 80 ([System.Drawing.Color]::FromArgb(20, 28, 46))
    FillRR $g 124 334 832 1472 66 $PageBg
    Text $g '9:41' 156 354 (Font 24 'Bold') $Ink
    FillRR $g 800 358 22 16 4 $Ink
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $Ink), 836, 358, 16, 16)
    $pen = New-Object System.Drawing.Pen $Ink, 3
    $g.DrawRectangle($pen, 866, 354, 52, 24)
    $pen.Dispose()
    FillRR $g 870 358 36 16 4 $Ink
}

function AppHeader($g, [string]$title, [string]$sub) {
    Text $g $title 156 402 (Font 46 'Bold') $Ink
    Text $g $sub 156 462 (Font 23) $Gray
}

function EventCard($g, [float]$y, [string[]]$badges, [string]$title, [string]$company, [string[]]$meta, [bool]$fav) {
    $x = 156; $w = 768; $h = 166 + $meta.Count * 36 + 22
    FillRR $g $x ($y + 5) $w $h 24 $CardShadow
    FillRR $g $x $y $w $h 24 ([System.Drawing.Color]::White)
    $bx = $x + 32; $by = $y + 26
    foreach ($bd in $badges) {
        $c = $bd.Split('|')
        $bx = (Pill $g $c[0] $bx $by ([System.Drawing.ColorTranslator]::FromHtml($c[1])) ([System.Drawing.ColorTranslator]::FromHtml($c[2]))) + 12
    }
    if ($fav) {
        Text $g '★' ($x + $w - 66) ($y + 22) (Font 30) $Yellow
    }
    Text $g $title ($x + 32) ($by + 56) (Font 29 'Bold') $Ink
    Text $g $company ($x + 32) ($by + 96) (Font 22) $Gray
    $my = $by + 136
    foreach ($m in $meta) {
        FillRR $g ($x + 34) ($my + 7) 11 11 5 $Accent
        Text $g $m ($x + 56) $my (Font 21) $Gray
        $my += 36
    }
    return $y + $h + 24
}

function DateChip($g, [float]$x, [float]$y, [string]$top, [string]$mid, [string]$bot, [bool]$sel) {
    $w = 112; $h = 116
    if ($sel) { FillRR $g $x $y $w $h 20 $Accent } else { FillRR $g $x $y $w $h 20 ([System.Drawing.Color]::White) }
    $fg  = if ($sel) { [System.Drawing.Color]::White } else { $Gray }
    $fgm = if ($sel) { [System.Drawing.Color]::White } else { $Ink }
    $f = New-Object System.Drawing.StringFormat; $f.Alignment = 'Center'
    $b1 = New-Object System.Drawing.SolidBrush $fg
    $b2 = New-Object System.Drawing.SolidBrush $fgm
    $g.DrawString($top, (Font 20), $b1, (New-Object System.Drawing.RectangleF $x, ($y + 12), $w, 30), $f)
    $g.DrawString($mid, (Font 27 'Bold'), $b2, (New-Object System.Drawing.RectangleF $x, ($y + 42), $w, 38), $f)
    $g.DrawString($bot, (Font 20), $b1, (New-Object System.Drawing.RectangleF $x, ($y + 82), $w, 28), $f)
    $b1.Dispose(); $b2.Dispose(); $f.Dispose()
    return $x + $w + 14
}

function TabBar($g, [int]$sel) {
    $y = 1696
    FillRR $g 124 $y 832 110 0 ([System.Drawing.Color]::White)
    $names = @('日程', '收藏', '我的')
    $f = New-Object System.Drawing.StringFormat; $f.Alignment = 'Center'
    for ($i = 0; $i -lt 3; $i++) {
        $cx = 124 + 832 / 6 + $i * (832 / 3)
        $c = if ($i -eq $sel) { $Accent } else { $Gray }
        $bc = New-Object System.Drawing.SolidBrush $c
        $g.FillEllipse($bc, ($cx - 12), ($y + 16), 24, 24)
        $g.DrawString($names[$i], (Font 22), $bc, (New-Object System.Drawing.RectangleF ($cx - 70), ($y + 52), 140, 32), $f)
        $bc.Dispose()
    }
    $f.Dispose()
}

function BaseShot([string]$title, [string]$sub) {
    $bmp = New-Object System.Drawing.Bitmap $W, $H
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAlias'
    $rect = New-Object System.Drawing.Rectangle 0, 0, $W, $H
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect,
        ([System.Drawing.Color]::FromArgb(233, 240, 255)),
        ([System.Drawing.Color]::FromArgb(248, 250, 254)),
        ([System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $g.FillRectangle($grad, $rect)
    $grad.Dispose()
    Text $g $title 0 96 (Font 56 'Bold') $Ink 'Center'
    Text $g $sub 0 178 (Font 28) ([System.Drawing.Color]::FromArgb(96, 110, 138)) 'Center'
    Phone $g
    return ,@($bmp, $g)
}

# ---------- Shot 1: schedule ----------
$r = BaseShot '宣讲日程 一目了然' '按日期分组 · 每日场次实时更新'
$bmp = $r[0]; $g = $r[1]
AppHeader $g 'DUToffer' '数据来自大工就业网 · 更新于今天 16:02'
$dx = 156
$dx = DateChip $g $dx 510 '全部' '日程' '' $true
$dx = DateChip $g $dx 510 '今天' '9/20' '16场' $false
$dx = DateChip $g $dx 510 '周日' '9/21' '30场' $false
$dx = DateChip $g $dx 510 '周一' '9/22' '26场' $false
$dx = DateChip $g $dx 510 '周二' '9/23' '36场' $false
Text $g '9月20日 今天 · 16场' 156 662 (Font 30 'Bold') $Ink
$cy = EventCard $g 716 @('宣讲会|#E4EDFF|#0A59F7', '进行中|#E0F5EA|#24A069') '一汽解放2027届校园招聘宣讲会' '一汽解放汽车有限公司' @('9月20日 今天  18:00 - 20:00', '综合教学2号楼A304 · 大连凌水主校区') $true
$cy = EventCard $g $cy @('组团招聘|#FDEBE0|#D86A1F') '中国航空工业集团组团招聘会' '中航工业各下属单位' @('9月20日 今天  14:00 - 17:00', '学生文化中心报告厅') $false
$cy = EventCard $g $cy @('宣讲会|#E4EDFF|#0A59F7') '中车大连机车2027校园招聘' '中车大连机车车辆有限公司' @('9月20日 今天  19:00 - 21:00', '研教楼报告厅') $false
TabBar $g 0
$g.Dispose(); $bmp.Save("$out\shot-1.png", 'Png'); $bmp.Dispose()

# ---------- Shot 2: search & filter ----------
$r = BaseShot '搜索筛选 直达目标' '关键词 · 学历 · 城市 · 单位性质'
$bmp = $r[0]; $g = $r[1]
AppHeader $g '搜索' '支持企业、岗位、专业、城市关键词'
FillRR $g 156 510 768 74 37 ([System.Drawing.Color]::White)
$pen = New-Object System.Drawing.Pen $Gray, 4
$g.DrawEllipse($pen, 190, 534, 26, 26)
$g.DrawLine($pen, 212, 556, 224, 568)
$pen.Dispose()
Text $g '芯片' 236 530 (Font 27) $Ink
$dx = 156
$dx = Pill $g '类型' $dx 616 ([System.Drawing.Color]::White) $Gray; $dx += 12
$dx = Pill $g '校区' $dx 616 ([System.Drawing.Color]::White) $Gray; $dx += 12
$dx = Pill $g '硕士' $dx 616 $Accent ([System.Drawing.Color]::White); $dx += 12
$dx = Pill $g '国企' $dx 616 $Accent ([System.Drawing.Color]::White); $dx += 12
$dx = Pill $g '城市' $dx 616 ([System.Drawing.Color]::White) $Gray
Text $g '筛选结果 · 12 场' 156 690 (Font 23) $Gray
$cy = EventCard $g 736 @('宣讲会|#E4EDFF|#0A59F7') '中电科芯片技术研究院2027校招' '中电科芯片技术（集团）有限公司' @('9月22日 周二  14:00 - 16:00', '微电子学院报告厅 · 学历：硕士') $false
$cy = EventCard $g $cy @('宣讲会|#E4EDFF|#0A59F7') '华为海思2027届校园宣讲' '华为技术有限公司' @('9月23日 周三  19:00 - 21:00', '综合教学2号楼B102 · 学历：硕士') $true
$cy = EventCard $g $cy @('宣讲会|#E4EDFF|#0A59F7') '中兴通讯2027校招宣讲会' '中兴通讯股份有限公司' @('9月24日 周四  15:00 - 17:00', '综合教学2号楼A205 · 学历：硕士') $false
TabBar $g 0
$g.Dispose(); $bmp.Save("$out\shot-2.png", 'Png'); $bmp.Dispose()

# ---------- Shot 3: favorites & notes ----------
$r = BaseShot '收藏备注 防忘防漏' '收藏存本机 · 时间地点变更实时提醒'
$bmp = $r[0]; $g = $r[1]
AppHeader $g '我的收藏' '3 场活动 · 仅保存在本机'
FillRR $g 156 510 768 76 20 $RedSoft
Text $g '⚠' 192 528 (Font 27) $Red
Text $g '1 场收藏活动时间地点有更新' 244 534 (Font 24 'Bold') $Red
$cy = EventCard $g 614 @('宣讲会|#E4EDFF|#0A59F7', '有更新|#FDE8E8|#E63E42') '一汽解放2027届校园招聘宣讲会' '一汽解放汽车有限公司' @('9月20日 今天  18:00 - 20:00', '综合教学2号楼A304 · 大连凌水主校区', '✎ 我的备注：带3份简历，着正装') $true
$cy = EventCard $g $cy @('宣讲会|#E4EDFF|#0A59F7') '中车大连机车2027校园招聘' '中车大连机车车辆有限公司' @('9月22日 周二  10:00 - 12:00', '研教楼报告厅', '✎ 我的备注：提前打印成绩单') $true
TabBar $g 1
$g.Dispose(); $bmp.Save("$out\shot-3.png", 'Png'); $bmp.Dispose()

# ---------- Shot 4: calendar ----------
$r = BaseShot '一键加入系统日历' '提前 30 分钟自动提醒 · 支持导出分享'
$bmp = $r[0]; $g = $r[1]
AppHeader $g '活动详情' '时间地点一键写入系统日历'
FillRR $g 156 510 768 176 24 ([System.Drawing.Color]::White)
$bx = Pill $g '宣讲会' 192 544 $AccentSoft $Accent
$bx = (Pill $g '进行中' ($bx + 12) 544 $GreenSoft $Green)
Text $g '一汽解放2027届校园招聘宣讲会' 192 606 (Font 30 'Bold') $Ink
Text $g '一汽解放汽车有限公司' 192 650 (Font 23) $Gray
$rows = @('日期|9月20日 今天', '时间|18:00 - 20:00', '地点|综合教学2号楼A304', '校区|大连凌水主校区')
$ry = 710
foreach ($row in $rows) {
    $kv = $row.Split('|')
    FillRR $g 156 $ry 768 78 0 ([System.Drawing.Color]::White)
    Text $g $kv[0] 192 ($ry + 24) (Font 23) $Gray
    $f = New-Object System.Drawing.StringFormat; $f.Alignment = 'Far'
    $b = New-Object System.Drawing.SolidBrush $Ink
    $g.DrawString($kv[1], (Font 23 'Bold'), $b, (New-Object System.Drawing.RectangleF 330, ($ry + 24), 558, 40), $f)
    $b.Dispose(); $f.Dispose()
    if ($ry -lt 710 + 78 * 3) { FillRR $g 192 ($ry + 77) 700 2 0 $Line }
    $ry += 78
}
FillRR $g 156 ($ry + 20) 768 96 22 $AccentSoft
Text $g '✓ 已写入系统日历' 192 ($ry + 50) (Font 25 'Bold') $Accent
Text $g '将于 17:30 提醒（提前30分钟）' 500 ($ry + 54) (Font 21) $Gray
# bottom action bar mock
$ay = 1370
FillRR $g 156 $ay 768 150 26 ([System.Drawing.Color]::White)
$acts = @('★|已收藏', '历|加日历', '↗|分享', '文|原文')
for ($i = 0; $i -lt 4; $i++) {
    $cx = 156 + 768 / 8 + $i * (768 / 4)
    $kv = $acts[$i].Split('|')
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $AccentSoft), ($cx - 30), ($ay + 24), 60, 60)
    $f = New-Object System.Drawing.StringFormat; $f.Alignment = 'Center'
    $b = New-Object System.Drawing.SolidBrush $Accent
    $g.DrawString($kv[0], (Font 28), $b, (New-Object System.Drawing.RectangleF ($cx - 40), ($ay + 34), 80, 44), $f)
    $b.Dispose()
    $b = New-Object System.Drawing.SolidBrush $Gray
    $g.DrawString($kv[1], (Font 20), $b, (New-Object System.Drawing.RectangleF ($cx - 60), ($ay + 96), 120, 30), $f)
    $b.Dispose(); $f.Dispose()
}
TabBar $g 0
$g.Dispose(); $bmp.Save("$out\shot-4.png", 'Png'); $bmp.Dispose()

# Shot 5 uses a real device screenshot: store/shot-5-current.png.
# Capture it after installing the current build; do not recreate a mock widget.
