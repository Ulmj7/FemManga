import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../domain/account_profile.dart';
import '../domain/account_repository.dart';

class AccountController extends ChangeNotifier {
  AccountController(this.repository, {this.onAccessChanged});
  final AccountRepository repository;
  final VoidCallback? onAccessChanged;
  String? userId, error;
  AccountProfile? data;
  int _epoch = 0, _writes = 0, _pending = 0;
  Future<void> _queue = Future.value();
  Future<void>? _load;
  bool loading = false, _disposed = false;
  bool get isMock => repository.isMock;
  bool get busy => _pending > 0;
  int get epoch => _epoch;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _check(int epoch, String owner) {
    if (_disposed || _epoch != epoch || userId != owner) {
      throw const ApiFailure(
        'Нэвтрэх төлөв өөрчлөгдсөн. Дахин оролдоно уу.',
        statusCode: 401,
      );
    }
  }

  void bind(String? owner) {
    _epoch++;
    _writes++;
    userId = owner;
    data = null;
    error = null;
    _pending = 0;
    loading = false;
    _load = null;
    _queue = Future.value();
    _notify();
  }

  Future<void> load() {
    if (userId == null) return Future.value();
    return _load ??= _read();
  }

  Future<void> _read() async {
    final owner = userId!, epoch = _epoch, writes = _writes;
    loading = true;
    error = null;
    _notify();
    try {
      final next = await repository.fetchProfile();
      _check(epoch, owner);
      if (next.identity.id != owner) {
        throw const FormatException('Profile identity mismatch');
      }
      if (writes != _writes) return;
      _replace(next);
    } catch (e) {
      if (!_disposed && epoch == _epoch) error = ApiFailure.from(e).message;
    } finally {
      if (!_disposed && epoch == _epoch) {
        loading = false;
        _load = null;
        _notify();
      }
    }
  }

  void _replace(AccountProfile next) {
    final previous = data;
    data = next;
    if (previous != null &&
        (previous.ageConfirmedAt != next.ageConfirmedAt ||
            previous.adultApproved != next.adultApproved ||
            previous.premiumUntil != next.premiumUntil)) {
      onAccessChanged?.call();
    }
  }

  Future<T> _mutate<T>(Future<T> Function(int epoch, String owner) action) {
    final owner = userId, epoch = _epoch;
    if (owner == null) {
      return Future.error(
        const ApiFailure('Дахин нэвтэрнэ үү.', statusCode: 401),
      );
    }
    _pending++;
    _notify();
    final operation = _queue.then((_) async {
      _check(epoch, owner);
      return action(epoch, owner);
    });
    _queue = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation.whenComplete(() {
      if (!_disposed && epoch == _epoch) {
        _pending--;
        _notify();
      }
    });
  }

  void _identity(AccountIdentity identity, int epoch, String owner) {
    _check(epoch, owner);
    if (identity.id != owner) {
      throw const FormatException('Account identity mismatch');
    }
    _writes++;
    data = (data ?? AccountProfile(identity: identity)).withIdentity(identity);
    _notify();
  }

  Future<void> requestAdultVerification() => _mutate((epoch, owner) async {
    try {
      final next = await repository.requestAdultVerification();
      _check(epoch, owner);
      if (next.identity.id != owner) {
        throw const FormatException('Profile identity mismatch');
      }
      _writes++;
      _replace(next);
    } catch (error) {
      throw ApiFailure.from(error);
    }
  });

  Future<void> rename(String name) => _mutate((epoch, owner) async {
    final clean = name.trim();
    if (clean.runes.length < 2 || clean.runes.length > 50) {
      throw const ApiFailure('Нэр 2–50 тэмдэгттэй байна.');
    }
    try {
      _identity(await repository.rename(clean), epoch, owner);
    } catch (e) {
      throw ApiFailure.from(e);
    }
  });
  Future<String> changeAvatar(AvatarFile file) => _mutate((epoch, owner) async {
    try {
      if (file.bytes.isEmpty) {
        throw const ApiFailure('Зургийн файл хоосон байна.');
      }
      final ticket = await repository.presignAvatar(
        file.fileName,
        file.mimeType,
      );
      _check(epoch, owner);
      await repository.uploadAvatar(ticket, file);
      _check(epoch, owner);
      final identity = await repository.saveAvatar(ticket.url);
      _identity(identity, epoch, owner);
      return identity.avatar ?? '';
    } catch (e) {
      throw ApiFailure.from(e);
    }
  });
  Future<bool> setAgeConfirmed(bool confirmed, {bool consent = false}) =>
      _mutate((epoch, owner) async {
        if (confirmed && !consent) {
          throw const ApiFailure(
            'Насны баталгаажуулалтыг эхлээд зөвшөөрнө үү.',
          );
        }
        try {
          final value = confirmed
              ? await repository.confirmAge()
              : await repository.revokeAge();
          _check(epoch, owner);
          if (!confirmed && value != null) {
            throw const ApiFailure('Насны баталгаажуулалтыг цуцалж чадсангүй.');
          }
          _writes++;
          final base = data;
          if (base != null) data = base.withAge(value);
          onAccessChanged?.call();
          _notify();
          return value != null;
        } catch (e) {
          throw ApiFailure.from(e);
        }
      });
  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    super.dispose();
  }
}

final accountControllerProvider = Provider<AccountController?>((ref) => null);
final accountSnapshotProvider = Provider<AccountProfile?>((ref) {
  final controller = ref.watch(accountControllerProvider);
  if (controller == null) return null;
  void changed() => ref.invalidateSelf();
  controller.addListener(changed);
  ref.onDispose(() => controller.removeListener(changed));
  return controller.data;
});

final accountEpochProvider = Provider<int?>((ref) {
  final controller = ref.watch(accountControllerProvider);
  if (controller == null) return null;
  void changed() => ref.invalidateSelf();
  controller.addListener(changed);
  ref.onDispose(() => controller.removeListener(changed));
  return controller.epoch;
});
