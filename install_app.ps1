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
$apkPath = "android\app\build\outputs\apk\release\app-release.apk"

# 3. Compilazione (Metodo Robusto via Gradle)
Write-Host "`n[2/4] Compilazione in corso (Gradle Wrapper)..." -ForegroundColor Yellow
Write-Host "Nota: Questo metodo bypassa i bug della CLI di Flutter su Windows." -ForegroundColor Gray

# Ci assicuriamo di essere nella root, poi andiamo in android ed eseguiamo gradle
Push-Location android
# Eseguiamo il build usando il wrapper. 
# Usiamo cmd /c per compatibilità sicura con l'esecuzione di file batch/exe da PS
$buildProcess = Start-Process -FilePath ".\gradlew.bat" -ArgumentList "assembleRelease" -NoNewWindow -PassThru -Wait
Pop-Location

if ($buildProcess.ExitCode -ne 0) {
    Write-Host "`nERRORE CRITICO: La compilazione Gradle ha fallito." -ForegroundColor Red
    Write-Host "Controlla l'output qui sopra per i dettagli." -ForegroundColor Red
    exit
}

# 4. Ricerca e Installazione
Write-Host "`n[3/4] Verifica file APK..." -ForegroundColor Yellow

if (Test-Path $apkPath) {
    Write-Host "APK Trovato in: $apkPath" -ForegroundColor Green
    
    Write-Host "`n[4/4] Installazione sul dispositivo..." -ForegroundColor Yellow
    # Usiamo adb direttamente
    $installResult = adb install -r $apkPath 2>&1
    
    if ($installResult -match "Success") {
        Write-Host "`n==========================================" -ForegroundColor Green
        Write-Host "   SUCCESS! APP INSTALLATA CORRETTAMENTE   " -ForegroundColor Green
        Write-Host "==========================================" -ForegroundColor Green
    } else {
        Write-Host "ERRORE durante l'installazione ADB:" -ForegroundColor Red
        Write-Host $installResult -ForegroundColor Red
    }
} else {
    Write-Host "`nERRORE CRITICO: Il file APK non esiste nonostante il successo di Gradle." -ForegroundColor Red
    Write-Host "Percorso atteso: $apkPath" -ForegroundColor Red
}

Write-Host "`nChiusura automatica tra 5 secondi..."
Start-Sleep -Seconds 5
