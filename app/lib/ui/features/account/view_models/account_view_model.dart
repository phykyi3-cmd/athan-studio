import 'package:flutter/foundation.dart';

import '../../../../data/repositories/studio_repository.dart';
import '../../../../domain/models/tts_models.dart';

class AccountViewModel extends ChangeNotifier {
  AccountViewModel({required StudioRepository repository}) : _repo = repository {
    _repo.addListener(_onRepoChanged);
  }

  final StudioRepository _repo;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  String? _feedback;
  String? get feedback => _feedback;
  bool _feedbackIsError = false;
  bool get feedbackIsError => _feedbackIsError;

  UserAccount get account => _repo.account;
  String get backendUrl => _repo.backendUrl;
  bool get isBackendConnected => _repo.isBackendConnected;
  Map<ApiProviderType, bool> get configuredKeys => _repo.configuredByokKeys;
  Map<ApiProviderType, String> get maskedKeys => _repo.maskedByokKeys;
  int get todayByokChars => _repo.todayByokChars;

  void _onRepoChanged() => notifyListeners();

  Future<void> saveAndTestKey(ApiProviderType provider, String rawKey, {bool testNow = false}) async {
    _isBusy = true;
    _feedback = null;
    notifyListeners();
    try {
      final clean = rawKey.trim();
      if (clean.isEmpty) {
        final existing = await _repo.readByokKey(provider);
        if (existing != null && existing.isNotEmpty) {
          _feedback = testNow
              ? await _repo.testByokKey(provider, existing)
              : '${provider.title} Key ကို သိမ်းဆည်းထားပြီးသား ဖြစ်ပါတယ်။';
          _feedbackIsError = false;
        } else {
          _feedback = '${provider.title} Key အရင်ထည့်ပေးပါ။';
          _feedbackIsError = true;
        }
        return;
      }

      await _repo.saveByokKey(provider, clean);
      if (testNow) {
        _feedback = await _repo.testByokKey(provider, clean);
      } else {
        _feedback = '${provider.title} Key ကို ဖုန်းထဲတွင် သိမ်းဆည်းပြီးပါပြီ။';
      }
      _feedbackIsError = false;
    } catch (e) {
      _feedback = e.toString().replaceFirst('Exception: ', '');
      _feedbackIsError = true;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> clearKey(ApiProviderType provider) async {
    await _repo.deleteByokKey(provider);
    _feedback = '${provider.title} Key ကို ဖုန်းထဲမှ ဖျက်လိုက်ပါပြီ။';
    _feedbackIsError = false;
    notifyListeners();
  }

  Future<void> redeemCode(String code) async {
    if (code.trim().isEmpty) {
      _feedback = 'KBZPay / WavePay Top-Up Code ထည့်ပေးပါ။';
      _feedbackIsError = true;
      notifyListeners();
      return;
    }
    _isBusy = true;
    _feedback = null;
    notifyListeners();
    try {
      _feedback = await _repo.redeemTopupCode(code);
      _feedbackIsError = false;
    } catch (e) {
      _feedback = e.toString().replaceFirst('Exception: ', '');
      _feedbackIsError = true;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> reconnectServer(String newUrl) async {
    _isBusy = true;
    _feedback = null;
    notifyListeners();
    final ok = await _repo.connectBackend(customUrl: newUrl);
    _feedback = ok
        ? 'Pro Backend Server နှင့် အောင်မြင်စွာ ချိတ်ဆက်ပြီးပါပြီ!'
        : 'Server နှင့် မချိတ်ဆက်နိုင်ပါ ($newUrl) — Backend စက်ဖွင့်ထားခြင်း ရှိ/မရှိ စစ်ပါ။';
    _feedbackIsError = !ok;
    _isBusy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoChanged);
    super.dispose();
  }
}
