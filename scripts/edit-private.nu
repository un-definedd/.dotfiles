#!/usr/bin/env nu
def main [] {
  let src = $env.FILE_PWD | path dirname | path join "home" "private.yaml.age"
  let tmp = mktemp --suffix .yaml
  try {
    chezmoi decrypt $src | save -f $tmp
    let before = open --raw $tmp | hash sha256
    let editor = $env.EDITOR? | default "nvim"
    mut discard = false
    loop {
      run-external $editor $tmp
      let err = try { open --raw $tmp | from yaml | ignore; "" } catch {|e| $e.msg }
      if ($err | is-empty) { break }
      if (input $"invalid YAML: ($err)\nenter to edit again, q to discard: ") == "q" {
        $discard = true
        break
      }
    }
    if $discard {
      print "discarded"
    } else if (open --raw $tmp | hash sha256) == $before {
      print "unchanged"
    } else {
      chezmoi encrypt --output $src $tmp
      print $"re-encrypted ($src)"
    }
  } catch {|e| rm -f $tmp; error make {msg: $e.msg} }
  rm -f $tmp
}
