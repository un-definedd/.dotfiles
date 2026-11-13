const schemes = path self ../home/dot_config/wallust/colorschemes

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

def check-scheme [file: path] {
    let s = open $file
    let bg = rgb $s.special.background
    let fg = rgb $s.special.foreground
    let surface = rgb $s.colors.color0
    let apart = delta-e (rgb $s.colors.color1) (rgb $s.colors.color2)
    let text = [1 2 3 4 5 6 7 8 9 10 11 12 13 14 15] | each {|i| [$"color($i)" (rgb ($s.colors | get $"color($i)")) $bg 4.5] }
    [
        [foreground $fg $bg 7.0]
        [accent (rgb $s.special.cursor) $bg 4.5]
        ...$text
        ["foreground on surface" $fg $surface 4.5]
        ["color15 on surface" (rgb $s.colors.color15) $surface 4.5]
    ] | each {|r|
        let got = ratio $r.1 $r.2
        {theme: ($file | path parse | get stem), role: $r.0, value: $got, min: $r.3, ok: ($got >= $r.3)}
    } | append {theme: ($file | path parse | get stem), role: "color1 vs color2 (delta E)", value: $apart, min: 20.0, ok: ($apart >= 20.0)}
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
