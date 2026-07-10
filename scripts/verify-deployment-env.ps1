param(
    [ValidateSet("local", "staging", "prod")]
    [string] $Env,
    [string] $Path,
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
        "BACKUP_MYSQL_RESTORE_BINARY"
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
        "CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS",
        "OAUTH_PRIVATE_KEY_PATH",
        "OAUTH_PUBLIC_KEY_PATH",
        "OAUTH_PRIVATE_KEY_PASSPHRASE",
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

function Get-StrictEnvKeys {
    return @(
        "APP_KEY",
        "SDK_PUBLIC_BASE_URL",
        "ADS_PUBLIC_BASE_URL",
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
        "OAUTH_PRIVATE_KEY_PASSPHRASE",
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
        [string] $FilePath
    )

    $entries = Get-EnvFileEntries -FilePath $FilePath
    $issues = New-Object System.Collections.Generic.List[string]
    $requiredKeys = @(Get-RequiredEnvKeys)

    if ($EnvironmentName -eq "local") {
        $requiredKeys += @(Get-LocalOnlyRequiredEnvKeys)
    }

    foreach ($key in $requiredKeys) {
        if (-not $entries.ContainsKey($key)) {
            $issues.Add("missing $key") | Out-Null
        }
    }

    if ($entries.ContainsKey("APP_ENV") -and $entries["APP_ENV"] -ne $EnvironmentName) {
        $issues.Add("APP_ENV is '$($entries["APP_ENV"])', expected '$EnvironmentName'") | Out-Null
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

    if ($entries.ContainsKey("BACKUP_S3_SERVER_SIDE_ENCRYPTION") -and
        $entries["BACKUP_S3_SERVER_SIDE_ENCRYPTION"] -notin @("AES256", "aws:kms")) {
        $issues.Add("BACKUP_S3_SERVER_SIDE_ENCRYPTION must be AES256 or aws:kms") | Out-Null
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

    if ($issues.Count -gt 0) {
        Write-Host "$EnvironmentName env check failed for $FilePath"
        foreach ($issue in $issues) {
            Write-Host " - $issue"
        }
        return 1
    }

    Write-Host "$EnvironmentName env check passed for $FilePath"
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
        CRON_PARTITION_MAINTENANCE_LOOKAHEAD_MONTHS = "3"
        OAUTH_PRIVATE_KEY_PATH = "C:\vertoad\oauth\private.key"
        OAUTH_PUBLIC_KEY_PATH = "C:\vertoad\oauth\public.key"
        OAUTH_PRIVATE_KEY_PASSPHRASE = "staging-oauth-private-key-passphrase"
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

function Invoke-SelfTest {
    $tempDir = Join-Path $env:TEMP "vertoad-env-selftest"
    New-Item -ItemType Directory -Force -Path $tempDir | Out-Null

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
        OAUTH_PRIVATE_KEY_PASSPHRASE = "replace-with-local-oauth-private-key-passphrase"
        ARCHIVE_WRITER = "deterministic"
        ARCHIVE_COLD_QUERY_RUNNER = "fixture"
        BACKUP_S3_ENDPOINT = "http://127.0.0.1:9000"
    }
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "local" -FilePath $validLocal) -ne 0) {
        throw "Self-test expected local env to pass"
    }

    $validStaging = Join-Path $tempDir "staging.env"
    New-SelfTestEnvFile -FilePath $validStaging -Overrides @{}
    if ((Invoke-DeploymentEnvValidation -EnvironmentName "staging" -FilePath $validStaging) -ne 0) {
        throw "Self-test expected strict staging env to pass"
    }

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

exit (Invoke-DeploymentEnvValidation -EnvironmentName $Env -FilePath $Path)
