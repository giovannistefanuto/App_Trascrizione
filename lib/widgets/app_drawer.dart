import 'package:flutter/material.dart';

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
        ],
      ),
    );
  }
}
