<#
Agent-JUJU: check every Yosihealth repo for new Dev pushes before analysing a ticket (user rule, 2026-12-09).
Per repo:
  1. git fetch --all --prune (always; refreshes origin/qa, origin/preprod, origin/master, feature branches)
  2. count commits on the upstream that are not in HEAD
       0  -> "no new changes: pull skipped" (proceed with existing code)
       >0 -> git pull --ff-only, only when the working tree is clean
  - never stashes, resets, switches branches, or discards changes; dirty repos are reported and skipped
Usage:
  powershell -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\skills\agent-juju\scripts\sync-repos.ps1" [-Root C:\Users\Jeevesh\Yosihealth] [-FetchOnly]
If a branch DIVERGED (remote qa was rewritten 2026-11-26; see origin/backup/qa-*), do NOT reset/stash on your own:
analyse with remote refs (git show / git diff / git log origin/qa ...), and ask the user before any
`git reset --hard origin/<branch>` (destroys local-only commits).
#>
param([string]$Root = "$env:USERPROFILE\Yosihealth", [switch]$FetchOnly)
$ErrorActionPreference = 'Continue'
$rows = @()
Get-ChildItem -LiteralPath $Root -Directory | Where-Object { Test-Path (Join-Path $_.FullName '.git') } | ForEach-Object {
  $repo = $_.FullName; $name = $_.Name
  $branch = (git -C $repo branch --show-current 2>$null)
  $before = @{}
  git -C $repo for-each-ref --format='%(refname:short) %(objectname:short)' refs/remotes 2>$null | ForEach-Object { $p = $_ -split ' '; $before[$p[0]] = $p[1] }
  $null = git -C $repo fetch --all --prune --quiet 2>&1
  $fetchOk = ($LASTEXITCODE -eq 0)
  $updated = @()
  git -C $repo for-each-ref --format='%(refname:short) %(objectname:short)' refs/remotes 2>$null | ForEach-Object { $p = $_ -split ' '; if ($before[$p[0]] -ne $p[1]) { $updated += $p[0] } }
  $dirty = @(git -C $repo status --porcelain --untracked-files=no 2>$null).Count
  $up = git -C $repo rev-parse --abbrev-ref '@{u}' 2>$null
  $behind = if ($up) { [int](git -C $repo rev-list --count 'HEAD..@{u}' 2>$null) } else { $null }
  $ahead  = if ($up) { [int](git -C $repo rev-list --count '@{u}..HEAD' 2>$null) } else { $null }
  if (-not $fetchOk) { $res = 'FETCH FAILED (VPN/auth?)' }
  elseif (-not $up) { $res = 'no upstream' }
  elseif ($behind -eq 0) { $res = 'no new changes: pull skipped' }
  elseif ($FetchOnly) { $res = "fetch only ($behind new)" }
  elseif ($ahead -gt 0) { $res = "DIVERGED: local-only $ahead, remote-only $behind -> analyse origin/$branch; ask user before reset" }
  elseif ($dirty -gt 0) { $res = "NEW CHANGES ($behind) but SKIPPED: $dirty local change(s) -> analyse origin/$branch" }
  else {
    $null = git -C $repo pull --ff-only --quiet 2>&1
    $res = if ($LASTEXITCODE -eq 0) { "pulled $behind new commit(s)" } else { 'PULL FAILED' }
  }
  $rows += [pscustomobject]@{ repo = $name; branch = $branch; result = $res; new_remote_refs = ($updated.Count); head = (git -C $repo log -1 --format='%h %cs' 2>$null) }
}
$rows | Format-Table -AutoSize
