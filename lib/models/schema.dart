import 'package:powersync/powersync.dart';

/// Defines the local database schema using PowerSync.
/// This schema acts as the bridge between the local SQLite database
/// and the remote Supabase PostgreSQL database.
const schema = Schema([
  Table('transcripts', [
    // The 'id' column is automatically added by PowerSync as a TEXT primary key (UUID).
    
    // Maps to 'title' in TranscriptionNote
    Column.text('title'),
    
    // Maps to 'content' in TranscriptionNote. 
    // In the future, we might want to split this into a separate 'segments' table
    // for granular syncing, but for the initial migration, keeping it as a single
    // text block preserves the existing architecture.
    Column.text('content'),
    
    // Maps to 'date' in TranscriptionNote (stored as ISO8601 string)
    Column.text('created_at'),
    
    // Maps to 'tags' in TranscriptionNote.
    // Stored as a comma-separated string (e.g., "work,meeting") since SQLite 
    // doesn't support arrays natively like Postgres.
    Column.text('tags'),
    
    // Essential for Row Level Security (RLS)
    Column.text('user_id'),
    
    // To track if the file has been migrated from the old JSON system
    Column.integer('is_legacy'),
  ]),
]);
