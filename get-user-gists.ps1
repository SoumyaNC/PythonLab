param(
  [Parameter(Mandatory=$true)]
  [string]$Org
)

function Get-UserRows {
  param($User, $Role, $Type)

  $lines = @(gh api --paginate /users/$User/gists --jq '.[] | [.id, .html_url, .public, .description] | @tsv' 2>&1)
  if ($LASTEXITCODE -ne 0) {
    Write-Warning "Gists not readable for $User (exit $LASTEXITCODE): $($lines -join ' ')"
    $lines = @()
  }
  $lines = @($lines | Where-Object { $_ -and $_ -notmatch '^gh:' })

  if ($lines.Count -eq 0) {
    [pscustomobject]@{ User=$User; Role=$Role; Type=$Type; GistId=""; Url=""; Public=""; Description="" }
    return
  }

  foreach ($line in $lines) {
    $f = $line -split "`t"
    [pscustomobject]@{ User=$User; Role=$Role; Type=$Type; GistId=$f[0]; Url=$f[1]; Public=$f[2]; Description=$f[3] }
  }
}

$rows = @()

# Organisation members
$members = @(gh api --paginate /orgs/$Org/members --jq '.[].login' 2>&1 | Where-Object { $_ -and $_ -notmatch '^gh:' })
foreach ($user in $members) {
  $role = gh api /orgs/$Org/memberships/$user --jq .role 2>$null
  if (-not $role) { $role = "unknown" }
  $rows += Get-UserRows -User $user -Role $role -Type "member"
}

# Outside collaborators (owners only)
$outside = @(gh api --paginate /orgs/$Org/outside_collaborators --jq '.[].login' 2>&1 | Where-Object { $_ -and $_ -notmatch '^gh:' })
if ($LASTEXITCODE -eq 0) {
  foreach ($user in $outside) {
    $rows += Get-UserRows -User $user -Role "outside collaborator" -Type "outside"
  }
} else {
  Write-Warning "Outside collaborators could not be read. Check that you are an owner."
}

$file = "users-gists-$Org.csv"
$rows | Export-Csv -Path $file -NoTypeInformation
"Exported $($rows.Count) rows to $file"
