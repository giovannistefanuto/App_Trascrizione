import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart' hide Column;
import '../services/database_service.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
           DrawerHeader(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(Icons.mic, color: Colors.white, size: 48),
                SizedBox(height: 10),
                Text(
                  'Voice Notes AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.keyboard_voice),
            title: const Text('Registra'),
            onTap: () {
              // Chiudi drawer e vai alla home (se non ci siamo già)
              Navigator.pop(context); 
              // Qui assumiamo che la Home sia la rotta base '/'
              // Se fossimo in un'altra pagina, faremmo pushReplacement
              Navigator.of(context).pushReplacementNamed('/');
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Trascrizioni Salvate'),
            onTap: () {
              Navigator.pop(context);
              Navigator.of(context).pushReplacementNamed('/history');
            },
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Guida Rapida'),
            onTap: () {
              Navigator.pop(context);
              Navigator.of(context).pushNamed('/guide');
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.key),
            title: const Text('Gestione API Key'),
            onTap: () {
              Navigator.pop(context);
              Navigator.of(context).pushReplacementNamed('/api_keys');
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_sync),
            title: const Text('Cloud & Sync'),
            onTap: () {
              Navigator.pop(context);
              _showAuthDialog(context);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showAuthDialog(BuildContext context) async {
    final db = DatabaseService(); // Singleton
    final user = db.currentUser; // Get full user object if possible, or use Supabase directly
    final email = user?.email;
    final isAnonymous = user?.isAnonymous ?? true;
    
    // Simple controllers for the dialog
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Stato Sincronizzazione"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isAnonymous && email != null) ...[
              // LOGGED IN STATE
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text("Autenticato come:", style: TextStyle(fontSize: 10, color: Colors.grey)),
                          Text(email, style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ] else ...[
              // LOGGED OUT / ANONYMOUS STATE
              const Text("Per sincronizzare Windows e Android, devi usare la stessa email su entrambi."),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: "Email", border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                decoration: const InputDecoration(labelText: "Password", border: OutlineInputBorder()),
                obscureText: true,
              ),
              const SizedBox(height: 20),
            ],

            // SYNC STATUS (Always visible)
            const Text("Diagnostica Connessione:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            const SizedBox(height: 5),
            StreamBuilder<SyncStatus>(
              stream: db.syncStatus,
              initialData: db.currentStatus,
              builder: (context, snapshot) {
                final status = snapshot.data;
                if (status == null) return const Text("In attesa dello stato...");
                
                final isConnected = status.connected;
                final lastSync = status.lastSyncedAt;
                
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  color: Colors.grey.shade100,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isConnected ? Icons.cloud_done : Icons.cloud_off, 
                            color: isConnected ? Colors.green : Colors.red,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isConnected ? "Connesso al Cloud" : "Disconnesso",
                            style: TextStyle(
                              color: isConnected ? Colors.green : Colors.red, 
                              fontWeight: FontWeight.bold
                            )
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text("Ultimo Sync: ${lastSync != null ? '${lastSync.hour}:${lastSync.minute}:${lastSync.second}' : 'Mai'}", style: const TextStyle(fontSize: 11)),
                      if (status.uploadError != null)
                         Text("Errore Upload: ${status.uploadError}", style: const TextStyle(color: Colors.red, fontSize: 10)),
                      if (status.downloadError != null)
                         Text("Errore Download: ${status.downloadError}", style: const TextStyle(color: Colors.red, fontSize: 10)),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        actions: [
          if (!isAnonymous && email != null)
            TextButton(
              onPressed: () async {
                await db.signOut();
                if (context.mounted) Navigator.pop(context);
              },
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text("Disconnetti"),
            )
          else ...[
            TextButton(
              onPressed: () async {
                 try {
                  await db.signUp(emailCtrl.text.trim(), passCtrl.text.trim());
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Errore: $e")));
                }
              },
              child: const Text("Registrati"),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  await db.signIn(emailCtrl.text.trim(), passCtrl.text.trim());
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Errore: $e")));
                }
              },
              child: const Text("Accedi"),
            ),
          ]
        ],
      ),
    );
  }
}
