import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../models/transcription_note.dart';

class StorageService {
  Future<String> _getDirPath() async {
    final dir = await getApplicationDocumentsDirectory();
    final notesDir = Directory('${dir.path}/notes');
    if (!await notesDir.exists()) {
      await notesDir.create(recursive: true);
    }
    return notesDir.path;
  }

  Future<void> saveNote(String title, String content, {List<String> tags = const []}) async {
    final dirPath = await _getDirPath();
    final id = const Uuid().v4();
    final note = TranscriptionNote(
      id: id,
      title: title,
      content: content,
      date: DateTime.now(),
      tags: tags,
    );

    final file = File('$dirPath/note_$id.json');
    await file.writeAsString(jsonEncode(note.toJson()));
  }

  /// Recupera la lista di tutti i tag unici utilizzati nelle note salvate.
  /// Utile per fornire contesto a Gemini ("Dynamic Suggestion").
  Future<List<String>> getAllUniqueTags() async {
    final notes = await getAllNotes();
    final Set<String> uniqueTags = {};
    
    for (var note in notes) {
      uniqueTags.addAll(note.tags);
    }
    
    // Ordina alfabeticamente per pulizia
    final sortedTags = uniqueTags.toList()..sort();
    return sortedTags;
  }

  Future<List<TranscriptionNote>> getAllNotes() async {
    final dirPath = await _getDirPath();
    final dir = Directory(dirPath);
    final List<TranscriptionNote> notes = [];

    if (await dir.exists()) {
      final List<FileSystemEntity> entities = await dir.list().toList();
      for (final entity in entities) {
        if (entity is File && entity.path.endsWith('.json')) {
          try {
            final content = await entity.readAsString();
            final jsonMap = jsonDecode(content);
            notes.add(TranscriptionNote.fromJson(jsonMap));
          } catch (e) {
            // print("Errore lettura file ${entity.path}: $e");
          }
        }
      }
    }

    // Ordina dal più recente
    notes.sort((a, b) => b.date.compareTo(a.date));
    return notes;
  }

  Future<void> deleteNote(String id) async {
    final dirPath = await _getDirPath();
    final file = File('$dirPath/note_$id.json');
    if (await file.exists()) {
      await file.delete();
    }
  }
}
