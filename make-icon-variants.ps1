Add-Type -AssemblyName System.Drawing

$S = 1024
$out = (Join-Path $PSScriptRoot 'artifacts/icon-options')
New-Item -ItemType Directory -Force $out | Out-Null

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

$Accent = [System.Drawing.Color]::FromArgb(10, 89, 247)
$White  = [System.Drawing.Color]::White

# ============ A: refined calendar (current direction, polished) ============
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g ([System.Drawing.Color]::FromArgb(64, 138, 255)) ([System.Drawing.Color]::FromArgb(6, 58, 190))
# card
FillRR $g 202 320 620 560 72 ([System.Drawing.Color]::FromArgb(50, 0, 15, 70))   # shadow
FillRR $g 202 298 620 560 72 $White
$clip = RR 202 298 620 560 72
$g.SetClip($clip)
FillRR $g 202 298 620 104 0 $Accent
$g.ResetClip(); $clip.Dispose()
# rings
FillRR $g 328 258 40 100 20 $White
FillRR $g 656 258 40 100 20 $White
# day number
$f = New-Object System.Drawing.Font ('Microsoft YaHei', 200, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment='Center'; $fmt.LineAlignment='Center'
$g.DrawString('20', $f, (New-Object System.Drawing.SolidBrush $Accent), (New-Object System.Drawing.RectangleF 202, 402, 620, 456), $fmt)
$bmp.Save("$out\A-calendar.png",'Png'); $g.Dispose(); $bmp.Dispose()

# ============ B: calendar + briefcase ============
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g ([System.Drawing.Color]::FromArgb(64, 138, 255)) ([System.Drawing.Color]::FromArgb(6, 58, 190))
FillRR $g 202 320 620 560 72 ([System.Drawing.Color]::FromArgb(50, 0, 15, 70))
FillRR $g 202 298 620 560 72 $White
$clip = RR 202 298 620 560 72
$g.SetClip($clip)
FillRR $g 202 298 620 104 0 $Accent
$g.ResetClip(); $clip.Dispose()
FillRR $g 328 258 40 100 20 $White
FillRR $g 656 258 40 100 20 $White
# briefcase glyph centered in body
$bx = 512; $bw = 330; $bh = 210; $byy = 560
FillRR $g ($bx - 62) ($byy - 74) 124 74 20 $Accent                    # handle
FillRR $g ($bx - 40) ($byy - 52) 80 52 12 $White                       # handle hole
FillRR $g ($bx - $bw/2) $byy $bw $bh 34 $Accent                        # body
FillRR $g ($bx - $bw/2) ($byy + 78) $bw 16 0 ([System.Drawing.Color]::FromArgb(8, 60, 170))  # seam
FillRR $g ($bx - 26) ($byy + 62) 52 46 10 $White                       # clasp
$bmp.Save("$out\B-briefcase.png",'Png'); $g.Dispose(); $bmp.Dispose()

# ============ C: monogram "D" ============
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g ([System.Drawing.Color]::FromArgb(64, 138, 255)) ([System.Drawing.Color]::FromArgb(6, 58, 190))
$f = New-Object System.Drawing.Font ('Segoe UI', 560, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$fmt = New-Object System.Drawing.StringFormat; $fmt.Alignment='Center'; $fmt.LineAlignment='Center'
$g.DrawString('D', $f, (New-Object System.Drawing.SolidBrush $White), (New-Object System.Drawing.RectangleF 0, 0, $S, $S), $fmt)
# small calendar dot accent bottom-right of D
$g.FillEllipse((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 90, 90))), 640, 640, 84, 84)
$bmp.Save("$out\C-monogram.png",'Png'); $g.Dispose(); $bmp.Dispose()

# ============ D: offer document + check ============
$r = NewBmp; $bmp = $r[0]; $g = $r[1]
VGrad $g ([System.Drawing.Color]::FromArgb(64, 138, 255)) ([System.Drawing.Color]::FromArgb(6, 58, 190))
# document card
FillRR $g 242 220 540 620 56 ([System.Drawing.Color]::FromArgb(50, 0, 15, 70))   # shadow
FillRR $g 232 200 540 620 56 $White
# folded corner
$fold = New-Object System.Drawing.Drawing2D.GraphicsPath
$fold.AddLine(772, 200, 772, 300); $fold.AddLine(772, 300, 672, 200); $fold.CloseFigure()
$g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(210, 222, 245))), $fold)
$fold.Dispose()
# text lines on doc
FillRR $g 300 300 300 30 15 ([System.Drawing.Color]::FromArgb(205, 218, 245))
FillRR $g 300 356 380 30 15 ([System.Drawing.Color]::FromArgb(228, 236, 252))
FillRR $g 300 412 340 30 15 ([System.Drawing.Color]::FromArgb(228, 236, 252))
FillRR $g 300 468 300 30 15 ([System.Drawing.Color]::FromArgb(228, 236, 252))
# big check circle
$g.FillEllipse((New-Object System.Drawing.SolidBrush $Accent), 372, 560, 280, 280)
# check mark
$pen = New-Object System.Drawing.Pen $White, 40
$pen.StartCap = 'Round'; $pen.EndCap = 'Round'
$pts = @(
    (New-Object System.Drawing.PointF 452, 700),
    (New-Object System.Drawing.PointF 494, 746),
    (New-Object System.Drawing.PointF 580, 640)
)
$g.DrawLines($pen, $pts)
$pen.Dispose()
$bmp.Save("$out\D-offer.png",'Png'); $g.Dispose(); $bmp.Dispose()

Write-Output 'variants done'
