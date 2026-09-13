const script_dir = path self .
const config_path = ($script_dir | path join "skills.json")

def main [] {
    let config = open $config_path

    for entry in $config {
        print $"Installing skills from ($entry.repo): ($entry.skills | str join ', ')"

        mut args = [
            "skills"
            "add"
            $entry.repo
            "--global"
            "--yes"
        ]

        for skill in $entry.skills {
            $args = [
                ...$args
                "--skill"
                $skill
            ]
        }

        let result = (
            ^npx --yes ...$args
            | complete
        )

        if $result.exit_code != 0 {
            print --stderr $result.stderr

            error make {
                msg: $"Failed to install skills from ($entry.repo)"
            }
        }

        if not ($result.stdout | is-empty) {
            print $result.stdout
        }
    }

    print "All skills installed."
}
