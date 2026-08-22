/// Centralized Form Validators using Regular Expressions (RegExp)
/// Used across Admin and Employee profile screens and forms.
class FormValidators {
  /// Regular Expressions
  static final RegExp emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
  static final RegExp phoneRegex = RegExp(r'^\+?[0-9]{10,15}$');
  static final RegExp nameRegex = RegExp(r"^[a-zA-Z\s\.'-]{2,50}$");
  static final RegExp panRegex = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]{1}$');
  static final RegExp aadhaarRegex = RegExp(r'^\d{12}$');
  static final RegExp bankAccRegex = RegExp(r'^\d{9,18}$');
  static final RegExp ifscRegex = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final RegExp pincodeRegex = RegExp(r'^\d{6}$');
  static final RegExp urlRegex = RegExp(
      r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9\-]+(\.[a-zA-Z]{2,})+(\/.*)?$');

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
