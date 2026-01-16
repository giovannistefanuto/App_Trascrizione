import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/transcription_note.dart';
import 'database_service.dart';

class MigrationService {
  final DatabaseService _dbService = DatabaseService();

  /// Executes the migration from local JSON files to the SQLite database.
  /// Returns the number of files migrated.
  Future<int> migrateJsonToSql() async {
    final docDir = await getApplicationDocumentsDirectory();
    final directory = Directory('${docDir.path}/notes');
    
    if (!await directory.exists()) {
      print('ℹ️ No legacy "notes" folder found. Skipping migration.');
      return 0;
    }
    
    final files = directory.listSync();
    int migratedCount = 0;

    print('🔄 Starting migration scan in ${directory.path}...');

    // Prepare a batch for efficient insertion
    // PowerSync doesn't expose a direct 'batch' object like standard sqflite in all versions,
    // but we can execute transactions.
    await _dbService.db.writeTransaction((tx) async {
      for (var entity in files) {
        if (entity is File && entity.path.endsWith('.json')) {
          try {
            final content = await entity.readAsString();
            final Map<String, dynamic> jsonData = jsonDecode(content);

            // Attempt to parse existing JSON to Model
            // We handle potential errors if the JSON structure is corrupted
            final note = TranscriptionNote.fromJson(jsonData);

            // Check if this ID already exists in DB to avoid duplicates
            final existing = await tx.getOptional(
              'SELECT id FROM transcripts WHERE id = ?',
              [note.id],
            );

            if (existing == null) {
              // Convert tags list to comma-separated string
              final tagsString = note.tags.join(',');
              final userId = _dbService.currentUserId;

              // Insert into SQLite
              await tx.execute(
                '''
                INSERT INTO transcripts (id, title, content, created_at, tags, is_legacy, user_id)
                VALUES (?, ?, ?, ?, ?, 1, ?)
                ''',
                [
                  note.id,
                  note.title,
                  note.content,
                  note.date.toIso8601String(),
                  tagsString,
                  userId,
                ],
              );
              migratedCount++;
              print('✅ Migrated: ${note.title}');
            }

            // Optional: Move file to backup folder instead of deleting?
            // For now, we leave them. The user can delete them later once confident.
            
          } catch (e) {
            print('❌ Failed to migrate ${entity.path}: $e');
          }
        }
      }
    });

    if (migratedCount > 0) {
      print('🎉 Migration complete. $migratedCount files moved to Database.');
    } else {
      print('ℹ️ No new files to migrate.');
    }

    return migratedCount;
  }
}
