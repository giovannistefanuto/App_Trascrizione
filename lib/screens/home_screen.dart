import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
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
  bool _isProcessing = false;
  TranscriptionMode _selectedMode = TranscriptionMode.standard;
  
  // Per gestire il recupero file
  List<FileSystemEntity> _pendingRecordings = [];

  String? _resultContent;
  String? _resultTitle;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    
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
    
    // 3. Start con config standard (Android gestisce bene il background se i permessi ci sono)
    await _audioRecorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc, // Ottimizzato per voce
        bitRate: 128000,
        sampleRate: 44100,
      ), 
      path: filePath
    );

    setState(() {
      _isRecording = true;
      _errorMessage = null;
    });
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

      // Avvia elaborazione sicura
      await _processAudioFile(path);

    } catch (e) {
      setState(() {
        _isRecording = false;
        _errorMessage = "Errore arresto registrazione: $e";
      });
      await WakelockPlus.disable(); // Sicurezza
    }
  }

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
  Future<void> _processAudioFile(String path, {bool isRecovery = false, bool shouldDelete = true}) async {
    setState(() {
      _isProcessing = true;
      // Se è un recupero, mostriamo un messaggio diverso magari, ma per ora standard
    });

    try {
      // 1. Invia a Gemini
      final fullText = await _geminiService.transcribeAndSummarize(path, mode: _selectedMode);

      // 2. Parsing Risultato
      final lines = fullText.split('\n');
      String title = "Nota senza titolo";
      String content = fullText;

      if (lines.isNotEmpty) {
        final firstLine = lines.first.trim();
        // Rimuove eventuali marcatori markdown dal titolo se presenti (es ## Titolo)
        title = firstLine.replaceAll(RegExp(r'^#+\s*'), '');
        
        if (title.isNotEmpty) {
           if (lines.length > 1) {
            content = lines.sublist(1).join('\n').trim();
          } else {
            content = "";
          }
        } else {
          title = "Nota del ${DateFormat('dd/MM HH:mm').format(DateTime.now())}";
        }
      }

      // 3. Salvataggio Nota nel DB/JSON
      await _storageService.saveNote(title, content);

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
        _resultContent = content;
        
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
        // Avvia elaborazione senza cancellare il file originale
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
    return SizedBox(
      height: 50,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: TranscriptionMode.values.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final mode = TranscriptionMode.values[index];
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
        },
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
          Column(
            children: [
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
            ],
          ),

          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.5), // Opacity corretta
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

          // SELETTORE MODALITA'
           if (!showResult && !_isProcessing && !_isRecording)
             Positioned(
               top: 20,
               left: 0, 
               right: 0,
               child: _buildModeSelector(),
             ),

          // PULSANTE REGISTRAZIONE
          if (!showResult && !_isProcessing)
            Center(
              child: GestureDetector(
                onTap: _isRecording ? _stopAndProcess : _checkApiKeyAndRecord,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: _isRecording ? 100 : 120,
                  width: _isRecording ? 100 : 120,
                  decoration: BoxDecoration(
                    color: _isRecording ? Colors.red : Theme.of(context).primaryColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 15,
                        spreadRadius: 2,
                      )
                    ],
                  ),
                  child: Icon(
                    _isRecording ? Icons.stop : Icons.mic,
                    color: Colors.white,
                    size: 50,
                  ),
                ),
              ),
            ),
          
          // PULSANTE IMPORTAZIONE FILE
          if (!showResult && !_isProcessing && !_isRecording)
            Positioned(
              bottom: 20, // Abbasso un po' il bottom base perché SafeArea aggiungerà il padding necessario
              right: 30,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min, // Importante per non occupare spazio inutile
                  children: [
                    IconButton.filledTonal(
                      onPressed: _pickAndTranscribeFile,
                      icon: const Icon(Icons.upload_file, size: 28),
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(16),
                        elevation: 4, // Un po' di ombra per staccarlo
                      ),
                      tooltip: "Importa Audio (es. WhatsApp)",
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Importa",
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.secondary,
                        fontWeight: FontWeight.bold,
                        shadows: [
                            Shadow(blurRadius: 2, color: Colors.white.withValues(alpha: 0.5)) // Leggibilità
                        ]
                      ),
                    )
                  ],
                ),
              ),
            ),
          
           if (!showResult && !_isProcessing)
            Positioned(
              bottom: MediaQuery.of(context).size.height * 0.25,
              left: 0, 
              right: 0,
              child: Column(
                children: [
                  // WAVEFORM FEEDBACK
                  if (_isRecording)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: AudioWaveform(recorder: _audioRecorder),
                    ),

                  Text(
                    _isRecording ? "Registrazione in corso..." : "Tocca per registrare",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      color: _isRecording ? Colors.red : Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (_isRecording)
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: Text(
                        "Lo schermo rimarrà acceso",
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    )
                ],
              ),
            ),

           // PULSANTE ANNULLA (CESTINO) - Visibile solo durante la registrazione
           if (_isRecording)
             Positioned(
               top: 20,
               right: 20,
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
