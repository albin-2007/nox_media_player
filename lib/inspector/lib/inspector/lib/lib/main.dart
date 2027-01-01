import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'inspector/audio_inspector_controller.dart';
import 'inspector/left_media_badges.dart';
import 'inspector/media_inspector_controller.dart';
import 'theme/netflix_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const NoxPlayerApp());
}

class NoxPlayerApp extends StatelessWidget {
  const NoxPlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NOX Player',
      debugShowCheckedModeBanner: false,
      theme: NetflixTheme.darkTheme,
      home: const NoxPlayerScreen(),
    );
  }
}

class NoxPlayerScreen extends StatefulWidget {
  const NoxPlayerScreen({super.key});

  @override
  State<NoxPlayerScreen> createState() => _NoxPlayerScreenState();
}

class _NoxPlayerScreenState extends State<NoxPlayerScreen> {
  late final Player _player = Player();
  late final VideoController _controller = VideoController(_player);
  late final AudioInspectorController _audioInspector =
      AudioInspectorController(_player);
  late final MediaInspectorController _mediaInspector =
      MediaInspectorController(_player, _audioInspector);

  bool _showControls = true;
  Timer? _hideTimer;
  String _videoTitle = 'Select a movie to play';
  String? _hudText;
  Timer? _hudTimer;
  double _rate = 1.0;

  @override
  void initState() {
    super.initState();
    _enterLandscape();
    _initPlayer();
  }

  Future<void> _enterLandscape() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _initPlayer() async {
    await Permission.videos.request();
    await _mediaInspector.init();
    VolumeController.instance.showSystemUI = false;

    _player.stream.playing.listen((playing) {
      if (playing) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    });
    _resetHideTimer();
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _showHud(String text) {
    _hudTimer?.cancel();
    setState(() => _hudText = text);
    _hudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _hudText = null);
    });
  }

  Future<void> _pickVideo() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = res?.files.single.path;
    if (path == null) return;

    setState(() => _videoTitle = res!.files.single.name);
    _mediaInspector.setSourceHint(path);
    await _player.open(Media(path));
    _resetHideTimer();
  }

  void _showTrackSelector() {
    final audioTracks = _player.state.tracks.audio;
    final subtitleTracks = _player.state.tracks.subtitle;

    showModalBottomSheet(
      context: context,
      backgroundColor: NetflixTheme.surface,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Audio Tracks',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ...audioTracks.map(
              (track) => ListTile(
                title: Text(track.title ?? track.language ?? track.id),
                onTap: () {
                  _player.setAudioTrack(track);
                  Navigator.pop(context);
                },
              ),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Subtitles',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ...subtitleTracks.map(
              (track) => ListTile(
                title: Text(track.title ?? track.language ?? track.id),
                onTap: () {
                  _player.setSubtitleTrack(track);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _seekBy(int seconds) async {
    final current = _player.state.position;
    final target = current + Duration(seconds: seconds);
    await _player.seek(target < Duration.zero ? Duration.zero : target);
    _showHud(seconds > 0 ? '+${seconds}s' : '${seconds}s');
  }

  void _cycleSpeed() {
    final speeds = [1.0, 1.25, 1.5, 2.0];
    final next = speeds[(speeds.indexOf(_rate) + 1) % speeds.length];
    _rate = next;
    _player.setRate(next);
    _showHud('${next}x');
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    WakelockPlus.disable();
    _mediaInspector.dispose();
    _audioInspector.dispose();
    _player.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: NetflixTheme.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _showControls = !_showControls);
          if (_showControls) _resetHideTimer();
        },
        onDoubleTapDown: (details) {
          if (details.globalPosition.dx < width * 0.35) {
            _seekBy(-10);
          } else if (details.globalPosition.dx > width * 0.65) {
            _seekBy(10);
          }
        },
        onVerticalDragUpdate: (details) async {
          final delta = -details.primaryDelta! / 220;
          if (details.globalPosition.dx < width / 2) {
            final cur = await ScreenBrightness().current;
            final next = (cur + delta).clamp(0.0, 1.0);
            await ScreenBrightness().setScreenBrightness(next);
            _showHud('Brightness ${(next * 100).round()}%');
          } else {
            final cur = await VolumeController.instance.getVolume();
            final next = (cur + delta).clamp(0.0, 1.0);
            VolumeController.instance.setVolume(next);
            _showHud('Volume ${(next * 100).round()}%');
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(controller: _controller, controls: NoVideoControls),

            // Left-side Dolby Vision / HDR10 / Atmos badges
            Positioned(
              left: 20,
              top: 76,
              child: AnimatedOpacity(
                opacity: _showControls ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: LeftMediaBadges(
                  audioInspector: _audioInspector,
                  mediaInspector: _mediaInspector,
                ),
              ),
            ),

            if (_hudText != null)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: NetflixTheme.red.withOpacity(0.7)),
                  ),
                  child: Text(
                    _hudText!,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ),

            AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 18, 16, 14),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black87, Colors.transparent],
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text(
                            'NOX',
                            style: TextStyle(
                              color: NetflixTheme.red,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _videoTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.subtitles),
                            onPressed: _showTrackSelector,
                          ),
                          IconButton(
                            icon: const Icon(Icons.folder_open),
                            onPressed: _pickVideo,
                          ),
                        ],
                      ),
                    ),
                    StreamBuilder<Duration>(
                      stream: _player.stream.position,
                      initialData: _player.state.position,
                      builder: (context, posSnap) {
                        final pos = posSnap.data ?? Duration.zero;
                        final dur = _player.state.duration;
                        final maxMs = dur.inMilliseconds > 0
                            ? dur.inMilliseconds.toDouble()
                            : 1.0;
                        final val =
                            pos.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();

                        return Container(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Colors.black87, Colors.transparent],
                            ),
                          ),
                          child: Column(
                            children: [
                              SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  activeTrackColor: NetflixTheme.red,
                                  thumbColor: NetflixTheme.red,
                                  inactiveTrackColor: Colors.white24,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 7,
                                  ),
                                ),
                                child: Slider(
                                  min: 0,
                                  max: maxMs,
                                  value: val,
                                  onChanged: (v) => _player.seek(
                                    Duration(milliseconds: v.toInt()),
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      _player.state.playing
                                          ? Icons.pause
                                          : Icons.play_arrow,
                                      size: 30,
                                    ),
                                    onPressed: () => _player.playOrPause(),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.replay_10),
                                    onPressed: () => _seekBy(-10),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.forward_10),
                                    onPressed: () => _seekBy(10),
                                  ),
                                  Text('${_fmt(pos)} / ${_fmt(dur)}'),
                                  const Spacer(),
                                  TextButton(
                                    onPressed: _cycleSpeed,
                                    child: Text(
                                      '${_rate}x',
                                      style: const TextStyle(color: Colors.white),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

