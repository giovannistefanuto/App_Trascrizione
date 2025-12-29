# App_Trascrizione (Voice Notes to AI)

**App_Trascrizione** è un'applicazione mobile sviluppata in **Flutter**, progettata per evolvere il concetto di "registratore vocale". Non si limita a registrare, ma utilizza l'intelligenza artificiale di **Google Gemini** per trasformare flussi di coscienza, riunioni o appunti vocali caotici in testi strutturati, email pronte all'invio o riassunti azionabili.

> *"L'obiettivo è rimuovere l'attrito tra il pensare e il documentare. Affidabile come un registratore analogico, intelligente come un assistente virtuale."*

---

## 📱 Caratteristiche Principali

### 🎙️ Registrazione & Trascrizione Intelligente
*   **Registrazione Vocale:** Interfaccia pulita con visualizzazione waveform in tempo reale e gestione automatica dello schermo acceso (Wakelock).
*   **Modalità di Trascrizione Avanzate (Prompt Engineering):**
    *   **Standard:** Riassunto strutturato con bullet points e Markdown.
    *   **Email Pro:** Trasforma appunti parlati in bozze email professionali e cortesi.
    *   **Meeting/To-Do:** Estrazione rapida di punti chiave e action items.
    *   **Meeting PRO:** Analisi avanzata con **identificazione dei parlanti** (diarizzazione simulata via AI) e riassunto strutturato degli interventi.
    *   **Verbatim:** Trascrizione fedele parola per parola.
    *   **WhatsApp:** Messaggistica fluida e informale.
    *   **Domanda (Assistente Tecnico):** Risponde a quesiti specifici integrando il contesto dell'utente (background informatico, hardware in uso).

### 📂 Gestione Audio Universale
*   **Importazione File:** Supporto per caricare audio esterni (es. vocali WhatsApp) in formato `.mp3`, `.m4a`, `.ogg`, `.wav`, `.opus`, `.aac`.
*   **Riconoscimento MIME:** Gestione automatica dei tipi di file per la massima compatibilità con Gemini.

### 🧠 Archivo & "Secondo Cervello"
*   **Ricerca Smart:** Motore di ricerca interno che indicizza titoli e contenuti. I risultati sono ordinati per rilevanza (Match nel Titolo > Cronologico).
*   **Azioni Multiple (Batch):** Possibilità di selezionare più note contemporaneamente per eliminarle o condividerle in blocco (es. esportare 10 note in un colpo solo via email/telegram).
*   **Condivisione Flessibile:** Condividi il testo delle note singolarmente o raggruppato.

### 🛡️ Robustezza & "Enterprise Features" (Under the Hood)
*   **Safe-Record & Auto-Recovery:** I file audio vengono salvati con prefisso `rec_`. Se l'app crasha o il telefono si spegne durante l'elaborazione, al riavvio successivo un sistema di **recovery automatico** rileva i file pendenti e propone all'utente di trascriverli.
*   **Multi-API Key & Importazione Massiva:** Gestione avanzata delle chiavi.
    *   **Rotazione Automatica:** Se una chiave esaurisce la quota (Errore 429), l'app passa alla successiva trasparentemente.
    *   **Mass Import:** Strumento per incollare blocchi di testo contenenti più chiavi (formato `Nome=Chiave`) e importarle tutte in un click.
*   **Model Fallback System:** Nelle modalità avanzate (che usano `gemini-3-pro-preview`), se il modello fallisce o è sovraccarico, l'app effettua un downgrade intelligente a `gemini-2.5-flash` per garantire comunque il risultato.
*   **Persistenza Locale:** Note salvate in formato JSON criptabile localmente, garantendo privacy e velocità di accesso senza necessità di un server.

---

## 🏗️ Architettura Tecnica

Il progetto segue un'architettura modulare rigorosa per garantire manutenibilità e scalabilità.

### Struttura del Codice
*   `lib/models`: **Definizioni Dati (POJO)**. Classi pure come `TranscriptionNote` che gestiscono solo la serializzazione `toJson`/`fromJson`.
*   `lib/services`: **Logica di Business**.
    *   `GeminiService`: Gestisce l'autenticazione con API Key e l'invio di prompt multimediali (Testo + Audio).
    *   `StorageService`: Gestisce il file system locale. Le note sono salvate come singoli file JSON nella directory dei documenti dell'app (`getApplicationDocumentsDirectory()`), garantendo persistenza anche senza database complessi.
