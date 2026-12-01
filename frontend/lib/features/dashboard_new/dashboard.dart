import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:ui' as ui show ImageFilter;

/// ============================================================
/// MedOracle — Dashboard (Home) Screen
/// Exact brand palette preserved:
///   cream #F7F0E6 · slate #4F7391 / #38566F · terra #C4532D
///   ink #1D2A33 · mute #7C858C · teal #3E7563
/// ============================================================

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const MedOracleApp());
}

class AppColors {
  static const cream = Color(0xFFF7F0E6);
  static const card = Colors.white;
  static const ink = Color(0xFF1D2A33);
  static const mute = Color(0xFF7C858C);
  static const slate = Color(0xFF4F7391);
  static const slateDeep = Color(0xFF38566F);
  static const terra = Color(0xFFC4532D);
  static const terraDeep = Color(0xFFB24726);
  static const teal = Color(0xFF3E7563);
  static const tealSoft = Color(0xFFD9EEE5);
  static const urgSoft = Color(0xFFFCE5DC);
  static const tileSoft = Color(0xFFF3EEE6);
  static const line = Color(0xFFECE4D6);
}

/// Helper: Plus Jakarta Sans text style.
/// NOTE: add the font via `google_fonts` package or assets; until then it
/// falls back to the system sans with identical weights/sizes.
TextStyle jt(
  double size, {
  FontWeight w = FontWeight.w600,
  Color c = AppColors.ink,
  double? ls,
}) => TextStyle(
  fontSize: size,
  fontWeight: w,
  color: c,
  letterSpacing: ls,
  fontFamily: 'PlusJakartaSans',
);

