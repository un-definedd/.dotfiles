def compact-k [tokens: float] {
  let value = ($tokens / 1000 | math round --precision 1)
  let whole = ($value | math round)
  if $value == $whole { $whole | into string } else { $value | into string }
}

def main [] {
  let quota = (^gh api copilot_internal/user | from json).quota_snapshots.premium_interactions
  let used = ($quota.credits_used | into float)
  let entitlement = ($quota.entitlement | into float)
  let used_label = $"(compact-k $used)k"
  let entitlement_label = $"(compact-k $entitlement)k"

  {
    used: $used_label
    entitlement: $entitlement_label
    used_exact: ($used | into int | into string)
    entitlement_exact: ($entitlement | into int | into string)
  } | to json --raw
}
