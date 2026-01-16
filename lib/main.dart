import 'package:flutter/material.dart';
import 'services/storage_service.dart';
import 'screens/home_screen.dart';
import 'screens/history_screen.dart';
import 'screens/api_keys_screen.dart';
import 'screens/guide_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice Notes AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ),
      ),
      home: const SplashScreen(),
      routes: {
        '/home': (context) => const HomeScreen(),
        '/history': (context) => const HistoryScreen(),
        '/api_keys': (context) => const ApiKeysScreen(),
        '/guide': (context) => const GuideScreen(),
      },
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String _status = 'Inizializzazione...';

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    try {
      setState(() => _status = 'Connessione Database...');
      final storage = StorageService();
      
      // Init Storage (DB + Migration)
      // This is now inside the UI loop, so we can show progress if we wanted to
      await storage.init();

      if (mounted) {
        // Navigate to Home and remove Splash from stack
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } catch (e) {
      setState(() => _status = 'Errore durante l\'inizializzazione:\n$e');
      print('CRITICAL INIT ERROR: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isError = _status.startsWith('Errore');

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!isError) const CircularProgressIndicator(),
              if (isError) const Icon(Icons.error_outline, color: Colors.red, size: 48),
              const SizedBox(height: 20),
              Text(
                _status, 
                style: TextStyle(fontSize: 16, color: isError ? Colors.red : Colors.black),
                textAlign: TextAlign.center,
              ),
              if (isError) ...[
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _initApp,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Riprova'),
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'App_Trascrizione Cloud v1.0', 
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}