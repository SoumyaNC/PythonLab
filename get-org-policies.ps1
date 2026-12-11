param(
  [Parameter(Mandatory=$true)]
  [string]$Org
)

$rows = New-Object System.Collections.Generic.List[object]

function Add-Row {
  param($Policy, $Setting, $Value, $Status)
  $rows.Add([pscustomobject]@{ Policy=$Policy; Setting=$Setting; Value=$Value; Status=$Status })
}

function Get-Policy {
  param([string]$Name, [string]$Path)

  $out = gh api $Path 2>&1
  if ($LASTEXITCODE -ne 0) {
    $msg = (($out -join " ") -replace '\s+', ' ').Trim()
    Add-Row $Name "(endpoint)" $Path "NOT READABLE: $msg"
    Write-Warning "$Name not readable: $msg"
    return
  }

  $text = ($out -join "`n").Trim()
  if (-not $text) {
    Add-Row $Name "(endpoint)" $Path "OK (empty)"
    return
  }

  try {
    $data = $text | ConvertFrom-Json
  } catch {
    Add-Row $Name "(endpoint)" $Path "PARSE ERROR"
    return
  }

  Add-Row $Name "(endpoint)" $Path "OK"

  $items = @($data)
  $i = 0
  foreach ($item in $items) {
    $i++
    $label = if ($items.Count -gt 1) { "$Name[$i]" } else { $Name }

    if ($item -is [string]) {
      Add-Row $label "value" "$item" "OK"
      continue
    }

    foreach ($p in $item.PSObject.Properties) {
      $v = $p.Value
      if ($v -is [System.Management.Automation.PSCustomObject] -or $v -is [System.Array]) {
        $v = ($v | ConvertTo-Json -Depth 5 -Compress)
      }
      Add-Row $label $p.Name "$v" "OK"
    }
  }
}

# Organisation core settings
Get-Policy "org"                 "/orgs/$Org"

# Actions permissions
Get-Policy "actions_permissions" "/orgs/$Org/actions/permissions"
Get-Policy "actions_workflow"    "/orgs/$Org/actions/permissions/workflow"
Get-Policy "actions_allowed"     "/orgs/$Org/actions/permissions/selected-actions"

# Rulesets, security configurations, runners, webhooks
Get-Policy "rulesets"            "/orgs/$Org/rulesets"
Get-Policy "code_security"       "/orgs/$Org/code-security/configurations"
Get-Policy "runners"             "/orgs/$Org/actions/runners"
Get-Policy "webhooks"            "/orgs/$Org/hooks"

# Copilot (owners only)
Get-Policy "copilot_billing"     "/orgs/$Org/copilot/billing"

$file = "org-policies-$Org.csv"
$rows | Export-Csv -Path $file -NoTypeInformation
"Exported $($rows.Count) rows to $file"