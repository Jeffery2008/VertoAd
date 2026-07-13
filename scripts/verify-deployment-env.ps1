param(
    [ValidateSet("local", "staging", "prod")]
    [string] $Env,
    [string] $Path,
    [switch] $InstallerBootstrap,
    [switch] $SelfTest
)

$ErrorActionPreference = "Stop"

function Get-EnvFileEntries {
    param([string] $FilePath)

    if (-not (Test-Path -LiteralPath $FilePath)) {
        throw "Env file not found: $FilePath"
    }

    $entries = @{}
    $lineNumber = 0

    foreach ($rawLine in Get-Content -LiteralPath $FilePath) {
        $lineNumber++
        $line = $rawLine.Trim()

        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith("#")) {
            continue
        }

        $equalsIndex = $line.IndexOf("=")
        if ($equalsIndex -lt 1) {
            throw "Invalid env line $lineNumber in $FilePath`: expected KEY=VALUE"
        }

        $key = $line.Substring(0, $equalsIndex).Trim()
        $value = $line.Substring($equalsIndex + 1)

        if ([string]::IsNullOrWhiteSpace($key)) {
            throw "Invalid env line $lineNumber in $FilePath`: empty key"
        }

        if ($entries.ContainsKey($key)) {
            throw "Duplicate env key '$key' in $FilePath at line $lineNumber"
        }

        $entries[$key] = $value
    }

    return $entries
}

function Test-PlaceholderLike {
    param([string] $Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $true
    }

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    $lower = $trimmed.ToLowerInvariant()

    $placeholderPatterns = @(
        'change-me',
        'change-root',
        'replace-with-',
        'example',
        'placeholder',
        'todo',
        'tbd',
        '^secret$',
        '^secret-key$',
        'key-goes-here',
        '^key$',
        '^token$',
        '^password$',
        '^passphrase$',
        '^api-key$',
        '^random-string$',
        '^set-me$',
        '^fill-me$',
        'your-',
        '^<.*>$'
    )

    foreach ($pattern in $placeholderPatterns) {
        if ($lower -match $pattern) {
            return $true
        }
    }

    if ($lower -match 'localhost' -or $lower -match '127\.0\.0\.1' -or $lower -match '::1') {
        return $true
    }

    if ($lower -match '^def00000' -or $lower -eq 'whsec_local_dev_secret') {
        return $true
    }

    return $false
}

function Test-ValueAllowedForEnv {
    param(
        [string] $EnvironmentName,
        [string] $Key,
        [string] $Value
    )

    if ($EnvironmentName -eq "local") {
        return $true
    }

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $false
    }

    if ($Key -in @(
        "OAUTH_PRIVATE_KEY_PATH",
        "OAUTH_PUBLIC_KEY_PATH",
        "ARCHIVE_DUCKDB_BINARY",
        "ARCHIVE_TEMP_DIR",
        "BACKUP_TEMP_DIR",
        "BACKUP_MYSQL_DUMP_BINARY",
        "BACKUP_MYSQL_RESTORE_BINARY",
        "CRON_ASSET_SNAPSHOT_FFMPEG_BINARY"
    )) {
        return $true
    }

    return -not (Test-PlaceholderLike -Value $Value)
}

function Get-PublicBaseUrlIssue {
    param(
        [string] $Key,
        [string] $Value,
        [string] $EnvironmentName
    )

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return "$Key must not be empty"
    }

    [Uri] $uri = $null
    if (-not [Uri]::TryCreate($trimmed, [UriKind]::Absolute, [ref] $uri)) {
        return "$Key must be an absolute HTTP(S) origin/base URL"
    }

    if ($uri.Scheme -notin @("http", "https") -or [string]::IsNullOrWhiteSpace($uri.Host)) {
        return "$Key must be an absolute HTTP(S) origin/base URL"
    }

    if (-not [string]::IsNullOrEmpty($uri.UserInfo) -or
        -not [string]::IsNullOrEmpty($uri.Query) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) {
        return "$Key must not contain credentials, a query, or a fragment"
    }

    if ($EnvironmentName -ne "local" -and $uri.Scheme -ne "https") {
        return "$Key must use HTTPS outside local"
    }

    if ($Key -eq "SDK_PUBLIC_BASE_URL" -and $uri.AbsolutePath -match '(?i)\.js/?$') {
        return "SDK_PUBLIC_BASE_URL must not include a script filename"
    }

    return $null
}

