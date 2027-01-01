import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class RevenueCatPurchaseOutcome {
  final bool success;
  final bool cancelled;
  final CustomerInfo? customerInfo;
  final String? errorMessage;

  const RevenueCatPurchaseOutcome({
    this.success = false,
    this.cancelled = false,
    this.customerInfo,
    this.errorMessage,
  });
}

/// Manages Google Play Billing & Apple App Store subscriptions via RevenueCat.
/// Completely inactive on Web (which uses Stripe Checkout) and desktop platforms.
class RevenueCatService {
  RevenueCatService._();
  static final RevenueCatService instance = RevenueCatService._();

  static const String _googleApiKey = String.fromEnvironment('REVENUECAT_GOOGLE_API_KEY');
  static const String _appleApiKey = String.fromEnvironment('REVENUECAT_APPLE_API_KEY');

  bool _configured = false;

  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  String get _activeApiKey {
    if (!isSupportedPlatform) return '';
    if (defaultTargetPlatform == TargetPlatform.android) return _googleApiKey;
    if (defaultTargetPlatform == TargetPlatform.iOS) return _appleApiKey;
    return '';
  }

  bool get isConfigured => isSupportedPlatform && _activeApiKey.isNotEmpty;

  String get storeName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'Apple App Store' : 'Google Play';

  String get manageSubscriptionsUrl =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? 'https://apps.apple.com/account/subscriptions'
          : 'https://play.google.com/store/account/subscriptions';

  /// Canonical store product IDs to create in both Google Play Console and App Store Connect.
  static String productIdForPlan(String tier, String billingCycle) {
    final t = tier.toLowerCase().trim();
    final c = billingCycle.toLowerCase().trim();
    switch (t) {
      case 'basic':
        return 'k9atlas_basic_annual';
      case 'silver':
        return c == 'monthly' ? 'k9atlas_silver_monthly' : 'k9atlas_silver_annual';
      case 'gold':
        return c == 'monthly' ? 'k9atlas_gold_monthly' : 'k9atlas_gold_annual';
      default:
        return '';
    }
  }

  Future<void> ensureConfigured() async {
    if (_configured || !isConfigured) return;
    final config = PurchasesConfiguration(_activeApiKey);
    await Purchases.configure(config);
    _configured = true;
  }

  Future<void> logIn(String userId) async {
    if (!isConfigured || userId.trim().isEmpty) return;
    try {
      await ensureConfigured();
      await Purchases.logIn(userId.trim());
    } catch (e) {
      debugPrint('RevenueCat logIn warning: $e');
    }
  }

  Future<void> logOut() async {
    if (!_configured) return;
    try {
      final isAnon = await Purchases.isAnonymous;
      if (!isAnon) {
        await Purchases.logOut();
      }
    } catch (e) {
      debugPrint('RevenueCat logOut warning: $e');
    }
  }

  /// Returns available RevenueCat packages indexed by store product identifier.
  Future<Map<String, Package>> fetchPackagesByProductId() async {
    if (!isConfigured) return {};
    await ensureConfigured();
    final offerings = await Purchases.getOfferings();
    final current = offerings.current;
    if (current == null) return {};

    final result = <String, Package>{};
    for (final pkg in current.availablePackages) {
      result[pkg.storeProduct.identifier] = pkg;
    }
    return result;
  }

  Future<RevenueCatPurchaseOutcome> purchaseProduct(String productId) async {
    if (!isConfigured) {
      return RevenueCatPurchaseOutcome(
        errorMessage: '$storeName billing is not configured in this build.',
      );
    }
    try {
      await ensureConfigured();
      final packages = await fetchPackagesByProductId();
      Package? pkg = packages[productId];
      if (pkg == null) {
        // Google Play Billing v5+ may append ":<basePlanId>" to storeProduct.identifier.
        for (final entry in packages.entries) {
          if (entry.key.split(':').first == productId) {
            pkg = entry.value;
            break;
          }
        }
      }
      if (pkg == null) {
        return RevenueCatPurchaseOutcome(
          errorMessage: 'Plan "$productId" is not available in $storeName yet. Verify offerings in RevenueCat.',
        );
      }

      final purchaseResult = await Purchases.purchase(PurchaseParams.package(pkg));
      return RevenueCatPurchaseOutcome(
        success: true,
        customerInfo: purchaseResult.customerInfo,
      );
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return const RevenueCatPurchaseOutcome(cancelled: true);
      }
      return RevenueCatPurchaseOutcome(
        errorMessage: e.message ?? 'Purchase failed on $storeName.',
      );
    } catch (e) {
      return RevenueCatPurchaseOutcome(errorMessage: e.toString());
    }
  }

  Future<RevenueCatPurchaseOutcome> restorePurchases() async {
    if (!isConfigured) {
      return RevenueCatPurchaseOutcome(
        errorMessage: '$storeName billing is not configured in this build.',
      );
    }
    try {
      await ensureConfigured();
      final info = await Purchases.restorePurchases();
      final hasActive = info.entitlements.active.isNotEmpty;
      return RevenueCatPurchaseOutcome(
        success: hasActive,
        customerInfo: info,
        errorMessage: hasActive ? null : 'No active subscriptions found to restore.',
      );
    } on PlatformException catch (e) {
      return RevenueCatPurchaseOutcome(
        errorMessage: e.message ?? 'Could not restore purchases from $storeName.',
      );
    } catch (e) {
      return RevenueCatPurchaseOutcome(errorMessage: e.toString());
    }
  }
}
