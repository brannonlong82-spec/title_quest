import 'package:flutter/material.dart';

class K9AtlasBrandSplash extends StatelessWidget {
  final double logoSize;
  final bool showTagline;

  const K9AtlasBrandSplash({
    super.key,
    this.logoSize = 160,
    this.showTagline = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: const BoxDecoration(
        color: Color(0xFF091526),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.asset(
              'assets/images/k9_atlas.png',
              width: logoSize,
              height: logoSize,
              fit: BoxFit.contain,
            ),
          ),
          if (showTagline) ...[
            const SizedBox(height: 14),
            const Text(
              "Your dog's entire world in one app",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFF5E6C8),
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}