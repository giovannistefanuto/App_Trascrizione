import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/transcription_note.dart';
import '../services/storage_service.dart';
import '../widgets/app_drawer.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final StorageService _storageService = StorageService();
  
  // Dati
  List<TranscriptionNote> _allNotes = [];      // Fonte della verità
  List<TranscriptionNote> _filteredNotes = []; // Lista visualizzata
  bool _isLoading = true;

  // Ricerca
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _currentQuery = "";

  // Gestione Selezione Multipla
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};
  
  // Real-time Sync
  StreamSubscription<List<TranscriptionNote>>? _notesSubscription;

  @override
  void initState() {
    super.initState();
    _initRealTimeNotes();
  }

  @override
  void dispose() {
    _notesSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Sottoscrizione Real-Time al database (Sostituisce _refreshNotes)
  void _initRealTimeNotes() {
    setState(() => _isLoading = true);
    
    _notesSubscription = _storageService.watchAllNotes().listen((notes) {
      if (mounted) {
        setState(() {
          _allNotes = notes;
          // Se c'è una ricerca attiva, ri-applichiamo il filtro sui nuovi dati
          _performSearch(_currentQuery); 
          _isLoading = false;
        });
      }
    }, onError: (e) {
      print("Stream Error: $e");
      if (mounted) setState(() => _isLoading = false);
    });
  }

  /// Ricarica le note dal disco e ri-applica eventuali filtri
  /// (Deprecato: usare _initRealTimeNotes, ma mantenuto se servisse un refresh manuale forzato)
  Future<void> _refreshNotes() async {
    // Non fa nulla ora, il lavoro è delegato allo stream
  }

  /// Logica Core della Ricerca
  void _performSearch(String query) {
    _currentQuery = query;

    if (query.isEmpty) {
      setState(() {
        _filteredNotes = List.from(_allNotes);
      });
      return;
    }

    final lowerQuery = query.toLowerCase();

    setState(() {
      _filteredNotes = _allNotes.where((note) {
        final matchesTags = note.tags.any((tag) => tag.toLowerCase().contains(lowerQuery));
        return note.title.toLowerCase().contains(lowerQuery) || 
               note.content.toLowerCase().contains(lowerQuery) ||
               matchesTags;
      }).toList();

      // ORDINAMENTO PER PRIORITÀ
      _filteredNotes.sort((a, b) {
        final aTitleMatch = a.title.toLowerCase().contains(lowerQuery);
        final bTitleMatch = b.title.toLowerCase().contains(lowerQuery);

        if (aTitleMatch && !bTitleMatch) return -1; 
        if (!aTitleMatch && bTitleMatch) return 1;
        
        return b.date.compareTo(a.date);
      });
    });
  }

  void _startSearch() {
    setState(() {
      _isSearching = true;
      _isSelectionMode = false; // La ricerca disattiva la selezione
      _selectedIds.clear();
    });
  }

  void _stopSearch() {
    setState(() {
      _isSearching = false;
      _searchController.clear();
      _performSearch(""); // Resetta la lista
    });
  }

  // --- AZIONI SELEZIONE ---

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      _selectedIds.clear();
      if (_isSelectionMode) {
        _isSearching = false; 
      }
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _isSelectionMode = false;
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _selectAll() {
    setState(() {
      if (_selectedIds.length == _filteredNotes.length) {
        _selectedIds.clear();
      } else {
        _selectedIds.addAll(_filteredNotes.map((n) => n.id));
      }
    });
  }

  Future<void> _batchDelete() async {
    if (_selectedIds.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Nota"),
        content: Text("Vuoi eliminare ${_selectedIds.length} note selezionate?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Annulla"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Elimina"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      for (final id in _selectedIds) {
        await _storageService.deleteNote(id);
      }
      setState(() {
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      _refreshNotes();
    }
  }

  Future<void> _batchShare() async {
    if (_selectedIds.isEmpty) return;

    final selectedNotes = _allNotes.where((n) => _selectedIds.contains(n.id)).toList();
    
    final buffer = StringBuffer();
    for (var note in selectedNotes) {
      buffer.writeln("=== ${note.title} ===");
      buffer.writeln("Data: ${DateFormat('dd/MM/yyyy HH:mm').format(note.date)}");
      buffer.writeln("");
      buffer.writeln(note.content);
      buffer.writeln("\n-------------------\n");
    }

    // Crea file temporaneo
    final directory = await getTemporaryDirectory();
    final path = '${directory.path}/raccolta_note.txt';
    final file = File(path);
    await file.writeAsString(buffer.toString());

    // Condividi file
    await Share.shareXFiles([XFile(path)], text: "Raccolta Note Trascritte");
    
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: _isSelectionMode 
          ? IconButton(icon: const Icon(Icons.close), onPressed: _toggleSelectionMode)
          : (_isSearching 
              ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: _stopSearch)
              : null), 
        
        title: _isSelectionMode
          ? Text("${_selectedIds.length} selezionati")
          : (_isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: "Cerca note o tag...",
                    border: InputBorder.none,
                    hintStyle: TextStyle(color: Colors.black54),
                  ),
                  style: const TextStyle(color: Colors.black),
                  onChanged: _performSearch,
                )
              : const Text('Trascrizioni Salvate')) ,
        
        actions: _isSelectionMode
          ? [
              IconButton(icon: const Icon(Icons.select_all), onPressed: _selectAll, tooltip: "Seleziona Tutto"),
              IconButton(icon: const Icon(Icons.share), onPressed: _batchShare, tooltip: "Condividi Selezione"),
              IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: _batchDelete, tooltip: "Elimina Selezione"),
            ]
          : [
              if (!_isSearching)
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _startSearch,
                  tooltip: "Cerca",
                ),
              if (!_isSearching)
                TextButton(
                  onPressed: _toggleSelectionMode,
                  child: const Text("Seleziona"),
                ),
              if (_isSearching && _searchController.text.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    _performSearch("");
                  },
                )
            ],
      ),
      drawer: (_isSelectionMode || _isSearching) ? null : const AppDrawer(),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator())
        : _filteredNotes.isEmpty 
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text(
                    _isSearching ? "Nessun risultato trovato." : "Nessuna trascrizione salvata.",
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            )
          : ListView.builder(
              itemCount: _filteredNotes.length,
              itemBuilder: (context, index) {
                final note = _filteredNotes[index];
                final dateStr = DateFormat('dd/MM/yyyy HH:mm').format(note.date);
                final isSelected = _selectedIds.contains(note.id);

                return Card(
                  color: isSelected ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.3) : null,
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: ListTile(
                    leading: _isSelectionMode
                      ? Checkbox(
                          value: isSelected,
                          onChanged: (_) => _toggleSelection(note.id),
                        )
                      : null,
                    title: Text(
                      note.title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dateStr, 
                          style: TextStyle(
                            color: (_isSearching && note.title.toLowerCase().contains(_currentQuery.toLowerCase())) 
                              ? Theme.of(context).primaryColor 
                              : null
                          ),
                        ),
                        if (note.tags.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: note.tags.take(4).map((tag) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            )).toList(),
                          ),
                        ],
                      ],
                    ),
                    trailing: _isSelectionMode 
                      ? null 
                      : const Icon(Icons.chevron_right),
                    onTap: () async {
                      if (_isSelectionMode) {
                        _toggleSelection(note.id);
                      } else {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => NoteDetailScreen(note: note),
                          ),
                        );
                        if (result == true) {
                          _refreshNotes();
                        }
                      }
                    },
                    onLongPress: () {
                      if (!_isSelectionMode) {
                        _toggleSelectionMode();
                        _toggleSelection(note.id);
                      }
                    },
                  ),
                );
              },
            ),
    );
  }
}

