import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/tts_models.dart';
import '../app_theme.dart';

class AudioPlayerCard extends StatefulWidget {
  const AudioPlayerCard({
    super.key,
    required this.clip,
  });

  final GeneratedClip clip;

  @override
  State<AudioPlayerCard> createState() => _AudioPlayerCardState();
}

class _AudioPlayerCardState extends State<AudioPlayerCard> {
  final AudioPlayer _player = AudioPlayer();
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;

  @override
  void initState() {
    super.initState();
    _duration = Duration(milliseconds: (widget.clip.durationSec * 1000).round());
    _stateSub = _player.onPlayerStateChanged.listen((s) {
      if (!mounted) return;
      setState(() => _isPlaying = s == PlayerState.playing);
    });
    _posSub = _player.onPositionChanged.listen((p) {
      if (!mounted) return;
      setState(() => _position = p);
    });
    _durSub = _player.onDurationChanged.listen((d) {
      if (!mounted || d.inMilliseconds <= 0) return;
      setState(() => _duration = d);
    });
  }

  @override
  void didUpdateWidget(covariant AudioPlayerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.id != widget.clip.id) {
      _player.stop();
      _position = Duration.zero;
      _duration = Duration(milliseconds: (widget.clip.durationSec * 1000).round());
    }
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_isPlaying) {
      await _player.pause();
      return;
    }

    try {
      if (widget.clip.audioBytes != null && widget.clip.audioBytes!.isNotEmpty) {
        await _player.play(BytesSource(widget.clip.audioBytes!));
      } else if (widget.clip.audioUrl != null && widget.clip.audioUrl!.isNotEmpty) {
        await _player.play(UrlSource(widget.clip.audioUrl!));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('အသံဖွင့်ရာတွင် အမှားဖြစ်ပွားပါသည်: $e')),
      );
    }
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final isPremiumClip = clip.mode == StudioMode.proCloud;
    final accent = isPremiumClip ? AppTheme.neonOrange : AppTheme.neonGreen;
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final progress = (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _isPlaying ? accent.withValues(alpha: 0.7) : AppTheme.borderSubtle,
          width: _isPlaying ? 1.4 : 1,
        ),
        boxShadow: _isPlaying
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.16),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ]
            : const [],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _togglePlay,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: AppTheme.bgDark,
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        clip.voiceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _Badge(label: clip.moodLabel, color: AppTheme.textSecondary),
                          if (clip.cacheHit)
                            const _Badge(
                              label: '⚡ Cache Hit (0 Credit)',
                              color: AppTheme.neonGreen,
                            )
                          else if (isPremiumClip)
                            _Badge(
                              label: 'PRO • ${clip.chargedCredits} cr',
                              color: AppTheme.neonOrange,
                            )
                          else
                            const _Badge(
                              label: 'FREE',
                              color: AppTheme.neonGreen,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_fmt(_position)} / ${_fmt(_duration)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: AppTheme.surfaceElevated,
                color: accent,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              clip.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (clip.srtContent.isNotEmpty || clip.srtUrl != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      final copyVal = clip.srtContent.isNotEmpty ? clip.srtContent : (clip.srtUrl ?? '');
                      Clipboard.setData(ClipboardData(text: copyVal));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('SRT စာတန်းထိုး ဖိုင်/လင့်ခ် Copy ကူးပြီးပါပြီ။')),
                      );
                    },
                    icon: Icon(Icons.subtitles_outlined, size: 16, color: accent),
                    label: const Text('SRT ကူးမယ်', style: TextStyle(fontSize: 12)),
                  ),
                if (clip.audioUrl != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: clip.audioUrl!));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Audio Download Link Copy ကူးပြီးပါပြီ။')),
                      );
                    },
                    icon: Icon(Icons.download_rounded, size: 16, color: accent),
                    label: const Text('Audio Link', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
