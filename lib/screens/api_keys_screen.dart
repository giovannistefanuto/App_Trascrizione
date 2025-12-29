import 'package:flutter/material.dart';
import '../services/gemini_service.dart';
import '../models/api_key_setting.dart';
import '../widgets/app_drawer.dart';

class ApiKeysScreen extends StatefulWidget {
  const ApiKeysScreen({super.key});

  @override
  State<ApiKeysScreen> createState() => _ApiKeysScreenState();
}

class _ApiKeysScreenState extends State<ApiKeysScreen> {
  final GeminiService _geminiService = GeminiService();
  List<ApiKeySetting> _keys = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadKeys();
  }

  Future<void> _loadKeys() async {
    setState(() => _isLoading = true);
    final keys = await _geminiService.getAllKeys();
    setState(() {
      _keys = keys;
      _isLoading = false;
    });
  }

  Future<void> _addKey(String key) async {
    await _geminiService.addKey(key);
    _loadKeys();
  }

  Future<void> _deleteKey(String id) async {
    await _geminiService.deleteKey(id);
    _loadKeys();
  }

  void _showAddKeyDialog() {
    final controller = TextEditingController();
    // Usiamo una variabile locale modificabile dentro il dialog grazie a StatefulBuilder
    bool isMultiMode = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              title: Text(isMultiMode ? "Importazione Massiva" : "Nuova Chiave Singola"),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Toggle per la modalità
                    SwitchListTile(
                      title: const Text("Modalità Multipla"),
                      subtitle: const Text("Estrae chiavi dal testo (dopo il simbolo =)"),
                      value: isMultiMode,
                      onChanged: (val) {
                        setStateDialog(() {
                          isMultiMode = val;
                        });
                      },
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: controller,
                      maxLines: isMultiMode ? 8 : 1,
                      minLines: isMultiMode ? 4 : 1,
                      decoration: InputDecoration(
                        hintText: isMultiMode 
                            ? "Incolla qui il testo contenente le chiavi.\nEsempio:\nProjectA=AIzaSy1...\nProjectB=AIzaSy2..." 
                            : "Incolla qui la tua API Key",
                        border: const OutlineInputBorder(),
                        helperText: isMultiMode 
                            ? "Il sistema cercherà pattern '...=CHIAVE'" 
                            : null,
                        helperMaxLines: 2,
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
                  onPressed: () async {
                    final text = controller.text;
                    if (text.isEmpty) return;

                    if (isMultiMode) {
                      // Logica di Parsing: Trova tutto ciò che sta tra un = e uno spazio/a capo
                      // Regex: =([^\s]+) -> Cattura '=' seguito da caratteri non-whitespace
                      final regex = RegExp(r'=([^\s]+)');
                      final matches = regex.allMatches(text);
                      int count = 0;
                      
                      if (matches.isEmpty) {
                         ScaffoldMessenger.of(context).showSnackBar(
                           const SnackBar(content: Text("Nessuna chiave trovata nel formato '=CHIAVE'")),
                         );
                         return;
                      }

                      // Mostra loading se necessario, ma è veloce
                      for (final match in matches) {
                        final key = match.group(1);
                        if (key != null && key.isNotEmpty) {
                          // Aggiunge direttamente al service per evitare refresh UI continui
                          await _geminiService.addKey(key);
                          count++;
                        }
                      }
                      
                      // Aggiorna UI una volta sola alla fine
                      await _loadKeys();
                      
                      if (context.mounted) {
                         Navigator.pop(context);
                         ScaffoldMessenger.of(context).showSnackBar(
                           SnackBar(content: Text("Importate con successo $count nuove chiavi!")),
                         );
                      }
                    } else {
                      // Modalità Singola Classica
                      // Rimuoviamo eventuali spazi o a capo accidentali
                      await _addKey(text.trim());
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                  child: const Text("Salva"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestione API Key'),
      ),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddKeyDialog,
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _keys.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24.0),
                    child: Text(
                      "Nessuna API Key salvata.\n\nAggiungi le tue chiavi qui. \nIl sistema le userà a rotazione automaticamente in caso di errore 'Quota Exceeded'.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey, fontSize: 16),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: _keys.length,
                  itemBuilder: (context, index) {
                    final keyItem = _keys[index];
                    return ListTile(
                      leading: const Icon(Icons.vpn_key_outlined),
                      title: Text(
                        keyItem.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        "${keyItem.key.substring(0, 5)}...${keyItem.key.substring(keyItem.key.length - 4)}",
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _deleteKey(keyItem.id),
                      ),
                    );
                  },
                ),
    );
  }
}