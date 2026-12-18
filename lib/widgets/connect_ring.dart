// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../common/design/tokens.dart';
import '../models/models.dart';

/// The main connect control: a Titanium-styled circular power button with a
/// status ring. Tapping toggles the tunnel. Appearance follows [state]:
/// crisp Titanium outline when disconnected, amber pulse when connecting
/// (honoring reduced motion), high-contrast filled Titanium disc when
/// connected, red ring on error.
class ConnectRing extends StatefulWidget {
  const ConnectRing({
    super.key,
    required this.state,
    required this.onTap,
    this.size = 220,
  });

  final FxConnState state;
  final VoidCallback onTap;
  final double size;

  @override
  State<ConnectRing> createState() => _ConnectRingState();
}

class _ConnectRingState extends State<ConnectRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  bool get _busy =>
      widget.state == FxConnState.connecting ||
      widget.state == FxConnState.authorizing ||
      widget.state == FxConnState.disconnecting;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (_busy) _pulse.repeat();
  }

  @override
  void didUpdateWidget(ConnectRing old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      if (_busy) {
        _pulse.repeat();
      } else {
        _pulse.stop();
        _pulse.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = widget.state == FxConnState.connected;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) => CustomPaint(
            painter: _PowerRingPainter(
              state: widget.state,
              pulse: reduceMotion ? 0.0 : _pulse.value,
              reduceMotion: reduceMotion,
            ),
            child: child,
          ),
          child: Center(
            child: Icon(
              Icons.power_settings_new_rounded,
              size: widget.size * 0.30,
              color: connected ? Fx.fgOnBrand : _accent(widget.state),
            ),
          ),
        ),
      ),
    );
  }
}

Color _accent(FxConnState s) => switch (s) {
      FxConnState.disconnected => Fx.fgSecondary,
      FxConnState.authorizing ||
      FxConnState.connecting ||
      FxConnState.disconnecting =>
        Fx.warning,
      FxConnState.connected => Fx.brand,
      FxConnState.error => Fx.danger,
    };

class _PowerRingPainter extends CustomPainter {
  _PowerRingPainter({
    required this.state,
    required this.pulse,
    required this.reduceMotion,
  });

  final FxConnState state;
  final double pulse;
  final bool reduceMotion;

  bool get _busy =>
      state == FxConnState.connecting ||
      state == FxConnState.authorizing ||
      state == FxConnState.disconnecting;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringR = size.width * 0.40;
    final accent = _accent(state);
    final connected = state == FxConnState.connected;

    // Expanding amber pulse halos while connecting (disabled under reduced motion).
    if (_busy && !reduceMotion) {
      for (final delay in const [0.0, 0.4, 0.8]) {
        final t = (pulse + (1 - delay)) % 1.0;
        final r = ringR * (1.0 + 0.42 * t);
        final op = (0.36 * (1 - t)).clamp(0.0, 0.36);
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = accent.withValues(alpha: op),
        );
      }
    }

    // Connected: crisp Titanium primary disc with subtle success halo.
    if (connected) {
      canvas.drawCircle(
        center,
        ringR + 8,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Fx.success.withValues(alpha: 0.45),
      );
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..color = Fx.brand.withValues(alpha: Fx.isDark ? 0.16 : 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
      canvas.drawCircle(
        center,
        ringR,
        Paint()..color = Fx.brand,
      );
    } else {
      canvas.drawCircle(
        center,
        ringR,
        Paint()..color = Fx.bgSurface,
      );
      canvas.drawCircle(
        center,
        ringR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = state == FxConnState.disconnected ? 2 : 3.5
          ..color = state == FxConnState.disconnected
              ? Fx.lineStrong
              : accent.withValues(alpha: 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(_PowerRingPainter old) =>
      old.state != state ||
      old.pulse != pulse ||
      old.reduceMotion != reduceMotion;
}
