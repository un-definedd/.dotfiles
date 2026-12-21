{{- range .wallust -}}
{{- if and (eq .name "dbeaver") (eq .context $.context) -}}
{{- $bundle := dir (dir .windows) | replace "\\" "/" -}}
{{- $parts := splitList "_" (base $bundle) -}}
{{- $id := first $parts -}}
{{- $version := last $parts -}}
# Scoop upgrades can replace SimpleConfigurator's bundles.info.
def register-dbeaver [] {
  let scoop = $env.SCOOP? | default ($nu.home-dir | path join "scoop")
  let dbeaver_bundle = $nu.home-dir | path join {{ $bundle | quote }}
  let bundles_info = $scoop | path join "apps" "dbeaver" "current" "configuration" "org.eclipse.equinox.simpleconfigurator" "bundles.info"
  if ($bundles_info | path exists) and ($dbeaver_bundle | path exists) {
    let uri_path = $dbeaver_bundle
      | str replace --all '\' '/'
      | str trim --right --char '/'
      | str replace --all '%' '%25'
      | str replace --all ' ' '%20'
      | str replace --all '#' '%23'
      | str replace --all '?' '%3F'
    let entry = $"{{ $id }},{{ $version }},file:/($uri_path)/,4,false"
    let lines = open --raw $bundles_info | lines
    if $entry not-in $lines {
      $lines
      | where {|l| not ($l | str starts-with "{{ $id }},") }
      | append $entry
      | str join (char nl)
      | $"($in)(char nl)"
      | save -f $bundles_info
    }
  }
}
register-dbeaver
{{- end -}}
{{- end -}}
