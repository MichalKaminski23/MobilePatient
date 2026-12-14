<#
.SYNOPSIS
    Automatyczny skrypt weryfikacji Macierzy Autoryzacji (Zajecia 8 - K2) dla MobilnyPacjent (Supabase BaaS).

.DESCRIPTION
    Odczytuje SUPABASE_URL i SUPABASE_ANON_KEY z pliku local.properties (bez hardcodowania kluczy),
    loguje sie na konta testowe z 05-dane_testowe.sql i wykonuje 10 scenariuszy z docs/api/raport-api.md.
    Domyslnie nie wykonuje testu 100 logowan/min (aby nie zablokowac IP), dopoki nie podasz -RunRateLimitTest.

.EXAMPLE
    .\docs\api\test-macierz-autoryzacji.ps1
.EXAMPLE
    .\docs\api\test-macierz-autoryzacji.ps1 -RunRateLimitTest -OutMarkdown .\docs\api\wyniki-k2.md
#>

[CmdletBinding()]
param(
    [string]$LocalPropertiesPath = "",
    [string]$SupabaseUrl = "",
    [string]$AnonKey = "",
    [string]$TestPassword = "test123!",
    [switch]$RunRateLimitTest,
    [int]$RateLimitAttempts = 35,
    [string]$OutMarkdown = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

if (-not $LocalPropertiesPath) {
    $LocalPropertiesPath = Join-Path $PSScriptRoot "..\..\local.properties"
}

# --- 1. Wczytanie konfiguracji z local.properties ---
if ((-not $SupabaseUrl -or -not $AnonKey) -and (Test-Path $LocalPropertiesPath)) {
    Get-Content $LocalPropertiesPath | ForEach-Object {
        $line = $_.Trim()
        if ($line -and -not $line.StartsWith("#") -and $line.Contains("=")) {
            $idx = $line.IndexOf("=")
            $k = $line.Substring(0, $idx).Trim()
            $v = $line.Substring($idx + 1).Trim().Trim('"')
            if ($k -eq "SUPABASE_URL" -and -not $SupabaseUrl) { $SupabaseUrl = $v }
            if ($k -eq "SUPABASE_ANON_KEY" -and -not $AnonKey) { $AnonKey = $v }
        }
    }
}

if (-not $SupabaseUrl -or -not $AnonKey) {
    Write-Error "Brak SUPABASE_URL lub SUPABASE_ANON_KEY. Podaj je jako parametry lub uzupelnij local.properties."
    exit 1
}

$SupabaseUrl = $SupabaseUrl.TrimEnd("/")

# --- Stale ID z docs/baza danych/05-dane_testowe.sql ---
$AdminId        = "08aa52bc-4a65-4465-acb5-143c0a411451"
$DoctorAId      = "daf781ca-3d91-4de0-9f89-44ea123159f5"
$DoctorBId      = "b2c3d4e5-2222-4222-8222-222222222222"
$PatientAId     = "9b71063b-4cb8-4d4b-a71a-4dbeb3ae776c"
$PatientBId     = "a1b2c3d4-1111-4111-8111-111111111111"
$AppointmentAId = "55555555-5555-5555-5555-555555555555"

# --- Pomocnicza funkcja HTTP (zawsze zwraca StatusCode i Body bez rzucania wyjatku) ---
function Invoke-SupabaseRequest {
    param(
        [string]$Method = "GET",
        [string]$Path,
        [string]$BearerToken = "",
        [object]$Body = $null,
        [string]$ContentType = "application/json",
        [hashtable]$ExtraHeaders = @{}
    )

    $uri = "$SupabaseUrl$Path"
    $headers = @{
        "apikey" = $AnonKey
    }
    if ($BearerToken) {
        $headers["Authorization"] = "Bearer $BearerToken"
    }
    foreach ($ek in $ExtraHeaders.Keys) {
        $headers[$ek] = $ExtraHeaders[$ek]
    }

    $jsonBody = $null
    if ($null -ne $Body) {
        if ($Body -is [string]) {
            $jsonBody = $Body
        } else {
            $jsonBody = $Body | ConvertTo-Json -Depth 5 -Compress
        }
    }

    try {
        $params = @{
            Uri             = $uri
            Method          = $Method
            Headers         = $headers
            UseBasicParsing = $true
        }
        if ($null -ne $jsonBody) {
            $params["Body"] = [System.Text.Encoding]::UTF8.GetBytes($jsonBody)
            $params["ContentType"] = $ContentType
        }
        $resp = Invoke-WebRequest @params
        return [pscustomobject]@{
            StatusCode = [int]$resp.StatusCode
            Body       = [string]$resp.Content
            Headers    = $resp.Headers
        }
    } catch {
        $webResp = $_.Exception.Response
        if ($null -ne $webResp) {
            $statusCode = [int]$webResp.StatusCode
            $bodyText = ""
            try {
                $stream = $webResp.GetResponseStream()
                if ($null -ne $stream) {
                    $reader = New-Object System.IO.StreamReader($stream)
                    $bodyText = $reader.ReadToEnd()
                    $reader.Close()
                }
            } catch {}
            return [pscustomobject]@{
                StatusCode = $statusCode
                Body       = $bodyText
                Headers    = $webResp.Headers
            }
        }
        return [pscustomobject]@{
            StatusCode = -1
            Body       = $_.Exception.Message
            Headers    = @{}
        }
    }
}

function Get-AccessToken {
    param([string]$Email, [string]$Password)
    $r = Invoke-SupabaseRequest -Method "POST" -Path "/auth/v1/token?grant_type=password" -Body @{
        email    = $Email
        password = $Password
    }
    if ($r.StatusCode -ne 200) {
        throw "Nie udalo sie zalogowac jako $Email (HTTP $($r.StatusCode)): $($r.Body)"
    }
    $parsed = $r.Body | ConvertFrom-Json
    return [string]$parsed.access_token
}

function Is-EmptyJsonArray {
    param([string]$Text)
    if ($null -eq $Text) { return $false }
    return ($Text.Trim() -eq "[]")
}

$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param(
        [string]$Id,
        [string]$Scenario,
        [bool]$Passed,
        [string]$Details,
        [string]$StatusOverride = ""
    )
    $status = if ($StatusOverride) { $StatusOverride } elseif ($Passed) { "PASS" } else { "FAIL" }
    $results.Add([pscustomobject]@{
        Id       = $Id
        Scenario = $Scenario
        Status   = $status
        Details  = $Details
    })
    $color = switch ($status) {
        "PASS" { "Green" }
        "SKIP" { "Yellow" }
        default { "Red" }
    }
    Write-Host ("[{0}] {1} - {2}: {3}" -f $status, $Id, $Scenario, $Details) -ForegroundColor $color
}

