import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/bluetooth_route_service.dart';
import '../theme/app_theme.dart';
import 'marquee_text.dart';

/// Shows the name + type icon of whatever Bluetooth audio device is
/// currently connected, and nothing at all otherwise. The label sits in a fixed-width box -- if a device name is
/// too long to fit, it auto-scrolls right to reveal the rest instead of
/// just truncating.
class BluetoothIndicator extends StatelessWidget {
  final double iconSize;
  final double fontSize;
  final Color color;
  final double nameWidth;
  final MainAxisAlignment alignment;

  const BluetoothIndicator({
    super.key,
    this.iconSize = 12,
    this.fontSize = 11,
    this.color = AppColors.accent,
    this.nameWidth = 120,
    this.alignment = MainAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    final device = context.watch<BluetoothRouteService>().currentDevice;
    if (device == null) return const SizedBox.shrink();

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignment,
      children: [
        Icon(device.icon, size: iconSize, color: color),
        const SizedBox(width: 4),
        MarqueeText(
          text: device.name,
          width: nameWidth,
          style: TextStyle(
            fontFamily: AppFonts.mono,
            fontFamilyFallback: AppFonts.fallback,
            fontSize: fontSize,
            color: color,
          ),
        ),
      ],
    );
  }
}
