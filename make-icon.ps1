Add-Type -AssemblyName System.Drawing

$SIZE = 1024
$out = $PSScriptRoot

function RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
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

function Star($cx, $cy, $rOut, $rIn) {
    $pts = New-Object 'System.Drawing.PointF[]' 10
    for ($i = 0; $i -lt 10; $i++) {
        $r = if ($i % 2 -eq 0) { $rOut } else { $rIn }
        $a = [math]::PI * $i / 5 - [math]::PI / 2
        $pts[$i] = New-Object System.Drawing.PointF ($cx + $r * [math]::Cos($a)), ($cy + $r * [math]::Sin($a))
    }
    return $pts
}

function FillRR2($g, $x, $y, $w, $h, $r, $color) {
    $b = New-Object System.Drawing.SolidBrush $color
    $p = RoundedRectPath $x $y $w $h $r
    $g.FillPath($b, $p)
    $p.Dispose(); $b.Dispose()
}

function DrawGlyph([System.Drawing.Graphics]$g) {
    $accent = [System.Drawing.Color]::FromArgb(10, 89, 247)
    $White  = [System.Drawing.Color]::White
    $Line   = [System.Drawing.Color]::FromArgb(215, 226, 250)
    $Shadow = [System.Drawing.Color]::FromArgb(55, 0, 15, 70)

    # scale whole composition inward for icon safe zone
    $g.TranslateTransform(512, 512)
    $g.ScaleTransform(0.86, 0.86)
    $g.TranslateTransform(-512, -512)

    # ===== back: calendar page =====
    FillRR2 $g 200 258 560 470 56 $Shadow
    FillRR2 $g 200 236 560 470 56 $White
    $clip = RoundedRectPath 200 236 560 470 56
    $g.SetClip($clip)
    FillRR2 $g 200 236 560 92 0 $accent
    $g.ResetClip(); $clip.Dispose()
    FillRR2 $g 312 200 36 84 18 $White
    FillRR2 $g 612 200 36 84 18 $White
    # grid 3x2
    $gx0 = 246; $gy0 = 362; $cs = 84; $gap = 38
    for ($row = 0; $row -lt 2; $row++) {
        for ($col = 0; $col -lt 3; $col++) {
            $px = $gx0 + $col * ($cs + $gap); $py = $gy0 + $row * ($cs + $gap)
            if ($row -eq 0 -and $col -eq 1) {
                FillRR2 $g $px $py $cs $cs 20 ([System.Drawing.Color]::FromArgb(230, 62, 66))
                $g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star ($px + $cs/2) ($py + $cs/2) 25 10))
            } else {
                FillRR2 $g $px $py $cs $cs 20 $Line
            }
        }
    }
    FillRR2 $g 246 610 340 24 12 ([System.Drawing.Color]::FromArgb(232, 238, 252))

    # ===== front: stack of offer documents =====
    FillRR2 $g 566 500 300 380 40 $Shadow
    FillRR2 $g 560 494 300 380 40 ([System.Drawing.Color]::FromArgb(208, 220, 245))
    FillRR2 $g 536 530 300 380 40 $Shadow
    FillRR2 $g 530 524 300 380 40 ([System.Drawing.Color]::FromArgb(233, 240, 252))
    FillRR2 $g 506 560 300 380 40 $Shadow
    FillRR2 $g 500 554 300 380 40 $White
    # folded corner
    $fold = New-Object System.Drawing.Drawing2D.GraphicsPath
    $fx = 800; $fy = 554
    $fold.AddLine($fx - 70, $fy, $fx, $fy + 70)
    $fold.AddLine($fx, $fy + 70, $fx - 6, $fy + 70)
    $fold.AddLine($fx - 6, $fy + 70, $fx - 6, $fy + 6)
    $fold.AddLine($fx - 6, $fy + 6, $fx - 70, $fy)
    $fold.CloseFigure()
    $g.SetClip((RoundedRectPath 500 554 300 380 40))
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(196, 211, 240))), $fold)
    $g.ResetClip()
    $fold.Dispose()
    # text lines
    FillRR2 $g 542 624 120 26 13 $accent
    FillRR2 $g 542 672 200 20 10 $Line
    FillRR2 $g 542 714 170 20 10 $Line
    FillRR2 $g 542 756 140 20 10 $Line
    # red seal
    $g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(230, 62, 66))), 700, 800, 84, 84)
    $g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star 742 842 26 11))
    # sparkles
    $g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 200, 60))), (Star 838 280 38 15))
    $g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(170, 205, 255))), (Star 180 760 28 11))

    $g.ResetTransform()
}

$rect = New-Object System.Drawing.Rectangle 0, 0, $SIZE, $SIZE
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect,
    ([System.Drawing.Color]::FromArgb(66, 140, 255)),
    ([System.Drawing.Color]::FromArgb(8, 63, 196)),
    ([System.Drawing.Drawing2D.LinearGradientMode]::Vertical)

# ---- background.png ----
$bg = New-Object System.Drawing.Bitmap $SIZE, $SIZE
$g = [System.Drawing.Graphics]::FromImage($bg)
$g.SmoothingMode = 'AntiAlias'
$g.FillRectangle($grad, $rect)
$g.Dispose()
$bg.Save("$out\AppScope\resources\base\media\background.png", 'Png')
$bg.Dispose()

# ---- foreground.png ----
$fg = New-Object System.Drawing.Bitmap $SIZE, $SIZE
$g = [System.Drawing.Graphics]::FromImage($fg)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAlias'
DrawGlyph $g
$g.Dispose()
$fg.Save("$out\AppScope\resources\base\media\foreground.png", 'Png')
$fg.Dispose()

# ---- store icon ----
New-Item -ItemType Directory -Force "$out\store" | Out-Null
$ic = New-Object System.Drawing.Bitmap $SIZE, $SIZE
$g = [System.Drawing.Graphics]::FromImage($ic)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAlias'
$g.FillRectangle($grad, $rect)
DrawGlyph $g
$g.Dispose()
$ic.Save("$out\store\icon-1024.png", 'Png')
$ic.Dispose()
$grad.Dispose()

Write-Output 'icons done'