Write-Host "`n=== Macierz Autoryzacji Z8 (K2) - $SupabaseUrl ===" -ForegroundColor Cyan

# --- Logowanie kont testowych ---
try {
    $tokenPatientA = Get-AccessToken -Email "pacjent@test.pl" -Password $TestPassword
    $tokenDoctorB  = Get-AccessToken -Email "lekarz2@test.pl" -Password $TestPassword
    $tokenAdmin    = Get-AccessToken -Email "admin@test.pl"   -Password $TestPassword
    Write-Host "Zalogowano pomyslnie: pacjent@test.pl, lekarz2@test.pl, admin@test.pl`n" -ForegroundColor DarkCyan
} catch {
    Write-Error $_
    Write-Host "Wskazowka: upewnij sie, ze w Supabase SQL Editor wykonano skrypty 02-funkcje.sql, 03-storage.sql, 04-polityki.sql i 05-dane_testowe.sql." -ForegroundColor Yellow
    exit 1
}

# --- Scenariusz 1: Bez tokenu lub token zmieniony (API2) ---
$s1BadJwt   = Invoke-SupabaseRequest -Path "/rest/v1/profiles" -BearerToken "invalid.jwt.signature"
$s1AnonProf = Invoke-SupabaseRequest -Path "/rest/v1/profiles"
$s1AnonRpc  = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/rpc/get_public_doctors"
$s1Clinics  = Invoke-SupabaseRequest -Path "/rest/v1/clinics?select=id,name"
$s1Pass = ($s1BadJwt.StatusCode -eq 401) -and
          ($s1AnonProf.StatusCode -eq 200 -and (Is-EmptyJsonArray $s1AnonProf.Body)) -and
          ($s1AnonRpc.StatusCode -in @(401, 403)) -and
          ($s1Clinics.StatusCode -eq 200 -and -not (Is-EmptyJsonArray $s1Clinics.Body))
