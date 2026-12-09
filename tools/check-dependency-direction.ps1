# check-dependency-direction.ps1
# Enforce the dependency-direction rule (.trae/skills/principle-dependency-direction):
#   - db/, domain/, platform/, notifications/ must not import ui/ (main.dart is the
#     composition root and is exempt; db/ <-> domain/ mutual is by design).
#   - ui/<feature>/ must not import another feature directory.
#     Hub directories are exempt in both directions: ui/shell/ composes pages,
#     ui/detail/, plus ui/prototype/ (to be discarded). Cross-feature shared code
#     belongs in ui/shared/. Files directly under ui/ (app_shell.dart, theme.dart)
#     are composition roots.
# Exit 0 when clean; exit 1 and print each violation otherwise.
param(
  # Repository root; defaults to two levels up from this script.
  [string]$RepoRoot = ''
)
$ErrorActionPreference = 'Stop'
if (-not $RepoRoot) {
  $RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
}
$libDir = Join-Path $RepoRoot 'lib'
if (-not (Test-Path -LiteralPath $libDir)) { Write-Host "FAIL: lib dir not found: $libDir"; exit 1 }

$exemptFeatures = @('shell', 'detail', 'prototype')
$violations = New-Object System.Collections.Generic.List[string]

$files = Get-ChildItem -LiteralPath $libDir -Recurse -Filter *.dart |
  Where-Object { $_.Name -notlike '*.g.dart' }

foreach ($f in $files) {
  $relPath = $f.FullName.Substring($libDir.Length + 1).Replace('\', '/')
  $segments = $relPath -split '/'
  $srcDir = $segments[0]
  $srcFeature = if ($srcDir -eq 'ui' -and $segments.Count -ge 2) { $segments[1] } else { '' }

  $lines = [System.IO.File]::ReadAllLines($f.FullName)
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $line = $lines[$i]
    if ($line -notmatch '^\s*(?:import|export|part)\s') { continue }
    if ($line -notmatch "['""]([^'""]+)['""]") { continue }
    $uri = $Matches[1]
    if ($uri -eq 'app_database.g.dart') { continue }
    if ($uri.StartsWith('dart:')) { continue }
    if ($uri.StartsWith('package:')) {
      if ($uri.StartsWith('package:monotask/')) {
        $target = $uri.Substring('package:monotask/'.Length)
      } else { continue }
    } else {
      # Resolve relative URI against the file's directory, then normalize.
      $baseDir = $f.Directory.FullName
      $targetPath = [System.IO.Path]::GetFullPath((Join-Path $baseDir $uri))
      if (-not $targetPath.StartsWith($libDir, [System.StringComparison]::OrdinalIgnoreCase)) {
        $violations.Add("${relPath}:$($i + 1) imports outside lib/: $uri")
        continue
      }
      $target = $targetPath.Substring($libDir.Length + 1).Replace('\', '/')
    }
    if ($target -notmatch '^ui/') { continue }
    if (@('db', 'domain', 'platform', 'notifications') -contains $srcDir) {
      $violations.Add("${relPath}:$($i + 1) reverse dependency ($srcDir -> ui/): $uri")
      continue
    }
    if ($srcDir -ne 'ui') { continue }
    if ($exemptFeatures -contains $srcFeature) { continue }
    # Cross-feature check only applies to files inside ui/<feature>/ subdirs.
    if ($segments.Count -lt 3) { continue }
    $m = [regex]::Match($target, '^ui/([^/]+)(?:/.+)?\.dart$')
    if (-not $m.Success) { continue }
    # Files directly under ui/ (tokens.dart, theme.dart, app_shell.dart) are
    # shared infrastructure or composition roots; only subdir targets are features.
    if ($target -notmatch '^ui/[^/]+/.+\.dart$') { continue }
    $dstFeature = $m.Groups[1].Value
    if ($dstFeature -eq $srcFeature) { continue }
    if (@('shared', 'shell', 'detail') -contains $dstFeature) { continue }
    $violations.Add("${relPath}:$($i + 1) cross-feature import (ui/$srcFeature -> ui/$dstFeature): $uri")
  }
}

if ($violations.Count -gt 0) {
  Write-Host "FAIL: $($violations.Count) dependency-direction violation(s):"
  foreach ($v in $violations) { Write-Host "  $v" }
  exit 1
}
Write-Host 'OK: dependency direction clean.'
exit 0
