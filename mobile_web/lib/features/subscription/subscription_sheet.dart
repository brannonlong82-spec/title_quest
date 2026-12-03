import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'legal_policies_dialog.dart';

/// Flip to `false` when the beta testing window closes to hide the Beta Tester tier.
const bool kEnableBetaTier = true;

class SubscriptionSheet extends StatefulWidget {
  final TitleQuestApi? api;
  final String currentTier;
  final int currentDogCount;
  final Future<void> Function(String newTier) onSelectTier;

  const SubscriptionSheet({
    super.key,
    this.api,
    required this.currentTier,
    required this.currentDogCount,
    required this.onSelectTier,
  });

  @override
  State<SubscriptionSheet> createState() => _SubscriptionSheetState();
}

class _SubscriptionSheetState extends State<SubscriptionSheet> {
  late String _selectedTier;
  String _billingCycle = 'annual';
  bool _saving = false;
  JsonObj? _billingState;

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

  Future<void> _openPaymentAndTrialCheckout() async {
    final cardNumCtrl = TextEditingController();
    final expCtrl = TextEditingController();
    final cvcCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final priceText = _priceForSelected();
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
            title: Text('Start 30-Day Free Trial — ${_selectedTier.toUpperCase()}'),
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
                          const Text(
                            r'Due Today: $0.00 (30-Day Free Trial)',
                            style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF065F46)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Then $priceText starting $renewalDate, auto-renewing each billing period until canceled.',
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
                              const Icon(Icons.info_outline, size: 16, color: Color(0xFF1E3A8A)),
                              const SizedBox(width: 6),
                              const Expanded(
                                child: Text(
                                  'Your Right to Cancel & How to Cancel',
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
                            '• Cancel anytime before $renewalDate and you will NOT be charged.\n'
                            '• How to cancel in 2 taps: Open Title Quest -> tap your Plan Badge on My Team -> tap "Cancel Anytime" (or cancel via iPhone Settings / Google Play Subscriptions).',
                            style: const TextStyle(fontSize: 11.5, color: Colors.blueGrey, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Cardholder Name',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: cardNumCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 19,
                      decoration: const InputDecoration(
                        labelText: 'Card Number',
                        hintText: '4242 •••• •••• 4242',
                        prefixIcon: Icon(Icons.credit_card),
                        border: OutlineInputBorder(),
                        isDense: true,
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: expCtrl,
                            decoration: const InputDecoration(
                              labelText: 'MM/YY',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: cvcCtrl,
                            obscureText: true,
                            maxLength: 4,
                            decoration: const InputDecoration(
                              labelText: 'CVC',
                              border: OutlineInputBorder(),
                              isDense: true,
                              counterText: '',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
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
                          InkWell(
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
                        'I authorize Title Quest to charge my payment method $priceText automatically starting $renewalDate (after my 30-day free trial) and on a recurring basis until I cancel.',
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
                label: const Text('Agree & Start 30-Day Free Trial'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    setState(() => _saving = true);
    try {
      final digits = cardNumCtrl.text.replaceAll(RegExp(r'\D'), '');
      final last4 = digits.length >= 4 ? digits.substring(digits.length - 4) : '4242';
      if (widget.api != null) {
        final updatedBilling = await widget.api!.startAutoRenewTrial(
          tier: _selectedTier,
          billingCycle: _selectedTier == 'basic' ? 'annual' : _billingCycle,
          cardLast4: last4,
          agreedToTerms: agreedToTerms,
          agreedToAutoRenew: agreedToAutoRenew,
        );
        if (mounted) setState(() => _billingState = updatedBilling);
      }
      await widget.onSelectTier(_selectedTier);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Trial active! Auto-renews at $priceText on $renewalDate unless canceled anytime.',
            ),
          ),
        );
        Navigator.of(context, rootNavigator: true).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Subscription error: $e')),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auto-renewal canceled. Full access remains active until $endStr.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCanceled = _billingState?['cancel_at_period_end'] == true;
    final last4 = (_billingState?['payment_method_last4'] ?? '').toString();
    final periodEnd = _formatDate((_billingState?['current_period_end'] ?? '').toString());
    final isBetaSelected = _selectedTier == 'beta';
    final isCurrentlyBeta = widget.currentTier.toLowerCase().trim() == 'beta';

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
                    'Title Quest Membership',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
                  ),
                ],
              ),
              const Text(
                '100% Ad-Free • Choose Beta Tester Access or a 30-Day Free Trial',
                style: TextStyle(fontSize: 13, color: Colors.blueGrey, fontWeight: FontWeight.w600),
              ),
              if (last4.isNotEmpty && !isCurrentlyBeta) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isCanceled ? Colors.amber.shade50 : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isCanceled ? Colors.amber.shade400 : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            isCanceled
                                ? 'AUTO-RENEW CANCELED'
                                : 'AUTO-RENEW ACTIVE (Card •••• $last4)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: isCanceled ? Colors.amber.shade900 : const Color(0xFF065F46),
                            ),
                          ),
                          if (!isCanceled)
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
                      Text(
                        isCanceled
                            ? 'You will not be charged. Access remains active until $periodEnd.'
                            : 'Next scheduled charge (${_billingState?['price_label'] ?? _priceForSelected()}): $periodEnd',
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
                price: r'$9.99 / year',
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
                price: _billingCycle == 'monthly' ? r'$4.99 / month' : r'$49.99 / year',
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
                price: _billingCycle == 'monthly' ? r'$8.99 / month' : r'$79.99 / year',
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
                child: FilledButton.icon(
                  style: isBetaSelected
                      ? FilledButton.styleFrom(backgroundColor: Colors.deepPurple.shade700)
                      : null,
                  onPressed: _saving
                      ? null
                      : (isBetaSelected
                          ? (isCurrentlyBeta ? null : _activateBetaWithoutPayment)
                          : _openPaymentAndTrialCheckout),
                  icon: Icon(isBetaSelected ? Icons.science_outlined : Icons.credit_card),
                  label: Text(
                    isBetaSelected
                        ? (isCurrentlyBeta
                            ? 'Beta All-Access Active'
                            : 'Activate Free Beta All-Access (No Card Needed)')
                        : 'Continue to 30-Day Free Trial (${_priceForSelected()} after)',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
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