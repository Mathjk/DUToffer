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

function NewBmp() {
    $b = New-Object System.Drawing.Bitmap $S, $S
    $g = [System.Drawing.Graphics]::FromImage($b)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAlias'
    return ,@($b, $g)
}

function VGrad($g, $c1, $c2) {
    $rect = New-Object System.Drawing.Rectangle 0, 0, $S, $S
    $br = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $c1, $c2,
        ([System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
    $g.FillRectangle($br, $rect)
    $br.Dispose()
}

function FillRR($g, $x, $y, $w, $h, $r, $color) {
    $b = New-Object System.Drawing.SolidBrush $color
    $p = RR $x $y $w $h $r
    $g.FillPath($b, $p)
    $p.Dispose(); $b.Dispose()
}

function FillPoly($g, [System.Drawing.PointF[]]$pts, $color) {
    $b = New-Object System.Drawing.SolidBrush $color
    $g.FillPolygon($b, $pts)
    $b.Dispose()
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
$BlueTop = [System.Drawing.Color]::FromArgb(64, 138, 255)
$BlueBot = [System.Drawing.Color]::FromArgb(6, 58, 190)

# ===================== E: envelope + offer letter + wax seal =====================
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g $BlueTop $BlueBot

# letter (peeks out of envelope top)
FillRR $g 322 240 380 420 30 ([System.Drawing.Color]::FromArgb(245, 248, 255))
# letter text lines
FillRR $g 366 292 160 26 13 $Accent
FillRR $g 366 344 292 22 11 ([System.Drawing.Color]::FromArgb(210, 222, 248))
FillRR $g 366 390 250 22 11 ([System.Drawing.Color]::FromArgb(210, 222, 248))
FillRR $g 366 436 200 22 11 ([System.Drawing.Color]::FromArgb(210, 222, 248))
# letter bottom edge inside envelope — draw envelope body over lower part
# envelope body
$envY = 470; $envH = 300; $envX = 252; $envW = 520
FillRR $g $envX $envY $envW $envH 40 ([System.Drawing.Color]::FromArgb(50, 0, 15, 70))
FillRR $g $envX ($envY - 10) $envW $envH 40 $White
# envelope flap (V shape, slightly darker white / light blue)
$flap = @(
    (New-Object System.Drawing.PointF ($envX + 10), ($envY + 10)),
    (New-Object System.Drawing.PointF ($envX + $envW - 10), ($envY + 10)),
    (New-Object System.Drawing.PointF ($envX + $envW/2), ($envY + 190))
)
FillPoly $g $flap ([System.Drawing.Color]::FromArgb(226, 234, 250))
# side fold lines
$pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(200, 212, 240)), 5
$g.DrawLine($pen, ($envX + 14), ($envY + $envH - 14), ($envX + $envW/2), ($envY + 186))
$g.DrawLine($pen, ($envX + $envW - 14), ($envY + $envH - 14), ($envX + $envW/2), ($envY + 186))
$pen.Dispose()
# wax seal: red circle at flap tip
$scx = $envX + $envW/2; $scy = $envY + 195; $sd = 150
# seal scallop edge: draw slightly bigger darker circle
$g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(190, 40, 46))), ($scx - $sd/2 - 8), ($scy - $sd/2 - 8), ($sd + 16), ($sd + 16))
$g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(230, 62, 66))), ($scx - $sd/2), ($scy - $sd/2), $sd, $sd)
# inner ring + star on seal
$penW = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(255, 170, 170)), 6
$g.DrawEllipse($penW, ($scx - $sd/2 + 16), ($scy - $sd/2 + 16), ($sd - 32), ($sd - 32))
$penW.Dispose()
$g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star $scx $scy 34 14))
$bmp.Save("$out\E-envelope.png",'Png'); $g.Dispose(); $bmp.Dispose()

