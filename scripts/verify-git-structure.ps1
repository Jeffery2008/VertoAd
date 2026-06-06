$ErrorActionPreference = "Stop"

Write-Host "VertoAD Git structure verification"

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$gitPath = "E:\Program Files\Git\cmd\git.exe"
if (Test-Path $gitPath) {
  $git = $gitPath
} else {
  $gitCommand = Get-Command git -ErrorAction SilentlyContinue
  if ($null -eq $gitCommand) {
    throw "git is not available on PATH and was not found at $gitPath"
  }
  $git = $gitCommand.Source
}

$failures = New-Object System.Collections.Generic.List[string]

function Add-Failure {
  param([string] $Message)
  $script:failures.Add($Message) | Out-Null
  Write-Host "FAIL $Message" -ForegroundColor Red
}

function Add-Ok {
  param([string] $Message)
  Write-Host "ok   $Message" -ForegroundColor Green
}

function Add-Warn {
  param([string] $Message)
  Write-Host "warn $Message" -ForegroundColor Yellow
}

function Invoke-Git {
  param(
    [string[]] $Arguments,
    [string] $WorkingDirectory = $root,
    [switch] $AllowFailure
  )

  $output = & $git -C $WorkingDirectory @Arguments 2>&1
  $exitCode = $LASTEXITCODE
  if ($exitCode -ne 0 -and -not $AllowFailure) {
    throw "git $($Arguments -join ' ') failed in ${WorkingDirectory}: $output"
  }

  return [pscustomobject]@{
    ExitCode = $exitCode
    Output = $output
  }
}

$parentRoot = Invoke-Git @("rev-parse", "--show-toplevel")
if ($parentRoot.Output -eq $root.Replace("\", "/")) {
  Add-Ok "parent repository root is $root"
} else {
  Add-Failure "parent repository root mismatch: $($parentRoot.Output)"
}

$parentBranch = Invoke-Git @("branch", "--show-current")
if ($parentBranch.Output -eq "dev") {
  Add-Ok "parent branch is dev"
} else {
  Add-Failure "parent branch is '$($parentBranch.Output)', expected dev"
}

if (Test-Path ".gitmodules") {
  Add-Ok ".gitmodules exists"
} else {
  Add-Failure ".gitmodules is missing"
}

$expectedSubmodules = @("frontend", "backend")
foreach ($name in $expectedSubmodules) {
  $path = Invoke-Git @("config", "--file", ".gitmodules", "--get", "submodule.$name.path") -AllowFailure
  $url = Invoke-Git @("config", "--file", ".gitmodules", "--get", "submodule.$name.url") -AllowFailure
  $branch = Invoke-Git @("config", "--file", ".gitmodules", "--get", "submodule.$name.branch") -AllowFailure

  if ($path.ExitCode -eq 0 -and $path.Output -eq $name) {
    Add-Ok ".gitmodules has submodule.$name.path=$name"
  } else {
    Add-Failure ".gitmodules missing or incorrect submodule.$name.path"
  }

  if ($url.ExitCode -eq 0 -and -not [string]::IsNullOrWhiteSpace($url.Output)) {
    if ($url.Output -match "^(\.\./vertoad-(frontend|backend)\.git|PLACEHOLDER|https://|git@)") {
      Add-Ok ".gitmodules has submodule.$name.url=$($url.Output)"
    } else {
      Add-Warn ".gitmodules submodule.$name.url is unusual: $($url.Output)"
    }
  } else {
    Add-Failure ".gitmodules missing submodule.$name.url"
  }

  if ($branch.ExitCode -eq 0 -and $branch.Output -eq "dev") {
    Add-Ok ".gitmodules has submodule.$name.branch=dev"
  } else {
    Add-Failure ".gitmodules missing or incorrect submodule.$name.branch"
  }
}

$indexEntries = Invoke-Git @("ls-files", "--stage", "--", "frontend", "backend")
foreach ($name in $expectedSubmodules) {
  if ($indexEntries.Output -match "160000\s+[0-9a-f]{40}\s+0\s+$name") {
    Add-Ok "parent index tracks $name as a gitlink"
  } else {
    Add-Failure "parent index does not track $name as a submodule gitlink"
  }
}

foreach ($name in $expectedSubmodules) {
  $subPath = Join-Path $root $name
  if (-not (Test-Path $subPath)) {
    Add-Failure "$name directory is missing"
    continue
  }

  if (Test-Path (Join-Path $subPath ".git")) {
    Add-Ok "$name has its own .git metadata"
  } else {
    Add-Failure "$name has no .git metadata"
  }

  $subRoot = Invoke-Git @("rev-parse", "--show-toplevel") $subPath -AllowFailure
  if ($subRoot.ExitCode -eq 0) {
    Add-Ok "$name repository root is $($subRoot.Output)"
  } else {
    Add-Failure "$name is not a valid Git repository"
    continue
  }

  $subBranch = Invoke-Git @("branch", "--show-current") $subPath -AllowFailure
  if ($subBranch.Output -eq "dev") {
    Add-Ok "$name branch is dev"
  } else {
    Add-Failure "$name branch is '$($subBranch.Output)', expected dev"
  }

  $remotes = Invoke-Git @("remote", "-v") $subPath -AllowFailure
  if ($remotes.Output.Count -gt 0) {
    Add-Ok "$name has remotes configured"
  } else {
    Add-Warn "$name has no remotes configured yet"
  }
}

foreach ($ignoredPath in @("node_modules/", "dist/")) {
  $frontendIgnored = Invoke-Git @("check-ignore", "-q", $ignoredPath) (Join-Path $root "frontend") -AllowFailure
  if ($frontendIgnored.ExitCode -eq 0) {
    Add-Ok "frontend ignores $ignoredPath"
  } else {
    Add-Failure "frontend does not ignore $ignoredPath"
  }
}

foreach ($ignoredPath in @("vendor/", "build/", "dist/")) {
  $backendIgnored = Invoke-Git @("check-ignore", "-q", $ignoredPath) (Join-Path $root "backend") -AllowFailure
  if ($backendIgnored.ExitCode -eq 0) {
    Add-Ok "backend ignores $ignoredPath"
  } else {
    Add-Failure "backend does not ignore $ignoredPath"
  }
}

Write-Host ""
Write-Host "Parent status:"
& $git -C $root status --short --branch

Write-Host ""
Write-Host "Frontend status:"
& $git -C (Join-Path $root "frontend") status --short --branch

Write-Host ""
Write-Host "Backend status:"
& $git -C (Join-Path $root "backend") status --short --branch

Write-Host ""
if ($failures.Count -gt 0) {
  Write-Host "Git structure verification failed with $($failures.Count) issue(s)." -ForegroundColor Red
  exit 1
}

Write-Host "Git structure verification passed." -ForegroundColor Green