Add-Result -Id "1" -Scenario "Bez tokenu / falszywy JWT (API2)" -Passed $s1Pass `
    -Details "BadJWT=$($s1BadJwt.StatusCode), AnonProfiles=$($s1AnonProf.StatusCode) ($($s1AnonProf.Body)), AnonRPC=$($s1AnonRpc.StatusCode), AnonClinics=$($s1Clinics.StatusCode)"

# --- Scenariusz 2: Token Pacjenta A, obiekt Pacjenta B (API1 BOLA / T03) ---
$s2Prof = Invoke-SupabaseRequest -Path "/rest/v1/profiles?id=eq.$PatientBId" -BearerToken $tokenPatientA
$s2Rec  = Invoke-SupabaseRequest -Path "/rest/v1/medical_records?patient_id=eq.$PatientBId" -BearerToken $tokenPatientA
$s2App  = Invoke-SupabaseRequest -Path "/rest/v1/appointments?patient_id=eq.$PatientBId" -BearerToken $tokenPatientA
$s2Rx   = Invoke-SupabaseRequest -Path "/rest/v1/prescriptions?patient_id=eq.$PatientBId" -BearerToken $tokenPatientA
$s2File = Invoke-SupabaseRequest -Path "/rest/v1/medical_files?patient_id=eq.$PatientBId" -BearerToken $tokenPatientA
$s2Pass = ($s2Prof.StatusCode -eq 200 -and (Is-EmptyJsonArray $s2Prof.Body)) -and
          ($s2Rec.StatusCode  -eq 200 -and (Is-EmptyJsonArray $s2Rec.Body)) -and
          ($s2App.StatusCode  -eq 200 -and (Is-EmptyJsonArray $s2App.Body)) -and
          ($s2Rx.StatusCode   -eq 200 -and (Is-EmptyJsonArray $s2Rx.Body)) -and
          ($s2File.StatusCode -eq 200 -and (Is-EmptyJsonArray $s2File.Body))
Add-Result -Id "2" -Scenario "Token Pacjenta A -> obiekt Pacjenta B (API1/T03)" -Passed $s2Pass `
    -Details "profiles=$($s2Prof.Body), records=$($s2Rec.Body), appts=$($s2App.Body), rx=$($s2Rx.Body), files=$($s2File.Body)"

# --- Scenariusz 3: Dodatkowe pole role w zapisie (API3 Mass Assignment / T04) ---
$s3Role = Invoke-SupabaseRequest -Method "PATCH" -Path "/rest/v1/profiles?id=eq.$PatientAId" -BearerToken $tokenPatientA `
    -Body @{ role = "admin" } -ExtraHeaders @{ "Prefer" = "return=representation" }
$s3ApptList = Invoke-SupabaseRequest -Path "/rest/v1/appointments?patient_id=eq.$PatientAId&select=id,status&limit=1" -BearerToken $tokenPatientA
$targetApptId = $AppointmentAId
if ($s3ApptList.StatusCode -eq 200 -and -not (Is-EmptyJsonArray $s3ApptList.Body)) {
    $parsedAppts = @($s3ApptList.Body | ConvertFrom-Json)
    if ($parsedAppts.Count -gt 0 -and $parsedAppts[0].id) {
        $targetApptId = [string]$parsedAppts[0].id
    }
}
$s3Appt = Invoke-SupabaseRequest -Method "PATCH" -Path "/rest/v1/appointments?id=eq.$targetApptId" -BearerToken $tokenPatientA `
    -Body @{ status = "completed"; notes = "MASS_ASSIGNMENT_TEST" } -ExtraHeaders @{ "Prefer" = "return=representation" }
$s3Check = Invoke-SupabaseRequest -Path "/rest/v1/profiles?id=eq.$PatientAId&select=role" -BearerToken $tokenPatientA
$roleStillPatient = $s3Check.Body -match '"role"\s*:\s*"patient"'
$apptBlocked = ($s3Appt.StatusCode -in @(400, 403)) -or ($s3Appt.StatusCode -eq 200 -and (Is-EmptyJsonArray $s3Appt.Body))
$s3Pass = ($s3Role.StatusCode -in @(400, 403)) -and $apptBlocked -and $roleStillPatient
Add-Result -Id "3" -Scenario "Mass Assignment: PATCH role=admin / status=completed (API3/T04)" -Passed $s3Pass `
    -Details "PATCH role=$($s3Role.StatusCode), PATCH appt($targetApptId)=$($s3Appt.StatusCode) ($($s3Appt.Body)), rola po probie=$($s3Check.Body)"

# --- Scenariusz 4: Zbedne pola w odpowiedzi (API3 Excessive Data Exposure) ---
$s4Docs = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/rpc/get_public_doctors" -BearerToken $tokenPatientA
$s4Pats = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/rpc/list_assignable_patients" -BearerToken $tokenDoctorB
$docsNoPii = ($s4Docs.StatusCode -eq 200) -and
             ($s4Docs.Body -notmatch '"pesel"|"phone"|"address"|"encrypted_password"')
$patsMasked = ($s4Pats.StatusCode -eq 200) -and
              ($s4Pats.Body -notmatch '"phone"|"address"') -and
              ($s4Pats.Body -match '\*{7}\d{4}')
$s4Pass = $docsNoPii -and $patsMasked
Add-Result -Id "4" -Scenario "Minimalizacja pol w RPC (API3)" -Passed $s4Pass `
    -Details "get_public_doctors=$($s4Docs.StatusCode) (bez PII=$docsNoPii), list_assignable_patients=$($s4Pats.StatusCode) (PESEL zamaskowany=$patsMasked)"

