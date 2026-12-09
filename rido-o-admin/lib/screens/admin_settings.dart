import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Admin settings form. Every field of [Settings] is editable here
/// and initialised from the live settings in [appState].
///
/// Notes the form itself calls out:
/// - Search radius and radar radius are two separate settings.
/// - Request expiry is 3 minutes (180s), not 10 minutes.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  late double _commissionPct;
  late bool _surgeEnabled;
  bool _busy = false;

  late final TextEditingController _minWalletBikeController;
  late final TextEditingController _minWalletCarController;
  late final TextEditingController _requestExpiryController;
  late final TextEditingController _offerExpiryController;
  late final TextEditingController _popupCountdownController;
  late final TextEditingController _searchRadiusController;
  late final TextEditingController _radarRadiusController;
  late final TextEditingController _womenOnlyWaitController;
  late final TextEditingController _offerFloorController;
  late final TextEditingController _minFareController;
  late final TextEditingController _surgeMultiplierController;
  late final TextEditingController _ratingThresholdController;
  late final TextEditingController _minRatingsController;
  late final TextEditingController _weeklyBonusTargetController;
  late final TextEditingController _weeklyBonusAmountController;
  late final TextEditingController _referralRewardController;
  late final TextEditingController _retentionController;
  late final TextEditingController _supportPhoneController;
  late final TextEditingController _supportWhatsappController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _bankTitleController;
  late final TextEditingController _bankNumberController;

  @override
  void initState() {
    super.initState();
    final s = appState.settings;
    _commissionPct = s.commissionPct.toDouble();
    _surgeEnabled = s.surgeEnabled;
    _minWalletBikeController =
        TextEditingController(text: '${s.minWalletBalanceBike}');
    _minWalletCarController =
        TextEditingController(text: '${s.minWalletBalanceCar}');
    _requestExpiryController =
        TextEditingController(text: '${s.requestExpirySec}');
    _offerExpiryController = TextEditingController(text: '${s.offerExpirySec}');
    _popupCountdownController =
        TextEditingController(text: '${s.popupCountdownSec}');
    _searchRadiusController =
        TextEditingController(text: '${s.searchRadiusKm}');
    _radarRadiusController = TextEditingController(text: '${s.radarRadiusKm}');
    _womenOnlyWaitController =
        TextEditingController(text: '${s.womenOnlyWaitSec}');
    _offerFloorController = TextEditingController(text: '${s.offerFloorPct}');
    _minFareController = TextEditingController(text: '${s.minFare}');
    _surgeMultiplierController =
        TextEditingController(text: '${s.surgeMultiplier}');
    _ratingThresholdController =
        TextEditingController(text: '${s.ratingThreshold}');
    _minRatingsController =
        TextEditingController(text: '${s.minRatingsBeforeSuspension}');
    _weeklyBonusTargetController =
        TextEditingController(text: '${s.weeklyBonusTarget}');
    _weeklyBonusAmountController =
        TextEditingController(text: '${s.weeklyBonusAmount}');
    _referralRewardController =
        TextEditingController(text: '${s.referralReward}');
    _retentionController =
        TextEditingController(text: '${s.rideHistoryRetentionDays}');
    _supportPhoneController = TextEditingController(text: s.supportPhone);
    _supportWhatsappController = TextEditingController(text: s.supportWhatsapp);
    _bankNameController = TextEditingController(text: s.bankName);
    _bankTitleController = TextEditingController(text: s.bankAccountTitle);
    _bankNumberController = TextEditingController(text: s.bankAccountNumber);
  }

  @override
  void dispose() {
    _minWalletBikeController.dispose();
    _minWalletCarController.dispose();
    _requestExpiryController.dispose();
    _offerExpiryController.dispose();
    _popupCountdownController.dispose();
    _searchRadiusController.dispose();
    _radarRadiusController.dispose();
    _womenOnlyWaitController.dispose();
    _offerFloorController.dispose();
    _minFareController.dispose();
    _surgeMultiplierController.dispose();
    _ratingThresholdController.dispose();
    _minRatingsController.dispose();
    _weeklyBonusTargetController.dispose();
    _weeklyBonusAmountController.dispose();
    _referralRewardController.dispose();
    _retentionController.dispose();
    _supportPhoneController.dispose();
    _supportWhatsappController.dispose();
    _bankNameController.dispose();
    _bankTitleController.dispose();
    _bankNumberController.dispose();
    super.dispose();
  }

  int _int(TextEditingController c, int fallback) =>
      int.tryParse(c.text.trim()) ?? fallback;

  double _double(TextEditingController c, double fallback) =>
      double.tryParse(c.text.trim()) ?? fallback;

  Future<void> _save() async {
    final adminId = appState.user?.uid;
    if (adminId == null) {
      showError(context, 'Admin session missing — please log in again.');
      return;
    }
    final s = appState.settings;
    final updated = s.copyWith(
      commissionPct: _commissionPct.round(),
      minWalletBalanceBike:
          _int(_minWalletBikeController, s.minWalletBalanceBike),
      minWalletBalanceCar: _int(_minWalletCarController, s.minWalletBalanceCar),
      requestExpirySec: _int(_requestExpiryController, s.requestExpirySec),
      offerExpirySec: _int(_offerExpiryController, s.offerExpirySec),
      popupCountdownSec: _int(_popupCountdownController, s.popupCountdownSec),
      searchRadiusKm: _double(_searchRadiusController, s.searchRadiusKm),
      radarRadiusKm: _double(_radarRadiusController, s.radarRadiusKm),
      womenOnlyWaitSec: _int(_womenOnlyWaitController, s.womenOnlyWaitSec),
      offerFloorPct: _int(_offerFloorController, s.offerFloorPct),
      minFare: _int(_minFareController, s.minFare),
      surgeEnabled: _surgeEnabled,
      surgeMultiplier: _double(_surgeMultiplierController, s.surgeMultiplier),
      ratingThreshold: _double(_ratingThresholdController, s.ratingThreshold),
      minRatingsBeforeSuspension:
          _int(_minRatingsController, s.minRatingsBeforeSuspension),
      weeklyBonusTarget:
          _int(_weeklyBonusTargetController, s.weeklyBonusTarget),
      weeklyBonusAmount:
          _int(_weeklyBonusAmountController, s.weeklyBonusAmount),
      referralReward: _int(_referralRewardController, s.referralReward),
      rideHistoryRetentionDays:
          _int(_retentionController, s.rideHistoryRetentionDays),
      supportPhone: _supportPhoneController.text.trim(),
      supportWhatsapp: _supportWhatsappController.text.trim(),
      bankName: _bankNameController.text.trim(),
      bankAccountTitle: _bankTitleController.text.trim(),
      bankAccountNumber: _bankNumberController.text.trim(),
    );
    setState(() => _busy = true);
    try {
      await appState.firebase.saveSettings(updated, adminId: adminId);
      await appState.refreshSettings();
      if (!mounted) return;
      showMessage(
        context,
        'Settings saved — they apply to new requests immediately.',
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _numberField(
    String label,
    TextEditingController controller, {
    String? helper,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, helperText: helper),
      ),
    );
  }

  Widget _textField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionHeader(
              title: 'Commission & wallet',
              subtitle:
                  'Commission is 20% by default — the driver keeps the rest.',
            ),
            Text(
              'Commission (%) — driver keeps the rest',
              style: AppText.label,
            ),
            Slider(
              value: _commissionPct,
              min: 0,
              max: 30,
              divisions: 30,
              label: '${_commissionPct.round()}%',
              activeColor: AppColors.yellow,
              onChanged: (value) => setState(() => _commissionPct = value),
            ),
            Text(
              'Commission ${_commissionPct.round()}% — driver keeps ${100 - _commissionPct.round()}%',
              style: AppText.subtitle,
            ),
            const SizedBox(height: 12),
            _numberField(
              'Minimum wallet balance — Bike / Scooty / Rickshaw (Rs)',
              _minWalletBikeController,
            ),
            _numberField(
              'Minimum wallet balance — Car (Rs)',
              _minWalletCarController,
            ),
            _numberField('Minimum fare (Rs)', _minFareController),
            const SectionHeader(title: 'Request timing'),
            _numberField(
              'Request expiry (seconds)',
              _requestExpiryController,
              helper: 'Request expiry is 3 minutes (180s), not 10 minutes.',
            ),
            _numberField(
              'Offer expiry (seconds)',
              _offerExpiryController,
            ),
            _numberField(
              'Pop-up countdown (seconds)',
              _popupCountdownController,
            ),
            _numberField(
              'Women-only wait (seconds)',
              _womenOnlyWaitController,
            ),
            const SectionHeader(title: 'Radius'),
            _numberField(
              'Search radius (km)',
              _searchRadiusController,
              helper: 'How far to look for nearby drivers.',
            ),
            _numberField(
              'Radar radius (km)',
              _radarRadiusController,
              helper:
                  'How far drivers see ride requests. Separate from search radius.',
            ),
            const SectionHeader(title: 'Offers & surge'),
            _numberField(
              'Offer floor (%)',
              _offerFloorController,
              helper: 'Lowest offer allowed, as % of the suggested fare.',
            ),
            SwitchListTile(
              title: const Text('Surge pricing', style: AppText.label),
              value: _surgeEnabled,
              onChanged: (value) => setState(() => _surgeEnabled = value),
            ),
            _numberField(
              'Surge multiplier',
              _surgeMultiplierController,
            ),
            const SectionHeader(title: 'Ratings & bonuses'),
            _numberField(
              'Rating threshold',
              _ratingThresholdController,
              helper: 'Drivers below this average can be suspended.',
            ),
            _numberField(
              'Minimum ratings before suspension',
              _minRatingsController,
            ),
            _numberField(
              'Weekly bonus target (rides)',
              _weeklyBonusTargetController,
            ),
            _numberField(
              'Weekly bonus amount (Rs)',
              _weeklyBonusAmountController,
            ),
            _numberField(
              'Referral reward (Rs)',
              _referralRewardController,
            ),
            _numberField(
              'Ride history retention (days)',
              _retentionController,
            ),
            const SectionHeader(title: 'Support & bank'),
            _textField('Support phone', _supportPhoneController),
            _textField('Support WhatsApp', _supportWhatsappController),
            _textField('Bank name', _bankNameController),
            _textField('Bank account title', _bankTitleController),
            _textField('Bank account number', _bankNumberController),
            const SizedBox(height: 8),
            YellowButton(
              label: _busy ? 'Saving…' : 'Save settings',
              onPressed: _busy ? null : _save,
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
