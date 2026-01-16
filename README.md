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
    *   **Conferenza / Aula:** (v1.1) Modalità ottimizzata per ambienti grandi con riverbero (es. chiese, aule magne). Attiva automaticamente il guadagno microfono e disabilita la soppressione rumore aggressiva.
    *   **Ripetizione / Studio:** (v1.2) **Esclusiva per studenti.** Registrazione continua a blocchi di 10 minuti. L'AI ascolta e, mentre continui a parlare, analizza il blocco precedente fornendo feedback su **errori concettuali**, **dubbi** e **argomenti trattati**. A fine sessione unisce tutto in un unico report di studio coerente.

### 🎮 Controllo Totale
*   **Pausa & Riprendi:** Gestione flessibile della registrazione per interruzioni momentanee.
*   **Stop Separato:** Pulsante dedicato per concludere e inviare all'AI.

### 📂 Gestione Audio Universale
*   **Importazione File:** Supporto per caricare audio esterni (es. vocali WhatsApp) in formato `.mp3`, `.m4a`, `.ogg`, `.wav`, `.opus`, `.aac`.
*   **Export Intelligente:** Condivisione delle note come file `.txt` per evitare che app come WhatsApp taglino i messaggi lunghi.
*   **Riconoscimento MIME:** Gestione automatica dei tipi di file per la massima compatibilità con Gemini.

### 🧠 Archivo & "Secondo Cervello"
*   **Ricerca Smart:** Motore di ricerca interno che indicizza titoli, contenuti e **tag**.
*   **Tagging Dinamico:** Le note mostrano i tag assegnati dall'AI (es. #Lavoro, #Idee). L'app suggerisce a Gemini i tag già usati per mantenere coerenza nel tempo.
*   **Azioni Multiple (Batch):** Possibilità di selezionare più note contemporaneamente per eliminarle o condividerle. La condivisione genera un **unico file di testo (.txt)** contenente tutte le note selezionate, ideale per l'invio via email/telegram.
*   **Persistenza Locale:** Note salvate in formato JSON nella memoria del dispositivo, garantendo privacy e accesso offline.

### 🛡️ Robustezza & "Enterprise Features"
*   **Safe-Record & Auto-Recovery:** I file audio vengono salvati con prefisso `rec_`. Se l'app crasha o il telefono si spegne, al riavvio un sistema di **recovery automatico** rileva i file pendenti e permette di recuperarli.
*   **Rotazione API Key:** Gestione avanzata di chiavi multiple. Se una chiave esaurisce la quota (Errore 429), l'app passa automaticamente alla successiva.
*   **Model Fallback System:** Downgrade automatico intelligente a modelli più leggeri (`flash`) se quelli PRO falliscono o sono sovraccarichi.

---

## 🚀 Setup e Installazione

### Prerequisiti
1.  **Flutter SDK** installato e configurato (consigliato stable channel).
2.  Dispositivo Android connesso (Debug USB attivo).
3.  **API Key di Google Gemini** (ottenibile da Google AI Studio).

### Metodo Consigliato (Script Automatico)
Poiché su Windows lo strumento di Flutter può dare falsi positivi durante la build (segnalando errori anche se l'APK è stato creato), abbiamo creato uno script che automatizza tutto:

1.  Apri il terminale nella cartella del progetto.
2.  Esegui:
    ```powershell
    .\install_app.ps1
    ```
    *(Se hai errori di permessi, usa: `powershell -ExecutionPolicy Bypass -File .\install_app.ps1`)*

### Metodo Manuale
Se preferisci il metodo classico:
```bash
# 1. Installa le dipendenze
flutter pub get

# 2. Compila (ignora eventuali errori finali "Gradle build failed to produce .apk")
flutter build apk --release

# 3. Installa via ADB
adb install -r android/app/build/outputs/apk/release/app-release.apk
```

---

## 🏗️ Architettura Tecnica

Il progetto segue un'architettura modulare per garantire manutenibilità:

*   `lib/models`: **Definizioni Dati (POJO)**. Classi pure come `TranscriptionNote` che gestiscono solo la serializzazione JSON.
*   `lib/services`: **Logica di Business**.
    *   `GeminiService`: Gestisce l'orchestrazione delle chiamate AI.
        *   **Modelli:** Utilizza **Gemini 2.5 Flash** per compiti rapidi e **Gemini 3 Pro Preview** per ragionamenti complessi (Aula, Meeting PRO, Domande).
        *   **Logica Fallback:** Downgrade automatico a Flash se Pro è sovraccarico.
    *   `StorageService`: Gestisce il file system locale.
*   `lib/screens`: **Interfaccia Utente**. Layout reattivi basati su `Column` e `Flex` (abbandonato `Stack` posizionale per stabilità).
*   `lib/widgets`: **Componenti**. `AudioWaveform` visualizza l'ampiezza in tempo reale.

**Specifiche Audio:**
*   Codec: **AAC LC** (MPEG-4 Audio)
*   Bitrate: **128 kbps** (Ottimale per la voce)
*   Sample Rate: **44.1 kHz**
*   **AutoGain:** Attivo dinamicamente in modalità "Conferenza".

---

## ⚠️ Diario di Sviluppo & Risoluzione Problemi

Questa sezione documenta le sfide tecniche significative incontrate durante lo sviluppo.

### 1. Il Problema "Ghost APK" su Windows 👻
*   **Sintomo:** `flutter run` fallisce dicendo che non trova l'APK appena compilato.
*   **Causa:** Lentezza del file system di Windows nel rilasciare il lock sui file generati, che confonde il tool CLI di Flutter.
*   **Soluzione:** Usare lo script `install_app.ps1` che verifica l'esistenza del file fisicamente e usa `adb` direttamente.

### 2. Integrazione "Direct Share" vs Importazione
*   **Sfida:** Permettere la condivisione diretta da WhatsApp all'app.
*   **Stato:** Funzionalità rimossa a favore dell'**Importazione In-App**. L'integrazione nativa richiedeva dipendenze Android troppo recenti (Java 17+) che andavano in conflitto con la stabilità del build system attuale. L'importazione manuale è risultata più affidabile.

### 3. Gestione MIME Types
*   **Soluzione:** Implementata logica custom in `GeminiService` per forzare il MIME type corretto (es. `audio/ogg`) per i file `.opus` di WhatsApp, che altrimenti venivano rifiutati dalle API di Gemini.

### 4. Aggiornamento v1.1 (Audio Distante & UI) 📢
*   **Problema:** In ambienti grandi (ad esempio le aule), la cancellazione rumore standard "tagliava" la voce distante considerandola rumore di fondo.
*   **Soluzione:** Introdotta modalità "Conferenza" che abilita l'`autoGain` e disabilita filtri aggressivi.
*   **Miglioramento UI:** Ridisegnata la Home con layout a colonna stabile e pulsanti modalità visibili (niente più scroll orizzontale nascosto).
*   **Fix WhatsApp:** L'export ora genera un file `.txt` invece di passare testo grezzo, aggirando il limite caratteri di Android/WhatsApp.

---

## 🔮 Roadmap (To-Do)

*   [x] **Tagging Automatico:** Categorizzazione delle note tramite AI (#Tag).
*   [x] **Ricerca Avanzata:** Ricerca per titolo, contenuto e tag.
*   [ ] **Esportazione PDF:** Generazione di documenti formattati per la stampa/condivisione.
*   [ ] **Backup Cloud:** Integrazione opzionale (es. Google Drive) per sincronizzare i JSON delle note.
*   [ ] **Player Audio Integrato:** Possibilità di riascoltare l'audio originale associato alla trascrizione (richiede storage permanente dell'audio).
