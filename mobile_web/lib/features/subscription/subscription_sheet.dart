import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api_client.dart';
import '../../core/services/revenuecat_service.dart';
import 'legal_policies_dialog.dart';

/// Flip to `false` when the beta testing window closes to hide the Beta Tester tier.
const bool kEnableBetaTier = true;

class SubscriptionSheet extends StatefulWidget {
  final TitleQuestApi? api;
  final String currentTier;
  final int currentDogCount;
  final Future<void> Function(String newTier) onSelectTier;
  final Future<void> Function()? onRefreshUser;

  const SubscriptionSheet({
    super.key,
    this.api,
    required this.currentTier,
    required this.currentDogCount,
    required this.onSelectTier,
    this.onRefreshUser,
  });

  @override
  State<SubscriptionSheet> createState() => _SubscriptionSheetState();
}

class _SubscriptionSheetState extends State<SubscriptionSheet> {
  late String _selectedTier;
  String _billingCycle = 'annual';
  bool _saving = false;
  JsonObj? _billingState;
  Map<String, Package> _storePackages = {};

  String _normalizeTier(String raw) {
    final t = raw.toLowerCase().trim();
    if (t == 'beta' && kEnableBetaTier) return 'beta';
    if (t == 'free' || t == 'trial' || t.isEmpty) return kEnableBetaTier ? 'beta' : 'silver';
    return t;
  }

  @override
  void initState() {
    super.initState();
    _selectedTier = _normalizeTier(widget.currentTier);
    _loadBillingState();
    _loadStoreOfferings();
  }

  Future<void> _loadStoreOfferings() async {
    if (!RevenueCatService.instance.isConfigured) return;
    try {
      final pkgs = await RevenueCatService.instance.fetchPackagesByProductId();
      if (mounted) setState(() => _storePackages = pkgs);
    } catch (e) {
      debugPrint('Could not load store offerings: $e');
    }
  }

  String _displayPrice(String tier, String cycle, String fallback) {
    if (!kIsWeb && _storePackages.isNotEmpty) {
      final pid = RevenueCatService.productIdForPlan(tier, cycle);
      Package? pkg = _storePackages[pid];
      if (pkg == null) {
        for (final entry in _storePackages.entries) {
          if (entry.key.split(':').first == pid) {
            pkg = entry.value;
            break;
          }
        }
      }
      if (pkg != null) {
        final suffix = cycle == 'monthly' ? ' / month' : ' / year';
        return '${pkg.storeProduct.priceString}$suffix';
      }
    }
    return fallback;
  }

  Future<void> _loadBillingState() async {
    if (widget.api == null) return;
    try {
      final status = await widget.api!.fetchBillingStatus();
      if (mounted) {
        setState(() {
          _billingState = status;
          final savedCycle = (status['billing_cycle'] ?? '').toString();
          if (savedCycle == 'monthly' || savedCycle == 'annual') {
            _billingCycle = savedCycle;
          }
        });
      }
    } catch (_) {}
  }

