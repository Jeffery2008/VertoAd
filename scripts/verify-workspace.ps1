$ErrorActionPreference = "Stop"

Write-Host "VertoAD workspace verification"

$requiredPaths = @(
  "goal.md",
  "AGENT.md",
  ".gitmodules",
  "frontend",
  "backend",
  "docs/architecture.md",
  "deployments/docker-compose.local.yml"
)

foreach ($path in $requiredPaths) {
  if (-not (Test-Path $path)) {
    throw "Missing required path: $path"
  }
  Write-Host "ok $path"
}

$git = Get-Command git -ErrorAction SilentlyContinue
if ($null -eq $git) {
  Write-Warning "git is not available on PATH; real repository/submodule initialization could not be verified."
} else {
  git status --short --branch
}

if (Test-Path "frontend/package.json") {
  Write-Host "ok frontend/package.json"
}

if (Test-Path "backend/composer.json") {
  Write-Host "ok backend/composer.json"
}

Write-Host "Workspace structure checks completed."

