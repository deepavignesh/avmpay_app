# AVM bazaar app

Flutter app for AVM bazaar: buy gift cards with AVM Coin, pay from the AVM bazaar balance or SafePal, and keep voucher codes in one place.

- `lib/`: the app (`main.dart` starts it; `store.dart` talks to the backend)
- `test/`: widget tests, run with `flutter test`
- `assets/`: Inter font, brand logos and voucher artwork

Build the Android APK for real payments:

```
flutter build apk --profile --target-platform android-arm64 --dart-define=LIVE_AVM=true
```

Without `LIVE_AVM=true` the app runs in demo mode with a simulated balance.
