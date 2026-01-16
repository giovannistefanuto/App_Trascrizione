import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/transcription_mode.dart';
import '../services/gemini_service.dart';
import '../services/storage_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/audio_waveform.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final GeminiService _geminiService = GeminiService();
  final StorageService _storageService = StorageService();
  final AudioRecorder _audioRecorder = AudioRecorder();

  bool _isRecording = false;
  bool _isPaused = false; // Nuovo stato per la pausa
  bool _isProcessing = false;
  TranscriptionMode _selectedMode = TranscriptionMode.standard;
  
  // Per gestire il recupero file
  List<FileSystemEntity> _pendingRecordings = [];

  String? _resultContent;
  String? _resultTitle;
  String? _errorMessage;
  
  // Contesto utente per modalità "Domanda"
  String? _userContext;
  static const String _userContextKey = 'gemini_user_context';

  // --- REPEATO (STUDY MODE) STATE ---
  Timer? _repeatoTimer;
  int _repeatoChunkCount = 0;
  final List<String> _repeatoProcessingQueue = [];
  bool _isRepeatoBackgroundProcessing = false; 
  final StringBuffer _repeatoFullLog = StringBuffer(); // Accumula i report dei vari chunk
  String _repeatoLastSummary = ""; // Per il contesto rolling
  String _repeatoSpecificContext = ""; // Materia, Esame, etc.
  static const int _chunkDurationMinutes = 10; // DURATA CHUNK (10 min)

  @override
  void initState() {
    super.initState();
    
    _loadUserContext();

    // Configura i callback del servizio per i popup
    _geminiService.setCallbacks(
      onKeySwitched: (oldName, newName) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Siamo passati dalla API $oldName all'API $newName"),
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      onModelFallback: (fromModel, toModel) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Modello avanzato non disponibile, uso standard."),
            duration: const Duration(seconds: 3),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );

    // 2. Controllo recupero file
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkForPendingRecordings();
    });
  }

  Future<void> _loadUserContext() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _userContext = prefs.getString(_userContextKey);
    });
  }

  Future<void> _saveUserContext(String context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userContextKey, context);
    setState(() {
      _userContext = context;
    });
  }

  @override
  void dispose() {
    _repeatoTimer?.cancel();
    _audioRecorder.dispose();
    super.dispose();
  }

  /// Cerca nella cartella documenti se ci sono file .m4a non elaborati
  Future<void> _checkForPendingRecordings() async {
    final dir = await getApplicationDocumentsDirectory();
    // Filtriamo i file che iniziano con "rec_" e finiscono con ".m4a"
    final files = dir.listSync().where((entity) {
      return entity.path.endsWith('.m4a') && 
             entity.path.split(Platform.pathSeparator).last.startsWith('rec_');
    }).toList();

    if (files.isNotEmpty) {
      setState(() {
        _pendingRecordings = files;
      });
      if (mounted) {
        _showPendingFilesDialog();
      }
    }
  }

  void _showPendingFilesDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Recupero Registrazioni"),
        content: Text(
          "Ho trovato ${_pendingRecordings.length} registrazione/i interrotta/i (forse per mancanza di internet o chiusura app).\n\nVuoi provare a trascriverle ora?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Dopo"),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _processNextPending();
            },
            child: const Text("Sì, Trascrivi"),
          ),
        ],
      ),
    );
  }

  Future<void> _processNextPending() async {
    if (_pendingRecordings.isEmpty) return;

    // Prende il primo file
    final file = _pendingRecordings.first;
    setState(() {
      _pendingRecordings.removeAt(0);
      _errorMessage = null; // Reset errori precedenti
    });

    // Avvia il processo come se avessimo appena finito di registrare
    await _processAudioFile(file.path, isRecovery: true);

    // Se ce ne sono altri, chiedi o continua (per ora facciamo uno alla volta o ricorsivo)
    if (_pendingRecordings.isNotEmpty && mounted) {
       // Piccolo delay per UX
       await Future.delayed(const Duration(milliseconds: 500));
       _processNextPending();
    }
  }

  Future<void> _checkApiKeyAndRecord() async {
    final keys = await _geminiService.getAllKeys();
    if (keys.isEmpty) {
      if (!mounted) return;
      _showNoKeyDialog();
      return;
    }

    if (_selectedMode == TranscriptionMode.repeato) {
      if (!mounted) return;
      _showRepeatoSetupDialog();
    } else {
      _startRecording();
    }
  }

  void _showRepeatoSetupDialog() {
    final TextEditingController subjectController = TextEditingController();
    final TextEditingController detailsController = TextEditingController();
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Modalità Ripetizione 🎓"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "In questa modalità l'app registrerà in continuo (a blocchi di 10 min) e analizzerà la tua esposizione mentre parli.\n\nDammi un po' di contesto:",
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: subjectController,
                decoration: const InputDecoration(
                  labelText: "Materia / Argomento",
                  hintText: "Es. Storia Medievale",
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.book),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: "Dettagli Esame / Obiettivo",
                  hintText: "Es. Esame orale con il Prof. Rossi, focus sulle date.",
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.info_outline),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Annulla"),
          ),
          FilledButton(
            onPressed: () {
              if (subjectController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Inserisci almeno la materia!")),
                );
                return;
              }
              
              setState(() {
                _repeatoSpecificContext = "Materia: ${subjectController.text}\nDettagli: ${detailsController.text}";
                _repeatoChunkCount = 0;
                _repeatoFullLog.clear();
                _repeatoLastSummary = "";
                _repeatoProcessingQueue.clear();
              });
              
              Navigator.pop(context);
              _startRecording();
            },
            child: const Text("Inizia Sessione"),
          ),
        ],
      ),
    );
  }

  void _showNoKeyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("API Key Mancante"),
        content: const Text("Devi inserire almeno una API Key di Gemini per usare l'app."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Annulla"),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushNamed(context, '/api_keys');
            },
            child: const Text("Gestisci Chiavi"),
          ),
        ],
      ),
    );
  }

  Future<void> _startRecording() async {
    if (_resultContent != null) {
      setState(() {
        _resultContent = null;
        _resultTitle = null;
      });
    }

    var status = await Permission.microphone.status;
    if (status.isDenied) status = await Permission.microphone.request();
    if (status.isPermanentlyDenied) {
      if (!mounted) return;
      openAppSettings();
      return;
    }
    if (!status.isGranted) return;

    // 1. Attiva Wakelock per tenere schermo acceso
    await WakelockPlus.enable();

    // 2. Definisci path persistente (Documenti, non cache)
    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final filePath = '${dir.path}/rec_$timestamp.m4a';
    
    // 3. Start con config
    RecordConfig config;
    
    if (_selectedMode == TranscriptionMode.lecture) {
      // CONFIGURAZIONE "AULA / CHIESA":
      // Attiviamo l'AutoGain per alzare il volume delle voci lontane.
      // Nota: noiseSuppressor ed echoCancel non sono esposti direttamente in questa versione della lib,
      // ci affidiamo all'AGC per mantenere il segnale alto.
      config = const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
        autoGain: true,
      );
    } else {
      // CONFIGURAZIONE STANDARD
      config = const RecordConfig(
        encoder: AudioEncoder.aacLc, 
        bitRate: 128000,
        sampleRate: 44100,
        // Lasciamo noiseSuppressor/echoCancel ai default di sistema (solitamente ON)
        // per pulire registrazioni vicine.
      );
    }

    await _audioRecorder.start(config, path: filePath);

    // AVVIO TIMER PER MODALITÀ RIPETIZIONE
    if (_selectedMode == TranscriptionMode.repeato) {
      _repeatoTimer?.cancel();
      _repeatoTimer = Timer.periodic(const Duration(minutes: _chunkDurationMinutes), (timer) {
        _onRepeatoTick();
      });
      _repeatoChunkCount = 1; // Inizia il primo chunk
    }

    setState(() {
      _isRecording = true;
      _isPaused = false;
      _errorMessage = null;
    });
  }

  Future<void> _pauseRecording() async {
    try {
      await _audioRecorder.pause();
      setState(() {
        _isPaused = true;
      });
    } catch (e) {
      setState(() => _errorMessage = "Errore pausa: $e");
    }
  }

  Future<void> _resumeRecording() async {
    try {
      await _audioRecorder.resume();
      setState(() {
        _isPaused = false;
      });
    } catch (e) {
      setState(() => _errorMessage = "Errore ripresa: $e");
    }
  }

  Future<void> _onRepeatoTick() async {
    if (!_isRecording || _isPaused) return; // Se è in pausa, il timer continua ma non spezziamo (o dovremmo?) Per ora ignoriamo.

    try {
      // 1. Stop rapido
      final path = await _audioRecorder.stop();
      if (path == null) return;

      // 2. Start immediato nuovo chunk
      final dir = await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final newFilePath = '${dir.path}/rec_$timestamp.m4a';
      
      // Usa la stessa config di prima
      // Nota: duplicazione logica config, per brevità usiamo standard qui, ma ideale rifattorizzare
      const config = RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100); 
      await _audioRecorder.start(config, path: newFilePath);
      
      setState(() {
         _repeatoChunkCount++;
      });

      // 3. Processa il vecchio file in background
      _processAudioFile(path, isBackground: true);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text("Blocco ${_repeatoChunkCount-1} salvato. Analisi in corso...")),
        );
      }
    } catch (e) {
      print("Errore Repeato Tick: $e");
    }
  }

  Future<void> _stopAndProcess() async {
    // Cancelliamo il timer se attivo
    _repeatoTimer?.cancel();
    _repeatoTimer = null;

    try {
      final path = await _audioRecorder.stop();
      
      // Rilascia lo schermo
      await WakelockPlus.disable();

      if (path == null) return;

      setState(() {
        _isRecording = false;
      });

      // GESTIONE REPEATO - FINE SESSIONE
      if (_selectedMode == TranscriptionMode.repeato) {
        // Elaboriamo l'ultimo chunk (bloccante, vogliamo vedere la fine)
        await _processAudioFile(path, isBackground: false);
        
        // Ora aggreghiamo e salviamo la nota FINALE
        final fullContent = _repeatoFullLog.toString();
        final title = "Sessione di Studio: ${_repeatoSpecificContext.split('\n').firstOrNull ?? 'Senza Titolo'}";
        final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
        
        // Salviamo nel DB
        await _storageService.saveNote(
          "$title ($dateStr)", 
          fullContent, 
          tags: ['Studio', 'Ripetizione']
        );

        setState(() {
           _resultTitle = title;
           _resultContent = fullContent;
           _isProcessing = false;
        });

      } else {
        // FLUSSO STANDARD O DOMANDA
        if (_selectedMode == TranscriptionMode.question) {
          await _checkQuestionContextFlow(path);
        } else {
          await _processAudioFile(path);
        }
      }

    } catch (e) {
      setState(() {
        _isRecording = false;
        _errorMessage = "Errore arresto registrazione: $e";
      });
      await WakelockPlus.disable();
    }
  }

  // --- LOGICA CONTESTO UTENTE ---

  Future<void> _checkQuestionContextFlow(String path) async {
    // Se il contesto non è mai stato settato (è null), chiediamo il setup iniziale
    if (_userContext == null) {
      if (mounted) {
        _showContextSetupDialog(path);
      }
    } else {
      // Se il contesto esiste (anche vuoto, significa che l'utente ha scelto), mostriamo le opzioni di invio
      if (mounted) {
        _showSendOptionsDialog(path);
      }
    }
  }

  void _showContextSetupDialog(String path) {
    final TextEditingController controller = TextEditingController();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Setup Contesto Utente"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Per rispondere al meglio alle tue domande, Gemini può usare informazioni su di te (chi sei, che lavoro fai, che hardware usi).\n\nInserisci qui il tuo contesto (o scrivi 'no' o lascia vuoto per rifiutare).",
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: "Es. Sono uno studente di ingegneria...",
                labelText: "Il tuo contesto",
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              String text = controller.text.trim();
              if (text.toLowerCase() == 'no') text = "";
              
              await _saveUserContext(text);
              if (context.mounted) {
                Navigator.pop(context);
                // Dopo il setup, procediamo al dialogo di invio (come richiesto "da li in poi")
                // oppure inviamo direttamente?
                // Il prompt dice "da li in poi... viene chiesto come pop up". 
                // Quindi ora che ho settato, mostro subito il popup di invio per conferma.
                _showSendOptionsDialog(path); 
              }
            },
            child: const Text("Salva e Continua"),
          ),
        ],
      ),
    );
  }

  void _showSendOptionsDialog(String path) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Invia Domanda"),
        content: Text(_userContext != null && _userContext!.isNotEmpty 
            ? "Vuoi includere il tuo contesto personalizzato?" 
            : "Non hai un contesto salvato. Vuoi inviare così o modificarlo?"),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          // 3 Pulsanti
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // Invia SENZA contesto
              _processAudioFile(path, userContext: null);
            },
            child: const Text("Senza Contesto"),
          ),
           TextButton(
            onPressed: () {
              Navigator.pop(context);
              // Riapri setup
              _showContextSetupDialog(path);
            },
            child: const Text("Modifica"),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              // Invia CON contesto
              _processAudioFile(path, userContext: _userContext);
            },
            child: const Text("Invia"),
          ),
        ],
      ),
    );
  }

  // -----------------------------

  /// Annulla la registrazione corrente ed elimina il file temporaneo
  Future<void> _cancelRecording() async {
    try {
      final path = await _audioRecorder.stop();
      await WakelockPlus.disable();

      if (path != null) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }

      setState(() {
        _isRecording = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Registrazione annullata")),
        );
      }
    } catch (e) {
      // print("Errore annullamento: $e");
    }
  }

  /// Logica centrale di elaborazione: Invia a Gemini -> Salva Nota -> Cancella Audio (Opzionale)
  Future<void> _processAudioFile(String path, {bool isRecovery = false, bool shouldDelete = true, String? userContext, bool isBackground = false}) async {
    setState(() {
      if (isBackground) {
        _isRepeatoBackgroundProcessing = true;
      } else {
        _isProcessing = true;
      }
    });

    try {
      // 0. Recupera tag esistenti per suggerimento dinamico
      final existingTags = await _storageService.getAllUniqueTags();

      // Preparazione contesto per Repeato
      String? finalContext = userContext;
      if (_selectedMode == TranscriptionMode.repeato) {
        // Combina: Contesto Utente Iniziale + Riassunto Chunk Precedente
        final sb = StringBuffer();
        if (_repeatoSpecificContext.isNotEmpty) {
          sb.writeln("CONTESTO GENERALE: $_repeatoSpecificContext");
        }
        if (_repeatoLastSummary.isNotEmpty) {
          sb.writeln("RIASSUNTO PARTE PRECEDENTE: $_repeatoLastSummary");
        }
        finalContext = sb.toString();
      }

      // 1. Invia a Gemini
      final fullText = await _geminiService.transcribeAndSummarize(
        path, 
        mode: _selectedMode,
        existingTags: existingTags,
        userContext: finalContext, 
      );

      // 2. Parsing Risultato (Estrazione Tag e Contenuto)
      String title = "Nota senza titolo";
      String content = fullText;
      List<String> tags = [];

      // Logica Estrazione TAGS
      if (content.contains('---TAGS:')) {
        final parts = content.split('---TAGS:');
        if (parts.length > 1) {
          content = parts[0].trim(); // Testo pulito
          final tagsStr = parts[1].trim();
          tags = tagsStr.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        } else {
          content = parts[0].trim();
        }
      }

      // Ricalcolo le righe basandomi sul contenuto pulito per estrarre il titolo
      final cleanLines = content.split('\n');
      if (cleanLines.isNotEmpty) {
        final firstLine = cleanLines.first.trim();
        title = firstLine.replaceAll(RegExp(r'^#+\s*'), '');
        
        if (title.isNotEmpty) {
           if (cleanLines.length > 1) {
            content = cleanLines.sublist(1).join('\n').trim();
          } else {
            content = "";
          }
        } else {
          title = "Nota del ${DateFormat('dd/MM HH:mm').format(DateTime.now())}";
        }
      }

      // GESTIONE REPEATO: Accumulo invece di sovrascrittura immediata
      if (_selectedMode == TranscriptionMode.repeato) {
        _repeatoFullLog.writeln("\n# BLOCCO ${_repeatoChunkCount} (00:${(_repeatoChunkCount-1)*10}:00 - 00:${_repeatoChunkCount*10}:00)\n");
        _repeatoFullLog.writeln(content);
        _repeatoFullLog.writeln("\n---\n");
        
        // Estrai un mini-riassunto per il prossimo contesto (molto grezzo per ora, prendiamo il blocco ARGOMENTI TRATTATI se esiste)
        if (content.contains("ARGOMENTI TRATTATI")) {
           final split = content.split("ARGOMENTI TRATTATI");
           if (split.length > 1) {
             _repeatoLastSummary = split[1].trim(); 
           }
        }
        
        // Non salviamo ancora nel DB storage principale, salviamo solo in ram/temp.
        // Il salvataggio avverrà alla fine della sessione.
      } else {
        // 3. Salvataggio Nota nel DB/JSON (Standard)
        await _storageService.saveNote(title, content, tags: tags);
      }

      // 4. SUCCESSO: Cancellazione file audio originale (SOLO SE RICHIESTO)
      if (shouldDelete) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }

      if (!mounted) return;  
      
      setState(() {
        if (isBackground) {
          _isRepeatoBackgroundProcessing = false;
          // Incrementa contatore chunk processati se servisse visualizzarlo
        } else {
          _isProcessing = false;
          // Se NON è repeato, mostriamo il risultato. 
          // Se è repeato e NON è background (quindi ultimo chunk), mostreremo il totale.
          if (_selectedMode != TranscriptionMode.repeato) {
             _resultTitle = title;
             _resultContent = content;
          }
        }
        
        if (isRecovery) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Trascrizione recuperata con successo!")),
            );
        }
      });

    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (isBackground) {
           _isRepeatoBackgroundProcessing = false;
           // In background, logghiamo l'errore ma non blocchiamo tutto
           ScaffoldMessenger.of(context).showSnackBar(
             SnackBar(content: Text("Errore elaborazione blocco background: $e"), backgroundColor: Colors.red),
           );
        } else {
          _isProcessing = false;
          _errorMessage = "Errore trascrizione: $e\n\n${shouldDelete ? "L'audio è stato salvato in locale per riprovare." : "Il file originale non è stato modificato."}";
        }
      });
    }
  }

  Future<void> _pickAndTranscribeFile() async {
    // Check API Key
    final keys = await _geminiService.getAllKeys();
    if (keys.isEmpty) {
      if (!mounted) return;
      _showNoKeyDialog();
      return;
    }

    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['mp3', 'm4a', 'ogg', 'wav', 'opus', 'aac'],
      );

      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        // Avvia elaborazione senza cancellare il file originale (e senza user context per import generico, o potremmo chiederlo anche qui?)
        // Per ora manteniamo semplice: import = no context, a meno che non estendiamo la logica
        await _processAudioFile(path, shouldDelete: false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Errore selezione file: $e")),
      );
    }
  }

  void _resetForNewRecording() {
    setState(() {
      _resultContent = null;
      _resultTitle = null;
      _errorMessage = null;
    });
  }

  Future<void> _copyResultToClipboard() async {
    if (_resultContent == null) return;
    final textToCopy = "${_resultTitle ?? ''}\n\n$_resultContent";
    await Clipboard.setData(ClipboardData(text: textToCopy));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Trascrizione copiata negli appunti")),
      );
    }
  }

  Widget _buildModeSelector() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: TranscriptionMode.values.map((mode) {
            final isSelected = _selectedMode == mode;
            return ChoiceChip(
              label: Text(mode.label),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  setState(() {
                    _selectedMode = mode;
                  });
                }
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool showResult = _resultContent != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Registra'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      drawer: const AppDrawer(),
      body: Stack(
        children: [
          // LAYER 1: CONTENUTO PRINCIPALE (COLUMN)
          Column(
            children: [
              // 1. MESSAGGIO ERRORE
              if (_errorMessage != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.red.shade50,
                  width: double.infinity,
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.red.shade800),
                    textAlign: TextAlign.center,
                  ),
                ),

              // 2. RISULTATO (Se presente, occupa tutto lo spazio restante)
              if (showResult)
                Expanded(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                _resultTitle ?? "",
                                style: Theme.of(context).textTheme.headlineSmall,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.copy),
                              onPressed: _copyResultToClipboard,
                              tooltip: "Copia Tutto",
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: Markdown(
                          data: _resultContent!,
                          selectable: true,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 80),
                        ),
                      ),
                    ],
                  ),
                ),

              // 3. INTERFACCIA DI REGISTRAZIONE (Se NON c'è risultato)
              if (!showResult && !_isProcessing)
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // SELETTORE MODALITÀ (Solo se non si sta registrando)
                      if (!_isRecording) ...[
                        const SizedBox(height: 20),
                        _buildModeSelector(),
                      ],
                      
                      const Spacer(),

                      // FEEDBACK TESTUALE & WAVEFORM
                      if (_isRecording)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: AudioWaveform(recorder: _audioRecorder),
                        ),
                      
                      Text(
                        _isRecording 
                          ? (_isPaused 
                              ? "In Pausa" 
                              : "Registrazione in corso...${_selectedMode == TranscriptionMode.repeato ? '\n(Blocco $_repeatoChunkCount)' : ''}") 
                          : "Tocca il microfono per iniziare",
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          color: _isRecording 
                            ? (_isPaused ? Colors.amber.shade800 : Colors.red) 
                            : Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      
                      // INDICATORE BACKGROUND PROCESSING
                      if (_isRecording && _isRepeatoBackgroundProcessing)
                        Padding(
                          padding: const EdgeInsets.only(top: 8.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: const [
                              SizedBox(
                                width: 12, 
                                height: 12, 
                                child: CircularProgressIndicator(strokeWidth: 2)
                              ),
                              SizedBox(width: 8),
                              Text("Analisi blocco precedente...", style: TextStyle(fontSize: 12, color: Colors.grey)),
                            ],
                          ),
                        ),
                      
                      if (_isRecording)
                         const Text(
                            "Lo schermo rimarrà acceso",
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                         ),

                      const SizedBox(height: 30),

                      // PULSANTI PRINCIPALI (MIC / PAUSA-STOP)
                      if (!_isRecording)
                        GestureDetector(
                          onTap: _checkApiKeyAndRecord,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            height: 120,
                            width: 120,
                            decoration: BoxDecoration(
                              color: Theme.of(context).primaryColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 15,
                                  spreadRadius: 2,
                                )
                              ],
                            ),
                            child: const Icon(Icons.mic, color: Colors.white, size: 50),
                          ),
                        )
                      else
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // PAUSA / RIPRENDI
                            GestureDetector(
                              onTap: _isPaused ? _resumeRecording : _pauseRecording,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                height: 80,
                                width: 80,
                                decoration: BoxDecoration(
                                  color: _isPaused ? Colors.green : Colors.amber.shade700,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 10,
                                      spreadRadius: 1,
                                    )
                                  ],
                                ),
                                child: Icon(
                                  _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                                  color: Colors.white,
                                  size: 40,
                                ),
                              ),
                            ),
                            
                            const SizedBox(width: 30),

                            // STOP
                            GestureDetector(
                              onTap: _stopAndProcess,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                height: 80,
                                width: 80,
                                decoration: BoxDecoration(
                                  color: Colors.red.shade600,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 10,
                                      spreadRadius: 1,
                                    )
                                  ],
                                ),
                                child: const Icon(Icons.stop_rounded, color: Colors.white, size: 40),
                              ),
                            ),
                          ],
                        ),

                      const Spacer(),

                      // IMPORTA FILE (Solo se non registra)
                      if (!_isRecording)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 30, right: 20),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton.filledTonal(
                                  onPressed: _pickAndTranscribeFile,
                                  icon: const Icon(Icons.upload_file, size: 28),
                                  style: IconButton.styleFrom(padding: const EdgeInsets.all(16)),
                                ),
                                const SizedBox(height: 4),
                                Text("Importa", style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.secondary)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),

          // LAYER 2: OVERLAY CARICAMENTO
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.5),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 20),
                    Text(
                      _pendingRecordings.isNotEmpty 
                        ? "Recupero in corso..." 
                        : "Gemini sta elaborando...", 
                      style: const TextStyle(color: Colors.white, fontSize: 16)
                    ),
                  ],
                ),
              ),
            ),

          // LAYER 3: PULSANTE ANNULLA (Solo in registrazione)
          if (_isRecording)
             Positioned(
               top: 10,
               right: 10,
               child: SafeArea(
                 child: IconButton.filled(
                   onPressed: _cancelRecording,
                   style: IconButton.styleFrom(backgroundColor: Colors.red.shade100),
                   icon: const Icon(Icons.delete_forever, color: Colors.red, size: 30),
                   tooltip: "Annulla e Elimina",
                 ),
               ),
             ),
        ],
      ),

      floatingActionButton: showResult
          ? FloatingActionButton.extended(
              onPressed: _resetForNewRecording,
              icon: const Icon(Icons.mic),
              label: const Text("Nuova Reg."),
            )
          : null,
    );
  }
}