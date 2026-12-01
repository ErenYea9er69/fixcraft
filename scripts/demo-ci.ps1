param(
  [Parameter(Mandatory = $true)]
  [ValidateSet('Green', 'Red')]
  [string]$Mode,

  [switch]$LocalOnly
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Push-Location $repoRoot

try {
  $statusLines = @(git status --porcelain)
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not read Git status.'
  }

  # Allow this new helper to be untracked while it is being introduced.
  $unexpectedChanges = @($statusLines | Where-Object { $_ -ne '?? scripts/demo-ci.ps1' })
  if ($unexpectedChanges.Count -gt 0) {
    throw "Commit or stash other changes before running this demo:`n$($unexpectedChanges -join "`n")"
  }

  git fetch origin
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not fetch origin. Check your network and GitHub sign-in, then retry.'
  }

  $runId = "$(Get-Date -Format 'yyyyMMdd-HHmmss')-$([guid]::NewGuid().ToString('N').Substring(0, 6))"
  $modeName = $Mode.ToLowerInvariant()
  $branch = "demo-ci-$modeName-$runId"
  $relativeTestPath = "test/ci-demo-$modeName-$runId.test.js"
  $absoluteTestPath = Join-Path $repoRoot $relativeTestPath

  git switch --create $branch origin/main
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not create a fresh demo branch from origin/main.'
  }

  if ($Mode -eq 'Green') {
    $actual = 42
    $message = 'Green CI demo passed.'
  } else {
    $actual = 0
    $message = 'Intentional failure for the red CI demo.'
  }

  $testSource = @"
import { test } from 'node:test';
import assert from 'node:assert/strict';

test('$Mode CI demo $runId', () => {
  assert.equal($actual, 42, '$message');
});
"@

  $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
  [System.IO.File]::WriteAllText($absoluteTestPath, $testSource, $utf8NoBom)

  git add -- $relativeTestPath
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not stage the generated test file.'
  }

  git commit -m "test: add $modeName CI demo $runId"
  if ($LASTEXITCODE -ne 0) {
    throw 'Could not commit the generated test file. Check your Git author settings.'
  }

  if ($LocalOnly) {
    Write-Host "Prepared local $Mode demo on branch $branch (not pushed)."
    Write-Host "Test file: $relativeTestPath"
    Write-Host "To run it locally: npm test"
    Write-Host "To publish it: git push --set-upstream origin $branch"
    return
  }

  git push --set-upstream origin $branch
  if ($LASTEXITCODE -ne 0) {
    throw "The local demo branch is ready, but push failed. Retry with: git push --set-upstream origin $branch"
  }

  $compareUrl = "https://github.com/ErenYea9er69/fixcraft/compare/main...$branch?expand=1"
  Write-Host "Pushed the $Mode demo branch: $branch"
  Write-Host "Open a pull request: $compareUrl"
  if ($Mode -eq 'Red') {
    Write-Host 'Expected result: the test jobs fail; do not merge this pull request.'
  } else {
    Write-Host 'Expected result: both test jobs pass. Open the pull request Checks tab to show the PR-triggered run.'
  }
} finally {
  Pop-Location
}
