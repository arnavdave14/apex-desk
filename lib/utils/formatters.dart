import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class IndianCurrencyFormatter extends TextInputFormatter {
  final NumberFormat _formatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '',
    decimalDigits: 0,
  );

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue.copyWith(text: '');
    }

    // Remove all non-digit characters
    String numericString = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    
    if (numericString.isEmpty) {
      return newValue.copyWith(text: '');
    }

    try {
      final int value = int.parse(numericString);
      final String newText = _formatter.format(value).trim();
      
      return TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: newText.length),
      );
    } catch (e) {
      return oldValue;
    }
  }
}