class MedOracleApp extends StatelessWidget {
  const MedOracleApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'MedOracle',
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.cream,
      splashFactory: NoSplash.splashFactory,
    ),
    home: const DashboardScreen(),
  );
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entrance; // staggered entrance + gauge
  late final AnimationController _loop; // shimmer + pulse (repeating)

  int _tab = 0;
  String _toast = '';
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..forward();
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _entrance.dispose();
    _loop.dispose();
    _toastTimer?.cancel();
    super.dispose();
  }

  void showToast(String msg) {
    _toastTimer?.cancel();
    setState(() => _toast = msg);
    _toastTimer = Timer(
      const Duration(milliseconds: 1600),
      () => setState(() => _toast = ''),
    );
  }

  /// Staggered fade-up entrance wrapper (index-driven delay).
  Widget enter(int i, Widget child) => AnimatedBuilder(
    animation: _entrance,
    builder: (_, w) {
      final start = 0.05 * i;
      final raw = ((_entrance.value - start) / 0.5).clamp(0.0, 1.0);
      final e = Curves.easeOutCubic.transform(raw);
      return Opacity(
        opacity: e,
        child: Transform.translate(offset: Offset(0, 18 * (1 - e)), child: w),
      );
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greet = hour < 12
        ? 'Good morning'
        : (hour < 18 ? 'Good afternoon' : 'Good evening');

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 130),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ---------- status bar ----------
                  enter(0, _statusBar()),
                  const SizedBox(height: 14),
                  // ---------- greeting header ----------
                  enter(1, _header(greet)),
                  // ---------- hero: latest result ----------
                  enter(2, const HeroCard()),
                  // ---------- quick actions ----------
                  enter(3, _sectionTitle('Quick actions')),
                  enter(
                    4,
                    Pressable(
                      onTap: () => showToast('Starts a new assessment'),
                      child: _mainCta(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  enter(
                    5,
                    Row(
                      children: [
                        Expanded(
                          child: Pressable(
                            onTap: () =>
                                showToast('Opens the lifestyle simulator'),
                            child: _tile(
                              icon: Icons.tune,
                              tint: AppColors.slate,
                              bg: AppColors.tileSoft,
                              title: 'Simulate Lifestyle',
                              sub: 'See how habits lower risk',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Pressable(
                            onTap: () => showToast('Opens the doctor finder'),
                            child: _tile(
                              icon: Icons.location_on_outlined,
                              tint: AppColors.slate,
                              bg: AppColors.tileSoft,
                              title: 'Find Specialists',
                              sub: 'Match with the right doctor',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // ---------- what if you ----------
                  enter(6, _sectionTitle('What if you…')),
                  enter(7, _whatIf()),
                  // ---------- health signals ----------
                  enter(
                    8,
                    _sectionTitle(
                      'Health signals',
                      action: GestureDetector(
                        onTap: () => showToast('Add labs'),
                        child: Text(
                          'Add labs',
                          style: jt(
                            12.5,
                            w: FontWeight.w700,
                            c: AppColors.slate,
                          ),
                        ),
                      ),
                    ),
                  ),
                  enter(8, _signals()),
                  // ---------- recent assessments ----------
                  enter(
                    9,
                    _sectionTitle(
                      'Recent assessments',
                      action: GestureDetector(
                        onTap: () => showToast('Full assessment history'),
                        child: Text(
                          'See all',
                          style: jt(
                            12.5,
                            w: FontWeight.w700,
                            c: AppColors.slate,
                          ),
                        ),
                      ),
                    ),
                  ),
                  enter(10, _recentList()),
                ],
              ),
            ),
          ),
          // ---------- floating glass nav ----------
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: enter(11, _navBar()),
          ),
          // ---------- toast ----------
          Positioned(
            left: 0,
            right: 0,
            bottom: 104,
            child: IgnorePointer(
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut,
                offset: _toast.isEmpty ? const Offset(0, .4) : Offset.zero,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 280),
                  opacity: _toast.isEmpty ? 0 : 1,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.ink,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.ink.withOpacity(.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Text(_toast, style: jt(12.5, c: Colors.white)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------- pieces
  Widget _statusBar() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('9:41', style: jt(12.5, w: FontWeight.w700)),
        Text('5G  ▮▮▮', style: jt(11, w: FontWeight.w700)),
      ],
    ),
  );

  Widget _header(String greet) => Row(
    children: [
      Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [Color(0xFF9DB8CC), AppColors.slate],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: AppColors.terra.withOpacity(.2),
              blurRadius: 0,
              spreadRadius: 2,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          'H',
          style: jt(18, w: FontWeight.w800, c: Colors.white),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(greet, style: jt(12.5, c: AppColors.mute)),
            Text('Hafsa', style: jt(20, w: FontWeight.w800)),
          ],
        ),
      ),
      Pressable(
        onTap: () => showToast('3 new notifications'),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withOpacity(.06),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.notifications_none,
                color: AppColors.slate,
                size: 22,
              ),
              Positioned(top: 11, right: 12, child: _PulseDot(loop: _loop)),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _sectionTitle(String t, {Widget? action}) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(t, style: jt(16.5, w: FontWeight.w800)),
        if (action != null) action,
      ],
    ),
  );

  Widget _mainCta() => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD2603A), AppColors.terraDeep],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.terra.withOpacity(.27),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Stack(
        children: [
          Row(
            children: [
              _iconBox(
                icon: Icons.description_outlined,
                bg: Colors.white.withOpacity(.18),
                tint: Colors.white,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Start New Assessment',
                      style: jt(15.5, w: FontWeight.w800, c: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Begin a new health check',
                      style: jt(12.5, c: Colors.white.withOpacity(.9)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward, color: Colors.white, size: 22),
            ],
          ),
          // shimmer sweep
          AnimatedBuilder(
            animation: _loop,
            builder: (_, __) => Positioned.fill(
              child: ShaderMask(
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment(-1 + 3 * (_loop.value * 2 % 1) - .6, 0),
                  end: Alignment(-1 + 3 * (_loop.value * 2 % 1) + .6, 0),
                  colors: const [
                    Colors.transparent,
                    Color(0x3AFFFFFF),
                    Colors.transparent,
                  ],
                ).createShader(r),
                blendMode: BlendMode.srcATop,
                child: Container(color: Colors.transparent),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _tile({
    required IconData icon,
    required Color tint,
    required Color bg,
    required String title,
    required String sub,
  }) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withOpacity(.04),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _iconBox(icon: icon, bg: bg, tint: tint),
        const SizedBox(height: 12),
        Text(title, style: jt(15, w: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(sub, style: jt(12, c: AppColors.mute)),
        const SizedBox(height: 6),
        const Align(
          alignment: Alignment.centerRight,
          child: Icon(Icons.chevron_right, size: 18, color: Color(0xFFB7C0C8)),
        ),
      ],
    ),
  );

  Widget _whatIf() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFFE7F1EE), Color(0xFFF4EFE2)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ),
      borderRadius: BorderRadius.circular(22),
    ),
    child: Row(
      children: [
        _iconBox(
          icon: Icons.directions_walk,
          bg: Colors.white,
          tint: AppColors.teal,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: jt(12.5, c: const Color(0xFF4D5A60)),
              children: [
                TextSpan(
                  text: 'Walk 30 min a day\n',
                  style: jt(14, w: FontWeight.w700, c: AppColors.ink),
                ),
                const TextSpan(text: 'Could lower your 1-year risk by '),
                TextSpan(
                  text: '6 points',
                  style: jt(12.5, w: FontWeight.w800, c: AppColors.teal),
                ),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _signals() {
    final data = [
      _Sig(
        'Heart rate',
        '78',
        'bpm',
        AppColors.terra,
        Icons.monitor_heart_outlined,
        const [20, 16, 22, 10, 14, 6, 9],
      ),
      _Sig(
        'Glucose',
        '104',
        'mg/dL',
        AppColors.slate,
        Icons.water_drop_outlined,
        const [8, 12, 9, 18, 14, 22, 19],
      ),
      _Sig(
        'Sleep',
        '6.2',
        'hrs',
        AppColors.teal,
        Icons.bedtime_outlined,
        const [14, 18, 8, 20, 12, 16, 13],
      ),
    ];
    return SizedBox(
      height: 116,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: data.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final s = data[i];
          return enter(8 + i, _signalCard(s, i));
        },
      ),
    );
  }

  Widget _signalCard(_Sig s, int i) => Container(
    width: 136,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withOpacity(.04),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(s.icon, size: 15, color: s.color),
            const SizedBox(width: 5),
            Text(s.name, style: jt(11.5, c: AppColors.mute)),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(s.value, style: jt(21, w: FontWeight.w800)),
            const SizedBox(width: 3),
            Text(s.unit, style: jt(10.5, c: AppColors.mute)),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: AnimatedBuilder(
            animation: _entrance,
            builder: (_, __) {
              final iv = Interval(.55 + i * .06, .95, curve: Curves.easeOut);
              return CustomPaint(
                size: const Size(double.infinity, 34),
                painter: SparkPainter(
                  color: s.color,
                  pts: s.pts,
                  t: iv.transform(_entrance.value),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _recentList() => Container(
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(22),
      boxShadow: [
        BoxShadow(
          color: AppColors.ink.withOpacity(.04),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      children: [
        _assessmentRow('OCT', '15', 'Type 2 Diabetes Check'),
        Container(height: 1, color: AppColors.line),
        _assessmentRow('SEP', '22', 'General Wellness'),
      ],
    ),
  );

  Widget _assessmentRow(String mon, String day, String title) => Pressable(
    onTap: () => showToast('Opens $title'),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: AppColors.tileSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  mon,
                  style: jt(10, w: FontWeight.w700, c: AppColors.mute),
                ),
                Text(
                  day,
                  style: jt(18, w: FontWeight.w800, c: AppColors.ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: jt(14.5, w: FontWeight.w700)),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tealSoft,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check, size: 12, color: AppColors.teal),
                      const SizedBox(width: 3),
                      Text(
                        'Completed',
                        style: jt(11, w: FontWeight.w700, c: AppColors.teal),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.tileSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.chevron_right,
              size: 16,
              color: AppColors.mute,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _navBar() => Stack(
    alignment: Alignment.bottomCenter,
    children: [
      Padding(padding: const EdgeInsets.only(top: 20), child: _glassBar()),
      Positioned(top: 0, child: _addButton()),
    ],
  );

  Widget _glassBar() => ClipRRect(
    borderRadius: BorderRadius.circular(30),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.85),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: AppColors.ink.withOpacity(.20),
              blurRadius: 34,
              offset: const Offset(0, 16),
            ),
          ],
          border: Border.all(color: Colors.white.withOpacity(.7)),
        ),
        child: LayoutBuilder(
          builder: (ctx, c) {
            final itemW = c.maxWidth / 5;
            return Stack(
              children: [
                // sliding indicator pill
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 380),
                  curve: const Cubic(.3, 1.25, .4, 1),
                  top: 8,
                  bottom: 8,
                  left: _tab * itemW,
                  width: itemW,
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.terra.withOpacity(.10),
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < 5; i++)
                      if (i == 2)
                        const Expanded(child: SizedBox())
                      else
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() => _tab = i);
                              if (i != 0) {
                                final label = const [
                                  'Home',
                                  'History',
                                  '',
                                  'Doctors',
                                  'Profile',
                                ][i];
                                showToast('$label screen (not designed yet)');
                              }
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  const [
                                    Icons.home_outlined,
                                    Icons.history,
                                    Icons.add,
                                    Icons.local_hospital_outlined,
                                    Icons.person_outline,
                                  ][i],
                                  size: 22,
                                  color: _tab == i
                                      ? AppColors.terra
                                      : AppColors.mute,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  const [
                                    'Home',
                                    'History',
                                    '',
                                    'Doctors',
                                    'Profile',
                                  ][i],
                                  style: jt(
                                    10.5,
                                    w: FontWeight.w700,
                                    c: _tab == i
                                        ? AppColors.terra
                                        : AppColors.mute,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _addButton() => Pressable(
    onTap: () => showToast('New assessment'),
    child: Container(
      width: 56,
      height: 56,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFFD2603A), AppColors.terraDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x66C4532D),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
          BoxShadow(color: AppColors.cream, spreadRadius: 5),
        ],
      ),
      child: const Icon(Icons.add, color: Colors.white, size: 26),
    ),
  );
}

class _Sig {
  final String name, value, unit;
  final Color color;
  final IconData icon;
  final List<double> pts;
  const _Sig(this.name, this.value, this.unit, this.color, this.icon, this.pts);
}

// ============================================================ widgets

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const Pressable({super.key, required this.child, required this.onTap});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapDown: (_) => setState(() => _down = true),
    onTapUp: (_) => setState(() => _down = false),
    onTapCancel: () => setState(() => _down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _down ? .97 : 1,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

class _PulseDot extends StatelessWidget {
  final AnimationController loop;
  const _PulseDot({required this.loop});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: loop,
    builder: (_, __) {
      final p = (math.sin(loop.value * 2 * math.pi) + 1) / 2;
      return Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.terra,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: AppColors.terra.withOpacity(.25 * (1 - p)),
              blurRadius: 2 + 6 * p,
              spreadRadius: 2 * p,
            ),
          ],
        ),
      );
    },
  );
}

Widget _iconBox({
  required IconData icon,
  required Color bg,
  required Color tint,
}) => Container(
  width: 48,
  height: 48,
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(15)),
  child: Icon(icon, color: tint, size: 22),
);

// ============================================================ hero card

class HeroCard extends StatefulWidget {
  const HeroCard({super.key});
  @override
  State<HeroCard> createState() => _HeroCardState();
}

class _HeroCardState extends State<HeroCard> {
  static const _score = 24;
  @override
  Widget build(BuildContext context) {
    final entrance = context.findAncestorStateOfType<_DashboardScreenState>()!;
    return AnimatedBuilder(
      animation: entrance._entrance,
      builder: (_, __) => _card(entrance),
    );
  }

  Widget _card(_DashboardScreenState entrance) {
    final gaugeT = const Interval(
      .30,
      .85,
      curve: Curves.easeOutCubic,
    ).transform(entrance._entrance.value);
    final score = (_score * gaugeT).round();

    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.slate, AppColors.slateDeep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: AppColors.slateDeep.withOpacity(.27),
            blurRadius: 34,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LATEST RESULT',
                style: jt(
                  11,
                  w: FontWeight.w700,
                  c: Colors.white.withOpacity(.85),
                  ls: 1.3,
                ),
              ),
              // pulsing urgency pill
              AnimatedBuilder(
                animation: entrance._loop,
                builder: (_, __) {
                  final p =
                      (math.sin(entrance._loop.value * 2 * math.pi) + 1) / 2;
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.urgSoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.terra,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.terra.withOpacity(
                                  .3 * (1 - p),
                                ),
                                blurRadius: 2 + 6 * p,
                                spreadRadius: 2 * p,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'High urgency',
                          style: jt(12, w: FontWeight.w700, c: AppColors.terra),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          // gauge
          SizedBox(
            height: 150,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                AnimatedBuilder(
                  animation: entrance._entrance,
                  builder: (_, __) => CustomPaint(
                    size: const Size(236, 150),
                    painter: GaugePainter(gaugeT),
                  ),
                ),
                Positioned(
                  bottom: 6,
                  child: Column(
                    children: [
                      Text(
                        '$score',
                        style: jt(56, w: FontWeight.w800, c: Colors.white),
                      ),
                      Text(
                        'out of 100',
                        style: jt(13, c: Colors.white.withOpacity(.9)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Coronary Artery Disease Risk',
            style: jt(19, w: FontWeight.w800, c: Colors.white),
          ),
          const SizedBox(height: 14),
          // consensus strip
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 5 * 22.0 - 4 * 6.0 + 6,
                  height: 22,
                  child: Stack(
                    children: [
                      for (var i = 0; i < 5; i++)
                        Positioned(
                          left: i * 16.0,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const [
                                Color(0xFFF4A582),
                                Color(0xFF92C5DE),
                                Color(0xFFB8E1C5),
                                Color(0xFFFDDB9A),
                                Color(0xFFC9B6E4),
                              ][i],
                              border: Border.all(
                                color: AppColors.slateDeep,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '5 AI agents reached consensus',
                        style: jt(13, w: FontWeight.w700, c: Colors.white),
                      ),
                      Text(
                        '87% confidence · 1 challenge resolved',
                        style: jt(11.5, c: Colors.white.withOpacity(.8)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Pressable(
            onTap: () => entrance.showToast('Opens the full report'),
            child: Container(
              width: double.infinity,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(.12),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'View Full Report',
                    style: jt(15, w: FontWeight.w800, c: AppColors.ink),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: AppColors.ink,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================ painters

class GaugePainter extends CustomPainter {
  final double t; // 0..1 animation progress toward 24/100
  GaugePainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.min(size.width / 2 - 8, size.height - 14);
    final c = Offset(size.width / 2, size.height - 10);
    final rect = Rect.fromCircle(center: c, radius: r);
    final bg = Paint()
      ..color = Colors.white.withOpacity(.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, bg);
    final frac = .24 * t;
    final fg = Paint()
      ..shader = const LinearGradient(colors: [Color(0xFFFFE2C4), Colors.white])
          .createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi * frac, false, fg);
    // travelling knob
    final a = math.pi + math.pi * frac;
    final kp = c + Offset(math.cos(a) * r, math.sin(a) * r);
    canvas.drawCircle(kp, 9, Paint()..color = Colors.white);
    canvas.drawCircle(
      kp,
      9,
      Paint()
        ..color = AppColors.terra
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(GaugePainter old) => old.t != t;
}

class SparkPainter extends CustomPainter {
  final Color color;
  final List<double> pts; // y values 0..24 (canvas coords, lower = better)
  final double t;
  SparkPainter({required this.color, required this.pts, required this.t});
  @override
  void paint(Canvas canvas, Size size) {
    if (pts.length < 2 || t <= 0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final n = pts.length - 1;
    final total = n * t;
    final full = total.floor();
    final part = total - full;
    final dx = size.width / n;
    Offset at(int i) => Offset(i * dx, pts[i] * size.height / 24);
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= full && i < pts.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    if (full < n && part > 0) {
      final p0 = at(full), p1 = at(full + 1);
      final q = Offset(
        p0.dx + (p1.dx - p0.dx) * part,
        p0.dy + (p1.dy - p0.dy) * part,
      );
      path.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(SparkPainter old) =>
      old.t != t || old.color != color || old.pts != pts;
}
