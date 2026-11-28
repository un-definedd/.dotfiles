const schemes = path self ../home/dot_config/wallust/exact_colorschemes

def channel [v: float] {
    let c = $v / 255
    if $c <= 0.03928 { $c / 12.92 } else { (($c + 0.055) / 1.055) ** 2.4 }
}

def rgb [hex: string] {
    let h = $hex | str trim --left --char '#'
    [0 2 4] | each {|i| $h | str substring $i..($i + 1) | into int --radix 16 | into float }
}

def luminance [c: list<float>] {
    let l = $c | each {|v| channel $v }
    0.2126 * $l.0 + 0.7152 * $l.1 + 0.0722 * $l.2
}

def ratio [a: list<float>, b: list<float>] {
    let la = luminance $a
    let lb = luminance $b
    ((([$la $lb] | math max) + 0.05) / (([$la $lb] | math min) + 0.05)) | math round --precision 2
}

def lab [c: list<float>] {
    let l = $c | each {|v| channel $v }
    let x = (0.4124 * $l.0 + 0.3576 * $l.1 + 0.1805 * $l.2) / 0.95047
    let y = 0.2126 * $l.0 + 0.7152 * $l.1 + 0.0722 * $l.2
    let z = (0.0193 * $l.0 + 0.1192 * $l.1 + 0.9505 * $l.2) / 1.08883
    let f = [$x $y $z] | each {|t| if $t > 0.008856 { $t ** (1 / 3) } else { 7.787 * $t + 16 / 116 } }
    [(116 * $f.1 - 16) (500 * ($f.0 - $f.1)) (200 * ($f.1 - $f.2))]
}

def delta-e [a: list<float>, b: list<float>] {
    let p = lab $a
    let q = lab $b
    (($p.0 - $q.0) ** 2 + ($p.1 - $q.1) ** 2 + ($p.2 - $q.2) ** 2) | math sqrt | math round --precision 2
}

def hue-sat [c: list<float>] {
    let r = $c.0 / 255
    let g = $c.1 / 255
    let b = $c.2 / 255
    let mx = [$r $g $b] | math max
    let mn = [$r $g $b] | math min
    let d = $mx - $mn
    let l = ($mx + $mn) / 2
    let s = if $d == 0 { 0.0 } else { $d / (1 - (2 * $l - 1 | math abs)) }
    let h = if $d == 0 { 0.0 } else if $mx == $r {
        60 * ((($g - $b) / $d) + (if $g < $b { 6 } else { 0 }))
    } else if $mx == $g {
        60 * ((($b - $r) / $d) + 2)
    } else {
        60 * ((($r - $g) / $d) + 4)
    }
    {h: ((($h | math round) mod 360) | into int), s: (($s * 100) | math round | into int)}
}

def in-hue [h: int, lo: int, hi: int] {
    if $lo <= $hi { $h >= $lo and $h <= $hi } else { $h >= $lo or $h <= $hi }
}

def check-scheme [file: path] {
    let name = $file | path parse | get stem
    let s = open $file
    let bg = rgb $s.special.background
    let fg = rgb $s.special.foreground
    let surface = rgb $s.colors.color0
    let c8 = rgb $s.colors.color8
    let apart = delta-e (rgb $s.colors.color1) (rgb $s.colors.color2)
    let text = [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15] | each {|i| [$"color($i)" (rgb ($s.colors | get $"color($i)")) $bg 4.5] }
    let contrast = [
        [foreground $fg $bg 7.0]
        [accent (rgb $s.special.cursor) $bg 4.5]
        ...$text
        ["foreground on surface" $fg $surface 4.5]
        ["color15 on surface" (rgb $s.colors.color15) $surface 4.5]
    ] | each {|r|
        let got = ratio $r.1 $r.2
        {theme: $name, role: $r.0, value: $got, min: $r.3, ok: ($got >= $r.3)}
    }
    let fg_lum = luminance $fg
    let c8_lum = luminance $c8
    let muted = {
        theme: $name
        role: "color8 < foreground (lum)"
        value: ($c8_lum | math round --precision 2)
        min: $"< ($fg_lum | math round --precision 2)"
        ok: ($c8_lum < $fg_lum)
    }
    let hues = [
        [color1 red 330 25]
        [color2 green 65 165]
        [color3 yellow 25 75]
        [color4 blue 165 260]
        [color5 magenta 235 355]
        [color6 cyan 110 215]
    ] | each {|spec|
        let hs = hue-sat (rgb ($s.colors | get $spec.0))
        {
            theme: $name
            role: $"($spec.0) hue - ($spec.1)"
            value: $"($hs.h)°/($hs.s)%"
            min: $"($spec.2)°–($spec.3)°"
            ok: ($hs.s >= 5 and (in-hue $hs.h $spec.2 $spec.3))
        }
    }
    $contrast
    | append {theme: $name, role: "color1 vs color2 (delta E)", value: $apart, min: 20.0, ok: ($apart >= 20.0)}
    | append $muted
    | append $hues
}

def main [...themes: string, --all] {
    let files = if ($themes | is-empty) {
        glob $"($schemes)/*.json"
    } else {
        $themes | each {|t| $schemes | path join $"($t).json" }
    }
    let rows = $files | each {|f| check-scheme $f } | flatten
    let failed = $rows | where not ok
    if $all { print ($rows | table) } else if ($failed | is-not-empty) { print ($failed | table) }
    if ($failed | is-not-empty) { exit 1 }
    print $"($files | length) themes pass"
}
