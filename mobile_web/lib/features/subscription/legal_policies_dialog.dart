import 'package:flutter/material.dart';

class LegalPoliciesDialog extends StatelessWidget {
  final int initialTab;

  const LegalPoliciesDialog({super.key, this.initialTab = 0});

  static Future<void> show(BuildContext context, {int initialTab = 0}) {
    return showDialog<void>(
      context: context,
      builder: (_) => LegalPoliciesDialog(initialTab: initialTab),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Terms, Auto-Renewal & Cancellation',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const TabBar(
              labelColor: Color(0xFF1E3A8A),
              tabs: [
                Tab(text: 'Auto-Renew & Cancel'),
                Tab(text: 'Terms of Service'),
              ],
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          height: 360,
          child: const TabBarView(
            children: [
              SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AUTO-RENEWAL & 30-DAY FREE TRIAL POLICY',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                    SizedBox(height: 8),
                    Text(
                      r'1. Free Trial & Recurring Billing: Your membership begins with a 30-day free trial ($0.00 charged today). Unless you cancel before the end of your 30-day trial, your payment method on file will be automatically charged the recurring subscription rate you selected (Basic $9.99/year; Silver $4.99/month or $49.99/year; Gold $8.99/month or $79.99/year, plus applicable taxes). Subscriptions automatically renew at the end of each billing cycle until canceled.'
                      '\n\n'
                      r'2. Your Right to Cancel Anytime: You have the right to cancel your trial or subscription at any time, for any reason, with zero cancellation penalties. If you cancel during your 30-day free trial (at least 24 hours before the trial ends), you will NOT be charged. If you cancel during a paid billing period, auto-renewal stops immediately and you retain full access through the end of your current paid period.'
                      '\n\n'
                      r'3. How to Cancel (3 Easy Ways):'
                      '\n'
                      r'• Inside Title Quest (Web & App): Tap your Plan Badge on the My Team screen -> tap "Cancel Anytime" -> tap "Confirm Cancellation".'
                      '\n'
                      r'• Apple iOS (if subscribed via App Store): Open iPhone Settings -> tap your Apple ID name -> Subscriptions -> Title Quest -> Cancel Subscription.'
                      '\n'
                      r'• Android (if subscribed via Google Play): Open Google Play Store -> tap your Profile icon -> Payments & subscriptions -> Subscriptions -> Title Quest -> Cancel subscription.',
                      style: TextStyle(fontSize: 12, height: 1.45),
                    ),
                  ],
                ),
              ),
              SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TITLE QUEST TERMS OF SERVICE (Version 2026-12-03)',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                    ),
                    SizedBox(height: 8),
                    Text(
                      r'1. Operator & Ownership: Title Quest is owned and operated by L7 Creative Industries ("L7"). All software, rule engines, designs, and trademarks are the property of L7 Creative Industries.'
                      '\n\n'
                      r'2. Independent Application Disclaimer: Title Quest is an independent companion tool and is NOT affiliated with, endorsed by, or sponsored by the American Kennel Club (AKC), Orthopedic Foundation for Animals (OFA), United Kennel Club (UKC), Australian Shepherd Club of America (ASCA), or K9-Data. Exhibitors remain responsible for verifying official points, legs, and entry rules with each sanctioning organization.'
                      '\n\n'
                      r'3. Veterinary & Breeder Records Disclaimer: Health, vaccine, progesterone, and heat-cycle projections in Title Quest are informational record-keeping estimates only and do not constitute veterinary medical advice.'
                      '\n\n'
                      r'4. User Content & Data: You retain ownership of all dog profiles, show logs, pedigrees, photos, and health records you upload or import. You authorize Title Quest to store and process those records solely to provide the service to you and your invited co-owners/handlers.'
                      '\n\n'
                      r'5. Account Termination & Refunds: You may cancel auto-renewal at any time as outlined in the Auto-Renewal Policy. Except where required by applicable law, partial-period subscription fees after a trial has converted are non-refundable, though full service continues until the end of the billing cycle.',
                      style: TextStyle(fontSize: 12, height: 1.45),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done Reading'),
          ),
        ],
      ),
    );
  }
}