*   `lib/screens`: **Interfaccia Utente**. Contiene solo la logica di presentazione.
*   `lib/widgets`: **Componenti UI Riutilizzabili** (es. `AudioWaveform`, `AppDrawer`).

### Dipendenze Chiave (`pubspec.yaml`)
*   `google_generative_ai`: SDK ufficiale per Gemini.
*   `record`: Per la gestione dell'hardware microfonico.
*   `file_picker`: Per l'importazione di file esterni.
*   `flutter_markdown`: Per il rendering del testo generato.
*   `wakelock_plus`: Per la gestione energetica dello schermo.

---

## ⚠️ Diario di Sviluppo & Risoluzione Problemi

Questa sezione documenta le sfide tecniche significative incontrate durante lo sviluppo e le soluzioni adottate. Utile per manutenzione futura.

### 1. Il Problema "Ghost APK" su Windows 👻
*   **Sintomo:** Eseguendo `flutter run` su Windows per un device Android, il processo fallisce con errori generici o non trova l'APK, nonostante Gradle riporti "BUILD SUCCESSFUL". Errore tipico: *Gradle build failed to produce an .apk file. It's likely that this file was generated under... but the tool couldn't find it.*
*   **Causa:** Disallineamento tra i percorsi di output effettivi di Gradle (configurati nel progetto Android) e le aspettative del tool CLI di Flutter su Windows.
*   **Soluzione (Workaround):**
    Non affidarsi all'installazione automatica di `flutter run`.
    1.  Compilare l'APK manualmente: `flutter build apk --debug`
    2.  L'APK viene generato in: `android/app/build/outputs/apk/debug/app-debug.apk`
    3.  Installare via ADB: `adb install -r android/app/build/outputs/apk/debug/app-debug.apk`
    4.  Avviare l'activity principale manualmente o via launcher.

### 2. Integrazione "Direct Share" (Fallita) ❌
*   **Obiettivo:** Permettere agli utenti di condividere un audio da WhatsApp direttamente all'App_Trascrizione tramite il menu "Condividi" di Android.
*   **Ostacolo Tecnico:** "Dependency Hell" tra versioni Java/Kotlin.
    *   Il plugin `receive_sharing_intent` richiede versioni recenti di Android/Java (Java 17+).
    *   Il plugin `file_picker` e il setup di base del progetto erano ancorati a Java 11/1.8.
    *   L'aggiornamento forzato delle versioni ha causato instabilità nel build system di Gradle difficili da risolvere senza una riscrittura completa dei file di configurazione Android (`build.gradle.kts`).
*   **Risultato:** Funzionalità rimossa. Sostituita con l'approccio **"Importazione In-App"** (pulsante Importa nella Home), che è più stabile e meno invasivo a livello di sistema.

### 3. Gestione MIME Types e Audio Esterni
*   **Sfida:** L'API di Gemini è schizzinosa sui formati file. Un file `.opus` proveniente da WhatsApp potrebbe non avere i metadati corretti.
*   **Soluzione:** Implementata logica di controllo nel `GeminiService`. Se il file ha estensione nota (es. `.opus`, `.ogg`), viene forzato il MIME type corretto (`audio/ogg` o `audio/opus`) nell'header della richiesta API, indipendentemente da come il sistema operativo identifica il file.

---

## 🚀 Setup e Installazione

### Prerequisiti
1.  **Flutter SDK** installato e configurato.
2.  Dispositivo Android connesso (Debug USB attivo).
3.  **API Key di Google Gemini** (ottenibile da Google AI Studio).

### Configurazione
1.  Clonare il repository.
2.  Eseguire `flutter pub get` per installare le dipendenze.
3.  Avviare l'app sul dispositivo.
4.  Al primo avvio, inserire la propria API Key nelle Impostazioni (icona ingranaggio nel Drawer).

### Build (Nota Bene)
Se riscontri problemi con `flutter run`, usa la procedura manuale:
```bash
flutter build apk --debug
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
```

---

## 🔮 Roadmap (To-Do)

*   [ ] **Esportazione PDF:** Generazione di documenti formattati per la stampa/condivisione.
*   [ ] **Backup Cloud:** Integrazione opzionale con Google Drive per salvare i JSON delle note.
*   [ ] **Ricerca Full-Text:** Possibilità di cercare testo all'interno delle note passate.
*   [ ] **Tagging Automatico:** Categorizzazione delle note tramite AI (es. #Lavoro, #Personale).
