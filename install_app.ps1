Write-Host "==========================================" -ForegroundColor Cyan
Write-Host "   INSTALLAZIONE AUTOMATICA (BYPASS ERRORI)   " -ForegroundColor Cyan
Write-Host "==========================================" -ForegroundColor Cyan

# 1. Controllo Dispositivo
Write-Host "`n[1/4] Controllo dispositivi connessi..." -ForegroundColor Yellow
$devices = flutter devices | Out-String
if ($devices -match "No devices found") {
    Write-Host "ERRORE: Nessun dispositivo trovato. Collega il telefono via USB." -ForegroundColor Red
    exit
}
Write-Host "Dispositivo trovato." -ForegroundColor Green

# 2. Pulizia preventiva (Opzionale, per evitare vecchi file)
# Rimuoviamo eventuali APK vecchi per essere sicuri di installare quello nuovo
$possiblePaths = @(
    "build\app\outputs\flutter-apk\app-release.apk",
    "android\app\build\outputs\apk\release\app-release.apk"
)
foreach ($path in $possiblePaths) {
    if (Test-Path $path) {
        Remove-Item $path -Force
    }
}

# 3. Compilazione
Write-Host "`n[2/4] Compilazione in corso (può richiedere tempo)..." -ForegroundColor Yellow
# Eseguiamo il build ma NON blocchiamo lo script se restituisce errore (per via del bug di Windows)
cmd /c "flutter build apk --release" 2>&1 | Out-Null

# 4. Ricerca e Installazione
Write-Host "`n[3/4] Ricerca del file APK..." -ForegroundColor Yellow

$apkFound = $false

foreach ($path in $possiblePaths) {
    if (Test-Path $path) {
        Write-Host "APK Trovato in: $path" -ForegroundColor Green
        
        Write-Host "`n[4/4] Installazione sul dispositivo..." -ForegroundColor Yellow
        $installResult = adb install -r $path 2>&1
        
        if ($installResult -match "Success") {
            Write-Host "`n==========================================" -ForegroundColor Green
            Write-Host "   SUCCESS! APP INSTALLATA CORRETTAMENTE   " -ForegroundColor Green
            Write-Host "==========================================" -ForegroundColor Green
        } else {
            Write-Host "ERRORE durante l'installazione ADB:" -ForegroundColor Red
            Write-Host $installResult -ForegroundColor Red
        }
        $apkFound = $true
        break
    }
}

if (-not $apkFound) {
    Write-Host "`nERRORE CRITICO: La compilazione sembra aver fallito davvero." -ForegroundColor Red
    Write-Host "Nessun file APK è stato generato nelle cartelle previste." -ForegroundColor Red
    Write-Host "Controlla i log eseguendo 'flutter build apk --release' manualmente." -ForegroundColor Red
}

Write-Host "`nChiusura automatica tra 5 secondi..."
Start-Sleep -Seconds 5
