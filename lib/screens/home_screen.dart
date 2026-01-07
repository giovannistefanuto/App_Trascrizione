import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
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
    _startRecording();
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

  Future<void> _stopAndProcess() async {
    try {
      final path = await _audioRecorder.stop();
      
      // Rilascia lo schermo, ora può spegnersi se vuole
      await WakelockPlus.disable();

      if (path == null) return;

      setState(() {
        _isRecording = false;
        // Non settiamo _isProcessing subito a true globale se vogliamo gestire errori finemente,
        // ma qui va bene.
      });

      // GESTIONE FLUSSO DOMANDA (USER CONTEXT)
      if (_selectedMode == TranscriptionMode.question) {
        await _checkQuestionContextFlow(path);
      } else {
        // Avvia elaborazione sicura standard
        await _processAudioFile(path);
      }

    } catch (e) {
      setState(() {
        _isRecording = false;
        _errorMessage = "Errore arresto registrazione: $e";
      });
      await WakelockPlus.disable(); // Sicurezza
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
  Future<void> _processAudioFile(String path, {bool isRecovery = false, bool shouldDelete = true, String? userContext}) async {
    setState(() {
      _isProcessing = true;
      // Se è un recupero, mostriamo un messaggio diverso magari, ma per ora standard
    });

    try {
      // 0. Recupera tag esistenti per suggerimento dinamico
      final existingTags = await _storageService.getAllUniqueTags();

      // 1. Invia a Gemini
      final fullText = await _geminiService.transcribeAndSummarize(
        path, 
        mode: _selectedMode,
        existingTags: existingTags,
        userContext: userContext, // Passiamo il contesto opzionale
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
          // Caso in cui il separatore c'è ma non c'è testo dopo
          content = parts[0].trim();
        }
      }

      // Ricalcolo le righe basandomi sul contenuto pulito per estrarre il titolo
      final cleanLines = content.split('\n');
      if (cleanLines.isNotEmpty) {
        final firstLine = cleanLines.first.trim();
        // Rimuove eventuali marcatori markdown dal titolo se presenti (es ## Titolo)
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

      // 3. Salvataggio Nota nel DB/JSON
      await _storageService.saveNote(title, content, tags: tags);

      // 4. SUCCESSO: Cancellazione file audio originale (SOLO SE RICHIESTO)
      if (shouldDelete) {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      }

      if (!mounted) return;  
      
      setState(() {
        _isProcessing = false;
        _resultTitle = title;
        _resultContent = content; // Mostra solo il contenuto pulito
        
        if (isRecovery) {
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Trascrizione recuperata con successo!")),
            );
        }
      });

    } catch (e) {
      // 5. ERRORE: Il file audio NON viene cancellato (se era previsto che lo fosse). Rimane lì per il prossimo avvio.
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = "Errore trascrizione: $e\n\n${shouldDelete ? "L'audio è stato salvato in locale per riprovare." : "Il file originale non è stato modificato."}";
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
                        child: SelectableText(
                          _resultTitle ?? "",
                          style: Theme.of(context).textTheme.headlineSmall,
                          textAlign: TextAlign.center,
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
                          ? (_isPaused ? "In Pausa" : "Registrazione in corso...") 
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