class NoteDetailScreen extends StatelessWidget {
  final TranscriptionNote note;
  const NoteDetailScreen({super.key, required this.note});

  Future<void> _copyToClipboard(BuildContext context) async {
    final textToCopy = "${note.title}\n\n${note.content}";
    await Clipboard.setData(ClipboardData(text: textToCopy));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Testo copiato negli appunti"),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _deleteNote(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Nota"),
        content: const Text("Stai eliminando questa nota.\nVuoi veramente eliminarla?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("No"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Sì, Elimina"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final storage = StorageService();
      await storage.deleteNote(note.id);
      if (context.mounted) {
        Navigator.pop(context, true);
      }
    }
  }

  Future<void> _shareNote() async {
    final String textToShare = "${note.title}\n\n${note.content}";
    
    final directory = await getTemporaryDirectory();
    // Sanificazione nome file
    final safeTitle = note.title.replaceAll(RegExp(r'[^\w\s]+'), '').replaceAll(' ', '_');
    final path = '${directory.path}/$safeTitle.txt';
    
    final file = File(path);
    await file.writeAsString(textToShare);

    await Share.shareXFiles([XFile(path)], text: note.title);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          note.title,
          style: const TextStyle(fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () => _copyToClipboard(context),
            tooltip: "Copia Tutto",
          ),
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: _shareNote,
            tooltip: "Condividi",
          ),
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () => _deleteNote(context),
            tooltip: "Elimina",
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
           if (note.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: note.tags.map((tag) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2)),
                  ),
                  child: Text(
                    "#$tag",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                )).toList(),
              ),
            ),
          Expanded(
            child: Markdown(
              data: note.content,
              selectable: true,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: "btnDelete",
            onPressed: () => _deleteNote(context),
            backgroundColor: Colors.red.shade100,
            foregroundColor: Colors.red.shade900,
            child: const Icon(Icons.delete),
          ),
          const SizedBox(height: 16),
          FloatingActionButton.extended(
            heroTag: "btnShare",
            onPressed: _shareNote,
            icon: const Icon(Icons.share),
            label: const Text("Condividi"),
          ),
        ],
      ),
    );
  }
}