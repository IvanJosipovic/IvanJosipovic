# Updating the profile README

Edit `data/readme.json`; its structure is defined by `data/readme.schema.json`.
Each project entry only needs its GitHub repository URL and an optional
`projectType` (`"NuGet"`, `"Docker"`, or omitted). The generator fetches the
repository description from the GitHub API and creates standard badges for
that project type. For NuGet projects whose package ID differs from the
repository name, set the optional `nugetPackageId` override. Set `preRelease`
to `true` to mark projects without a stable release. Then
generate and validate the README locally with PowerShell 7:

```powershell
./scripts/Update-Readme.ps1
```

Descriptions already present in `README.md` are reused to avoid repeated
GitHub API requests. To explicitly refresh them, run
`./scripts/Update-Readme.ps1 -RefreshDescriptions`; refresh requests are spaced
one second apart.

The generator uses the GitHub API to fetch project descriptions. Set a
`GITHUB_TOKEN` environment variable when running locally to avoid the
unauthenticated API rate limit.

To validate the JSON and check that the committed README is already current:

```powershell
./scripts/Update-Readme.ps1 -Check
```

The GitHub Actions workflow runs the same script when the JSON, schema, or
generator changes on `main`, then opens or updates a pull request for any
resulting `README.md` change.