function Get-CorsAllowedOriginsIssue {
    param(
        [string] $Value,
        [string] $EnvironmentName
    )

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    if ([string]::IsNullOrWhiteSpace($trimmed)) {
        return "CORS_ALLOWED_ORIGINS must not be empty"
    }

    foreach ($rawOrigin in $trimmed.Split(',')) {
        $origin = $rawOrigin.Trim()
        if ([string]::IsNullOrWhiteSpace($origin)) {
            return "CORS_ALLOWED_ORIGINS must not contain empty origins"
        }

        [Uri] $uri = $null
        if ($origin -eq "null" -or
            $origin.Contains("*") -or
            $origin.Contains("\") -or
            $origin -match '\s' -or
            -not [Uri]::TryCreate($origin, [UriKind]::Absolute, [ref] $uri) -or
            $uri.Scheme -notin @("http", "https") -or
            [string]::IsNullOrWhiteSpace($uri.Host) -or
            -not [string]::IsNullOrEmpty($uri.UserInfo) -or
            -not [string]::IsNullOrEmpty($uri.Query) -or
            -not [string]::IsNullOrEmpty($uri.Fragment) -or
            $uri.AbsolutePath -notin @("", "/")) {
            return "CORS_ALLOWED_ORIGINS must contain only comma-separated HTTP(S) origins without wildcards, credentials, paths, queries, or fragments"
        }

        if ($EnvironmentName -ne "local" -and $uri.Scheme -ne "https") {
            return "CORS_ALLOWED_ORIGINS entries must use HTTPS outside local"
        }
    }

    return $null
}

function Get-S3EndpointIssue {
    param(
        [string] $Key,
        [string] $Value,
        [string] $EnvironmentName
    )

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    [Uri] $uri = $null
    if (-not [Uri]::TryCreate($trimmed, [UriKind]::Absolute, [ref] $uri) -or
        $uri.Scheme -notin @("http", "https") -or
        [string]::IsNullOrWhiteSpace($uri.Host)) {
        return "$Key must be an absolute HTTP(S) URL"
    }

    if (-not [string]::IsNullOrEmpty($uri.UserInfo) -or
        -not [string]::IsNullOrEmpty($uri.Query) -or
        -not [string]::IsNullOrEmpty($uri.Fragment)) {
        return "$Key must not contain credentials, a query, or a fragment"
    }

    if ($EnvironmentName -ne "local" -and $uri.Scheme -ne "https") {
        return "$Key must use HTTPS outside local"
    }

    return $null
}

function Test-CloudflareR2AccountEndpoint {
    param([string] $Value)

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    [Uri] $uri = $null
    return [Uri]::TryCreate($trimmed, [UriKind]::Absolute, [ref] $uri) -and
        $uri.Scheme -eq "https" -and
        $uri.Host.ToLowerInvariant().EndsWith(".r2.cloudflarestorage.com") -and
        [string]::IsNullOrEmpty($uri.UserInfo) -and
        [string]::IsNullOrEmpty($uri.Query) -and
        [string]::IsNullOrEmpty($uri.Fragment)
}

function Get-NormalizedS3Endpoint {
    param([string] $Value)

    $trimmed = $Value.Trim().Trim('"').Trim("'")
    [Uri] $uri = $null
    if ([Uri]::TryCreate($trimmed, [UriKind]::Absolute, [ref] $uri) -and
        $uri.Scheme -in @("http", "https") -and
        -not [string]::IsNullOrWhiteSpace($uri.Host)) {
        $normalizedScheme = $uri.Scheme.ToLowerInvariant()
        $normalizedHost = $uri.Host.ToLowerInvariant()
        $normalizedPort = if ($uri.IsDefaultPort) { "" } else { ":$($uri.Port)" }
        $normalizedPath = $uri.AbsolutePath.TrimEnd('/').ToLowerInvariant()

        return "${normalizedScheme}://$normalizedHost$normalizedPort$normalizedPath"
    }

    return $trimmed.TrimEnd('/').ToLowerInvariant()
}

function Get-NormalizedS3Bucket {
    param([string] $Value)

    return $Value.Trim().Trim('"').Trim("'").ToLowerInvariant()
}

function Test-SameS3Location {
    param(
        [string] $LeftEndpoint,
        [string] $LeftBucket,
        [string] $RightEndpoint,
        [string] $RightBucket
    )

    $normalizedLeftEndpoint = Get-NormalizedS3Endpoint -Value $LeftEndpoint
    $normalizedRightEndpoint = Get-NormalizedS3Endpoint -Value $RightEndpoint
    $normalizedLeftBucket = Get-NormalizedS3Bucket -Value $LeftBucket
    $normalizedRightBucket = Get-NormalizedS3Bucket -Value $RightBucket

    return -not [string]::IsNullOrWhiteSpace($normalizedLeftEndpoint) -and
        -not [string]::IsNullOrWhiteSpace($normalizedLeftBucket) -and
        $normalizedLeftEndpoint -ceq $normalizedRightEndpoint -and
        $normalizedLeftBucket -eq $normalizedRightBucket
}

function Get-RequiredEnvKeys {
    return @(
        "APP_ENV",
        "APP_URL",
        "API_URL",
        "SDK_PUBLIC_BASE_URL",
        "ADS_PUBLIC_BASE_URL",
        "ASSETS_URL",
        "DB_DRIVER",
        "DB_HOST",
        "DB_PORT",
        "DB_DATABASE",
        "DB_USERNAME",
        "DB_PASSWORD",
        "DB_CHARSET",
        "REDIS_HOST",
        "REDIS_PORT",
        "REDIS_DRIVER",
        "REDIS_PASSWORD",
        "REDIS_PREFIX",
        "REDIS_DATABASE",
        "REDIS_TIMEOUT_SECONDS",
        "REDIS_READ_TIMEOUT_SECONDS",
        "REDIS_SERVING_EVENT_VISIBILITY_TIMEOUT_SECONDS",
        "REDIS_SERVING_EVENT_RETENTION_SECONDS",
        "REDIS_DANGEROUS_COMMANDS_DISABLED",
        "REDIS_AUTH_FAILURE_ALERTING_CONFIGURED",
        "APP_KEY",
        "CRON_API_TOKEN",
        "CRON_API_ALLOWED_IPS",
        "CRON_LOCK_TTL_SECONDS",
        "CRON_EVENT_CONSUME_BATCH_SIZE",
        "CRON_AGGREGATE_STATISTICS_LOOKBACK_HOURS",
        "CRON_AI_REVIEW_BATCH_SIZE",
        "CRON_CONFIG_CACHE_TTL_SECONDS",
        "CRON_EXPIRED_TOKEN_RETENTION_SECONDS",
        "CRON_ASSET_SNAPSHOT_BATCH_SIZE",
        "CRON_ASSET_SNAPSHOT_LEASE_SECONDS",
        "CRON_ASSET_SNAPSHOT_MAX_ATTEMPTS",
        "CRON_ASSET_SNAPSHOT_RETRY_BACKOFF_SECONDS",
        "CRON_ASSET_SNAPSHOT_FFMPEG_BINARY",
        "CRON_ASSET_SNAPSHOT_FFMPEG_TIMEOUT_SECONDS",
        "CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS",
        "OAUTH_PRIVATE_KEY_PATH",
        "OAUTH_PUBLIC_KEY_PATH",
        "OAUTH_ENCRYPTION_KEY",
        "OAUTH_AUTHORIZATION_URL",
        "OAUTH_TOKEN_URL",
        "OAUTH_AUTHORIZATION_CODE_TTL_SECONDS",
        "OAUTH_ACCESS_TOKEN_TTL_SECONDS",
        "OAUTH_REFRESH_TOKEN_TTL_SECONDS",
        "TURNSTILE_SITE_KEY",
        "TURNSTILE_SECRET_KEY",
        "CLOUDFLARE_REAL_IP_HEADER",
        "CLOUDFLARE_TRUSTED_PROXIES",
        "WEBHOOK_SIGNING_SECRET",
        "S3_ENDPOINT",
        "S3_REGION",
        "S3_BUCKET",
        "S3_ACCESS_KEY_ID",
        "S3_SECRET_ACCESS_KEY",
        "S3_PATH_STYLE_ENDPOINT",
        "R2_PUBLIC_BASE_URL",
        "ASSET_S3_MAX_READ_BYTES",
        "ASSET_S3_SNAPSHOT_CACHE_CONTROL",
        "BACKUP_BASE_OBJECT_KEY",
        "BACKUP_TEMP_DIR",
        "BACKUP_MYSQL_DUMP_BINARY",
        "BACKUP_MYSQL_RESTORE_BINARY",
        "BACKUP_COMMAND_TIMEOUT_SECONDS",
        "BACKUP_RESTORE_ALLOWED_ENVIRONMENTS",
        "BACKUP_S3_ENDPOINT",
        "BACKUP_S3_REGION",
        "BACKUP_S3_BUCKET",
        "BACKUP_S3_ACCESS_KEY_ID",
        "BACKUP_S3_SECRET_ACCESS_KEY",
        "BACKUP_S3_PATH_STYLE_ENDPOINT",
        "BACKUP_S3_SERVER_SIDE_ENCRYPTION",
        "ARCHIVE_WRITER",
        "ARCHIVE_COLD_QUERY_RUNNER",
        "ARCHIVE_RAW_EVENTS_BASE_OBJECT_KEY",
        "ARCHIVE_QUERY_RESULTS_BASE_OBJECT_KEY",
        "ARCHIVE_DUCKDB_BINARY",
        "ARCHIVE_TEMP_DIR",
        "ARCHIVE_COMMAND_TIMEOUT_SECONDS",
        "ARCHIVE_MAX_SCANNED_OBJECTS",
        "ARCHIVE_MAX_RESULT_BYTES",
        "AI_REVIEW_API_KEY"
    )
}

function Get-LocalOnlyRequiredEnvKeys {
    return @(
        "MYSQL_DATABASE",
        "MYSQL_USER",
        "MYSQL_PASSWORD",
        "MYSQL_ROOT_PASSWORD"
    )
}

function Get-HostedOnlyRequiredEnvKeys {
    return @(
        "CORS_ALLOWED_ORIGINS",
        "WITHDRAWAL_PROOF_S3_ENDPOINT",
        "WITHDRAWAL_PROOF_S3_REGION",
        "WITHDRAWAL_PROOF_S3_BUCKET",
        "WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID",
        "WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY",
        "WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT",
        "WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION",
        "WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES"
    )
}

function Get-StrictEnvKeys {
    return @(
        "APP_KEY",
        "SDK_PUBLIC_BASE_URL",
        "ADS_PUBLIC_BASE_URL",
        "CORS_ALLOWED_ORIGINS",
        "DB_HOST",
        "DB_PORT",
        "DB_DATABASE",
        "DB_USERNAME",
        "DB_PASSWORD",
        "REDIS_HOST",
        "REDIS_PORT",
        "REDIS_PASSWORD",
        "REDIS_PREFIX",
        "CRON_API_TOKEN",
        "OAUTH_PRIVATE_KEY_PATH",
        "OAUTH_PUBLIC_KEY_PATH",
        "OAUTH_ENCRYPTION_KEY",
        "TURNSTILE_SITE_KEY",
        "TURNSTILE_SECRET_KEY",
        "CLOUDFLARE_REAL_IP_HEADER",
        "CLOUDFLARE_TRUSTED_PROXIES",
        "WEBHOOK_SIGNING_SECRET",
        "S3_ENDPOINT",
        "S3_REGION",
        "S3_BUCKET",
        "S3_ACCESS_KEY_ID",
        "S3_SECRET_ACCESS_KEY",
        "S3_PATH_STYLE_ENDPOINT",
        "R2_PUBLIC_BASE_URL",
        "WITHDRAWAL_PROOF_S3_ENDPOINT",
        "WITHDRAWAL_PROOF_S3_REGION",
        "WITHDRAWAL_PROOF_S3_BUCKET",
        "WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID",
        "WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY",
        "WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT",
        "WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION",
        "WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES",
        "BACKUP_BASE_OBJECT_KEY",
        "BACKUP_TEMP_DIR",
        "BACKUP_MYSQL_DUMP_BINARY",
        "BACKUP_MYSQL_RESTORE_BINARY",
        "BACKUP_COMMAND_TIMEOUT_SECONDS",
        "BACKUP_RESTORE_ALLOWED_ENVIRONMENTS",
        "BACKUP_S3_ENDPOINT",
        "BACKUP_S3_REGION",
        "BACKUP_S3_BUCKET",
        "BACKUP_S3_ACCESS_KEY_ID",
        "BACKUP_S3_SECRET_ACCESS_KEY",
        "BACKUP_S3_PATH_STYLE_ENDPOINT",
        "BACKUP_S3_SERVER_SIDE_ENCRYPTION",
        "ARCHIVE_WRITER",
        "ARCHIVE_COLD_QUERY_RUNNER",
        "ARCHIVE_RAW_EVENTS_BASE_OBJECT_KEY",
        "ARCHIVE_QUERY_RESULTS_BASE_OBJECT_KEY",
        "ARCHIVE_DUCKDB_BINARY",
        "ARCHIVE_TEMP_DIR",
        "ARCHIVE_COMMAND_TIMEOUT_SECONDS",
        "ARCHIVE_MAX_SCANNED_OBJECTS",
        "ARCHIVE_MAX_RESULT_BYTES",
        "AI_REVIEW_API_KEY"
    )
}

function Invoke-DeploymentEnvValidation {
    param(
        [string] $EnvironmentName,
        [string] $FilePath,
        [System.Collections.Generic.List[string]] $IssueSink = $null,
        [switch] $InstallerBootstrap,
        [switch] $Quiet
    )

    $entries = Get-EnvFileEntries -FilePath $FilePath
    $issues = New-Object System.Collections.Generic.List[string]
    $requiredKeys = if ($InstallerBootstrap) {
        @("APP_ENV", "INSTALL_TOKEN")
    }
    else {
        @(Get-RequiredEnvKeys)
    }

    if (-not $InstallerBootstrap -and $EnvironmentName -eq "local") {
        $requiredKeys += @(Get-LocalOnlyRequiredEnvKeys)
    }
    elseif (-not $InstallerBootstrap) {
        $requiredKeys += @(Get-HostedOnlyRequiredEnvKeys)
    }

    foreach ($key in $requiredKeys) {
        if (-not $entries.ContainsKey($key)) {
            $issues.Add("missing $key") | Out-Null
        }
    }

    if ($entries.ContainsKey("APP_ENV") -and $entries["APP_ENV"] -ne $EnvironmentName) {
        $issues.Add("APP_ENV is '$($entries["APP_ENV"])', expected '$EnvironmentName'") | Out-Null
    }

    if ($InstallerBootstrap -and $entries.ContainsKey("INSTALL_TOKEN")) {
        $installToken = $entries["INSTALL_TOKEN"].Trim().Trim('"').Trim("'")
        $uniqueCharacters = @($installToken.ToCharArray() | Select-Object -Unique).Count
        if ((Test-PlaceholderLike -Value $installToken) -or $installToken.Length -lt 32 -or $uniqueCharacters -lt 12) {
            $issues.Add("INSTALL_TOKEN must contain at least 32 characters and 12 distinct characters for installer bootstrap") | Out-Null
        }
    }

    if (-not $InstallerBootstrap -and $entries.ContainsKey("OAUTH_PRIVATE_KEY_PASSPHRASE")) {
        $issues.Add("unsupported OAUTH_PRIVATE_KEY_PASSPHRASE; VertoAD uses an unencrypted installer-managed OAuth private key") | Out-Null
    }

    $deprecatedPublicUrlKeys = [ordered]@{
        SDK_URL = "SDK_PUBLIC_BASE_URL"
        ADS_URL = "ADS_PUBLIC_BASE_URL"
    }
    foreach ($key in $deprecatedPublicUrlKeys.Keys) {
        if ($entries.ContainsKey($key)) {
            $issues.Add("deprecated $key; use $($deprecatedPublicUrlKeys[$key])") | Out-Null
        }
    }

    foreach ($key in @("SDK_PUBLIC_BASE_URL", "ADS_PUBLIC_BASE_URL")) {
        if (-not $entries.ContainsKey($key)) {
            continue
        }

        $issue = Get-PublicBaseUrlIssue -Key $key -Value $entries[$key] -EnvironmentName $EnvironmentName
        if ($null -ne $issue) {
            $issues.Add($issue) | Out-Null
        }
    }

    if ($entries.ContainsKey("CORS_ALLOWED_ORIGINS")) {
        $issue = Get-CorsAllowedOriginsIssue `
            -Value $entries["CORS_ALLOWED_ORIGINS"] `
            -EnvironmentName $EnvironmentName
        if ($null -ne $issue) {
            $issues.Add($issue) | Out-Null
        }
    }

    if ($entries.ContainsKey("S3_ENDPOINT")) {
        $issue = Get-S3EndpointIssue `
            -Key "S3_ENDPOINT" `
            -Value $entries["S3_ENDPOINT"] `
            -EnvironmentName $EnvironmentName
        if ($null -ne $issue) {
            $issues.Add($issue) | Out-Null
        }
    }

    if ($entries.ContainsKey("ASSET_S3_MAX_READ_BYTES")) {
        $rawMaxReadBytes = $entries["ASSET_S3_MAX_READ_BYTES"].Trim().Trim('"').Trim("'")
        [int64] $maxReadBytes = 0
        if ($rawMaxReadBytes -notmatch '^\d+$' -or -not [int64]::TryParse($rawMaxReadBytes, [ref] $maxReadBytes)) {
            $issues.Add("ASSET_S3_MAX_READ_BYTES must be an integer") | Out-Null
        }
        elseif ($maxReadBytes -lt 209715200) {
            $issues.Add("ASSET_S3_MAX_READ_BYTES must be at least 209715200 bytes") | Out-Null
        }
    }

    if ($entries.ContainsKey("ASSET_S3_SNAPSHOT_CACHE_CONTROL") -and
        [string]::IsNullOrWhiteSpace($entries["ASSET_S3_SNAPSHOT_CACHE_CONTROL"].Trim().Trim('"').Trim("'"))) {
        $issues.Add("ASSET_S3_SNAPSHOT_CACHE_CONTROL must not be empty") | Out-Null
    }

    if ($entries.ContainsKey("ASSET_S3_SERVER_SIDE_ENCRYPTION")) {
        $assetSse = $entries["ASSET_S3_SERVER_SIDE_ENCRYPTION"].Trim().Trim('"').Trim("'")
        if (-not [string]::IsNullOrWhiteSpace($assetSse) -and $assetSse -cnotin @("AES256", "aws:kms", "R2-AES256")) {
            $issues.Add("ASSET_S3_SERVER_SIDE_ENCRYPTION must be empty, AES256, aws:kms, or R2-AES256") | Out-Null
        }
        elseif ($assetSse -ceq "R2-AES256" -and
            (-not $entries.ContainsKey("S3_ENDPOINT") -or
             -not (Test-CloudflareR2AccountEndpoint -Value $entries["S3_ENDPOINT"]))) {
            $issues.Add("ASSET_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint") | Out-Null
        }
    }

    foreach ($key in @(
        "CRON_ASSET_SNAPSHOT_BATCH_SIZE",
        "CRON_ASSET_SNAPSHOT_LEASE_SECONDS",
        "CRON_ASSET_SNAPSHOT_MAX_ATTEMPTS",
        "CRON_ASSET_SNAPSHOT_RETRY_BACKOFF_SECONDS",
        "CRON_ASSET_SNAPSHOT_FFMPEG_TIMEOUT_SECONDS"
    )) {
        if (-not $entries.ContainsKey($key)) {
            continue
        }

        $rawPositiveInteger = $entries[$key].Trim().Trim('"').Trim("'")
        [int64] $positiveInteger = 0
        if ($rawPositiveInteger -notmatch '^\d+$' -or
            -not [int64]::TryParse($rawPositiveInteger, [ref] $positiveInteger) -or
            $positiveInteger -le 0) {
            $issues.Add("$key must be a positive integer") | Out-Null
        }
    }

    if ($EnvironmentName -ne "local") {
        if ($entries.ContainsKey("WITHDRAWAL_PROOF_S3_ENDPOINT")) {
            $issue = Get-S3EndpointIssue `
                -Key "WITHDRAWAL_PROOF_S3_ENDPOINT" `
                -Value $entries["WITHDRAWAL_PROOF_S3_ENDPOINT"] `
                -EnvironmentName $EnvironmentName
            if ($null -ne $issue) {
                $issues.Add($issue) | Out-Null
            }
        }

        if ($entries.ContainsKey("WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT")) {
            $pathStyle = $entries["WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT"].Trim().Trim('"').Trim("'").ToLowerInvariant()
            if ($pathStyle -notin @("true", "false")) {
                $issues.Add("WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT must be true or false") | Out-Null
            }
        }

        if ($entries.ContainsKey("WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION")) {
            $serverSideEncryption = $entries["WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION"].Trim().Trim('"').Trim("'")
            if ($serverSideEncryption -cnotin @("AES256", "aws:kms", "R2-AES256")) {
                $issues.Add("WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION must be AES256, aws:kms, or R2-AES256") | Out-Null
            }
            elseif ($serverSideEncryption -ceq "R2-AES256" -and
                (-not $entries.ContainsKey("WITHDRAWAL_PROOF_S3_ENDPOINT") -or
                 -not (Test-CloudflareR2AccountEndpoint -Value $entries["WITHDRAWAL_PROOF_S3_ENDPOINT"]))) {
                $issues.Add("WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint") | Out-Null
            }
        }

        if ($entries.ContainsKey("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES")) {
            $rawMaxInspectBytes = $entries["WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES"].Trim().Trim('"').Trim("'")
            [int64] $maxInspectBytes = 0
            $maxInspectBytesParsed = [int64]::TryParse($rawMaxInspectBytes, [ref] $maxInspectBytes)
            if ($rawMaxInspectBytes -notmatch '^\d+$' -or -not $maxInspectBytesParsed) {
                $issues.Add("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES must be an integer") | Out-Null
            }
            elseif ($maxInspectBytes -ne 10485760) {
                $issues.Add("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES must equal 10485760 bytes") | Out-Null
            }
        }

        $proofLocationKeys = @("WITHDRAWAL_PROOF_S3_ENDPOINT", "WITHDRAWAL_PROOF_S3_BUCKET")
        if (($proofLocationKeys | Where-Object { -not $entries.ContainsKey($_) }).Count -eq 0) {
            if ($entries.ContainsKey("S3_ENDPOINT") -and $entries.ContainsKey("S3_BUCKET") -and
                (Test-SameS3Location `
                    -LeftEndpoint $entries["WITHDRAWAL_PROOF_S3_ENDPOINT"] `
                    -LeftBucket $entries["WITHDRAWAL_PROOF_S3_BUCKET"] `
                    -RightEndpoint $entries["S3_ENDPOINT"] `
                    -RightBucket $entries["S3_BUCKET"])) {
                $issues.Add("withdrawal proof storage must use a bucket isolated from public asset storage") | Out-Null
            }

            if ($entries.ContainsKey("BACKUP_S3_ENDPOINT") -and $entries.ContainsKey("BACKUP_S3_BUCKET") -and
                (Test-SameS3Location `
                    -LeftEndpoint $entries["WITHDRAWAL_PROOF_S3_ENDPOINT"] `
                    -LeftBucket $entries["WITHDRAWAL_PROOF_S3_BUCKET"] `
                    -RightEndpoint $entries["BACKUP_S3_ENDPOINT"] `
                    -RightBucket $entries["BACKUP_S3_BUCKET"])) {
                $issues.Add("withdrawal proof storage must use a bucket isolated from backup target storage") | Out-Null
            }
        }
    }

    if ($entries.ContainsKey("BACKUP_S3_ENDPOINT")) {
        $backupEndpoint = $entries["BACKUP_S3_ENDPOINT"].Trim().Trim('"').Trim("'")
        [Uri] $backupUri = $null
        if (-not [Uri]::TryCreate($backupEndpoint, [UriKind]::Absolute, [ref] $backupUri) -or
            $backupUri.Scheme -notin @("http", "https") -or
            [string]::IsNullOrWhiteSpace($backupUri.Host)) {
            $issues.Add("BACKUP_S3_ENDPOINT must be an absolute HTTP(S) URL") | Out-Null
        }
        elseif ($EnvironmentName -ne "local" -and $backupUri.Scheme -ne "https") {
            $issues.Add("BACKUP_S3_ENDPOINT must use HTTPS outside local") | Out-Null
        }
    }

    if ($entries.ContainsKey("BACKUP_S3_SERVER_SIDE_ENCRYPTION")) {
        $backupSse = $entries["BACKUP_S3_SERVER_SIDE_ENCRYPTION"].Trim().Trim('"').Trim("'")
        if ($backupSse -cnotin @("AES256", "aws:kms", "R2-AES256")) {
            $issues.Add("BACKUP_S3_SERVER_SIDE_ENCRYPTION must be AES256, aws:kms, or R2-AES256") | Out-Null
        }
        elseif ($backupSse -ceq "R2-AES256" -and
            (-not $entries.ContainsKey("BACKUP_S3_ENDPOINT") -or
             -not (Test-CloudflareR2AccountEndpoint -Value $entries["BACKUP_S3_ENDPOINT"]))) {
            $issues.Add("BACKUP_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint") | Out-Null
        }
    }

    if ($entries.ContainsKey("BACKUP_COMMAND_TIMEOUT_SECONDS") -and
        ($entries["BACKUP_COMMAND_TIMEOUT_SECONDS"] -notmatch '^\d+$' -or
         [int64] $entries["BACKUP_COMMAND_TIMEOUT_SECONDS"] -le 0)) {
        $issues.Add("BACKUP_COMMAND_TIMEOUT_SECONDS must be a positive integer") | Out-Null
    }

    if ($entries.ContainsKey("BACKUP_S3_ENDPOINT") -and $entries.ContainsKey("S3_ENDPOINT") -and
        $entries.ContainsKey("BACKUP_S3_BUCKET") -and $entries.ContainsKey("S3_BUCKET")) {
        $backupEndpoint = $entries["BACKUP_S3_ENDPOINT"].Trim().Trim('"').Trim("'").TrimEnd('/').ToLowerInvariant()
        $primaryEndpoint = $entries["S3_ENDPOINT"].Trim().Trim('"').Trim("'").TrimEnd('/').ToLowerInvariant()
        if ($backupEndpoint -eq $primaryEndpoint -and $entries["BACKUP_S3_BUCKET"] -eq $entries["S3_BUCKET"]) {
            $issues.Add("backup storage must use a bucket isolated from primary object storage") | Out-Null
        }
    }

    if ($entries.ContainsKey("BACKUP_RESTORE_ALLOWED_ENVIRONMENTS")) {
        $restoreEnvironments = @($entries["BACKUP_RESTORE_ALLOWED_ENVIRONMENTS"].Split(',') | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
        if ($EnvironmentName -eq "staging" -and "staging" -notin $restoreEnvironments) {
            $issues.Add("staging must be included in BACKUP_RESTORE_ALLOWED_ENVIRONMENTS") | Out-Null
        }
        if ($EnvironmentName -eq "prod" -and ($restoreEnvironments -contains "prod" -or $restoreEnvironments -contains "production")) {
            $issues.Add("production restore must remain disabled in BACKUP_RESTORE_ALLOWED_ENVIRONMENTS") | Out-Null
        }
    }

    if ($EnvironmentName -ne "local") {
        if ($entries.ContainsKey("REDIS_PASSWORD")) {
            $redisPassword = $entries["REDIS_PASSWORD"].Trim().Trim('"').Trim("'")
            if ($redisPassword.Length -lt 32) {
                $issues.Add("REDIS_PASSWORD must contain at least 32 characters outside local") | Out-Null
            }
        }

        if ($entries.ContainsKey("REDIS_DANGEROUS_COMMANDS_DISABLED")) {
            $disabledCommands = @(
                $entries["REDIS_DANGEROUS_COMMANDS_DISABLED"].Split(',') |
                    ForEach-Object { $_.Trim().ToUpperInvariant() } |
                    Where-Object { $_ }
            )
            foreach ($command in @("FLUSHALL", "FLUSHDB", "CONFIG")) {
                if ($command -notin $disabledCommands) {
                    $issues.Add("REDIS_DANGEROUS_COMMANDS_DISABLED must include $command outside local") | Out-Null
                }
            }
        }

        if ($entries.ContainsKey("REDIS_AUTH_FAILURE_ALERTING_CONFIGURED") -and
            $entries["REDIS_AUTH_FAILURE_ALERTING_CONFIGURED"].Trim().ToLowerInvariant() -ne "true") {
            $issues.Add("REDIS_AUTH_FAILURE_ALERTING_CONFIGURED must be true outside local") | Out-Null
        }
    }

    if ($EnvironmentName -ne "local") {
        foreach ($key in Get-StrictEnvKeys) {
            if (-not $entries.ContainsKey($key)) {
                continue
            }

            $value = $entries[$key]
            if (-not (Test-ValueAllowedForEnv -EnvironmentName $EnvironmentName -Key $key -Value $value)) {
                $issues.Add("placeholder-ish $key=$value") | Out-Null
            }
        }
    }

    if ($null -ne $IssueSink) {
        foreach ($issue in $issues) {
            $IssueSink.Add($issue) | Out-Null
        }
    }

    if ($issues.Count -gt 0) {
        if (-not $Quiet) {
            Write-Host "$EnvironmentName env check failed for $FilePath"
            foreach ($issue in $issues) {
                Write-Host " - $issue"
            }
        }
        return 1
    }

    if (-not $Quiet) {
        Write-Host "$EnvironmentName env check passed for $FilePath"
    }
    return 0
}

function New-SelfTestEnvFile {
    param(
        [string] $FilePath,
        [hashtable] $Overrides,
        [string[]] $RemoveKeys = @()
    )

    $values = [ordered]@{
        APP_ENV = "staging"
        APP_URL = "https://staging-app.vertoad.internal"
        API_URL = "https://staging-api.vertoad.internal"
        SDK_PUBLIC_BASE_URL = "https://staging-sdk.vertoad.internal"
        ADS_PUBLIC_BASE_URL = "https://staging-ads.vertoad.internal"
        ASSETS_URL = "https://assets-staging.vertoad.internal"
        CORS_ALLOWED_ORIGINS = "https://staging-app.vertoad.internal, https://staging-docs.vertoad.internal/"
        DB_DRIVER = "pdo_mysql"
        DB_HOST = "mysql-staging.internal"
        DB_PORT = "3306"
        DB_DATABASE = "vertoad_staging"
        DB_USERNAME = "vertoad_staging"
        DB_PASSWORD = "staging-db-password-32-characters"
        DB_CHARSET = "utf8mb4"
        REDIS_HOST = "redis-staging.internal"
        REDIS_PORT = "6379"
        REDIS_DRIVER = "auto"
        REDIS_PASSWORD = "staging-redis-password-32-characters"
        REDIS_PREFIX = "vertoad:staging:"
        REDIS_DATABASE = "0"
        REDIS_TIMEOUT_SECONDS = "5"
        REDIS_READ_TIMEOUT_SECONDS = "5"
        REDIS_SERVING_EVENT_VISIBILITY_TIMEOUT_SECONDS = "300"
        REDIS_SERVING_EVENT_RETENTION_SECONDS = "604800"
        REDIS_DANGEROUS_COMMANDS_DISABLED = "FLUSHALL,FLUSHDB,CONFIG"
        REDIS_AUTH_FAILURE_ALERTING_CONFIGURED = "true"
        APP_KEY = "def50200stagingdefusekeymaterial"
        CRON_API_TOKEN = "staging-cron-token-32-characters"
        CRON_API_ALLOWED_IPS = "203.0.113.10"
        CRON_LOCK_TTL_SECONDS = "300"
        CRON_EVENT_CONSUME_BATCH_SIZE = "500"
        CRON_AGGREGATE_STATISTICS_LOOKBACK_HOURS = "24"
        CRON_AI_REVIEW_BATCH_SIZE = "50"
        CRON_CONFIG_CACHE_TTL_SECONDS = "300"
        CRON_EXPIRED_TOKEN_RETENTION_SECONDS = "86400"
        CRON_ASSET_SNAPSHOT_BATCH_SIZE = "25"
        CRON_ASSET_SNAPSHOT_LEASE_SECONDS = "300"
        CRON_ASSET_SNAPSHOT_MAX_ATTEMPTS = "3"
        CRON_ASSET_SNAPSHOT_RETRY_BACKOFF_SECONDS = "300"
        CRON_ASSET_SNAPSHOT_FFMPEG_BINARY = "C:\tools\ffmpeg\bin\ffmpeg.exe"
        CRON_ASSET_SNAPSHOT_FFMPEG_TIMEOUT_SECONDS = "30"
        CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS = "3"
        OAUTH_PRIVATE_KEY_PATH = "C:\vertoad\oauth\private.key"
        OAUTH_PUBLIC_KEY_PATH = "C:\vertoad\oauth\public.key"
        OAUTH_ENCRYPTION_KEY = "staging-oauth-encryption-key-32"
        OAUTH_AUTHORIZATION_URL = "https://staging-api.vertoad.internal/oauth/authorize"
        OAUTH_TOKEN_URL = "https://staging-api.vertoad.internal/oauth/token"
        OAUTH_AUTHORIZATION_CODE_TTL_SECONDS = "300"
        OAUTH_ACCESS_TOKEN_TTL_SECONDS = "900"
        OAUTH_REFRESH_TOKEN_TTL_SECONDS = "2592000"
        TURNSTILE_SITE_KEY = "staging-turnstile-site-key"
        TURNSTILE_SECRET_KEY = "staging-turnstile-secret-key"
        CLOUDFLARE_REAL_IP_HEADER = "CF-Connecting-IP"
        CLOUDFLARE_TRUSTED_PROXIES = "173.245.48.0/20"
        WEBHOOK_SIGNING_SECRET = "staging-webhook-signing-secret"
        S3_ENDPOINT = "https://r2-staging.vertoad.invalid"
        S3_REGION = "auto"
        S3_BUCKET = "vertoad-staging-assets"
        S3_ACCESS_KEY_ID = "staging-s3-access-key"
        S3_SECRET_ACCESS_KEY = "staging-s3-secret-key"
        S3_PATH_STYLE_ENDPOINT = "true"
        R2_PUBLIC_BASE_URL = "https://assets-staging.vertoad.internal"
        ASSET_S3_MAX_READ_BYTES = "262144000"
        ASSET_S3_SNAPSHOT_CACHE_CONTROL = "public, max-age=31536000, immutable"
        ASSET_S3_SERVER_SIDE_ENCRYPTION = ""
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://proof-storage-staging.vertoad.invalid"
        WITHDRAWAL_PROOF_S3_REGION = "us-east-1"
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-withdrawal-proofs"
        WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID = "staging-withdrawal-proof-access-id"
        WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY = "staging-withdrawal-proof-secret-value"
        WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT = "true"
        WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION = "AES256"
        WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES = "10485760"
        BACKUP_BASE_OBJECT_KEY = "backups"
        BACKUP_TEMP_DIR = "C:\vertoad\backup-tmp"
        BACKUP_MYSQL_DUMP_BINARY = "C:\tools\mysql\bin\mysqldump.exe"
        BACKUP_MYSQL_RESTORE_BINARY = "C:\tools\mysql\bin\mysql.exe"
        BACKUP_COMMAND_TIMEOUT_SECONDS = "900"
        BACKUP_RESTORE_ALLOWED_ENVIRONMENTS = "staging"
        BACKUP_S3_ENDPOINT = "https://backup-staging.vertoad.invalid"
        BACKUP_S3_REGION = "us-east-1"
        BACKUP_S3_BUCKET = "vertoad-staging-backups"
        BACKUP_S3_ACCESS_KEY_ID = "staging-backup-access-key"
        BACKUP_S3_SECRET_ACCESS_KEY = "staging-backup-secret-key"
        BACKUP_S3_PATH_STYLE_ENDPOINT = "true"
        BACKUP_S3_SERVER_SIDE_ENCRYPTION = "AES256"
        ARCHIVE_WRITER = "duckdb-s3"
        ARCHIVE_COLD_QUERY_RUNNER = "duckdb-s3"
        ARCHIVE_RAW_EVENTS_BASE_OBJECT_KEY = "s3://vertoad-staging-archive/raw-events"
        ARCHIVE_QUERY_RESULTS_BASE_OBJECT_KEY = "s3://vertoad-staging-archive/query-results"
        ARCHIVE_DUCKDB_BINARY = "C:\tools\duckdb\duckdb.exe"
        ARCHIVE_TEMP_DIR = "C:\vertoad\archive-tmp"
        ARCHIVE_COMMAND_TIMEOUT_SECONDS = "120"
        ARCHIVE_MAX_SCANNED_OBJECTS = "500"
        ARCHIVE_MAX_RESULT_BYTES = "10485760"
        AI_REVIEW_API_KEY = "staging-openai-compatible-api-key"
    }

    foreach ($key in $Overrides.Keys) {
        $values[$key] = $Overrides[$key]
    }

    foreach ($key in $RemoveKeys) {
        $values.Remove($key) | Out-Null
    }

    $lines = foreach ($key in $values.Keys) {
        "$key=$($values[$key])"
    }

    Set-Content -LiteralPath $FilePath -Value $lines
}

function Assert-SelfTestValidation {
    param(
        [string] $Name,
        [string] $EnvironmentName,
        [string] $FilePath,
        [int] $ExpectedExitCode,
        [string[]] $ExpectedIssues = @()
    )

    $actualIssues = New-Object System.Collections.Generic.List[string]
    $actualExitCode = Invoke-DeploymentEnvValidation `
        -EnvironmentName $EnvironmentName `
        -FilePath $FilePath `
        -IssueSink $actualIssues `
        -Quiet

    if ($actualExitCode -ne $ExpectedExitCode) {
        throw "Self-test '$Name' expected exit code $ExpectedExitCode, got $actualExitCode"
    }

    if ($actualIssues.Count -ne $ExpectedIssues.Count) {
        throw "Self-test '$Name' expected issues '$($ExpectedIssues -join ' | ')', got '$($actualIssues -join ' | ')'."
    }

    for ($index = 0; $index -lt $ExpectedIssues.Count; $index++) {
        if ($actualIssues[$index] -ne $ExpectedIssues[$index]) {
            throw "Self-test '$Name' expected issue '$($ExpectedIssues[$index])', got '$($actualIssues[$index])'."
        }
    }
}

function Assert-SelfTestPass {
    param(
        [string] $Name,
        [string] $EnvironmentName,
        [string] $FilePath
    )

    Assert-SelfTestValidation `
        -Name $Name `
        -EnvironmentName $EnvironmentName `
        -FilePath $FilePath `
        -ExpectedExitCode 0
}

function Assert-SelfTestFailure {
    param(
        [string] $Name,
        [string] $EnvironmentName,
        [string] $FilePath,
        [string[]] $ExpectedIssues
    )

    Assert-SelfTestValidation `
        -Name $Name `
        -EnvironmentName $EnvironmentName `
        -FilePath $FilePath `
        -ExpectedExitCode 1 `
        -ExpectedIssues $ExpectedIssues
}

function Invoke-SelfTest {
    $tempDir = Join-Path $env:TEMP ("vertoad-env-selftest-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Force -Path $tempDir | Out-Null

    $checkedInLocalTemplate = Join-Path (Split-Path -Parent $PSScriptRoot) "deployments\local.example.env"
    Assert-SelfTestPass `
        -Name "checked-in local deployment template" `
        -EnvironmentName "local" `
        -FilePath $checkedInLocalTemplate

    $validLocal = Join-Path $tempDir "local.env"
    New-SelfTestEnvFile -FilePath $validLocal -Overrides @{
        APP_ENV = "local"
        APP_URL = "http://localhost:5173"
        API_URL = "http://localhost:8080"
        SDK_PUBLIC_BASE_URL = "http://localhost:5173"
        ADS_PUBLIC_BASE_URL = "http://localhost:8080"
        ASSETS_URL = "http://localhost:8080/assets"
        DB_HOST = "127.0.0.1"
        DB_DATABASE = "vertoad"
        DB_USERNAME = "vertoad"
        DB_PASSWORD = "change-me"
        REDIS_HOST = "127.0.0.1"
        REDIS_PASSWORD = "replace-with-long-random-password"
        REDIS_PREFIX = "vertoad:local:"
        APP_KEY = "def00000replace-with-defuse-ascii-safe-key"
        CRON_API_TOKEN = "replace-with-long-random-cron-token"
        MYSQL_DATABASE = "vertoad"
        MYSQL_USER = "vertoad"
        MYSQL_PASSWORD = "change-me"
        MYSQL_ROOT_PASSWORD = "change-root"
        ARCHIVE_WRITER = "deterministic"
        ARCHIVE_COLD_QUERY_RUNNER = "fixture"
        BACKUP_S3_ENDPOINT = "http://127.0.0.1:9000"
    } -RemoveKeys @(Get-HostedOnlyRequiredEnvKeys)
    Assert-SelfTestPass `
        -Name "local without hosted-only settings" `
        -EnvironmentName "local" `
        -FilePath $validLocal

    $validStaging = Join-Path $tempDir "staging.env"
    New-SelfTestEnvFile -FilePath $validStaging -Overrides @{}
    Assert-SelfTestPass `
        -Name "staging with AES256 and path-style withdrawal proof storage" `
        -EnvironmentName "staging" `
        -FilePath $validStaging

    $emptyCorsOrigins = Join-Path $tempDir "empty-cors-origins.env"
    New-SelfTestEnvFile -FilePath $emptyCorsOrigins -Overrides @{
        CORS_ALLOWED_ORIGINS = '""'
    }
    Assert-SelfTestFailure `
        -Name "empty hosted CORS origins" `
        -EnvironmentName "staging" `
        -FilePath $emptyCorsOrigins `
        -ExpectedIssues @("CORS_ALLOWED_ORIGINS must not be empty")

    $emptyCorsOriginEntry = Join-Path $tempDir "empty-cors-origin-entry.env"
    New-SelfTestEnvFile -FilePath $emptyCorsOriginEntry -Overrides @{
        CORS_ALLOWED_ORIGINS = "https://staging-app.vertoad.internal,,https://staging-docs.vertoad.internal"
    }
    Assert-SelfTestFailure `
        -Name "empty hosted CORS origin entry" `
        -EnvironmentName "staging" `
        -FilePath $emptyCorsOriginEntry `
        -ExpectedIssues @("CORS_ALLOWED_ORIGINS must not contain empty origins")

    foreach ($invalidCorsOrigins in @(
        "https://staging-app.vertoad.internal/api",
        "https://*.vertoad.internal",
        "https://operator@staging-app.vertoad.internal"
    )) {
        $invalidCorsFile = Join-Path $tempDir ("invalid-cors-origins-" + [guid]::NewGuid().ToString("N") + ".env")
        New-SelfTestEnvFile -FilePath $invalidCorsFile -Overrides @{
            CORS_ALLOWED_ORIGINS = $invalidCorsOrigins
        }
        Assert-SelfTestFailure `
            -Name "invalid hosted CORS origins $invalidCorsOrigins" `
            -EnvironmentName "staging" `
            -FilePath $invalidCorsFile `
            -ExpectedIssues @("CORS_ALLOWED_ORIGINS must contain only comma-separated HTTP(S) origins without wildcards, credentials, paths, queries, or fragments")
    }

    $insecureCorsOrigins = Join-Path $tempDir "insecure-cors-origins.env"
    New-SelfTestEnvFile -FilePath $insecureCorsOrigins -Overrides @{
        CORS_ALLOWED_ORIGINS = "http://staging-app.vertoad.internal"
    }
    Assert-SelfTestFailure `
        -Name "insecure hosted CORS origins" `
        -EnvironmentName "staging" `
        -FilePath $insecureCorsOrigins `
        -ExpectedIssues @("CORS_ALLOWED_ORIGINS entries must use HTTPS outside local")

    $placeholderCorsOrigins = Join-Path $tempDir "placeholder-cors-origins.env"
    New-SelfTestEnvFile -FilePath $placeholderCorsOrigins -Overrides @{
        CORS_ALLOWED_ORIGINS = "https://staging-app.example.com"
    }
    Assert-SelfTestFailure `
        -Name "placeholder hosted CORS origins" `
        -EnvironmentName "staging" `
        -FilePath $placeholderCorsOrigins `
        -ExpectedIssues @("placeholder-ish CORS_ALLOWED_ORIGINS=https://staging-app.example.com")

    $insecureAssetEndpoint = Join-Path $tempDir "insecure-asset-endpoint.env"
    New-SelfTestEnvFile -FilePath $insecureAssetEndpoint -Overrides @{
        S3_ENDPOINT = "http://asset-storage-staging.vertoad.invalid"
    }
    Assert-SelfTestFailure `
        -Name "insecure asset S3 endpoint" `
        -EnvironmentName "staging" `
        -FilePath $insecureAssetEndpoint `
        -ExpectedIssues @("S3_ENDPOINT must use HTTPS outside local")

    $nonIntegerAssetReadLimit = Join-Path $tempDir "non-integer-asset-read-limit.env"
    New-SelfTestEnvFile -FilePath $nonIntegerAssetReadLimit -Overrides @{
        ASSET_S3_MAX_READ_BYTES = "250MiB"
    }
    Assert-SelfTestFailure `
        -Name "non-integer asset read limit" `
        -EnvironmentName "staging" `
        -FilePath $nonIntegerAssetReadLimit `
        -ExpectedIssues @("ASSET_S3_MAX_READ_BYTES must be an integer")

    $overflowingAssetReadLimit = Join-Path $tempDir "overflowing-asset-read-limit.env"
    New-SelfTestEnvFile -FilePath $overflowingAssetReadLimit -Overrides @{
        ASSET_S3_MAX_READ_BYTES = "999999999999999999999999"
    }
    Assert-SelfTestFailure `
        -Name "overflowing asset read limit" `
        -EnvironmentName "staging" `
        -FilePath $overflowingAssetReadLimit `
        -ExpectedIssues @("ASSET_S3_MAX_READ_BYTES must be an integer")

    $smallAssetReadLimit = Join-Path $tempDir "small-asset-read-limit.env"
    New-SelfTestEnvFile -FilePath $smallAssetReadLimit -Overrides @{
        ASSET_S3_MAX_READ_BYTES = "209715199"
    }
    Assert-SelfTestFailure `
        -Name "undersized asset read limit" `
        -EnvironmentName "staging" `
        -FilePath $smallAssetReadLimit `
        -ExpectedIssues @("ASSET_S3_MAX_READ_BYTES must be at least 209715200 bytes")

    $emptySnapshotCacheControl = Join-Path $tempDir "empty-snapshot-cache-control.env"
    New-SelfTestEnvFile -FilePath $emptySnapshotCacheControl -Overrides @{
        ASSET_S3_SNAPSHOT_CACHE_CONTROL = '""'
    }
    Assert-SelfTestFailure `
        -Name "empty snapshot cache control" `
        -EnvironmentName "staging" `
        -FilePath $emptySnapshotCacheControl `
        -ExpectedIssues @("ASSET_S3_SNAPSHOT_CACHE_CONTROL must not be empty")

    $invalidAssetSse = Join-Path $tempDir "invalid-asset-sse.env"
    New-SelfTestEnvFile -FilePath $invalidAssetSse -Overrides @{
        ASSET_S3_SERVER_SIDE_ENCRYPTION = "none"
    }
    Assert-SelfTestFailure `
        -Name "invalid asset snapshot SSE" `
        -EnvironmentName "staging" `
        -FilePath $invalidAssetSse `
        -ExpectedIssues @("ASSET_S3_SERVER_SIDE_ENCRYPTION must be empty, AES256, aws:kms, or R2-AES256")

    $invalidAssetR2Endpoint = Join-Path $tempDir "invalid-asset-r2-endpoint.env"
    New-SelfTestEnvFile -FilePath $invalidAssetR2Endpoint -Overrides @{
        ASSET_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
    }
    Assert-SelfTestFailure `
        -Name "R2 asset encryption on a non-R2 endpoint" `
        -EnvironmentName "staging" `
        -FilePath $invalidAssetR2Endpoint `
        -ExpectedIssues @("ASSET_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint")

    $invalidSnapshotIntegerCases = @(
        @{ Key = "CRON_ASSET_SNAPSHOT_BATCH_SIZE"; Value = "0" },
        @{ Key = "CRON_ASSET_SNAPSHOT_LEASE_SECONDS"; Value = "not-a-number" },
        @{ Key = "CRON_ASSET_SNAPSHOT_MAX_ATTEMPTS"; Value = "999999999999999999999999" },
        @{ Key = "CRON_ASSET_SNAPSHOT_RETRY_BACKOFF_SECONDS"; Value = "-1" },
        @{ Key = "CRON_ASSET_SNAPSHOT_FFMPEG_TIMEOUT_SECONDS"; Value = "1.5" }
    )
    foreach ($invalidSnapshotInteger in $invalidSnapshotIntegerCases) {
        $snapshotIntegerFile = Join-Path $tempDir ("invalid-" + $invalidSnapshotInteger.Key.ToLowerInvariant().Replace('_', '-') + ".env")
        New-SelfTestEnvFile -FilePath $snapshotIntegerFile -Overrides @{
            $invalidSnapshotInteger.Key = $invalidSnapshotInteger.Value
        }
        Assert-SelfTestFailure `
            -Name "invalid $($invalidSnapshotInteger.Key)" `
            -EnvironmentName "staging" `
            -FilePath $snapshotIntegerFile `
            -ExpectedIssues @("$($invalidSnapshotInteger.Key) must be a positive integer")
    }

    $validStagingEntries = Get-EnvFileEntries -FilePath $validStaging
    if ($validStagingEntries.ContainsKey("OAUTH_PRIVATE_KEY_PASSPHRASE")) {
        throw "Self-test fixture must not declare unsupported OAUTH_PRIVATE_KEY_PASSPHRASE"
    }

    $unsupportedOauthPassphrase = Join-Path $tempDir "unsupported-oauth-passphrase.env"
    New-SelfTestEnvFile -FilePath $unsupportedOauthPassphrase -Overrides @{
        OAUTH_PRIVATE_KEY_PASSPHRASE = "stale-ignored-passphrase"
    }
    Assert-SelfTestFailure `
        -Name "unsupported OAuth private-key passphrase" `
        -EnvironmentName "staging" `
        -FilePath $unsupportedOauthPassphrase `
        -ExpectedIssues @("unsupported OAUTH_PRIVATE_KEY_PASSPHRASE; VertoAD uses an unencrypted installer-managed OAuth private key")

    $validProd = Join-Path $tempDir "prod.env"
    New-SelfTestEnvFile -FilePath $validProd -Overrides @{
        APP_ENV = "prod"
        CORS_ALLOWED_ORIGINS = "https://app.vertoad.internal,https://docs.vertoad.internal"
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://proof-storage-prod.vertoad.invalid"
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-prod-withdrawal-proofs"
        WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT = "false"
        WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION = "aws:kms"
        WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES = "10485760"
    }
    Assert-SelfTestPass `
        -Name "prod with aws:kms and virtual-host-style withdrawal proof storage" `
        -EnvironmentName "prod" `
        -FilePath $validProd

    $validInstallerBootstrap = Join-Path $tempDir "installer-bootstrap.env"
    @(
        "APP_ENV=staging",
        "INSTALL_TOKEN=VertoAD-Installer-2026-Strong-9xQ7mK2p",
        "OAUTH_PRIVATE_KEY_PASSPHRASE=legacy-bootstrap-value-removed-by-installer"
    ) | Set-Content -LiteralPath $validInstallerBootstrap -Encoding UTF8
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $validInstallerBootstrap `
        -InstallerBootstrap) -ne 0) {
        throw "Self-test expected a strong installer bootstrap env to pass"
    }

    $weakInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-weak.env"
    @(
        "APP_ENV=staging",
        "INSTALL_TOKEN=short-token"
    ) | Set-Content -LiteralPath $weakInstallerBootstrap -Encoding UTF8
    $weakInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $weakInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $weakInstallerIssues `
        -Quiet) -eq 0 -or
        "INSTALL_TOKEN must contain at least 32 characters and 12 distinct characters for installer bootstrap" -notin $weakInstallerIssues) {
        throw "Self-test expected a weak installer token to fail"
    }

    $missingInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-missing.env"
    "APP_ENV=staging" | Set-Content -LiteralPath $missingInstallerBootstrap -Encoding UTF8
    $missingInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $missingInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $missingInstallerIssues `
        -Quiet) -eq 0 -or "missing INSTALL_TOKEN" -notin $missingInstallerIssues) {
        throw "Self-test expected a missing installer token to fail"
    }

    $emptyInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-empty.env"
    @(
        "APP_ENV=staging",
        'INSTALL_TOKEN=""'
    ) | Set-Content -LiteralPath $emptyInstallerBootstrap -Encoding UTF8
    $emptyInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $emptyInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $emptyInstallerIssues `
        -Quiet) -eq 0 -or
        "INSTALL_TOKEN must contain at least 32 characters and 12 distinct characters for installer bootstrap" -notin $emptyInstallerIssues) {
        throw "Self-test expected a cleared installer token to fail bootstrap validation"
    }

    $lowDiversityInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-low-diversity.env"
    @(
        "APP_ENV=staging",
        "INSTALL_TOKEN=aaaabbbbccccddddeeeeffffgggghhhh"
    ) | Set-Content -LiteralPath $lowDiversityInstallerBootstrap -Encoding UTF8
    $lowDiversityInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $lowDiversityInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $lowDiversityInstallerIssues `
        -Quiet) -eq 0 -or
        "INSTALL_TOKEN must contain at least 32 characters and 12 distinct characters for installer bootstrap" -notin $lowDiversityInstallerIssues) {
        throw "Self-test expected a low-diversity installer token to fail"
    }

    $placeholderInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-placeholder.env"
    @(
        "APP_ENV=staging",
        "INSTALL_TOKEN=replace-with-a-strong-random-installer-token-2026"
    ) | Set-Content -LiteralPath $placeholderInstallerBootstrap -Encoding UTF8
    $placeholderInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $placeholderInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $placeholderInstallerIssues `
        -Quiet) -eq 0 -or
        "INSTALL_TOKEN must contain at least 32 characters and 12 distinct characters for installer bootstrap" -notin $placeholderInstallerIssues) {
        throw "Self-test expected a placeholder installer token to fail"
    }

    $wrongEnvironmentInstallerBootstrap = Join-Path $tempDir "installer-bootstrap-wrong-environment.env"
    @(
        "APP_ENV=prod",
        "INSTALL_TOKEN=VertoAD-Installer-2026-Strong-9xQ7mK2p"
    ) | Set-Content -LiteralPath $wrongEnvironmentInstallerBootstrap -Encoding UTF8
    $wrongEnvironmentInstallerIssues = New-Object System.Collections.Generic.List[string]
    if ((Invoke-DeploymentEnvValidation `
        -EnvironmentName "staging" `
        -FilePath $wrongEnvironmentInstallerBootstrap `
        -InstallerBootstrap `
        -IssueSink $wrongEnvironmentInstallerIssues `
        -Quiet) -eq 0 -or
        "APP_ENV is 'prod', expected 'staging'" -notin $wrongEnvironmentInstallerIssues) {
        throw "Self-test expected a mismatched installer APP_ENV to fail"
    }

    foreach ($hostedKey in Get-HostedOnlyRequiredEnvKeys) {
        $missingHostedSetting = Join-Path $tempDir "missing-$($hostedKey.ToLowerInvariant().Replace('_', '-')).env"
        New-SelfTestEnvFile -FilePath $missingHostedSetting -Overrides @{} -RemoveKeys @($hostedKey)
        Assert-SelfTestFailure `
            -Name "missing $hostedKey" `
            -EnvironmentName "staging" `
            -FilePath $missingHostedSetting `
            -ExpectedIssues @("missing $hostedKey")
    }

    $placeholderProofValues = [ordered]@{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://replace-with-private-storage.invalid"
        WITHDRAWAL_PROOF_S3_REGION = "replace-with-private-storage-value"
        WITHDRAWAL_PROOF_S3_BUCKET = "replace-with-private-storage-value"
        WITHDRAWAL_PROOF_S3_ACCESS_KEY_ID = "replace-with-private-storage-value"
        WITHDRAWAL_PROOF_S3_SECRET_ACCESS_KEY = "replace-with-private-storage-value"
    }
    foreach ($proofKey in $placeholderProofValues.Keys) {
        $placeholderProofValue = $placeholderProofValues[$proofKey]
        $placeholderProofSetting = Join-Path $tempDir "placeholder-$($proofKey.ToLowerInvariant().Replace('_', '-')).env"
        New-SelfTestEnvFile -FilePath $placeholderProofSetting -Overrides @{
            $proofKey = $placeholderProofValue
        }
        Assert-SelfTestFailure `
            -Name "placeholder $proofKey" `
            -EnvironmentName "staging" `
            -FilePath $placeholderProofSetting `
            -ExpectedIssues @("placeholder-ish $proofKey=$placeholderProofValue")
    }

    $malformedProofEndpoint = Join-Path $tempDir "malformed-proof-endpoint.env"
    New-SelfTestEnvFile -FilePath $malformedProofEndpoint -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "not-a-storage-url"
    }
    Assert-SelfTestFailure `
        -Name "malformed withdrawal proof endpoint" `
        -EnvironmentName "staging" `
        -FilePath $malformedProofEndpoint `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_ENDPOINT must be an absolute HTTP(S) URL")

    $restrictedProofEndpointCases = @(
        @{
            Name = "credentialed"
            Value = "https://operator:secret@proof-storage-staging.vertoad.invalid"
        },
        @{
            Name = "query"
            Value = "https://proof-storage-staging.vertoad.invalid?mode=private"
        },
        @{
            Name = "fragment"
            Value = "https://proof-storage-staging.vertoad.invalid#private"
        }
    )
    foreach ($endpointCase in $restrictedProofEndpointCases) {
        $restrictedProofEndpoint = Join-Path $tempDir "$($endpointCase.Name)-proof-endpoint.env"
        New-SelfTestEnvFile -FilePath $restrictedProofEndpoint -Overrides @{
            WITHDRAWAL_PROOF_S3_ENDPOINT = $endpointCase.Value
        }
        Assert-SelfTestFailure `
            -Name "$($endpointCase.Name) withdrawal proof endpoint" `
            -EnvironmentName "staging" `
            -FilePath $restrictedProofEndpoint `
            -ExpectedIssues @("WITHDRAWAL_PROOF_S3_ENDPOINT must not contain credentials, a query, or a fragment")
    }

    $insecureProofEndpoint = Join-Path $tempDir "insecure-proof-endpoint.env"
    New-SelfTestEnvFile -FilePath $insecureProofEndpoint -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "http://proof-storage-staging.vertoad.invalid"
    }
    Assert-SelfTestFailure `
        -Name "insecure withdrawal proof endpoint" `
        -EnvironmentName "staging" `
        -FilePath $insecureProofEndpoint `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_ENDPOINT must use HTTPS outside local")

    $invalidProofPathStyle = Join-Path $tempDir "invalid-proof-path-style.env"
    New-SelfTestEnvFile -FilePath $invalidProofPathStyle -Overrides @{
        WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT = "sometimes"
    }
    Assert-SelfTestFailure `
        -Name "invalid withdrawal proof path-style flag" `
        -EnvironmentName "staging" `
        -FilePath $invalidProofPathStyle `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_PATH_STYLE_ENDPOINT must be true or false")

    $invalidProofSse = Join-Path $tempDir "invalid-proof-sse.env"
    New-SelfTestEnvFile -FilePath $invalidProofSse -Overrides @{
        WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION = "none"
    }
    Assert-SelfTestFailure `
        -Name "invalid withdrawal proof SSE" `
        -EnvironmentName "staging" `
        -FilePath $invalidProofSse `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION must be AES256, aws:kms, or R2-AES256")

    $invalidProofR2Endpoint = Join-Path $tempDir "invalid-proof-r2-endpoint.env"
    New-SelfTestEnvFile -FilePath $invalidProofR2Endpoint -Overrides @{
        WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
    }
    Assert-SelfTestFailure `
        -Name "R2 withdrawal proof encryption on a non-R2 endpoint" `
        -EnvironmentName "staging" `
        -FilePath $invalidProofR2Endpoint `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint")

    $nonIntegerProofMaxBytes = Join-Path $tempDir "non-integer-proof-max-bytes.env"
    New-SelfTestEnvFile -FilePath $nonIntegerProofMaxBytes -Overrides @{
        WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES = "10MiB"
    }
    Assert-SelfTestFailure `
        -Name "non-integer withdrawal proof inspect limit" `
        -EnvironmentName "staging" `
        -FilePath $nonIntegerProofMaxBytes `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES must be an integer")

    $overflowProofMaxBytes = Join-Path $tempDir "overflow-proof-max-bytes.env"
    New-SelfTestEnvFile -FilePath $overflowProofMaxBytes -Overrides @{
        WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES = "999999999999999999999999"
    }
    Assert-SelfTestFailure `
        -Name "overflowing withdrawal proof inspect limit" `
        -EnvironmentName "staging" `
        -FilePath $overflowProofMaxBytes `
        -ExpectedIssues @("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES must be an integer")

    foreach ($invalidProofMaxBytes in @("10485759", "104857600")) {
        $mismatchedProofMaxBytes = Join-Path $tempDir "mismatched-proof-max-$invalidProofMaxBytes.env"
        New-SelfTestEnvFile -FilePath $mismatchedProofMaxBytes -Overrides @{
            WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES = $invalidProofMaxBytes
        }
        Assert-SelfTestFailure `
            -Name "mismatched withdrawal proof inspect limit $invalidProofMaxBytes" `
            -EnvironmentName "staging" `
            -FilePath $mismatchedProofMaxBytes `
            -ExpectedIssues @("WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES must equal 10485760 bytes")
    }

    $sharedAssetProofStorage = Join-Path $tempDir "shared-asset-proof-storage.env"
    New-SelfTestEnvFile -FilePath $sharedAssetProofStorage -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "HTTPS://R2-STAGING.VERTOAD.INVALID/"
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-assets"
    }
    Assert-SelfTestFailure `
        -Name "withdrawal proof storage overlapping public assets" `
        -EnvironmentName "staging" `
        -FilePath $sharedAssetProofStorage `
        -ExpectedIssues @("withdrawal proof storage must use a bucket isolated from public asset storage")

    $normalizedSharedAssetProofStorage = Join-Path $tempDir "normalized-shared-asset-proof-storage.env"
    New-SelfTestEnvFile -FilePath $normalizedSharedAssetProofStorage -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://r2-staging.vertoad.invalid:443/"
        WITHDRAWAL_PROOF_S3_BUCKET = "VERTOAD-STAGING-ASSETS"
    }
    Assert-SelfTestFailure `
        -Name "normalized withdrawal proof storage overlapping public assets" `
        -EnvironmentName "staging" `
        -FilePath $normalizedSharedAssetProofStorage `
        -ExpectedIssues @("withdrawal proof storage must use a bucket isolated from public asset storage")

    $sharedBackupProofStorage = Join-Path $tempDir "shared-backup-proof-storage.env"
    New-SelfTestEnvFile -FilePath $sharedBackupProofStorage -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "HTTPS://BACKUP-STAGING.VERTOAD.INVALID/"
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-backups"
    }
    Assert-SelfTestFailure `
        -Name "withdrawal proof storage overlapping backup target" `
        -EnvironmentName "staging" `
        -FilePath $sharedBackupProofStorage `
        -ExpectedIssues @("withdrawal proof storage must use a bucket isolated from backup target storage")

    $sharedEndpointDistinctProofBucket = Join-Path $tempDir "shared-endpoint-distinct-proof-bucket.env"
    New-SelfTestEnvFile -FilePath $sharedEndpointDistinctProofBucket -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://r2-staging.vertoad.invalid/"
    }
    Assert-SelfTestPass `
        -Name "shared public endpoint with distinct withdrawal proof bucket" `
        -EnvironmentName "staging" `
        -FilePath $sharedEndpointDistinctProofBucket

    $distinctPortSharedAssetBucket = Join-Path $tempDir "distinct-port-shared-asset-bucket.env"
    New-SelfTestEnvFile -FilePath $distinctPortSharedAssetBucket -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://r2-staging.vertoad.invalid:9443/"
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-assets"
    }
    Assert-SelfTestPass `
        -Name "shared public bucket on distinct withdrawal proof port" `
        -EnvironmentName "staging" `
        -FilePath $distinctPortSharedAssetBucket

    $sharedBackupEndpointDistinctProofBucket = Join-Path $tempDir "shared-backup-endpoint-distinct-proof-bucket.env"
    New-SelfTestEnvFile -FilePath $sharedBackupEndpointDistinctProofBucket -Overrides @{
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://backup-staging.vertoad.invalid/"
    }
    Assert-SelfTestPass `
        -Name "shared backup endpoint with distinct withdrawal proof bucket" `
        -EnvironmentName "staging" `
        -FilePath $sharedBackupEndpointDistinctProofBucket

    $sharedAssetBucketDistinctProofEndpoint = Join-Path $tempDir "shared-asset-bucket-distinct-proof-endpoint.env"
    New-SelfTestEnvFile -FilePath $sharedAssetBucketDistinctProofEndpoint -Overrides @{
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-assets"
    }
    Assert-SelfTestPass `
        -Name "shared public bucket name on distinct withdrawal proof endpoint" `
        -EnvironmentName "staging" `
        -FilePath $sharedAssetBucketDistinctProofEndpoint

    $sharedBackupBucketDistinctProofEndpoint = Join-Path $tempDir "shared-backup-bucket-distinct-proof-endpoint.env"
    New-SelfTestEnvFile -FilePath $sharedBackupBucketDistinctProofEndpoint -Overrides @{
        WITHDRAWAL_PROOF_S3_BUCKET = "vertoad-staging-backups"
    }
    Assert-SelfTestPass `
        -Name "shared backup bucket name on distinct withdrawal proof endpoint" `
        -EnvironmentName "staging" `
        -FilePath $sharedBackupBucketDistinctProofEndpoint

    $sharedBackupStaging = Join-Path $tempDir "shared-backup-staging.env"
    New-SelfTestEnvFile -FilePath $sharedBackupStaging -Overrides @{
        BACKUP_S3_ENDPOINT = "https://r2-staging.vertoad.invalid"
        BACKUP_S3_BUCKET = "vertoad-staging-assets"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $sharedBackupStaging) -eq 0) {
        throw "Self-test expected shared primary/backup storage to fail"
    }

    $insecureBackupStaging = Join-Path $tempDir "insecure-backup-staging.env"
    New-SelfTestEnvFile -FilePath $insecureBackupStaging -Overrides @{
        BACKUP_S3_ENDPOINT = "http://backup-staging.vertoad.invalid"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $insecureBackupStaging) -eq 0) {
        throw "Self-test expected insecure BACKUP_S3_ENDPOINT to fail"
    }

    $invalidBackupR2Endpoint = Join-Path $tempDir "invalid-backup-r2-endpoint.env"
    New-SelfTestEnvFile -FilePath $invalidBackupR2Endpoint -Overrides @{
        BACKUP_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
    }
    Assert-SelfTestFailure `
        -Name "R2 backup encryption on a non-R2 endpoint" `
        -EnvironmentName "staging" `
        -FilePath $invalidBackupR2Endpoint `
        -ExpectedIssues @("BACKUP_S3_SERVER_SIDE_ENCRYPTION R2-AES256 requires a Cloudflare R2 account endpoint")

    $validR2ManagedEncryption = Join-Path $tempDir "valid-r2-managed-encryption.env"
    New-SelfTestEnvFile -FilePath $validR2ManagedEncryption -Overrides @{
        S3_ENDPOINT = "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
        ASSET_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
        WITHDRAWAL_PROOF_S3_ENDPOINT = "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
        WITHDRAWAL_PROOF_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
        BACKUP_S3_ENDPOINT = "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com"
        BACKUP_S3_SERVER_SIDE_ENCRYPTION = "R2-AES256"
    }
    Assert-SelfTestPass `
        -Name "Cloudflare R2 provider-managed AES-256" `
        -EnvironmentName "staging" `
        -FilePath $validR2ManagedEncryption

    $shortRedisPasswordStaging = Join-Path $tempDir "short-redis-password-staging.env"
    New-SelfTestEnvFile -FilePath $shortRedisPasswordStaging -Overrides @{
        REDIS_PASSWORD = "short-redis-password"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $shortRedisPasswordStaging) -eq 0) {
        throw "Self-test expected a short staging REDIS_PASSWORD to fail"
    }

    $unsafeRedisCommandsStaging = Join-Path $tempDir "unsafe-redis-commands-staging.env"
    New-SelfTestEnvFile -FilePath $unsafeRedisCommandsStaging -Overrides @{
        REDIS_DANGEROUS_COMMANDS_DISABLED = "FLUSHALL,FLUSHDB"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $unsafeRedisCommandsStaging) -eq 0) {
        throw "Self-test expected missing Redis dangerous-command controls to fail"
    }

    $missingRedisAlertingStaging = Join-Path $tempDir "missing-redis-alerting-staging.env"
    New-SelfTestEnvFile -FilePath $missingRedisAlertingStaging -Overrides @{
        REDIS_AUTH_FAILURE_ALERTING_CONFIGURED = "false"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $missingRedisAlertingStaging) -eq 0) {
        throw "Self-test expected disabled Redis auth-failure alerting to fail"
    }

    $invalidStaging = Join-Path $tempDir "bad-staging.env"
    New-SelfTestEnvFile -FilePath $invalidStaging -Overrides @{
        DB_PASSWORD = "replace-with-staging-db-password"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $invalidStaging) -eq 0) {
        throw "Self-test expected placeholder staging env to fail"
    }

    $missingPublicBaseStaging = Join-Path $tempDir "missing-public-base-staging.env"
    New-SelfTestEnvFile -FilePath $missingPublicBaseStaging -Overrides @{} -RemoveKeys @("SDK_PUBLIC_BASE_URL")
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $missingPublicBaseStaging) -eq 0) {
        throw "Self-test expected missing staging SDK_PUBLIC_BASE_URL to fail"
    }

    $legacyPublicUrlStaging = Join-Path $tempDir "legacy-public-url-staging.env"
    New-SelfTestEnvFile -FilePath $legacyPublicUrlStaging -Overrides @{
        SDK_URL = "https://staging-sdk.vertoad.internal/vertoad-sdk.js"
        ADS_URL = "https://staging-ads.vertoad.internal"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $legacyPublicUrlStaging) -eq 0) {
        throw "Self-test expected deprecated SDK_URL/ADS_URL to fail"
    }

    $sdkScriptPathStaging = Join-Path $tempDir "sdk-script-path-staging.env"
    New-SelfTestEnvFile -FilePath $sdkScriptPathStaging -Overrides @{
        SDK_PUBLIC_BASE_URL = "https://staging-sdk.vertoad.internal/vertoad-sdk.js"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $sdkScriptPathStaging) -eq 0) {
        throw "Self-test expected SDK_PUBLIC_BASE_URL with a script filename to fail"
    }

    $adsQueryStaging = Join-Path $tempDir "ads-query-staging.env"
    New-SelfTestEnvFile -FilePath $adsQueryStaging -Overrides @{
        ADS_PUBLIC_BASE_URL = "https://staging-ads.vertoad.internal/base?tenant=staging"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $adsQueryStaging) -eq 0) {
        throw "Self-test expected ADS_PUBLIC_BASE_URL with a query to fail"
    }

    $insecurePublicBaseStaging = Join-Path $tempDir "insecure-public-base-staging.env"
    New-SelfTestEnvFile -FilePath $insecurePublicBaseStaging -Overrides @{
        SDK_PUBLIC_BASE_URL = "http://staging-sdk.vertoad.internal"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $insecurePublicBaseStaging) -eq 0) {
        throw "Self-test expected staging SDK_PUBLIC_BASE_URL without HTTPS to fail"
    }

    Write-Host "Self-test passed."
    return 0
}

if ($SelfTest) {
    exit (Invoke-SelfTest)
}

if ([string]::IsNullOrWhiteSpace($Env)) {
    throw "Env is required."
}

if ([string]::IsNullOrWhiteSpace($Path)) {
    throw "Path is required."
}

exit (Invoke-DeploymentEnvValidation `
    -EnvironmentName $Env `
    -FilePath $Path `
    -InstallerBootstrap:$InstallerBootstrap)
