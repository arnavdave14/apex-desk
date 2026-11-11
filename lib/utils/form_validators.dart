import 'package:flutter/services.dart';

/// Centralized Form Validators and Input Formatters using Regular Expressions (RegExp)
/// Used across Admin and Employee profile screens and forms.
class FormValidators {
  /// Regular Expressions
  static final RegExp emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
  static final RegExp phoneRegex = RegExp(r'^\+?[0-9]{10,15}$');
  static final RegExp mobile10Regex = RegExp(r'^\d{10}$');
  static final RegExp nameRegex = RegExp(r"^[a-zA-Z\s\.'-]{2,50}$");
  static final RegExp employeeIdRegex = RegExp(r'^[A-Za-z0-9_-]{2,20}$');
  static final RegExp designationRegex =
      RegExp(r'^[a-zA-Z0-9\s\.\-/&()]{2,60}$');
  static final RegExp salaryRegex = RegExp(r'^\d+(\.\d{1,2})?$');
  static final RegExp shiftHoursRegex = RegExp(r'^\d{1,2}(\.\d{1,2})?$');
  static final RegExp panRegex = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]{1}$');
  static final RegExp aadhaarRegex = RegExp(r'^\d{12}$');
  static final RegExp bankAccRegex = RegExp(r'^\d{9,18}$');
  static final RegExp ifscRegex = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final RegExp pincodeRegex = RegExp(r'^\d{6}$');
  static final RegExp urlRegex = RegExp(
      r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9\-]+(\.[a-zA-Z]{2,})+(\/.*)?$');

  /// Reusable Input Formatters (prevents invalid characters while typing)
  static final List<TextInputFormatter> nameInputFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r"[a-zA-Z\s\.'-]")),
    LengthLimitingTextInputFormatter(50),
  ];
  static final List<TextInputFormatter> emailInputFormatters = [
    FilteringTextInputFormatter.deny(RegExp(r'\s')),
  ];
  static final List<TextInputFormatter> employeeIdInputFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')),
    LengthLimitingTextInputFormatter(20),
  ];
  static final List<TextInputFormatter> mobile10InputFormatters = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(10),
  ];
  static final List<TextInputFormatter> designationInputFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s\.\-/&()]')),
    LengthLimitingTextInputFormatter(60),
  ];
  static final List<TextInputFormatter> decimalNumberInputFormatters = [
    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
  ];

  /// Strips optional leading +91 / 91 prefix if a legacy number was saved with country code.
  static String stripCountryCode91(String raw) {
    final clean = raw.trim();
    if (clean.startsWith('+91')) {
      return clean.substring(3).replaceAll(RegExp(r'\D'), '');
    }
    final digits = clean.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    return digits;
  }

  /// Email Validation
  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email address is required';
    }
    final trimmed = value.trim();
    if (!emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address (e.g. name@company.com)';
    }
    return null;
  }

  /// Phone Validation
  static String? validatePhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Phone number is required';
    }
    final trimmed = value.trim();
    if (!phoneRegex.hasMatch(trimmed)) {
      return 'Enter a valid 10-15 digit phone number (e.g. +919876543210)';
    }
    return null;
  }

  /// Full Name Validation
  static String? validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Full name is required';
    }
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      return 'Name must be at least 2 characters';
    }
    if (!nameRegex.hasMatch(trimmed)) {
      return 'Name should contain alphabets only';
    }
    return null;
  }

  /// PAN Card Validation (India)
  static String? validatePan(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional, or 'PAN is required' if mandatory
    }
    final trimmed = value.trim().toUpperCase();
    if (!panRegex.hasMatch(trimmed)) {
      return 'Invalid PAN format (e.g. ABCDE1234F)';
    }
    return null;
  }

  /// Aadhaar Number Validation (India)
  static String? validateAadhaar(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional
    }
    final trimmed = value.trim();
    if (!aadhaarRegex.hasMatch(trimmed)) {
      return 'Aadhaar must be exactly 12 numeric digits';
    }
    return null;
  }

  /// Bank Account Number Validation
  static String? validateBankAccount(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional
    }
    final trimmed = value.trim();
    if (!bankAccRegex.hasMatch(trimmed)) {
      return 'Bank account must be between 9 and 18 digits';
    }
    return null;
  }

  /// IFSC Code Validation
  static String? validateIfsc(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional
    }
    final trimmed = value.trim().toUpperCase();
    if (!ifscRegex.hasMatch(trimmed)) {
      return 'Invalid IFSC format (e.g. SBIN0001234)';
    }
    return null;
  }

  /// Pincode / Zipcode Validation
  static String? validatePincode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional
    }
    final trimmed = value.trim();
    if (!pincodeRegex.hasMatch(trimmed)) {
      return 'Pincode must be 6 numeric digits';
    }
    return null;
  }

  /// URL Validation (LinkedIn, GitHub, Portfolio)
  static String? validateUrl(String? value, {String fieldName = 'URL'}) {
    if (value == null || value.trim().isEmpty) {
      return null; // Optional link
    }
    final trimmed = value.trim();
    if (!urlRegex.hasMatch(trimmed)) {
      return 'Enter a valid $fieldName (e.g. https://linkedin.com/in/username)';
    }
    return null;
  }

  /// 10-Digit Mobile Validation (digits only, without +91)
  static String? validateMobile10Digits(
    String? value, {
    bool isRequired = false,
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return isRequired ? 'Mobile number is required' : null;
    }
    if (!mobile10Regex.hasMatch(trimmed)) {
      return 'Enter exact 10 digits only (without +91)';
    }
    return null;
  }

  /// Employee ID Validation
  static String? validateEmployeeId(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Employee ID is required';
    if (!employeeIdRegex.hasMatch(trimmed)) {
      return 'Use 2-20 characters (letters, numbers, - or _)';
    }
    return null;
  }

  /// Designation / Role Validation
  static String? validateDesignation(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Designation / Role is required';
    if (!designationRegex.hasMatch(trimmed)) {
      return 'Enter valid designation (2-60 chars)';
    }
    return null;
  }

  /// Monthly Salary Validation (positive numeric only)
  static String? validateSalary(String? value) {
    final trimmed = (value ?? '').trim().replaceAll(',', '');
    if (trimmed.isEmpty) return 'Monthly salary is required';
    if (!salaryRegex.hasMatch(trimmed)) {
      return 'Enter valid numeric salary amount';
    }
    final parsed = double.tryParse(trimmed);
    if (parsed == null || parsed < 0) return 'Salary cannot be negative';
    return null;
  }

  /// Daily Shift Hours Validation (1 to 24)
  static String? validateShiftHours(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Daily shift hours are required';
    if (!shiftHoursRegex.hasMatch(trimmed)) {
      return 'Enter valid numeric hours (1 to 24)';
    }
    final h = double.tryParse(trimmed);
    if (h == null || h <= 0 || h > 24) return 'Enter between 1 and 24 hours';
    return null;
  }

  /// Password Validation
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 8) {
      return 'Password must be at least 8 characters long';
    }
    if (!RegExp(r'[A-Z]').hasMatch(value)) {
      return 'Include at least one uppercase letter (A-Z)';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return 'Include at least one number (0-9)';
    }
    return null;
  }
}
