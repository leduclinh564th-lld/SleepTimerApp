import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../services/timer_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedHour = 0;
  int _selectedMinute = 5;
  int _fadeSeconds = 30; // fade-out duration

  int _remaining = 0;
  bool _isRunning = false;

  static const _fadeOptions = [0, 15, 30, 60];
  static const _fadeLabels = ['Không', '15s', '30s', '60s'];

  static const _prefHour = 'last_selected_hour';
  static const _prefMinute = 'last_selected_minute';
  static const _prefFade = 'last_fade_seconds';

  late final FixedExtentScrollController _hourController;
  late final FixedExtentScrollController _minuteController;

  @override
  void initState() {
    super.initState();
    _hourController = FixedExtentScrollController(initialItem: _selectedHour);
    _minuteController = FixedExtentScrollController(initialItem: _selectedMinute);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initializeScreenState());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_persistLastSettings());
    }
  }

  Future<void> _loadLastSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedHour = prefs.getInt(_prefHour);
    final savedMinute = prefs.getInt(_prefMinute);
    final savedFade = prefs.getInt(_prefFade);

    if (!mounted) return;

    setState(() {
      if (savedHour != null) {
        _selectedHour = savedHour.clamp(0, 23);
      }
      if (savedMinute != null) {
        _selectedMinute = savedMinute.clamp(0, 59);
      }
      if (savedFade != null && _fadeOptions.contains(savedFade)) {
        _fadeSeconds = savedFade;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _hourController.jumpToItem(_selectedHour);
      _minuteController.jumpToItem(_selectedMinute);
    });
  }

  Future<void> _persistLastSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final appState = MyApp.of(context);

    final hour = _hourController.hasClients
        ? _hourController.selectedItem
        : _selectedHour;
    final minute = _minuteController.hasClients
        ? _minuteController.selectedItem
        : _selectedMinute;

    _selectedHour = hour.clamp(0, 23);
    _selectedMinute = minute.clamp(0, 59);

    await prefs.setInt(_prefHour, _selectedHour);
    await prefs.setInt(_prefMinute, _selectedMinute);
    await prefs.setInt(_prefFade, _fadeSeconds);
    if (appState != null) {
      await prefs.setBool('dark_mode', appState.isDarkMode);
    }
  }

  Future<void> _initializeScreenState() async {
    await _loadLastSettings();

    TimerService.attach(onTick: _handleTick, onFinish: _handleFinish);
    final snapshot = await TimerService.getState();
    if (!mounted) return;

    setState(() {
      _isRunning = snapshot.isRunning;
      _remaining = snapshot.remainingSeconds;
      if (_fadeOptions.contains(snapshot.fadeSeconds)) {
        _fadeSeconds = snapshot.fadeSeconds;
      }
    });
  }

  void _handleTick(int value) {
    if (!mounted) return;
    setState(() {
      _isRunning = value > 0;
      _remaining = value;
    });
  }

  void _handleFinish() {
    if (!mounted) return;
    setState(() {
      _isRunning = false;
      _remaining = 0;
    });
  }

  // ── Timer control ──────────────────────────────────────────────────────────

  void _startTimer() {
    final total = _selectedHour * 3600 + _selectedMinute * 60;
    if (total == 0) return;

    setState(() {
      _isRunning = true;
      _remaining = total;
    });

    TimerService.start(
      totalSeconds: total,
      fadeSeconds: _fadeSeconds,
      onTick: _handleTick,
      onFinish: _handleFinish,
    );
  }

  void _stopTimer() {
    TimerService.stop();
    setState(() {
      _isRunning = false;
      _remaining = 0;
    });
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _formatTime(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')}';
  }

  Widget _buildPicker({
    required int max,
    required FixedExtentScrollController controller,
    required ValueChanged<int> onChanged,
  }) {
    return SizedBox(
      width: 110,
      height: 180,
      child: CupertinoPicker(
        itemExtent: 42,
        scrollController: controller,
        onSelectedItemChanged: onChanged,
        magnification: 1.2,
        useMagnifier: true,
        squeeze: 1.2,
        children: List.generate(
          max + 1,
          (i) => Center(
            child: Text(
              i.toString().padLeft(2, '0'),
              style: const TextStyle(fontSize: 22),
            ),
          ),
        ),
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final appState = MyApp.of(context);
    final isDark = appState?.isDarkMode ?? false;

    final labelColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final cardColor = CupertinoColors.systemGroupedBackground.resolveFrom(
      context,
    );

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('Sleep Timer'),
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: appState?.toggleDarkMode,
          child: Icon(
            isDark ? CupertinoIcons.sun_max : CupertinoIcons.moon,
            size: 22,
          ),
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              // ── Countdown display ──────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  _isRunning ? _formatTime(_remaining) : '00:00:00',
                  style: const TextStyle(
                    fontSize: 52,
                    fontWeight: FontWeight.w200,
                    letterSpacing: 2,
                  ),
                ),
              ),

              // ── Running indicator ──────────────────────────────────────────
              AnimatedOpacity(
                opacity: _isRunning ? 1 : 0,
                duration: const Duration(milliseconds: 300),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      CupertinoIcons.circle_fill,
                      size: 8,
                      color: CupertinoColors.systemGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Đang chạy nền',
                      style: TextStyle(fontSize: 13, color: labelColor),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Hour / Minute pickers ──────────────────────────────────────
              AbsorbPointer(
                absorbing: _isRunning,
                child: AnimatedOpacity(
                  opacity: _isRunning ? 0.4 : 1.0,
                  duration: const Duration(milliseconds: 300),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          Text(
                            'Giờ',
                            style: TextStyle(fontSize: 13, color: labelColor),
                          ),
                          _buildPicker(
                            max: 23,
                            controller: _hourController,
                            onChanged: (v) {
                              setState(() => _selectedHour = v);
                              unawaited(_persistLastSettings());
                            },
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.only(top: 26),
                        child: Text(
                          ':',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ),
                      Column(
                        children: [
                          Text(
                            'Phút',
                            style: TextStyle(fontSize: 13, color: labelColor),
                          ),
                          _buildPicker(
                            max: 59,
                            controller: _minuteController,
                            onChanged: (v) {
                              setState(() => _selectedMinute = v);
                              unawaited(_persistLastSettings());
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // ── Fade-out option ────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Fade out nhạc',
                        style: TextStyle(fontSize: 14, color: labelColor),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: CupertinoSlidingSegmentedControl<int>(
                          groupValue: _fadeSeconds,
                          children: {
                            for (int i = 0; i < _fadeOptions.length; i++)
                              _fadeOptions[i]: Text(
                                _fadeLabels[i],
                                style: const TextStyle(fontSize: 13),
                              ),
                          },
                          onValueChanged: (v) {
                            if (v != null && !_isRunning) {
                              setState(() => _fadeSeconds = v);
                              unawaited(_persistLastSettings());
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 28),

              // ── Buttons ────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    SizedBox(
                      width: 220,
                      child: CupertinoButton.filled(
                        onPressed: _isRunning ? null : _startTimer,
                        child: const Text('Bắt đầu'),
                      ),
                    ),

                    const SizedBox(height: 10), // 👈 khoảng cách đẹp

                    SizedBox(
                      width: 220,
                      child: CupertinoButton.filled(
                        onPressed: _isRunning ? _stopTimer : null,
                        color: _isRunning
                            ? CupertinoColors.systemRed
                            : CupertinoColors.quaternarySystemFill,
                        child: const Text('Dừng'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