# ===================== F: rosette medal + ribbon =====================
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g $BlueTop $BlueBot
# ribbon tails behind medal
$rx = 512; $ry = 560
FillPoly $g @(
    (New-Object System.Drawing.PointF ($rx - 150), ($ry + 90)),
    (New-Object System.Drawing.PointF ($rx - 40), ($ry + 60)),
    (New-Object System.Drawing.PointF ($rx - 60), ($ry + 380)),
    (New-Object System.Drawing.PointF ($rx - 160), ($ry + 320))
) ([System.Drawing.Color]::FromArgb(230, 62, 66))
FillPoly $g @(
    (New-Object System.Drawing.PointF ($rx + 150), ($ry + 90)),
    (New-Object System.Drawing.PointF ($rx + 40), ($ry + 60)),
    (New-Object System.Drawing.PointF ($rx + 60), ($ry + 380)),
    (New-Object System.Drawing.PointF ($rx + 160), ($ry + 320))
) ([System.Drawing.Color]::FromArgb(200, 45, 52))
# ribbon notches
FillPoly $g @(
    (New-Object System.Drawing.PointF ($rx - 160), ($ry + 320)),
    (New-Object System.Drawing.PointF ($rx - 60), ($ry + 380)),
    (New-Object System.Drawing.PointF ($rx - 110), ($ry + 290))
) $BlueBot
FillPoly $g @(
    (New-Object System.Drawing.PointF ($rx + 160), ($ry + 320)),
    (New-Object System.Drawing.PointF ($rx + 60), ($ry + 380)),
    (New-Object System.Drawing.PointF ($rx + 110), ($ry + 290))
) $BlueBot
# scalloped medal ring: 12-lobe flower
$medalR = 240
for ($i = 0; $i -lt 12; $i++) {
    $a = 2 * [math]::PI * $i / 12
    $g.FillEllipse((New-Object System.Drawing.SolidBrush $White),
        ($rx + ($medalR - 20) * [math]::Cos($a) - 42), ($ry + ($medalR - 20) * [math]::Sin($a) - 42), 84, 84)
}
$g.FillEllipse((New-Object System.Drawing.SolidBrush $White), ($rx - $medalR), ($ry - $medalR), ($medalR*2), ($medalR*2))
# inner blue disc + star
$g.FillEllipse((New-Object System.Drawing.SolidBrush $Accent), ($rx - 150), ($ry - 150), 300, 300)
$g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star $rx $ry 110 44))
$bmp.Save("$out\F-medal.png",'Png'); $g.Dispose(); $bmp.Dispose()

# ===================== G: calendar + briefcase, richer =====================
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g $BlueTop $BlueBot
# calendar page (back layer, tilted slightly via offset grid)
FillRR $g 218 258 588 480 60 ([System.Drawing.Color]::FromArgb(50, 0, 15, 70))
FillRR $g 218 236 588 480 60 $White
$clip = RR 218 236 588 480 60
$g.SetClip($clip)
FillRR $g 218 236 588 92 0 $Accent
$g.ResetClip(); $clip.Dispose()
# rings
FillRR $g 330 198 36 88 18 $White
FillRR $g 658 198 36 88 18 $White
# date grid: 3x2 soft cells, one red w/ star
$gx0 = 262; $gy0 = 362; $cs = 88; $gap = 40
for ($row = 0; $row -lt 2; $row++) {
    for ($col = 0; $col -lt 3; $col++) {
        $px = $gx0 + $col * ($cs + $gap); $py = $gy0 + $row * ($cs + $gap)
        if ($row -eq 0 -and $col -eq 1) {
            FillRR $g $px $py $cs $cs 22 ([System.Drawing.Color]::FromArgb(230, 62, 66))
            $g.FillPolygon((New-Object System.Drawing.SolidBrush $White), (Star ($px + $cs/2) ($py + $cs/2) 26 11))
        } else {
            FillRR $g $px $py $cs $cs 22 ([System.Drawing.Color]::FromArgb(222, 231, 250))
        }
    }
}
# list line under grid
FillRR $g 262 620 400 26 13 ([System.Drawing.Color]::FromArgb(230, 236, 250))
# briefcase overlapping bottom-right of calendar
$bcx = 700; $bcy = 560; $bw = 260; $bh = 190
FillRR $g ($bcx - $bw/2 + 10) ($bcy + 10) $bw $bh 30 ([System.Drawing.Color]::FromArgb(60, 0, 15, 70))
FillRR $g ($bcx - 46) ($bcy - 58) 92 62 16 ([System.Drawing.Color]::FromArgb(8, 66, 210))
FillRR $g ($bcx - 30) ($bcy - 44) 60 46 10 $White
FillRR $g ($bcx - $bw/2) $bcy $bw $bh 30 ([System.Drawing.Color]::FromArgb(8, 66, 210))
FillRR $g ($bcx - $bw/2) ($bcy + 66) $bw 14 0 ([System.Drawing.Color]::FromArgb(6, 48, 160))
FillRR $g ($bcx - 22) ($bcy + 50) 44 40 10 $White
# sparkles
$g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 200, 60))), (Star 830 300 40 16))
$g.FillPolygon((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(160, 200, 255))), (Star 200 700 30 12))
$bmp.Save("$out\G-calcase.png",'Png'); $g.Dispose(); $bmp.Dispose()

Write-Output 'variants2 done'
