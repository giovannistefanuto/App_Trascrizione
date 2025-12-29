# App_Trascrizione (Voice Notes to AI)

Applicazione mobile sviluppata in **Flutter** per Android, progettata per trasformare appunti vocali caotici in note strutturate e sintetiche utilizzando l'intelligenza artificiale di Google Gemini.

## 🎯 Filosofia e Obiettivo
L'obiettivo è rimuovere l'attrito tra il "pensare" e il "documentare". L'app deve essere affidabile come un registratore analogico, ma intelligente come un assistente virtuale.
**Target Device:** Ottimizzato specificamente per **Redmi Note 13 Pro** (Android), gestendo aggressivamente il risparmio energetico e i permessi di background.

---

## 🏗️ Architettura del Progetto
Il progetto segue un'architettura modulare rigorosa per garantire manutenibilità e scalabilità. Non inserire logica di business nelle UI (`screens`).

### Struttura delle Cartelle
*   `lib/models`: **Definizioni Dati**. Classi pure (POJO) con metodi `toJson`/`fromJson`.
*   `lib/services`: **Logica di Business**.
*   `lib/screens`: **Interfaccia Utente**.
*   `lib/widgets`: **Componenti Riutilizzabili**.

---

## 🚀 Evoluzione e Changelog Dettagliato

### v2.3: Importazione Universale (Current)
*Focus: Oltre la registrazione diretta.*

#### 1. Supporto Audio Esterni (WhatsApp & Co.)
*   **Problema:** Spesso l'audio da trascrivere è già presente sul telefono (vocali WhatsApp, registrazioni di sistema).
*   **Soluzione:** Introdotto pulsante "Importa" nella Home Screen.
*   **Dettagli Tecnici:** 
    *   Integrazione `file_picker` con filtri selettivi.
    *   Riconoscimento automatico MIME Type per i formati `.opus` (WhatsApp), `.ogg`, `.mp3`, `.wav`, `.aac`, `.m4a`.
    *   **Privacy:** I file importati esternamente **non** vengono cancellati dopo la trascrizione.

### v2.2: Versatilità e Stili
*Focus: Adattare l'AI al contesto d'uso.*
*   Introdotto selettore di modalità: Standard, Email, Meeting, Verbatim, WhatsApp.

### v2.1: Robustezza e "Safe-Record"
*   Salvataggio fisico preventivo (`rec_`) per evitare perdite dati in caso di crash/offline.
*   Integrazione `wakelock_plus` per schermi Xiaomi/Redmi.
*   Feedback visivo `AudioWaveform`.

---

## 🛠️ Diario Tecnico & Problemi Noti (25/12/2025)

### 1. Tentativo Integrazione "Direct Share" (WhatsApp -> App) - FALLITO
*   **Obiettivo:** Permettere la condivisione diretta di audio da WhatsApp all'app tramite Android Intent.
*   **Ostacolo:** Conflitto insanabile di versioni JVM tra i vari plugin. `receive_sharing_intent` richiede Java 17+, `file_picker` usa Javac 11, l'ambiente CLI locale defaulta spesso su Java 1.8.
*   **Stato:** Funzionalità **RIMOSSA** per preservare la stabilità del build core. Il codice è pronto ma richiede un ambiente di sviluppo interamente migrato a Java 17.

### 2. Problema Ghost: "Gradle build failed to produce an .apk file" (Aggiornato 26/12/2025)
*   **Sintomo:** Flutter non trova il file `.apk` dopo la compilazione, impedendo l'installazione automatica (`flutter run` fallisce).
*   **Causa:** Disallineamento tra i percorsi di output di Gradle e le aspettative del tool Flutter su Windows. La compilazione Gradle in realtà ha successo, ma l'APK finisce in una cartella che Flutter ignora o non trova. La pulizia della cache non risolve il problema.
*   **Soluzione (Workaround Manuale):**
    1.  Compilare esplicitamente l'APK: `flutter build apk --debug`.
    2.  Verificare presenza file in: `android/app/build/outputs/apk/debug/app-debug.apk`.
    3.  Installare manualmente via ADB: `adb install -r android/app/build/outputs/apk/debug/app-debug.apk`.
    4.  Avviare l'app: `adb shell am start -n com.example.app_trascrizione/.MainActivity`.

---

## 📝 Roadmap (To-Do Futuri)
1.  **Esportazione PDF:** Generare un file PDF impaginato delle note.
2.  **Backup Cloud Opzionale:** Integrazione GDrive.
3.  **Tagging Automatico:** Categorizzazione AI dei contenuti.
