import 'package:flutter/material.dart';

/// Instagram-style verified blue tick.
/// Place it right after the astrologer's name.
///
/// Usage:
///   Row(children: [ Text(name), const SizedBox(width:4), const BlueTick() ])
class BlueTick extends StatelessWidget {
  final double size;
  const BlueTick({super.key, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // White circle behind the icon so the check is visible on any bg
          Container(
            width: size * 0.72,
            height: size * 0.72,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
          ),
          Icon(
            Icons.verified_rounded,
            size: size,
            color: const Color(0xFF1D9BF0), // Twitter/Instagram verified blue
          ),
        ],
      ),
    );
  }
}

/// Convenience: wraps a text widget and appends the blue tick when [show] = true.
class VerifiedName extends StatelessWidget {
  final String name;
  final TextStyle? style;
  final bool show;
  final double tickSize;

  const VerifiedName({
    super.key,
    required this.name,
    this.style,
    this.show = true,
    this.tickSize = 16,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Text(name,
              overflow: TextOverflow.ellipsis,
              style: style),
        ),
        if (show) ...[
          const SizedBox(width: 4),
          BlueTick(size: tickSize),
        ],
      ],
    );
  }
}
