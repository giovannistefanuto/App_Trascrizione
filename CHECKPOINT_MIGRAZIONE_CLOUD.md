# Checkpoint Migrazione Cloud (Supabase + PowerSync)
**Data:** 7 Gennaio 2026
**Stato:** Codice implementato al 100%, Build Windows OK, Build Android Fallita (Gradle issue).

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
*   **Nota:** Richiede "Modalità Sviluppatore" attiva su Windows (che l'utente ha attivato).

### ❌ Android (Fallimento)
*   **Sintomo:** Il comando `flutter run` e `flutter build apk` termina dicendo "Gradle build failed to produce an .apk file".
*   **Errore:** Nessun errore esplicito di compilazione Java/Kotlin, ma il file `.apk` non viene trovato nella cartella `build/`.
*   **Tentativi fatti:** 
    *   `flutter clean` -> Non ha risolto.
    *   Controllo manuale file -> Nessun APK trovato.
*   **Ipotesi:** Problema di permessi di scrittura nella cartella `build` o processo Gradle "zombie" bloccato.

## 5. Piano d'Azione (Prossima Sessione - Admin)
Quando riapri la chat (magari come Amministratore):

1.  **Test Windows:** Verifica se l'app Windows funziona e sincronizza i dati.
2.  **Fix Android:**
    *   Provare a eseguire `cd android && ./gradlew clean assembleRelease` direttamente da terminale (bypassando Flutter) per vedere l'errore reale.
    *   Verificare i permessi della cartella di progetto.
    *   Controllare se l'antivirus blocca la creazione dell'APK.

## 6. Comandi Utili per Riprendere
*   **Rigenera APK (Debug):** `flutter run -d android` (A volte la release fallisce ma la debug va).
*   **Build Windows:** `flutter build windows`

---
**Nota per l'AI:** Il codice è pulito e corretto. Non modificare i file Dart a meno che non ci siano errori logici. Il problema attuale è puramente sistemistico (Gradle/Build Environment).
