import 'package:flutter/material.dart';
import 'package:record/record.dart';

class AudioWaveform extends StatelessWidget {
  final AudioRecorder recorder;
  
  const AudioWaveform({super.key, required this.recorder});

  @override
  Widget build(BuildContext context) {
    // Stream che aggiorna ogni 40ms per un feedback quasi real-time (25fps)
    return StreamBuilder<Amplitude>(
      stream: recorder.onAmplitudeChanged(const Duration(milliseconds: 40)),
      builder: (context, snapshot) {
        final amplitude = snapshot.data?.current ?? -160.0;
        
        // Normalizzazione: -50dB (silenzio pratico) a 0dB (max)
        // Valori sotto -50dB vengono portati a 0 per evitare "rumore" visivo
        final double normalized = ((amplitude + 50) / 50).clamp(0.0, 1.0);

        return SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(5, (index) {
              // Creiamo una "campana" simmetrica: le barre centrali reagiscono di più
              // Indici: 0, 1, 2 (centro), 3, 4
              // Fattori: 0.5, 0.8, 1.0, 0.8, 0.5
              final double scaleFactor = [0.4, 0.7, 1.0, 0.7, 0.4][index];
              
              // Altezza dinamica base + variazione audio
              // Minimo 4px per visibilità, massimo 40px
              final double height = 4.0 + (36.0 * normalized * scaleFactor);

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3.0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 40),
                  curve: Curves.easeOutQuad, // Interpolazione morbida
                  width: 4,
                  height: height,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
