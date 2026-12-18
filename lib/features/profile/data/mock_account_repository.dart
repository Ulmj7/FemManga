import 'local_account_repository.dart';

class MockAccountRepository extends LocalAccountRepository {
  MockAccountRepository({required super.identity, super.local, super.now});

  @override
  bool get isMock => true;
}
