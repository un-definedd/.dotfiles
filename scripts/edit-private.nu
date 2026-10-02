#!/usr/bin/env nu
# Edit home/private.yaml.age: decrypt to a temp file, open $EDITOR, re-encrypt on save.
def main [] {
  let src = $env.FILE_PWD | path dirname | path join "home" "private.yaml.age"
  let tmp = mktemp --suffix .yaml
  try {
    chezmoi decrypt $src | save -f $tmp
    let before = open --raw $tmp | hash sha256
    run-external ($env.EDITOR? | default "nvim") $tmp
    if (open --raw $tmp | hash sha256) == $before {
      print "unchanged"
    } else {
      open --raw $tmp | from yaml | ignore  # refuse to encrypt invalid YAML
      chezmoi encrypt --output $src $tmp
      print $"re-encrypted ($src)"
    }
  } catch {|e| rm -f $tmp; error make {msg: $e.msg} }
  rm -f $tmp
}
