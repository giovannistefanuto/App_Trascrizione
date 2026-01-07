import 'package:powersync/powersync.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/schema.dart';

/// The connector links PowerSync with Supabase for cloud synchronization.
class SupabaseConnector extends PowerSyncBackendConnector {
  final SupabaseClient supabase;

  SupabaseConnector(this.supabase);

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    final session = supabase.auth.currentSession;
    if (session == null) return null;
    
    // The PowerSync endpoint provided by PowerSync dashboard
    return PowerSyncCredentials(
      endpoint: 'https://695e279f48645822f36efc68.powersync.journeyapps.com', 
      token: session.accessToken
    );
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    // Correct method name for the current version of PowerSync
    final transaction = await database.getCrudBatch();
    if (transaction == null) return;

    final rest = supabase.rest;

    try {
      for (var op in transaction.crud) {
        final table = op.table;
        final data = Map<String, dynamic>.from(op.opData ?? {});
        
        // Add ID if it's not in the data but in the op
        data['id'] = op.id;

        if (op.op == UpdateType.put) {
          // Ensure the user_id is set to the current authenticated user for RLS
          data['user_id'] = supabase.auth.currentUser?.id;
          await rest.from(table).upsert(data);
        } else if (op.op == UpdateType.patch) {
          await rest.from(table).update(data).eq('id', op.id);
        } else if (op.op == UpdateType.delete) {
          await rest.from(table).delete().eq('id', op.id);
        }
      }
      await transaction.complete();
    } catch (e) {
      print('❌ Error uploading to Supabase: $e');
      // In this version, we don't call complete() if we want to retry or we handle the error separately
    }
  }
}

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  late final PowerSyncDatabase _db;
  bool _initialized = false;

  factory DatabaseService() {
    return _instance;
  }

  DatabaseService._internal();

  Future<void> initialize() async {
    if (_initialized) return;

    // 1. Initialize Supabase
    await Supabase.initialize(
      url: 'https://gcunosjedluzllmlbsfg.supabase.co',
      anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImdjdW5vc2plZGx1emxsbWxic2ZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njc3NzI1MzQsImV4cCI6MjA4MzM0ODUzNH0.pjZqLjrBqlW-RNO8HvX_wE5iz5mkmsLLmNoQ0mzjXv4',
    );

    // 2. Setup the local database path
    final dir = await getApplicationSupportDirectory();
    final path = join(dir.path, 'app_trascrizione_v1.db');

    // 3. Open the PowerSync database
    _db = PowerSyncDatabase(schema: schema, path: path);
    await _db.initialize();

    // 4. Handle Authentication (Anonymous Login)
    final supabase = Supabase.instance.client;
    if (supabase.auth.currentSession == null) {
      await supabase.auth.signInAnonymously();
    }

    // 5. Connect to PowerSync for cloud sync
    _db.connect(connector: SupabaseConnector(supabase));

    _initialized = true;
  }

  PowerSyncDatabase get db {
    if (!_initialized) {
      throw Exception('DatabaseService not initialized.');
    }
    return _db;
  }
}