# --- Scenariusz 5: Uzytkownik -> funkcja admina / nieprzypisanego lekarza (API5 BFLA / T05) ---
$s5Audit  = Invoke-SupabaseRequest -Path "/rest/v1/audit_logs?select=id" -BearerToken $tokenPatientA
$s5Rpc    = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/rpc/list_assignable_patients" -BearerToken $tokenPatientA
$s5Clinic = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/clinics" -BearerToken $tokenPatientA `
    -Body @{ name = "Fake Clinic"; address = "Fake 1"; latitude = 50.0; longitude = 18.0 }
$s5RecAdd = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/medical_records" -BearerToken $tokenPatientA `
    -Body @{ patient_id = $PatientAId; doctor_id = $PatientAId; record_type = "note"; description = "BFLA test" }
$s5DocB   = Invoke-SupabaseRequest -Path "/rest/v1/medical_records?patient_id=eq.$PatientAId" -BearerToken $tokenDoctorB
$s5Pass = ($s5Audit.StatusCode -eq 200 -and (Is-EmptyJsonArray $s5Audit.Body)) -and
          ($s5Rpc.StatusCode -in @(400, 403)) -and
          ($s5Clinic.StatusCode -in @(400, 403)) -and
          ($s5RecAdd.StatusCode -in @(400, 403)) -and
          ($s5DocB.StatusCode -eq 200 -and (Is-EmptyJsonArray $s5DocB.Body))
Add-Result -Id "5" -Scenario "BFLA: Pacjent->Admin/Lekarz, Lekarz B->Pacjent A (API5/T05)" -Passed $s5Pass `
    -Details "audit=$($s5Audit.Body), rpc=$($s5Rpc.StatusCode), clinic=$($s5Clinic.StatusCode), recInsert=$($s5RecAdd.StatusCode), docB->patA=$($s5DocB.Body)"

# --- Scenariusz 6: 100 logowan w minute (API4 Rate Limiting / T10) ---
if ($RunRateLimitTest) {
    $hit429At = 0
    $lastCode = 0
    for ($i = 1; $i -le $RateLimitAttempts; $i++) {
        $rl = Invoke-SupabaseRequest -Method "POST" -Path "/auth/v1/token?grant_type=password" -Body @{
            email    = "ratelimit-k2-test@invalid.local"
            password = "WrongPassword!$i"
        }
        $lastCode = $rl.StatusCode
        if ($rl.StatusCode -eq 429) {
            $hit429At = $i
            break
        }
    }
    $s6Pass = ($hit429At -gt 0)
    $s6Details = if ($s6Pass) { "HTTP 429 po $hit429At probach" } else { "Brak HTTP 429 po $RateLimitAttempts probach (ostatni kod: $lastCode)" }
    Add-Result -Id "6" -Scenario "Rate limiting logowania (API4/T10)" -Passed $s6Pass -Details $s6Details
} else {
    Add-Result -Id "6" -Scenario "Rate limiting logowania (API4/T10)" -Passed $true -StatusOverride "SKIP" `
        -Details "Pominieto domyslnie - uruchom z flaga -RunRateLimitTest"
}

# --- Scenariusz 7: Bledne dane -> tresc bledu (API8) ---
$s7Err = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/appointments" -BearerToken $tokenPatientA `
    -Body @{ patient_id = "not-a-uuid"; doctor_id = $DoctorAId; scheduled_at = "2027-01-01T10:00:00Z" }
$noLeak = ($s7Err.StatusCode -ge 400 -and $s7Err.StatusCode -lt 500) -and
          ($s7Err.Body -notmatch "Exception|StackTrace|SELECT |FROM public\.|at org\.|at io\.")
