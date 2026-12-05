# Restore WSL environment variables for systemd-launched terminals.
def --env restore-wsl-env [
    --dry-run  # Preview changes without modifying anything
    --force    # Check even if WSL_DISTRO_NAME already exists
] {
    let current_distro = ($env.WSL_DISTRO_NAME? | default "")
    let current_path = ($env.PATH? | default [])

    if ($current_distro != "" and not $force) {
        if $dry_run {
            print "Skipped: WSL_DISTRO_NAME is already set."
        }
        return
    }

    if (which wslpath | is-empty) {
        if $dry_run {
            print "Skipped: wslpath is unavailable."
        }
        return
    }

    let uid = (^id -u | str trim)
    let runtime_dir = ($env.XDG_RUNTIME_DIR? | default $"/run/user/($uid)")
    let cache = ($runtime_dir | path join "wsl-env")

    mut cached = ""
    mut source = "cache"

    if ($cache | path exists) {
        $cached = (open --raw $cache)
    }

    if ($cached | str trim | is-empty) {
        $source = "wsl.exe"

        let windows_root = (^wslpath -w / | str trim)
        let distro = ($windows_root | split row '\' | where {|part| $part != ""} | last)
        let wsl_exe = (^wslpath -u 'C:\Windows\System32\wsl.exe' | str trim)

        if ($distro == "" or $wsl_exe == "") {
            print "Unable to identify the WSL distribution or wsl.exe."
            return
        }

        let result = (
            ^timeout 5 $wsl_exe -d $distro --exec printenv WSL_DISTRO_NAME PATH
            | complete
        )

        if $result.exit_code != 0 {
            print "Failed to retrieve the WSL environment."
            return
        }

        $cached = $result.stdout

        if not $dry_run {
            let writable = (^test -w $runtime_dir | complete)

            if $writable.exit_code == 0 {
                let temp = $"($cache).(random uuid)"
                $cached | save --force --raw $temp
                mv --force $temp $cache
            }
        }
    }

    let lines = ($cached | lines)

    if ($lines | length) < 2 {
        print "Invalid WSL environment data."
        return
    }

    let distro = ($lines | first)
    let windows_path = ($lines | get 1 | split row ':' | where {|p| $p != ""})

    let additions = (
        $windows_path
        | uniq
        | where {|p| $p not-in $current_path}
    )

    if $dry_run {
        print $"Source: ($source)"
        print $"Current WSL_DISTRO_NAME: ($current_distro)"
        print $"New WSL_DISTRO_NAME: ($distro)"
        print ""
        print "PATH entries that would be appended:"
        $additions | enumerate | table
        return
    }

    $env.WSL_DISTRO_NAME = $distro
    $env.PATH = ($current_path | append $additions)
}
