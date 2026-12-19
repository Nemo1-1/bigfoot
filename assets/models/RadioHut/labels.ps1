Add-Type -AssemblyName System.Drawing
$img=[Drawing.Bitmap]::new(1024,1024)
$g=[Drawing.Graphics]::FromImage($img)
$g.TextRenderingHint='AntiAliasGridFit'
$g.SmoothingMode='AntiAlias'
$g.Clear([Drawing.Color]::FromArgb(25,28,28))
function Paint($hex){[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml("#$hex"))}
function Plaque($i,$title,$small,$bg,$fg){
 $x=($i%2)*512
 $y=[math]::Floor($i/2)*128
 $ink=Paint $fg
 $g.FillRectangle((Paint $bg),$x,$y,512,128)
 $g.DrawRectangle([Drawing.Pen]::new($ink,2),$x+9,$y+9,493,109)
 $fmt=[Drawing.StringFormat]::new()
 $fmt.Alignment='Center'
 $fmt.LineAlignment='Center'
 foreach($pair in @(@($title,62,48),@($small,26,94))){
 $f=[Drawing.Font]::new('Arial',[float]$pair[1],[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
 while($g.MeasureString($pair[0],$f).Width -gt 475){$f=[Drawing.Font]::new('Arial',($f.Size-2),[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)}
 $g.DrawString($pair[0],$f,$ink,([Drawing.PointF]::new(($x+256),($y+$pair[2]))),$fmt)
 }
}
Plaque 0 'RELAY  07' 'FOREST   /   RADIO SERVICE' '223731' 'f4e8c7'
Plaque 1 'DANGER' 'HIGH VOLTAGE' '962e1d' 'fff3db'
Plaque 2 'FIELD POWER' 'G - 4500    /    AC   120 V' '222728' 'f5ce78'
Plaque 3 '121.500' 'VHF    /    AIR BAND' '102d2c' '95fdd1'
Plaque 4 'RADIO' 'EMERGENCY USE ONLY' 'bd9a42' '1e2423'
Plaque 5 'EXIT' 'KEEP CLEAR' '28483e' 'f2f0d8'
Plaque 6 'FUEL' 'UNLEADED ONLY' '292b2a' 'efcf91'
Plaque 7 'POWER' 'MAIN DISCONNECT' '242627' 'ece3cf'
Plaque 8 '01' 'TOOLS' '384045' 'e7dcc4'
Plaque 9 '02' 'SPARES' '384045' 'e7dcc4'
Plaque 10 '03' 'SUPPLIES' '384045' 'e7dcc4'
Plaque 11 'FIRE' 'EXTINGUISHER' 'a32922' 'fff0cb'
Plaque 12 'MIC' 'INPUT' '212525' 'dad6bf'
Plaque 13 'LOG BOOK' 'RADIO   /   07' '4d4335' 'e9d5a2'
Plaque 14 'STAND BY' 'CH  09    /    RX' '16211f' 'ffb548'
Plaque 15 'CAUTION' 'HOT EXHAUST' 'eaba5d' '241f1d'
$img.Save((Join-Path $PSScriptRoot 'Labels.png'),[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$img.Dispose()
