import 'package:ai_life_utility/services/document_facts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 1, 15);
  DocumentFacts read(String text, {bool monthFirst = false}) =>
      DocumentFacts.read(text, now: now, monthFirst: monthFirst);

  test('finds due dates in many forms', () {
    for (final (text, expected) in [
      ('Due date: 14 December 2026', DateTime(2026, 12, 14)),
      ('Payment due by Dec 14, 2026', DateTime(2026, 12, 14)),
      ('Pay before\n14/12/2026', DateTime(2026, 12, 14)),
      ('DUE 14.12.26', DateTime(2026, 12, 14)),
      ('Bill date 1 Nov 2026  Due date 14-Dec-2026', DateTime(2026, 12, 14)),
      ('Valid until 2027-03-01', DateTime(2027, 3)),
      ('Passport expires 3rd May 2029', DateTime(2029, 5, 3)),
      ('Fecha límite: 14 de diciembre de 2026', DateTime(2026, 12, 14)),
      ('Zahlbar bis 14. Dezember 2026', DateTime(2026, 12, 14)),
      ('Date limite 14 août 2027', DateTime(2027, 8, 14)),
      ('お支払期限 2026年12月14日', DateTime(2026, 12, 14)),
      ('अंतिम तिथि 14 दिसंबर 2026', DateTime(2026, 12, 14)),
      ('Due today 01/12/2026', DateTime(2026, 12, 1)),
    ]) {
      expect(read(text).due, expected, reason: text);
    }
    expect(read('Due 03/04/2027').due, DateTime(2027, 4, 3));
    expect(read('Due 03/04/2027', monthFirst: true).due, DateTime(2027, 3, 4));
    expect(read('Due 12/14/2026').due, DateTime(2026, 12, 14));
  });

  test('does not guess a due date', () {
    for (final text in [
      'Meeting on 14 December 2026',
      'Due date: 14 November 2026',
      'Due date: 31 February 2027',
      'Residue 14 December 2026',
      'Due soon. Call 22/7 or 1800 200 300',
      '',
    ]) {
      expect(read(text).due, isNull, reason: text);
    }
  });

  test('finds the total and its currency', () {
    for (final (text, amount, currency) in [
      ('Subtotal 1,900.00\nTax 190.40\nTotal due ₹2,090.40', 2090.40, '₹'),
      ('Milk 2.50\nBread 1.20\nTOTAL 3.70 EUR\nCash 5.00', 3.70, '€'),
      (r'Grand Total: $1,204', 1204.0, r'$'),
      ('Total\nRs. 1,25,000.00', 125000.0, '₹'),
      ('Gesamtbetrag 1.234,56 €', 1234.56, '€'),
      ('Total à payer 1 234,50 €', 1234.50, '€'),
      ('Amount payable: 640.00', 640.0, null),
      ('Price £4\nTotal 12.00', 12.0, '£'),
      ('Total due 14 December 2026: 99.00', 99.0, null),
      ('Total Rp 45.000', 45000.0, 'Rp'),
    ]) {
      final facts = read(text);
      expect(facts.amount, amount, reason: text);
      expect(facts.currency, currency, reason: text);
    }
  });

  test('does not guess a total', () {
    for (final text in [
      'Subtotal 12.00',
      'Totally fine, room 12',
      'Seat 14, 3 items',
      'Discount total 20%',
    ]) {
      expect(read(text).amount, isNull, reason: text);
    }
  });

  test('uses the newest past date as the purchase date', () {
    expect(
      read('Bill 5 Nov 2026, due 14 Dec 2026, since 2 Jan 2026').date,
      DateTime(2026, 11, 5),
    );
    expect(read('Born 4 May 1990').date, isNull);
  });
}