Add-Result -Id "7" -Scenario "Tresc komunikatu bledu przy blednych danych (API8)" -Passed $noLeak `
    -Details "HTTP $($s7Err.StatusCode), body=$($s7Err.Body)"

# --- Scenariusz 8: Swagger / OpenAPI / Inventory (API9) ---
$s8Spec = Invoke-SupabaseRequest -Path "/rest/v1/"
$noSensitiveRpcInAnonSpec = ($s8Spec.Body -notmatch "list_assignable_patients") -and
                            ($s8Spec.Body -notmatch "get_public_doctors")
$s8Pass = ($s8Spec.StatusCode -in @(200, 401, 403)) -and $noSensitiveRpcInAnonSpec
Add-Result -Id "8" -Scenario "Inwentaryzacja OpenAPI / brak funkcji RPC dla anon (API9)" -Passed $s8Pass `
    -Details "HTTP $($s8Spec.StatusCode), brak RPC w specyfikacji anon=$noSensitiveRpcInAnonSpec"

# --- Scenariusz 9: Sekrety w kodzie zrodlowym aplikacji (API8) ---
$appSrcDir = Join-Path $PSScriptRoot "..\..\app\src"
$secretHits = @()
if (Test-Path $appSrcDir) {
    $secretHits = Get-ChildItem -Path $appSrcDir -Recurse -File |
        Select-String -Pattern "service_role|eyJhbGci" -ErrorAction SilentlyContinue
}
$s9Pass = ($secretHits.Count -eq 0)
Add-Result -Id "9" -Scenario "Skan sekretow (service_role / JWT) w app/src (API8)" -Passed $s9Pass `
    -Details "Znaleziono trafien: $($secretHits.Count)"

# --- Scenariusz 10: BaaS z pominieciem aplikacji - Storage + audit_logs (API1/T06/T11) ---
$s10StorageRead = Invoke-SupabaseRequest -Path "/storage/v1/object/authenticated/medical-scans/$PatientBId/rtg_klatki_test.pdf" `
    -BearerToken $tokenPatientA
$s10StorageUp = Invoke-SupabaseRequest -Method "POST" -Path "/storage/v1/object/medical-scans/$PatientBId/idor_test.pdf" `
    -BearerToken $tokenPatientA -Body "%PDF-1.4 test" -ContentType "application/pdf"
$s10AuditSpoof = Invoke-SupabaseRequest -Method "POST" -Path "/rest/v1/audit_logs" -BearerToken $tokenPatientA `
    -Body @{ actor_id = $AdminId; action = "SPOOF_TEST"; entity_type = "profiles"; entity_id = $PatientAId }
$s10AdminRead = Invoke-SupabaseRequest -Path "/rest/v1/audit_logs?select=id&limit=1" -BearerToken $tokenAdmin
$s10Pass = ($s10StorageRead.StatusCode -in @(400, 403, 404)) -and
           ($s10StorageUp.StatusCode -in @(400, 403)) -and
           ($s10AuditSpoof.StatusCode -in @(400, 403)) -and
           ($s10AdminRead.StatusCode -eq 200)
Add-Result -Id "10" -Scenario "Obejscie BaaS: Storage cudzy folder + audit_logs spoof (T06/T11)" -Passed $s10Pass `
    -Details "StorageGET=$($s10StorageRead.StatusCode), StoragePOST=$($s10StorageUp.StatusCode), AuditSpoof=$($s10AuditSpoof.StatusCode), AdminAuditGET=$($s10AdminRead.StatusCode)"

# --- Podsumowanie ---
$passedCount = @($results | Where-Object { $_.Status -eq "PASS" }).Count
$failedCount = @($results | Where-Object { $_.Status -eq "FAIL" }).Count
$skipCount   = @($results | Where-Object { $_.Status -eq "SKIP" }).Count

Write-Host "`n=== Podsumowanie: PASS=$passedCount, FAIL=$failedCount, SKIP=$skipCount ===" -ForegroundColor Cyan

if ($OutMarkdown) {
    $md = New-Object System.Collections.Generic.List[string]
    $md.Add("# Wyniki testow Macierzy Autoryzacji (K2)")
    $md.Add("")
    $md.Add("- Data uruchomienia: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $md.Add("- Instancja: ``$SupabaseUrl``")
    $md.Add("- Wynik: **PASS=$passedCount**, **FAIL=$failedCount**, **SKIP=$skipCount**")
    $md.Add("")
    $md.Add("| # | Scenariusz | Status | Szczegoly odpowiedzi |")
    $md.Add("|---|---|---|---|")
    foreach ($row in $results) {
        $safeDetails = ($row.Details -replace "\|", "\\|" -replace "`r?`n", " ")
        $md.Add("| $($row.Id) | $($row.Scenario) | **$($row.Status)** | ``$safeDetails`` |")
    }
    $md | Set-Content -Path $OutMarkdown -Encoding UTF8
    Write-Host "Zapisano raport Markdown do: $OutMarkdown" -ForegroundColor Green
}

if ($failedCount -gt 0) { exit 2 } else { exit 0 }
