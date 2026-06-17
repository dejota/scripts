function cpu {
    param(
        [int]$MinDays = 7,
        [string]$PackageJsonPath = ".\package.json"
    )

    $resolvedPath = Resolve-Path $PackageJsonPath -ErrorAction SilentlyContinue
    if (-not $resolvedPath) {
        Write-Host "❌ No package.json found in current directory." -ForegroundColor Red
        return
    }

    function ConvertTo-Version {
        param([string]$v)
        # Pad short versions: "4" -> "4.0.0", "4.1" -> "4.1.0"
        $parts = $v -split '\.'
        while ($parts.Count -lt 3) { $parts += '0' }
        try { return [version]($parts -join '.') } catch { return $null }
    }

    function Fetch-PackageResults {
        param($deps, [int]$MinDays)

        $results = @()
        $errors  = @()

        foreach ($name in $deps.PSObject.Properties.Name) {
            $currentRaw = $deps.$name -replace '^[\^~>=<v]+'

            # Skip non-registry protocols
            if ($currentRaw -match '^(file:|workspace:|http|git)') {
                continue
            }

            $currentVer = ConvertTo-Version $currentRaw
            if (-not $currentVer) {
                $errors += "$name (unparseable version: $currentRaw)"
                continue
            }

            try {
                $reg = Invoke-RestMethod "https://registry.npmjs.org/$([uri]::EscapeDataString($name))" -ErrorAction Stop

                $latest = $reg.time.PSObject.Properties |
                    Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } |
                    ForEach-Object {
                        [pscustomobject]@{
                            Version = $_.Name
                            Date    = [datetime]$_.Value
                            Days    = [int]((Get-Date) - [datetime]$_.Value).TotalDays
                        }
                    } |
                    Sort-Object { [version]$_.Version } -Descending |
                    Where-Object { $_.Days -ge $MinDays } |
                    Select-Object -First 1

                if ($latest) {
                    $latestVer  = ConvertTo-Version $latest.Version
                    $isOutdated = $latestVer -gt $currentVer
                    $results += [pscustomobject]@{
                        Package  = $name
                        Current  = $currentRaw
                        Latest   = $latest.Version
                        Released = $latest.Date.ToString('dd/MM/yyyy')
                        Days     = $latest.Days
                        Status   = if ($isOutdated) { '⬆ Update' } else { '✔ OK' }
                    }
                }
            }
            catch {
                $errors += $name
            }
        }

        return [pscustomobject]@{ Results = $results; Errors = $errors }
    }

    function Print-Section {
        param($label, $results, $errors)

        Write-Host ""
        Write-Host "── $label " -ForegroundColor Cyan -NoNewline
        Write-Host ("─" * (50 - $label.Length)) -ForegroundColor DarkGray

        $updates  = $results | Where-Object { $_.Status -like '*Update*' }
        $upToDate = $results | Where-Object { $_.Status -like '*OK*' }

        if ($updates) {
            Write-Host "⬆  Updates available:" -ForegroundColor Yellow
            $updates | Format-Table Package, Current, Latest, Released, Days, Status -AutoSize
        }

        if ($upToDate) {
            Write-Host "✔  Up to date:" -ForegroundColor Green
            $upToDate | Format-Table Package, Current, Latest, Released, Days, Status -AutoSize
        }

        if (-not $results -and -not $errors) {
            Write-Host "  (none)" -ForegroundColor DarkGray
        }

        if ($errors) {
            Write-Host "⚠️  Could not fetch:" -ForegroundColor DarkYellow
            $errors | ForEach-Object { Write-Host "   - $_" -ForegroundColor DarkYellow }
        }
    }

    $pkg      = Get-Content $resolvedPath | ConvertFrom-Json
    $sections = [ordered]@{
        dependencies    = $pkg.dependencies
        devDependencies = $pkg.devDependencies
    }

    $totalCount = @($sections.Keys | ForEach-Object {
        if ($sections[$_]) { $sections[$_].PSObject.Properties.Name }
    }).Count

    Write-Host ""
    Write-Host "🔍 Checking $totalCount packages (min $MinDays days since release)..." -ForegroundColor Cyan

    foreach ($section in $sections.Keys) {
        $deps = $sections[$section]
        if (-not $deps) {
            Write-Host ""
            Write-Host "── $section " -ForegroundColor Cyan -NoNewline
            Write-Host ("─" * (50 - $section.Length)) -ForegroundColor DarkGray
            Write-Host "  (none)" -ForegroundColor DarkGray
            continue
        }

        $fetched = Fetch-PackageResults -deps $deps -MinDays $MinDays
        Print-Section -label $section -results $fetched.Results -errors $fetched.Errors
    }

    Write-Host ""
}