Add-Type -AssemblyName System.Drawing

$S = 1024
$out = (Join-Path $PSScriptRoot 'artifacts/icon-options')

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

function FillRR($g, $x, $y, $w, $h, $r, $color) {
    $b = New-Object System.Drawing.SolidBrush $color
    $p = RR $x $y $w $h $r
    $g.FillPath($b, $p)
    $p.Dispose(); $b.Dispose()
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

$Accent = [System.Drawing.Color]::FromArgb(10, 89, 247)
$White  = [System.Drawing.Color]::White
$Line   = [System.Drawing.Color]::FromArgb(215, 226, 250)
$Shadow = [System.Drawing.Color]::FromArgb(55, 0, 15, 70)

$bmp = New-Object System.Drawing.Bitmap $S, $S
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.TextRenderingHint = 'AntiAlias'
$rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
$grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect,
    ([System.Drawing.Color]::FromArgb(64, 138, 255)),
    ([System.Drawing.Color]::FromArgb(6, 58, 190)),
    ([System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
$g.FillRectangle($grad, $rect)

# ===== back: calendar page =====
FillRR $g 200 258 560 470 56 $Shadow
FillRR $g 200 236 560 470 56 $White
$clip = RR 200 236 560 470 56
$g.SetClip($clip)
FillRR $g 200 236 560 92 0 $Accent
$g.ResetClip(); $clip.Dispose()
FillRR $g 312 200 36 84 18 $White
FillRR $g 612 200 36 84 18 $White
# grid 3x2
$gx0 = 246; $gy0 = 362; $cs = 84; $gap = 38
for ($row = 0; $row -lt 2; $row++) {
    for ($col = 0; $col -lt 3; $col++) {
        $px = $gx0 + $col * ($cs + $gap); $py = $gy0 + $row * ($cs + $gap)
        if ($row -eq 0 -and $col -eq 1) {
            FillRR $g $px $py $cs $cs 20 ([System.Drawing.Color]::FromArgb(230, 62, 66))
            $g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star ($px + $cs/2) ($py + $cs/2) 25 10))
        } else {
            FillRR $g $px $py $cs $cs 20 $Line
        }
    }
}
FillRR $g 246 610 340 24 12 ([System.Drawing.Color]::FromArgb(232, 238, 252))

# ===== front: stack of offer documents (bottom-right overlap) =====
# back page 2 (deepest)
FillRR $g 566 500 300 380 40 $Shadow
FillRR $g 560 494 300 380 40 ([System.Drawing.Color]::FromArgb(208, 220, 245))
# back page 1
FillRR $g 536 530 300 380 40 $Shadow
FillRR $g 530 524 300 380 40 ([System.Drawing.Color]::FromArgb(233, 240, 252))
# front page
FillRR $g 506 560 300 380 40 $Shadow
FillRR $g 500 554 300 380 40 $White
# front page folded corner
$fold = New-Object System.Drawing.Drawing2D.GraphicsPath
$fx = 500 + 300; $fy = 554
$fold.AddLine($fx - 70, $fy, $fx, $fy + 70)
$fold.AddLine($fx, $fy + 70, $fx - 6, $fy + 70)
$fold.AddLine($fx - 6, $fy + 70, $fx - 6, $fy + 6)
$fold.AddLine($fx - 6, $fy + 6, $fx - 70, $fy)
$fold.CloseFigure()
$g.SetClip((RR 500 554 300 380 40))
$g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(196, 211, 240))), $fold)
$g.ResetClip()
$fold.Dispose()
# front page text lines
FillRR $g 542 624 120 26 13 $Accent
FillRR $g 542 672 200 20 10 $Line
FillRR $g 542 714 170 20 10 $Line
FillRR $g 542 756 140 20 10 $Line
# small red seal on front page
$g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(230, 62, 66))), 700, 800, 84, 84)
$g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star 742 842 26 11))
# sparkles
$g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 200, 60))), (Star 838 280 38 15))
$g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(170, 205, 255))), (Star 180 760 28 11))

$grad.Dispose()
$bmp.Save("$out\H-caldocs.png",'Png'); $g.Dispose(); $bmp.Dispose()
Write-Output 'done'
