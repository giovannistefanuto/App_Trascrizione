# Checkpoint Migrazione Cloud (Supabase + PowerSync)
**Data:** 7 Gennaio 2026
**Stato:** Codice implementato al 100%, Build Windows OK, Build Android OK.

## 1. Obiettivo
Migrare l'app da salvataggio locale JSON a Database SQLite Sincronizzato (Cloud).
Architettura: Flutter -> PowerSync (SQLite) <-> Supabase (Postgres).

## 2. Credenziali & Configurazione Attuale
Questi dati sono già inseriti nel codice (`lib/services/database_service.dart`).

*   **Supabase Project URL:** `https://gcunosjedluzllmlbsfg.supabase.co`
*   **Supabase Anon Key:** `eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...` (Presente nel codice)
*   **PowerSync URL:** `https://695e279f48645822f36efc68.powersync.journeyapps.com`
*   **Password DB Supabase:** Aggiornata dall'utente su PowerSync Dashboard.

## 3. Modifiche al Codice (Già Implementate)
Tutti i file sono stati modificati e salvati. Non c'è bisogno di riscriverli.

*   `pubspec.yaml`: Aggiunte dipendenze (`supabase_flutter`, `powersync`, `sqlite_async`, `path`).
*   `lib/models/schema.dart`: Definito schema tabella `transcripts` e `segments`.
*   `lib/services/database_service.dart`:
    *   Gestisce il DB locale SQLite.
    *   Si connette a PowerSync.
    *   Usa `SupabaseConnector` per passare il token di auth.
    *   **FIX Applicato:** Usato metodo `getCrudBatch()` invece di `getNextCrudBatch()` per compatibilità versione SDK.
*   `lib/services/migration_service.dart`: Logica per importare i vecchi JSON nel nuovo DB al primo avvio.
*   `lib/services/storage_service.dart`: Riscritto per usare il DB invece dei file.
*   `lib/main.dart`: Inizializzazione asincrona del DB prima di `runApp`.

## 4. Stato della Build

### ✅ Windows (Successo)
*   La compilazione è riuscita.
*   L'eseguibile si trova in: `build\windows\x64\runner\Release\app_trascrizione.exe`

### ✅ Android (Risolto)
*   **Stato:** Build OK, Installazione OK.
*   **Soluzione:** Il problema "Gradle build failed" era un falso positivo della CLI Flutter su Windows. Compilando direttamente con `gradlew assembleRelease` la build funziona perfettamente.
*   **Script Aggiornato:** È stato aggiornato `install_app.ps1` per usare il wrapper Gradle ed evitare questo errore in futuro.
*   **APK Generato:** `android\app\build\outputs\apk\release\app-release.apk`

## 5. Piano d'Azione (Prossima Sessione - Admin)
L'infrastruttura tecnica è completa.

1.  **Test Migrazione:** Verificare che aprendo l'app sul telefono le vecchie note vengano importate.
2.  **Verifica Sync:** Creare una nota sul telefono e vedere se appare su un altro dispositivo (o nel DB Supabase).

## 6. Comandi Utili per Riprendere
*   **Installazione Rapida:** `.\install_app.ps1` (Script PowerShell ottimizzato)
*   **Build Manuale:** `cd android; .\gradlew assembleRelease`


---
**Nota per l'AI:** Il codice è pulito e corretto. Non modificare i file Dart a meno che non ci siano errori logici. Il problema attuale è puramente sistemistico (Gradle/Build Environment).
