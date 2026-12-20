import 'package:flutter_test/flutter_test.dart';
import 'package:ordo/features/auth/domain/credentials_validator.dart';

void main() {
  test('email', () {
    expect(CredentialsValidator.email('angel@example.com'), isNull);
    expect(CredentialsValidator.email('  angel@example.com '), isNull);
    expect(CredentialsValidator.email(''), isNotNull);
    expect(CredentialsValidator.email('angel@'), isNotNull);
    expect(CredentialsValidator.email('a b@c.com'), isNotNull);
  });

  test('password needs 8 characters', () {
    expect(CredentialsValidator.password('1234567'), isNotNull);
    expect(CredentialsValidator.password('12345678'), isNull);
  });

  test('display and account names', () {
    expect(CredentialsValidator.displayName('   '), isNotNull);
    expect(CredentialsValidator.displayName('Angel'), isNull);
    expect(CredentialsValidator.displayName('x' * 81), isNotNull);
    expect(CredentialsValidator.accountName('x' * 61), isNotNull);
    expect(CredentialsValidator.accountName('BAC Débito'), isNull);
  });
}
