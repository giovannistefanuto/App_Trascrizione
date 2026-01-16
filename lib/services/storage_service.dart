import 'package:uuid/uuid.dart';
import '../models/transcription_note.dart';
import 'database_service.dart';
import 'migration_service.dart';

class StorageService {
  final DatabaseService _dbService = DatabaseService();
  final MigrationService _migrationService = MigrationService();

  /// Initializes the storage system:
  /// 1. Connects to the Database.
  /// 2. Runs the migration from legacy JSON files if needed.
  Future<void> init() async {
    await _dbService.initialize();
    await _migrationService.migrateJsonToSql();
  }

  Future<void> saveNote(String title, String content, {List<String> tags = const []}) async {
    try {
      final id = const Uuid().v4();
      final dateStr = DateTime.now().toIso8601String();
      final userId = _dbService.currentUserId;
      final tagsStr = tags.join(','); 

      print("💾 Saving Note: $title (User: $userId)");

      await _dbService.db.execute(
        '''
        INSERT INTO transcripts (id, title, content, created_at, tags, is_legacy, user_id)
        VALUES (?, ?, ?, ?, ?, 0, ?)
        ''',
        [id, title, content, dateStr, tagsStr, userId],
      );
      print("✅ Note saved successfully: $id");
    } catch (e) {
      print("❌ CRITICAL ERROR SAVING NOTE: $e");
      throw e;
    }
  }

  /// Recupera la lista di tutti i tag unici utilizzati nelle note salvate.
  /// Utile per fornire contesto a Gemini ("Dynamic Suggestion").
  Future<List<String>> getAllUniqueTags() async {
    // Optimized SQL query to get all tags strings
    final result = await _dbService.db.getAll('SELECT tags FROM transcripts');
    
    final Set<String> uniqueTags = {};
    
    for (var row in result) {
      final String? tagsStr = row['tags'] as String?;
      if (tagsStr != null && tagsStr.isNotEmpty) {
        // Split comma-separated string back to list
        final tagsList = tagsStr.split(',');
        uniqueTags.addAll(tagsList);
      }
    }
    
    // Ordina alfabeticamente per pulizia
    final sortedTags = uniqueTags.toList()..sort();
    return sortedTags;
  }

  Future<List<TranscriptionNote>> getAllNotes() async {
    try {
      // Get from DB
      final result = await _dbService.db.getAll('SELECT * FROM transcripts ORDER BY created_at DESC');
      print("📂 Loaded ${result.length} notes from DB.");

      return result.map((row) {
        // Map SQLite Row back to Dart Object
        return TranscriptionNote(
          id: row['id'] as String,
          title: row['title'] as String,
          content: row['content'] as String,
          date: DateTime.parse(row['created_at'] as String),
          tags: (row['tags'] as String?)?.split(',').where((t) => t.isNotEmpty).toList() ?? [], 
        );
      }).toList();
    } catch (e) {
      print("❌ ERROR LOADING NOTES: $e");
      return [];
    }
  }

  /// Streams updates from the database in real-time.
  Stream<List<TranscriptionNote>> watchAllNotes() {
    return _dbService.db.watch('SELECT * FROM transcripts ORDER BY created_at DESC').map((rows) {
      return rows.map((row) {
        return TranscriptionNote(
          id: row['id'] as String,
          title: row['title'] as String,
          content: row['content'] as String,
          date: DateTime.parse(row['created_at'] as String),
          tags: (row['tags'] as String?)?.split(',').where((t) => t.isNotEmpty).toList() ?? [], 
        );
      }).toList();
    });
  }

  Future<void> deleteNote(String id) async {
    await _dbService.db.execute('DELETE FROM transcripts WHERE id = ?', [id]);
  }
}