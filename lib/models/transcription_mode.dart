enum TranscriptionMode {
  standard,
  email,
  meeting,
  meetingPro,
  verbatim,
  whatsapp,
  question,
  lecture, // Nuova modalità per ambienti grandi
  repeato, // Modalità Ripetizione
}

extension TranscriptionModeExtension on TranscriptionMode {
  String get label {
    switch (this) {
      case TranscriptionMode.standard:
        return 'Standard';
      case TranscriptionMode.email:
        return 'Email Pro';
      case TranscriptionMode.meeting:
        return 'Meeting';
      case TranscriptionMode.meetingPro:
        return 'Meeting PRO';
      case TranscriptionMode.verbatim:
        return 'Verbatim';
      case TranscriptionMode.whatsapp:
        return 'WhatsApp';
      case TranscriptionMode.question:
        return 'Domanda';
      case TranscriptionMode.lecture:
        return 'Conferenza / Aula';
      case TranscriptionMode.repeato:
        return 'Ripetizione';
    }
  }

  String get promptInstruction {
    const String baseInstruction = """
FORMATO OBBLIGATORIO:
1. La PRIMA RIGA della tua risposta deve essere UNICAMENTE un titolo breve e descrittivo del contenuto (massimo 50 caratteri). Niente "Titolo:" o altro, solo il testo del titolo.
2. Lascia una riga vuota.
3. Dalla terza riga in poi, scrivi il contenuto seguendo le istruzioni specifiche qui sotto.
    """;

    switch (this) {
      case TranscriptionMode.standard:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Analizza questo audio. Fornisci una trascrizione e un riassunto strutturato in Markdown. Usa punti chiave, grassetti e liste per rendere il contenuto leggibile e sintetico.
        """;
      
      case TranscriptionMode.email:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Analizza questo audio e trasformalo in una bozza di email professionale. 
Correggi la grammatica, migliora la forma e adotta un tono formale e cortese. 
Struttura il corpo dell'email in modo chiaro.
        """;

      case TranscriptionMode.meeting:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Analizza questo audio come se fosse una riunione o un brainstorming.
Estrai ESCLUSIVAMENTE:
- Punti chiave discussi.
- Azioni da intraprendere (Action Items).
- Scadenze menzionate (se presenti).
Usa liste puntate o numerate. Ignora chiacchiere o digressioni non operative.
        """;

      case TranscriptionMode.meetingPro:
        return """
$baseInstruction
Contesto:
Questa modalità è progettata per l’analisi avanzata di una riunione con PIÙ partecipanti.
Si presuppone che l’audio contenga interventi di persone diverse, con cambi di turno, pause, sovrapposizioni e differenze di timbro e intonazione.

Obiettivi principali:
1. Analizzare e comprendere il contenuto della riunione.
2. Identificare e distinguere i diversi parlanti.
3. Attribuire correttamente ogni intervento al parlante corretto.
4. Produrre un riassunto strutturato, chiaro e professionale.

Istruzioni di analisi del parlato:
- Rileva i cambi di turno nel parlato.
- Usa indizi come timbro vocale, intonazione, ritmo, pause e stile espressivo per distinguere i parlanti.
- Se il nome del parlante è esplicitamente dichiarato, usalo (es. “Sono Sara del marketing…” → Sara).
- Se il nome NON è noto, assegna un identificatore coerente e stabile (es. “Voce Maschile 1”, “Voce Femminile 2”).
- Mantieni lo stesso identificatore per lo stesso parlante per tutta la trascrizione.

Output richiesto:

1. TRASCRIZIONE ATTRIBUITA
Riporta i principali interventi nel formato:
- Nome/Identificatore: testo dell’intervento

Esempio:
Sara (Marketing): Ciao a tutti, sono Sara del marketing e vorrei sottolineare che…
Voce Maschile 1: Io penso che il problema principale sia la tempistica.
Voce Maschile 2: Io invece credo che il budget sia il vero limite.

2. RIASSUNTO STRUTTURATO DEL MEETING
- Argomenti principali trattati
- Opinioni o posizioni emerse (associate ai parlanti quando rilevanti)
- Decisioni prese
- Punti aperti / azioni future

3. AZIONI E TO-DO (se presenti)
- Elenco puntato delle attività concordate
- Responsabile (se identificabile)
- Eventuali scadenze menzionate

Linee guida:
- Dai priorità alla chiarezza e all’accuratezza.
- Non inventare nomi o contenuti non presenti.
- Se un’informazione è incerta, segnalalo esplicitamente.
- Mantieni uno stile professionale e neutro.
        """;

      case TranscriptionMode.verbatim:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Fornisci una trascrizione letterale e fedele dell'audio. 
Non riassumere.
Correggi solo le esitazioni evidenti (ehm, uhm) e le ripetizioni involontarie, ma mantieni ogni parola significativa detta.
        """;
      
      case TranscriptionMode.whatsapp:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Trasforma questo audio in un messaggio di testo stile WhatsApp/chat.
Usa un tono informale, amichevole e diretto.
Mantieni il testo fluido e veloce da leggere.
        """;

      case TranscriptionMode.question:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
Rispondi alla domanda o richiesta contenuta nell'audio. 
Sii preciso, diretto e utile. Se l'audio chiede informazioni, forniscile. 
Se chiede un'opinione o un'analisi, elaborala in modo strutturato.
        """;

      case TranscriptionMode.lecture:
        return """
$baseInstruction
ISTRUZIONI CONTENUTO:
L'audio proviene da un ambiente grande (es. chiesa, aula magna) e potrebbe presentare riverbero o voce distante.
Il tuo compito è filtrare mentalmente il rumore ambientale e concentrarti sul discorso principale (predica, lezione, conferenza).
Ricostruisci il filo logico del discorso.
Fornisci un riassunto esaustivo dei concetti espressi, organizzato per punti logici.
Se ci sono passaggi poco chiari a causa dell'audio, cerca di dedurli dal contesto o segnala (in corsivo) che l'audio era confuso in quel punto.
        """;

      case TranscriptionMode.repeato:
        return """
$baseInstruction
ISTRUZIONI SPECIFICHE PER MODALITÀ RIPETIZIONE:
Stai ascoltando uno studente che ripete una materia per prepararsi a un esame. 
Il tuo compito è agire come un Tutor severo ma costruttivo.

Devi analizzare l'esposizione e fornire SOLO tre sezioni ben distinte. 
Non scrivere introduzioni o conclusioni generiche.

FORMATO OUTPUT RICHIESTO (Usa esattamente questi separatori):

## 🔴 ERRORI E IMPRECISIONI
- [Elenco puntato degli errori concettuali rilevati]
- [Spiega brevemente PERCHÉ è sbagliato]
- [Se non ci sono errori, scrivi: Nessun errore rilevato in questa parte]

## 🟡 DUBBI E ESITAZIONI
- [Elenco dei punti dove lo studente sembrava incerto, ha balbettato o si è corretto]
- [Suggerisci cosa ripassare meglio]

## 🟢 ARGOMENTI TRATTATI (RIASSUNTO)
- [Elenco sintetico dei concetti esposti correttamente]

NOTA BENE: Sii conciso. Non dilungarti. Vai dritto al punto.
        """;
    }
  }
}