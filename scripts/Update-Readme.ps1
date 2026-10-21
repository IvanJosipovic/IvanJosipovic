[CmdletBinding()]
param(
    [switch] $Check,
    [switch] $RefreshDescriptions
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dataPath = Join-Path $root 'data/readme.json'
$schemaPath = Join-Path $root 'data/readme.schema.json'
$readmePath = Join-Path $root 'README.md'

$jsonText = Get-Content -LiteralPath $dataPath -Raw
if (-not (Test-Json -Json $jsonText -SchemaFile $schemaPath)) {
    throw "'$dataPath' does not conform to '$schemaPath'."
}
$data = $jsonText | ConvertFrom-Json

# The generated README is also a cache, avoiding a GitHub API request for every
# project on every run. HEAD is a fallback when the working README was regenerated.
$cachedReadmes = [System.Collections.Generic.List[string]]::new()
if (Test-Path -LiteralPath $readmePath) {
    $cachedReadmes.Add([System.IO.File]::ReadAllText($readmePath))
}
$gitReadme = & git -C $root show HEAD:README.md 2>$null
if ($LASTEXITCODE -eq 0 -and $gitReadme) {
    $cachedReadmes.Add(($gitReadme -join "`n"))
}
$lastGitHubRequest = $null

$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('## Connect with me')
$lines.Add('<div align="center">')
foreach ($link in $data.socialLinks) {
    $lines.Add("<a href=`"$($link.url)`" target=`"_blank`">")
    $lines.Add("<img src=`"https://img.shields.io/badge/$($link.name)-%23$($link.color).svg?&style=for-the-badge&logo=$($link.name)&logoColor=white`" alt=`"$($link.name)`" style=`"margin-bottom: 5px;`" />")
    $lines.Add('</a>')
}
$lines.Add('</div>')
$lines.Add('')

if ($data.stats) {
    $username = $data.username
    $lines.Add("![$username's GitHub stats](https://github-readme-stats.vercel.app/api?username=$username&show_icons=true&theme=dark)")
    $lines.Add("![Top Langs](https://github-readme-stats.vercel.app/api/top-langs/?username=$username&theme=dark&layout=compact)")
    $lines.Add('')
}

foreach ($section in $data.sections) {
    $lines.Add("## $($section.title)")
    $lines.Add('')
    foreach ($project in $section.projects) {
        $repoUri = [Uri]$project.repoUrl.TrimEnd('/')
        $owner, $name = $repoUri.AbsolutePath.Trim('/').Split('/', 2)
        $apiUri = "https://api.github.com/repos/$owner/$name"
        $headers = @{ Accept = 'application/vnd.github+json'; 'User-Agent' = 'IvanJosipovic-README-Generator/1.0' }
        if ($env:GITHUB_TOKEN) {
            $headers.Authorization = "Bearer $env:GITHUB_TOKEN"
        }
        $projectPattern = '(?m)^\[' + [Regex]::Escape($name) + '\]\(' + [Regex]::Escape($project.repoUrl) + '\)(?: \*\*\(Pre-release\)\*\*)?(?: - (.*))?$'
        $cachedDescription = $null
        foreach ($cachedReadme in $cachedReadmes) {
            $cachedMatch = [Regex]::Match($cachedReadme, $projectPattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
            if ($cachedMatch.Success -and -not [string]::IsNullOrWhiteSpace($cachedMatch.Groups[1].Value)) {
                $cachedDescription = $cachedMatch.Groups[1].Value -replace '\s+\*\*\(Pre-release\)\*\*\s*$', ''
                break
            }
        }

        $description = $cachedDescription
        if ($RefreshDescriptions -or [string]::IsNullOrWhiteSpace($description)) {
            try {
                # Space uncached/refresh requests so repeated repositories are not hit in a burst.
                if ($lastGitHubRequest) {
                    Start-Sleep -Seconds 1
                }
                $lastGitHubRequest = Get-Date
                $repository = Invoke-RestMethod -Uri $apiUri -Headers $headers
                $description = $repository.description
            } catch {
                Write-Warning "Could not fetch repository metadata from GitHub ($apiUri); retaining the cached description when available. $($_.Exception.Message)"
            }
        }

        $description = $description -replace '\s+\*\*\(Pre-release\)\*\*\s*$', ''
        $projectLink = "[$name]($($project.repoUrl))"
        if ($project.preRelease) {
            $projectLink += ' **(Pre-release)**'
        }
        if ([string]::IsNullOrWhiteSpace($description)) {
            $projectLine = $projectLink
        } else {
            $projectLine = "$projectLink - $description"
        }
        $lines.Add($projectLine)
        $lines.Add('')

        $lines.Add("![GitHub stars](https://img.shields.io/github/stars/$owner/$name)")
        $lines.Add("![GitHub forks](https://img.shields.io/github/forks/$owner/$name)")
        $lines.Add("![GitHub top language](https://img.shields.io/github/languages/top/$owner/$name)")
        $lines.Add("![GitHub pull requests](https://img.shields.io/github/issues-pr/$owner/$name)")
        if ($project.projectType -eq 'NuGet') {
            $nugetPackageName = if ($project.nugetPackageId) { $project.nugetPackageId } else { $name }
            $packageId = [Uri]::EscapeDataString($nugetPackageName)
            $lines.Add("[![NuGet downloads (including prereleases)](https://img.shields.io/nuget/dt/$packageId)](https://www.nuget.org/packages/$packageId)")
        } elseif ($project.projectType -eq 'Docker') {
            $lines.Add("[![Docker](https://img.shields.io/badge/Docker-Container-2496ED?logo=docker&logoColor=white)]($($project.repoUrl))")
        }
        $lines.Add('')
    }
}

$content = ($lines -join "`n").TrimEnd() + "`n"
if ($Check) {
    if (-not (Test-Path -LiteralPath $readmePath) -or (Get-Content -LiteralPath $readmePath -Raw) -replace "`r`n", "`n" -cne $content) {
        throw 'README.md is out of date. Run: pwsh -File scripts/Update-Readme.ps1'
    }
    Write-Host 'README.md is up to date.'
} else {
    [System.IO.File]::WriteAllText($readmePath, $content, [System.Text.UTF8Encoding]::new($false))
    Write-Host 'Updated README.md from data/readme.json.'
}