  String _currentWebReturnUrl() {
    if (!kIsWeb) return '';
    return '${Uri.base.origin}${Uri.base.path}';
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return 'in 30 days';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  String _priceForSelected() {
    switch (_selectedTier) {
      case 'beta':
        return r'$0 (Beta Period)';
      case 'basic':
        return r'$9.99 / year';
      case 'silver':
        return _billingCycle == 'monthly' ? r'$4.99 / month' : r'$49.99 / year';
      case 'gold':
        return _billingCycle == 'monthly' ? r'$8.99 / month' : r'$79.99 / year';
      default:
        return r'$49.99 / year';
    }
  }

  bool get _isStripeConfigured => _billingState?['stripe_configured'] != false;
  bool get _hasStripeCustomer => _billingState?['has_stripe_customer'] == true;
  bool get _hasActiveSubscription => _billingState?['has_active_subscription'] == true;
  bool get _trialEligible => _billingState?['trial_eligible'] != false;
  String get _billingProvider => (_billingState?['billing_provider'] ?? 'stripe').toString().toLowerCase();
  bool get _isStoreManaged => _billingProvider == 'google_play' || _billingProvider == 'apple_app_store';

  String get _mobileStoreName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'Apple App Store' : 'Google Play';

  Future<void> _activateBetaWithoutPayment() async {
    setState(() => _saving = true);
    try {
      await widget.onSelectTier('beta');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Beta Tester All-Access activated! No payment info required.'),
          ),
        );
        Navigator.of(context, rootNavigator: true).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not activate Beta tier: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openStripeCheckoutConsent() async {
    if (!kIsWeb) return;
    if (widget.api == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Billing API is unavailable.')),
      );
      return;
    }

    final priceText = _priceForSelected();
    final eligibleForTrial = _trialEligible;
    final renewalDate = _formatDate(DateTime.now().add(const Duration(days: 30)).toIso8601String());

    bool agreedToTerms = false;
    bool agreedToAutoRenew = false;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final canSubmit = agreedToTerms && agreedToAutoRenew;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              eligibleForTrial
                  ? 'Start 30-Day Free Trial — ${_selectedTier.toUpperCase()}'
                  : 'Subscribe to ${_selectedTier.toUpperCase()}',
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFA7F3D0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            eligibleForTrial
                                ? r'Due Today: $0.00 (30-Day Free Trial)'
                                : 'Plan Total: $priceText',
                            style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            eligibleForTrial
                                ? 'Then $priceText starting $renewalDate, auto-renewing each billing period until canceled.'
                                : 'Auto-renews each billing period until canceled.',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF065F46)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_user_outlined, size: 16, color: Color(0xFF1E3A8A)),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Secure Checkout via Stripe',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF1E3A8A)),
                                ),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(50, 22),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => LegalPoliciesDialog.show(ctx, initialTab: 0),
                                child: const Text('Full Policy', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            eligibleForTrial
                                ? '• You will enter your payment method safely on Stripe\'s encrypted checkout page — K9 Atlas never sees or stores your card number.\n'
                                  '• Cancel anytime before $renewalDate and you will NOT be charged.\n'
                                  '• Cancel in 2 taps via Plan Badge -> "Cancel Anytime" or "Manage Billing".'
                                : '• You will enter your payment method safely on Stripe\'s encrypted checkout page — K9 Atlas never sees or stores your card number.\n'
                                  '• Cancel anytime via Plan Badge -> "Cancel Anytime" or "Manage Billing".',
                            style: const TextStyle(fontSize: 11.5, color: Colors.blueGrey, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      value: agreedToTerms,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (val) => setDialogState(() => agreedToTerms = val ?? false),
                      title: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('I have read and agree to the ', style: TextStyle(fontSize: 12)),
                          GestureDetector(
                            onTap: () => LegalPoliciesDialog.show(ctx, initialTab: 1),
                            child: const Text(
                              'Terms of Service & Privacy Notice',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF1E3A8A),
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                          const Text(' (required).', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                    CheckboxListTile(
                      value: agreedToAutoRenew,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (val) => setDialogState(() => agreedToAutoRenew = val ?? false),
                      title: Text(
                        eligibleForTrial
                            ? 'I authorize K9 Atlas to charge my payment method $priceText automatically starting $renewalDate (after my 30-day free trial) and on a recurring basis until I cancel.'
                            : 'I authorize K9 Atlas to charge my payment method $priceText on a recurring basis until I cancel.',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: canSubmit ? () => Navigator.pop(ctx, true) : null,
                icon: const Icon(Icons.lock_outline, size: 16),
                label: const Text('Continue to Stripe Checkout'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    setState(() => _saving = true);
    try {
      final session = await widget.api!.createStripeCheckoutSession(
        tier: _selectedTier,
        billingCycle: _selectedTier == 'basic' ? 'annual' : _billingCycle,
        agreedToTerms: agreedToTerms,
        agreedToAutoRenew: agreedToAutoRenew,
        returnUrl: _currentWebReturnUrl(),
      );
      final checkoutUrl = (session['url'] ?? '').toString();
      if (checkoutUrl.isEmpty) {
        throw Exception('Stripe checkout URL was not returned.');
      }
      final launched = await launchUrl(
        Uri.parse(checkoutUrl),
        webOnlyWindowName: '_self',
      );
      if (!launched) {
        throw Exception('Could not open Stripe Checkout.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Checkout error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openStripeBillingPortal() async {
    if (!kIsWeb || widget.api == null) return;
    setState(() => _saving = true);
    try {
      final portal = await widget.api!.createStripePortalSession(
        returnUrl: _currentWebReturnUrl(),
      );
      final url = (portal['url'] ?? '').toString();
      if (url.isEmpty) {
        throw Exception('Stripe billing portal URL was not returned.');
      }
      final launched = await launchUrl(
        Uri.parse(url),
        webOnlyWindowName: '_self',
      );
      if (!launched) {
        throw Exception('Could not open Stripe Billing Portal.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open billing portal: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmCancelSubscription() async {
    final endStr = _formatDate((_billingState?['current_period_end'] ?? '').toString());
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Auto-Renewal?'),
        content: Text(
          'Your subscription will not renew and you will not be charged again. You will keep full access to your plan through $endStr.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Subscription'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );

    if (sure != true || widget.api == null) return;
    setState(() => _saving = true);
    try {
      final updated = await widget.api!.cancelAutoRenewSubscription();
      if (mounted) {
        setState(() => _billingState = updated);
        if (widget.onRefreshUser != null) await widget.onRefreshUser!();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Auto-renewal canceled. Full access remains active until $endStr.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not cancel subscription: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resumeSubscription() async {
    if (widget.api == null) return;
    setState(() => _saving = true);
    try {
      final updated = await widget.api!.resumeAutoRenewSubscription();
      if (mounted) {
        setState(() => _billingState = updated);
        if (widget.onRefreshUser != null) await widget.onRefreshUser!();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Auto-renewal resumed!')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not resume subscription: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startMobileStorePurchase() async {
    final productId = RevenueCatService.productIdForPlan(
      _selectedTier,
      _selectedTier == 'basic' ? 'annual' : _billingCycle,
    );
    if (productId.isEmpty) return;

    setState(() => _saving = true);
    try {
      final outcome = await RevenueCatService.instance.purchaseProduct(productId);
      if (outcome.cancelled) return;
      if (!outcome.success) {
        if (mounted && outcome.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(outcome.errorMessage!)),
          );
        }
        return;
      }

      if (widget.api != null) {
        final synced = await widget.api!.syncRevenueCatSubscription();
        if (mounted) setState(() => _billingState = synced);
      }
      if (widget.onRefreshUser != null) await widget.onRefreshUser!();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${_selectedTier.toUpperCase()} subscription activated via ${RevenueCatService.instance.storeName}!',
            ),
          ),
        );
        Navigator.of(context, rootNavigator: true).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Purchase completed; syncing access shortly ($e)')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _restoreMobilePurchases() async {
    setState(() => _saving = true);
    try {
      final outcome = await RevenueCatService.instance.restorePurchases();
      if (outcome.success) {
        if (widget.api != null) {
          final synced = await widget.api!.syncRevenueCatSubscription();
          if (mounted) setState(() => _billingState = synced);
        }
        if (widget.onRefreshUser != null) await widget.onRefreshUser!();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Purchases restored!')),
          );
        }
      } else if (mounted && outcome.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome.errorMessage!)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openMobileStoreManagement() async {
    final uri = Uri.parse(RevenueCatService.instance.manageSubscriptionsUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildPrimaryActionButton() {
    final isBetaSelected = _selectedTier == 'beta';
    final isCurrentlyBeta = widget.currentTier.toLowerCase().trim() == 'beta';

    if (isBetaSelected) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: Colors.deepPurple.shade700),
        onPressed: _saving || isCurrentlyBeta ? null : _activateBetaWithoutPayment,
        icon: const Icon(Icons.science_outlined),
        label: Text(
          isCurrentlyBeta
              ? 'Beta All-Access Active'
              : 'Activate Free Beta All-Access (No Card Needed)',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      );
    }

    // Mobile builds strictly use Google Play Billing / Apple App Store via RevenueCat (never Stripe).
    if (!kIsWeb) {
      if (_hasActiveSubscription && !_isStoreManaged) {
        return OutlinedButton.icon(
          onPressed: null,
          icon: const Icon(Icons.language),
          label: const Text(
            'Active Web Subscription (Manage on Web)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        );
      }
      if (_hasActiveSubscription && _isStoreManaged) {
        return FilledButton.icon(
          onPressed: _saving ? null : _openMobileStoreManagement,
          icon: const Icon(Icons.manage_accounts_outlined),
          label: Text(
            'Manage Subscription on $_mobileStoreName',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        );
      }
      final rcConfigured = RevenueCatService.instance.isConfigured;
      return FilledButton.icon(
        onPressed: _saving || !rcConfigured ? null : _startMobileStorePurchase,
        icon: const Icon(Icons.storefront_outlined),
        label: Text(
          rcConfigured
              ? 'Continue with $_mobileStoreName (${_displayPrice(_selectedTier, _selectedTier == 'basic' ? 'annual' : _billingCycle, _priceForSelected())})'
              : '$_mobileStoreName Billing Not Configured',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      );
    }

    if (_isStoreManaged && _hasActiveSubscription) {
      final storeLabel = _billingProvider == 'apple_app_store' ? 'Apple App Store' : 'Google Play';
      return OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.phone_iphone),
        label: Text(
          'Managed via $storeLabel Subscriptions',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
      );
    }

    if (_hasActiveSubscription && !_isStoreManaged) {
      return FilledButton.icon(
        onPressed: _saving ? null : _openStripeBillingPortal,
        icon: const Icon(Icons.manage_accounts_outlined),
        label: const Text(
          'Manage Plan in Stripe Billing Portal',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      );
    }

    return FilledButton.icon(
      onPressed: _saving || !_isStripeConfigured ? null : _openStripeCheckoutConsent,
      icon: const Icon(Icons.lock_outline),
      label: Text(
        !_isStripeConfigured
            ? 'Stripe Checkout Not Configured Yet'
            : (_trialEligible
                ? 'Start 30-Day Free Trial with Stripe (${_priceForSelected()} after)'
                : 'Continue to Stripe Checkout (${_priceForSelected()})'),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCanceled = _billingState?['cancel_at_period_end'] == true;
    final subStatus = (_billingState?['subscription_status'] ?? '').toString().toLowerCase();
    final last4 = (_billingState?['payment_method_last4'] ?? '').toString();
    final brand = (_billingState?['payment_method_brand'] ?? '').toString();
    final periodEnd = _formatDate((_billingState?['current_period_end'] ?? '').toString());
    final isCurrentlyBeta = widget.currentTier.toLowerCase().trim() == 'beta';
    final cardDisplay = last4.isNotEmpty
        ? (brand.isNotEmpty ? '$brand •••• $last4' : 'Card •••• $last4')
        : 'Stripe';

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'K9 Atlas Membership',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
                  ),
                ],
              ),
              Text(
                kIsWeb
                    ? '100% Ad-Free • Secure Web Billing via Stripe'
                    : '100% Ad-Free • Mobile Subscriptions via $_mobileStoreName',
                style: const TextStyle(fontSize: 13, color: Colors.blueGrey, fontWeight: FontWeight.w600),
              ),
              if (kIsWeb && !_isStripeConfigured && _billingState != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.orange.shade300),
                  ),
                  child: const Text(
                    'Stripe test keys are not configured on the backend yet. Add STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, and STRIPE_PRICE_* variables to enable checkout.',
                    style: TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                ),
              ],
              if ((_hasActiveSubscription || subStatus == 'past_due') && !isCurrentlyBeta) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isCanceled
                        ? Colors.amber.shade50
                        : (subStatus == 'past_due' ? Colors.red.shade50 : const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isCanceled
                          ? Colors.amber.shade400
                          : (subStatus == 'past_due' ? Colors.red.shade300 : const Color(0xFFCBD5E1)),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            _isStoreManaged
                                ? 'ACTIVE VIA ${_billingProvider == 'apple_app_store' ? 'APP STORE' : 'GOOGLE PLAY'}'
                                : (subStatus == 'past_due'
                                    ? 'PAYMENT PAST DUE ($cardDisplay)'
                                    : (isCanceled
                                        ? 'AUTO-RENEW CANCELED'
                                        : '${subStatus == 'trialing' ? 'TRIALING' : 'AUTO-RENEW ACTIVE'} ($cardDisplay)')),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: isCanceled
                                  ? Colors.amber.shade900
                                  : (subStatus == 'past_due' ? Colors.red.shade900 : const Color(0xFF065F46)),
                            ),
                          ),
                          if (kIsWeb && !_isStoreManaged)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_hasStripeCustomer)
                                  TextButton(
                                    onPressed: _saving ? null : _openStripeBillingPortal,
                                    child: const Text(
                                      'Manage Billing',
                                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                    ),
                                  ),
                                if (isCanceled)
                                  TextButton(
                                    onPressed: _saving ? null : _resumeSubscription,
                                    child: const Text(
                                      'Resume',
                                      style: TextStyle(
                                        color: Color(0xFF065F46),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  )
                                else
                                  TextButton(
                                    onPressed: _saving ? null : _confirmCancelSubscription,
                                    child: Text(
                                      'Cancel Anytime',
                                      style: TextStyle(
                                        color: Colors.red.shade700,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                      Text(
                        _isStoreManaged
                            ? 'Manage or cancel this subscription in your mobile app store settings.'
                            : (isCanceled
                                ? 'You will not be charged again. Access remains active until $periodEnd.'
                                : 'Next scheduled charge (${_billingState?['price_label'] ?? _priceForSelected()}): $periodEnd'),
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
              ],
              if (kEnableBetaTier) ...[
                const SizedBox(height: 14),
                _buildTierCard(
                  tierKey: 'beta',
                  title: 'Beta Tester (All-Access Pass)',
                  price: r'$0 / Free',
                  subPrice: 'No payment card required • Temporary testing tier',
                  badge: 'EARLY TESTER • EVERYTHING UNLOCKED',
                  accentColor: Colors.deepPurple.shade700,
                  isCurrent: isCurrentlyBeta,
                  features: const [
                    'Full Gold-level access: Unlimited Dogs (5+) & Unlimited OCR scans',
                    'Health & OFA Vault, Heat & Ovulation Tracker & Registry Importer',
                    'Show Day Ring-Conflict Planner, Auto-Fill Entry PDFs & Breeder CRM',
                    'Requires NO credit card or billing info (removed after beta concludes)',
                  ],
                ),
              ],
              const SizedBox(height: 14),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'annual', label: Text('Annual (Save up to 26%)')),
                  ButtonSegment(value: 'monthly', label: Text('Monthly Billing')),
                ],
                selected: {_billingCycle},
                onSelectionChanged: (s) => setState(() => _billingCycle = s.first),
              ),
              const SizedBox(height: 14),
              _buildTierCard(
                tierKey: 'basic',
                title: 'Basic Handler',
                price: _displayPrice('basic', 'annual', r'$9.99 / year'),
                subPrice: 'After 30-day free trial (Annual only)',
                badge: '1 DOG • 100% AD-FREE',
                accentColor: Colors.blueGrey.shade700,
                isCurrent: widget.currentTier.toLowerCase().trim() == 'basic',
                features: const [
                  '1 Dog on roster + Unlimited active title goals',
                  'Full pre-programmed AKC rules (25+ titles & Div 1–7 points)',
                  '5 OCR scans / month + up to 10 photo uploads / month',
                ],
              ),
              const SizedBox(height: 12),
              _buildTierCard(
                tierKey: 'silver',
                title: 'Silver Competitor',
                price: _displayPrice(
                  'silver',
                  _billingCycle,
                  _billingCycle == 'monthly' ? r'$4.99 / month' : r'$49.99 / year',
                ),
                subPrice: _billingCycle == 'monthly'
                    ? 'After 30-day free trial'
                    : r'After 30-day free trial (Save $10/yr)',
                badge: 'UP TO 4 DOGS • MOST POPULAR',
                accentColor: const Color(0xFF1E3A8A),
                isCurrent: widget.currentTier.toLowerCase().trim() == 'silver',
                features: const [
                  'Up to 4 Dogs + Owner + 2 Co-Owners or Trainers',
                  'Health & OFA Record Keeper + Heat & Ovulation Tracker',
                  'One-Click Auto-Fill AKC Entry PDFs + 20 OCR scans / month',
                  'Watermark-free Brag Cards + Smart Trial & Unseen Judge Alerts',
                ],
              ),
              const SizedBox(height: 12),
              _buildTierCard(
                tierKey: 'gold',
                title: 'Gold Kennel & Pro',
                price: _displayPrice(
                  'gold',
                  _billingCycle,
                  _billingCycle == 'monthly' ? r'$8.99 / month' : r'$79.99 / year',
                ),
                subPrice: _billingCycle == 'monthly'
                    ? 'After 30-day free trial'
                    : r'After 30-day free trial (Save $28/yr)',
                badge: 'UNLIMITED DOGS (5+)',
                accentColor: Colors.amber.shade800,
                isCurrent: widget.currentTier.toLowerCase().trim() == 'gold',
                features: const [
                  'Unlimited Dogs (5+) & Unlimited Co-Owners, Trainers & Handlers',
                  'Unlimited OCR scans, photos, certificates & run videos',
                  'Full Multi-Dog Ring-Conflict Detector + Expense Split Reports',
                  'Breeder & Litter Rollups + Puppy Buyer Birthday/Holiday CRM',
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 52,
                child: _buildPrimaryActionButton(),
              ),
              if (!kIsWeb && RevenueCatService.instance.isConfigured) ...[
                const SizedBox(height: 6),
                Center(
                  child: TextButton.icon(
                    onPressed: _saving ? null : _restoreMobilePurchases,
                    icon: const Icon(Icons.restore, size: 16),
                    label: const Text(
                      'Restore Purchases',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
              if (!kIsWeb && !RevenueCatService.instance.isConfigured) ...[
                const SizedBox(height: 8),
                Text(
                  'Build with --dart-define=${defaultTargetPlatform == TargetPlatform.iOS ? 'REVENUECAT_APPLE_API_KEY=appl_...' : 'REVENUECAT_GOOGLE_API_KEY=goog_...'} to enable $_mobileStoreName checkout.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => LegalPoliciesDialog.show(context, initialTab: 1),
                    child: const Text('Terms of Service', style: TextStyle(fontSize: 12)),
                  ),
                  const Text('•', style: TextStyle(color: Colors.blueGrey)),
                  TextButton(
                    onPressed: () => LegalPoliciesDialog.show(context, initialTab: 0),
                    child: const Text('Auto-Renew & How to Cancel', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTierCard({
    required String tierKey,
    required String title,
    required String price,
    required String subPrice,
    required String badge,
    required Color accentColor,
    required bool isCurrent,
    required List<String> features,
  }) {
    final isSelected = _selectedTier == tierKey;

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => _selectedTier = tierKey),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? accentColor.withValues(alpha: 0.06) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? accentColor : const Color(0xFFCBD5E1),
            width: isSelected ? 2.2 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: accentColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(price, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: accentColor)),
                    Text(subPrice, style: const TextStyle(fontSize: 10, color: Colors.blueGrey)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: accentColor),
                  ),
                ),
                if (isCurrent) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'ACTIVE',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.green.shade900),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            ...features.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.check, size: 15, color: accentColor),
                    const SizedBox(width: 6),
                    Expanded(child: Text(f, style: const TextStyle(fontSize: 12))),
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
