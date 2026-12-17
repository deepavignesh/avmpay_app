import 'package:flutter/material.dart';

import 'style.dart';

/// The logo with a ring turning around it, shown while the app loads.
class Splash extends StatelessWidget {
  const Splash({super.key});

  /// Long enough to be seen without a flash when loading is quick.
  static const minimum = Duration(milliseconds: 900);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Semantics(
        label: 'AVM bazaar is loading',
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.square(
                      dimension: 132,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        color: accent,
                        backgroundColor: raisedSurface,
                      ),
                    ),
                    Mark(size: 80),
                  ],
                ),
              ),
              gap(26),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  t('AVM ', size: 26, spacing: -.6, weight: FontWeight.w900),
                  t(
                    'bazaar',
                    size: 26,
                    spacing: -.6,
                    weight: FontWeight.w700,
                    color: accent,
                  ),
                ],
              ),
              gap(8),
              t('Gift vouchers with AVM Coin', color: muted),
            ],
          ),
        ),
      ),
    ),
  );
}
