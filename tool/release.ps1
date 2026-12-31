# Shared by the publishing scripts of Android and Windows.

# Runs a program and stops when it fails. Its output is returned.
function Invoke-Tool([string]$Name, [string[]]$Arguments) {
    $output = & $Name @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Name $($Arguments[0..1] -join ' ') failed ($LASTEXITCODE)." }
    $output
}

function Invoke-Sql([string]$Sql, [switch]$Write) {
    # From a file: accents and quotes arrive as they are.
    $file = New-TemporaryFile
    try {
        Set-Content $file $Sql -Encoding utf8NoBOM
        $mode = $Write ? '--yes' : '--read-only'
        $json = Invoke-Tool npx @('supabase', 'db', 'query', '--remote', $mode, '--output-format', 'json', '--file', "$file")
        $text = $json -join "`n"
        $start = $text.IndexOf('{')
        if ($start -lt 0) { throw 'The database gave no answer.' }
        , @(($text.Substring($start) | ConvertFrom-Json).rows)
    } finally { Remove-Item $file }
}

# The public settings of the app, for `flutter build`.
function Get-DartDefines([string]$Repo) {
    $ref = (Get-Content "$Repo/supabase/.temp/project-ref" -Raw).Trim()
    $keys = (Invoke-Tool npx @('supabase', 'projects', 'api-keys', '--output-format', 'json')) -join "`n" | ConvertFrom-Json
    $key = @($keys.keys | Where-Object type -EQ 'publishable')[0].api_key
    if ($key -notlike 'sb_publishable_*') { throw 'No publishable key found.' }
    "--dart-define=SUPABASE_URL=https://$ref.supabase.co"
    "--dart-define=SUPABASE_PUBLISHABLE_KEY=$key"
    '--dart-define=CAPTURE_INBOX_ADDRESS=ordo.aapp@gmail.com'
}
