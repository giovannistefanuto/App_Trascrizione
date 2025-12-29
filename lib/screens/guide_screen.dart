import 'package:flutter/material.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Come Funziona'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // HEADER
          const Text(
            "Inizia in 30 secondi",
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          Text(
            "Non perdere tempo a scrivere. Parla liberamente, l'AI trasformerà la tua voce in testo perfetto.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.grey[700]),
          ),
          const SizedBox(height: 30),

          // STEP 1
          _buildStep(
            context,
            icon: Icons.vpn_key,
            title: "1. Configura (Solo la prima volta)",
            desc: "Vai su Impostazioni e inserisci la tua Google Gemini API Key. È gratuita e indispensabile.",
          ),

          // STEP 2
          _buildStep(
            context,
            icon: Icons.tune,
            title: "2. Scegli lo Stile",
            desc: "Prima di registrare, seleziona la modalità:\n• Standard: Per riassunti generali.\n• Email: Crea una bozza formale.\n• Meeting: Estrae compiti e scadenze.",
          ),

          // STEP 3
          _buildStep(
            context,
            icon: Icons.mic,
            title: "3. Registra o Importa",
            desc: "Premi il mic rosso per parlare. Oppure usa il tasto 📂 per caricare un vocale di WhatsApp o una registrazione esistente.",
          ),

          // STEP 4
          _buildStep(
            context,
            icon: Icons.auto_awesome,
            title: "4. Risultato",
            desc: "Attendi qualche secondo. L'AI rimuoverà le pause, correggerà la grammatica e formatterà il testo per te.",
          ),

          const Divider(height: 40),

          // PRO TIP
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amber.shade200),
            ),
            child: Row(
              children: [
                const Icon(Icons.lightbulb, color: Colors.amber),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Consiglio Pro",
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amber),
                      ),
                      Text(
                        "Non preoccuparti di parlare bene. Puoi balbettare, fare pause o correggerti. L'AI capirà comunque il senso finale.",
                        style: TextStyle(fontSize: 14, color: Colors.grey[800]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildStep(BuildContext context, {required IconData icon, required String title, required String desc}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 25),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Theme.of(context).primaryColor, size: 28),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 5),
                Text(
                  desc,
                  style: const TextStyle(height: 1.4, color: Colors.black87),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
