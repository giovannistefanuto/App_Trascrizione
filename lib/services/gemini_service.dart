import 'dart:convert';
import 'dart:io';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../models/api_key_setting.dart';
import '../models/transcription_mode.dart';

class GeminiService {
  static const String _storageKey = 'gemini_api_keys_list';
  static const String _legacyStorageKey = 'gemini_api_key';
  static const String _currentIndexKey = 'gemini_current_key_index';
  
  final List<String> _nameList = [
    'Giovanni', 'Mario', 'Luigi', 'Pino', 'Marco', 
    'Lucia', 'Anna', 'Sofia', 'Giulia', 'Antonio'
  ];

  // Modelli
  static const String _standardModel = 'gemini-2.5-flash';
  static const String _advancedModel = 'gemini-3-pro-preview'; // Placeholder per "Gemini 3" richiesto

  // Callbacks per la UI
  Function(String oldName, String newName)? onKeySwitched;
  Function(String fromModel, String toModel)? onModelFallback;

  // Imposta i callback
  void setCallbacks({
    Function(String, String)? onKeySwitched,
    Function(String, String)? onModelFallback,
  }) {
    this.onKeySwitched = onKeySwitched;
    this.onModelFallback = onModelFallback;
  }

  Future<int> _getCurrentKeyIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_currentIndexKey) ?? 0;
  }

  Future<void> _saveCurrentKeyIndex(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_currentIndexKey, index);
  }

  // Ottieni tutte le chiavi
  Future<List<ApiKeySetting>> getAllKeys() async {
    final prefs = await SharedPreferences.getInstance();
    
    // Migrazione Legacy
    if (prefs.containsKey(_legacyStorageKey)) {
      final oldKey = prefs.getString(_legacyStorageKey);
      if (oldKey != null && oldKey.isNotEmpty) {
        await addKey(oldKey);
        await prefs.remove(_legacyStorageKey);
      }
    }

    final String? jsonStr = prefs.getString(_storageKey);
    if (jsonStr == null) return [];

    try {
      final List<dynamic> list = jsonDecode(jsonStr);
      return list.map((e) => ApiKeySetting.fromJson(e)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> addKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    List<ApiKeySetting> currentKeys = await getAllKeys();

    int count = currentKeys.length;
    int nameIndex = count % _nameList.length;
    int suffix = count ~/ _nameList.length;
    
    String assignedName = _nameList[nameIndex];
    if (suffix > 0) {
      assignedName = "$assignedName $suffix";
    }

    // Nota: isSelected non viene più usato attivamente per la selezione, 
    // ma lo manteniamo nel modello per compatibilità o visualizzazione futura se serve.
    final newKey = ApiKeySetting(
      id: const Uuid().v4(),
      name: assignedName,
      key: key,
      isSelected: false, 
    );

    currentKeys.add(newKey);
    await prefs.setString(_storageKey, jsonEncode(currentKeys.map((e) => e.toJson()).toList()));
  }

  Future<void> deleteKey(String id) async {
    final prefs = await SharedPreferences.getInstance();
    List<ApiKeySetting> currentKeys = await getAllKeys();
    
    currentKeys.removeWhere((k) => k.id == id);

    // Resetta indice se fuori range
    int currentIndex = await _getCurrentKeyIndex();
    if (currentIndex >= currentKeys.length) {
      await _saveCurrentKeyIndex(0);
    }

    await prefs.setString(_storageKey, jsonEncode(currentKeys.map((e) => e.toJson()).toList()));
  }

  // Metodo deprecato ma tenuto per compatibilità, ora non fa nulla di rilevante
  Future<void> selectKey(String id) async {
    // Non serve più selezionare manualmente
  }

  Future<String> transcribeAndSummarize(String audioPath, {
    TranscriptionMode mode = TranscriptionMode.standard,
    List<String> existingTags = const [],
    String? userContext,
  }) async {
    final keys = await getAllKeys();
    if (keys.isEmpty) {
      throw Exception("Nessuna API Key inserita. Vai nelle impostazioni.");
    }

    int attempt = 0;
    int maxAttempts = keys.length; // Tentiamo al massimo un giro completo delle chiavi
    int currentIndex = await _getCurrentKeyIndex();

    // Assicuriamoci che l'indice sia valido all'inizio
    if (currentIndex >= keys.length) {
      currentIndex = 0;
      await _saveCurrentKeyIndex(0);
    }

    while (attempt < maxAttempts) {
      final currentKey = keys[currentIndex];
      
      // Scelta Modello
      String modelName = _standardModel;
      bool tryingAdvanced = false;

      // Usiamo il modello avanzato per compiti complessi o audio difficili (Lecture)
      if (mode == TranscriptionMode.question || 
          mode == TranscriptionMode.meetingPro || 
          mode == TranscriptionMode.lecture) {
        modelName = _advancedModel;
        tryingAdvanced = true;
      }

      try {
        return await _performTranscription(audioPath, currentKey.key, modelName, mode, existingTags, userContext);
      } catch (e) {
        final errorStr = e.toString();
        
        // SE STAVO USANDO IL MODELLO AVANZATO (DOMANDA)
        if (tryingAdvanced) {
           // Fallback INCONDIZIONATO al modello standard per qualsiasi errore del modello avanzato
           if (onModelFallback != null) {
             onModelFallback!(_advancedModel, _standardModel);
           }
           
           try {
             // Riprova subito con lo stesso audio e stessa chiave, ma modello standard
             return await _performTranscription(audioPath, currentKey.key, _standardModel, mode, existingTags, userContext);
           } catch (e2) {
             // Se fallisce ANCHE lo standard, controlliamo se è un problema di quota
             final errorStr2 = e2.toString();
             if (_isQuotaError(errorStr2)) {
                final oldName = currentKey.name;
                currentIndex = (currentIndex + 1) % keys.length;
                await _saveCurrentKeyIndex(currentIndex);
                final newName = keys[currentIndex].name;
                
                if (onKeySwitched != null) {
                  onKeySwitched!(oldName, newName);
                }
                attempt++;
                continue; // Riprova il ciclo while con la nuova chiave (e riproverà l'avanzato -> fallback -> standard)
             }
             rethrow; // Errore generico sullo standard
           }
        }

        // SE ERO GIA' SUL MODELLO STANDARD (o altri modi)
        if (_isQuotaError(errorStr)) {
          final oldName = currentKey.name;
          
          // Ruota indice
          currentIndex = (currentIndex + 1) % keys.length;
          await _saveCurrentKeyIndex(currentIndex);
          
          final newName = keys[currentIndex].name;
          
          if (onKeySwitched != null) {
            onKeySwitched!(oldName, newName);
          }
          
          attempt++;
          // Continua il while loop con la nuova chiave
          continue; 
        }

        // Se è un altro errore, lancia
        rethrow;
      }
    }

    throw Exception("Tutte le API Key hanno esaurito la quota o sono non valide.");
  }

  bool _isQuotaError(String error) {
    final err = error.toLowerCase();
    return err.contains('quota') || err.contains('exceeded') || err.contains('429');
  }

  Future<String> _performTranscription(
    String audioPath, 
    String apiKey, 
    String modelName, 
    TranscriptionMode mode,
    List<String> existingTags,
    String? userContext,
  ) async {
    final model = GenerativeModel(
      model: modelName,
      apiKey: apiKey,
    );

    final file = File(audioPath);
    if (!await file.exists()) {
      throw Exception("File audio non trovato.");
    }
    final audioBytes = await file.readAsBytes();

    final mimeType = _getMimeType(audioPath);
    
    // Costruzione del Prompt con Logica "Dynamic Suggestion" per i Tag
    final sb = StringBuffer();
    sb.write(mode.promptInstruction);

    // INJECTION DEL CONTESTO UTENTE (Per modalità Domanda e Ripetizione)
    if ((mode == TranscriptionMode.question || mode == TranscriptionMode.repeato) && userContext != null && userContext.isNotEmpty) {
      sb.writeln("\n\nCONTESTO UTENTE / PRECEDENTE:");
      sb.writeln(userContext);
      sb.writeln("Usa queste informazioni per contestualizzare l'analisi dell'audio corrente.");
    }
    
    sb.writeln("\n\n*** ISTRUZIONI PER I TAG (IMPORTANTE) ***");
    sb.writeln("Alla fine assoluta della risposta, genera una lista di 3-5 tag pertinenti.");
    
    if (existingTags.isNotEmpty) {
      sb.writeln("Ecco una lista di tag già usati dall'utente: ${existingTags.join(', ')}.");
      sb.writeln("Usa questi tag se sono rilevanti per mantenere consistenza, altrimenti creane di nuovi.");
    } else {
      sb.writeln("Genera nuovi tag rilevanti.");
    }
    
    sb.writeln("Il formato DEVE essere esattamente (senza altro testo dopo):");
    sb.writeln("---TAGS: Tag1, Tag2, Tag3");

    final prompt = sb.toString();

    final content = [
      Content.multi([
        TextPart(prompt),
        DataPart(mimeType, audioBytes),
      ])
    ];

    final response = await model.generateContent(content);
    return response.text ?? "Nessuna risposta generata.";
  }

  String _getMimeType(String path) {
    final ext = path.split('.').last.toLowerCase();
    switch (ext) {
      case 'mp3':
        return 'audio/mp3';
      case 'wav':
        return 'audio/wav';
      case 'aac':
      case 'm4a':
        return 'audio/mp4';
      case 'ogg':
      case 'opus':
        return 'audio/ogg';
      case 'flac':
        return 'audio/flac';
      default:
        return 'audio/mp4';
    }
  }
}