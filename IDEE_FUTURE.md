# Roadmap Evolutiva: Idee Future 🚀

Questo documento raccoglie le proposte per le prossime versioni dell'app, analizzando il problema, la soluzione tecnica e l'impatto sull'utente.

---

## 1. Ricerca Globale (Full-Text Search) 🔍
*   **Stato:** ✅ Implementato.
*   **Problema:** Con l'aumentare delle note (50+), diventa difficile ritrovare informazioni specifiche scorrendo cronologicamente.
*   **Soluzione:** Implementare una barra di ricerca nella `HistoryScreen`.
*   **Dettagli Tecnici:** Filtro in tempo reale della lista `_notes` confrontando la stringa di ricerca con `note.title` e `note.content` (case-insensitive).
*   **Impatto:** Trasforma l'app da un semplice registratore a un vero "Secondo Cervello" consultabile istantaneamente.

---

## 2. Modalità di Trascrizione (Prompt Templates) 🎭 (COMPLETATO v2.2)
*   **Stato:** ✅ Implementato.
*   **Problema:** Gemini usa un prompt generico. Dettare una mail richiede una struttura diversa rispetto a un brainstorming o a una lista della spesa.
*   **Soluzione:** Aggiunto selettore di "Stile" nella Home Screen.
*   **Modalità Disponibili:**
    *   **Standard:** Trascrizione e riassunto strutturato.
    *   **Email:** Bozza professionale.
    *   **Meeting:** Action items e scadenze.
    *   **Verbatim:** Trascrizione letterale.
    *   **Whatsapp:** Messaggio informale.

---

## 3. Importazione File Audio Esterni 📂
*   **Stato:** ✅ Implementato.
*   **Problema:** L'app può elaborare solo l'audio registrato internamente. Audio di WhatsApp, Telegram o registrazioni di sistema rimangono esclusi.
*   **Soluzione:** Aggiungere un'azione "Importa Audio" nel menu o nella Home.
*   **Dettagli Tecnici:** Utilizzo del pacchetto `file_picker` per selezionare file `.mp3` o `.m4a` oppure `.opus` e inviarli al `GeminiService`.
*   **Impatto:** Rende l'app uno strumento universale per la trascrizione di qualsiasi file audio in possesso dell'utente.

---

## 4. Tagging Automatico e Categorizzazione 🏷️
*   **Problema:** L'unico modo per organizzare le note è la data.
*   **Soluzione:** Istruire Gemini a generare dei "Tag" basati sul contenuto (es: #lavoro, #personale, #finanze).
*   **Dettagli Tecnici:** Aggiornamento del prompt per includere una lista di tag; salvataggio dei tag nel modello `TranscriptionNote` e filtraggio nella UI.
*   **Impatto:** Organizzazione automatica a "zero sforzo" da parte dell'utente.

---

## 5. Esportazione PDF e Stampa 📄
*   **Problema:** Per stampare o archiviare formalmente una nota, il "Copia-Incolla" è scomodo.
*   **Soluzione:** Pulsante "Esporta PDF" nel dettaglio della nota.
*   **Dettagli Tecnici:** Utilizzo del pacchetto `pdf` per generare un documento impaginato con titolo, data e contenuto Markdown renderizzato.
*   **Impatto:** Rende le note pronte per l'invio via email o la stampa come documenti ufficiali.

---

## 6. Sincronizzazione Cloud (Google Drive) ☁️
*   **Problema:** Se il telefono viene perso o rotto, i dati locali vanno persi (attualmente non c'è backup).
*   **Soluzione:** Backup/Sync opzionale su Google Drive.
*   **Dettagli Tecnici:** Integrazione con `googleapis` per caricare i file JSON e gli audio orfani in una cartella nascosta dell'app su Drive.
*   **Impatto:** Massima sicurezza dei dati e possibilità di ripristino su un nuovo dispositivo.
