/// 100% Offline, Zero-cost Hinglish to Hindi Transliteration Utility.
/// Supports common administrative, government document & invoice terms,
/// plus a fallback phonetic transliteration engine for general words.
class HindiTransliteration {
  /// Direct dictionary for common government, office, and document words.
  static const Map<String, String> _dictionary = {
    // Dates & Numbers
    'dinank': 'दिनांक',
    'tarikh': 'तारीख',
    'tareekh': 'तारीख',
    'date': 'दिनांक',
    'kramank': 'क्रमांक',
    'kram': 'क्रम',
    'ank': 'अंक',
    'sankhya': 'संख्या',
    'no': 'नंबर',
    'number': 'नंबर',
    'varsh': 'वर्ष',
    'quarter': 'क्वार्टर',
    'agla': 'अगला',
    'agle': 'अगले',

    // Applications & People
    'aavedan': 'आवेदन',
    'aavedak': 'आवेदक',
    'naam': 'नाम',
    'name': 'नाम',
    'prastut': 'प्रस्तुत',
    'prastutkarta': 'प्रस्तुतकर्ता',
    'bhugtan': 'भुगतान',
    'bhugtankarta': 'भुगतानकर्ता',
    'adhikari': 'अधिकारी',
    'marmat': 'मरम्मत',
    'marmatkarta': 'मरम्मतकर्ता',
    'grahak': 'ग्राहक',
    'upbhokta': 'उपभोक्ता',

    // Address & Geography
    'pata': 'पता',
    'address': 'पता',
    'jila': 'जिला',
    'zila': 'जिला',
    'tehsil': 'तहसील',
    'nagar': 'नगर',
    'nikay': 'निकाय',
    'panchayat': 'पंचायत',
    'samiti': 'समिति',
    'gram': 'ग्राम',
    'shahar': 'शहर',
    'rajasthan': 'राजस्थान',
    'sarkar': 'सरकार',

    // Fees & Finance
    'shulk': 'शुल्क',
    'fee': 'शुल्क',
    'fees': 'शुल्क',
    'anya': 'अन्य',
    'kul': 'कुल',
    'total': 'कुल',
    'rashi': 'राशि',
    'jama': 'जमा',
    'ru': 'रु.',
    'rs': 'रु.',
    'rupaye': 'रुपये',
    'koshagar': 'कोषागार',
    'rasid': 'रसीद',
    'raseed': 'रसीद',
    'amount': 'राशि',
    'adhiktam': 'अधिकतम',
    'matrik': 'मैट्रिक',
    'metric': 'मैट्रिक',
    'tan': 'टन',
    'ton': 'टन',
    'kshamta': 'क्षमता',
    'capacity': 'क्षमता',
    'make': 'मेक',
    'model': 'मॉडल',
    'serial': 'सीरियल',
    'upkaran': 'उपकरण',

    // Documents & Certification
    'satyapan': 'सत्यापन',
    'pramaan': 'प्रमाण',
    'praman': 'प्रमाण',
    'patr': 'पत्र',
    'patra': 'पत्र',
    'pramanpatr': 'प्रमाण पत्र',
    'pramaanpatr': 'प्रमाण पत्र',
    'mohar': 'मोहर',
    'firm': 'फर्म',
    'vibhag': 'विभाग',
    'karyakari': 'कार्यकारी',
    'manak': 'मानक',
    'prayogshala': 'प्रयोगशाला',
    'vidhik': 'विधिक',
    'mapvigyan': 'मापविज्ञान',
    'prakoshth': 'प्रकोष्ठ',
    'vivaran': 'विवरण',
    'nirdesh': 'निर्देश',
    'niyam': 'नियम',

    // Logistics & Invoices
    'gst': 'जीएसटी',
    'gstin': 'जीएसटी',
    'pan': 'पैन',
    'challan': 'चालान',
    'bilty': 'बिल्टी',
    'vahan': 'वाहन',
    'gadi': 'गाड़ी',
    'vajan': 'वजन',
    'bhaar': 'भार',
    'dar': 'दर',
    'matra': 'मात्रा',
    'mobile': 'मोबाइल',
    'phone': 'फ़ोन',

    // Connectors & Common Words
    'ka': 'का',
    'ki': 'की',
    'ke': 'के',
    'ko': 'को',
    'se': 'से',
    'me': 'में',
    'mein': 'में',
    'hai': 'है',
    'aur': 'और',
    'evam': 'एवं',
    'tatha': 'तथा',
  };

  /// Transliterates a single word from Hinglish to Devanagari.
  static String transliterateWord(String word) {
    if (word.isEmpty) return '';
    final clean = word.toLowerCase().trim();

    // 1. Direct dictionary lookup (exact match)
    if (_dictionary.containsKey(clean)) {
      return _dictionary[clean]!;
    }

    // 2. Phonetic transliteration engine fallback
    return _phoneticTransliterate(clean);
  }

  /// Transliterates an entire sentence / phrase word-by-word.
  static String transliterateText(String input) {
    if (input.isEmpty) return '';
    final words = input.split(' ');
    final converted = words.map((w) {
      if (w.trim().isEmpty) return '';
      // If already contains Devanagari, keep as is
      if (w.runes.any((r) => r >= 0x0900 && r <= 0x097F)) {
        return w;
      }
      return transliterateWord(w);
    }).toList();

    return converted.join(' ');
  }

  /// Automatically suggests a clean ASCII field key based on the label.
  static String suggestFieldKey(String label) {
    final lower = label.toLowerCase().trim();

    if (lower.contains('दिनांक') || lower.contains('tarikh') || lower.contains('date')) {
      if (lower.contains('अगल') || lower.contains('next')) return 'next_verification_date';
      return 'doc_date';
    }
    if (lower.contains('आवेदन') || lower.contains('application')) return 'application_no';
    if (lower.contains('क्रमांक') || lower.contains('serial')) return 'kramank';
    if (lower.contains('प्रस्तुतकर्ता') || lower.contains('applicant')) return 'applicant_name';
    if (lower.contains('भुगतानकर्ता') || lower.contains('payer')) return 'payer_name';
    if (lower.contains('नाम') || lower.contains('name')) return 'name';
    if (lower.contains('पता') || lower.contains('address')) return 'address';
    if (lower.contains('सत्यापन शुल्क')) return 'verification_fee';
    if (lower.contains('अन्य शुल्क')) return 'other_fee';
    if (lower.contains('शुल्क') || lower.contains('fee')) return 'fee';
    if (lower.contains('कुल') || lower.contains('total') || lower.contains('राशि')) return 'total_amount';
    if (lower.contains('मोहर')) return 'seal_number';
    if (lower.contains('अधिकारी')) return 'officer_name';
    if (lower.contains('कोषागार')) return 'treasury_receipt_no';
    if (lower.contains('रसीद')) return 'receipt_no';
    if (lower.contains('तहसील')) return 'tehsil';
    if (lower.contains('जिला')) return 'district';
    if (lower.contains('मोबाइल') || lower.contains('फोन') || lower.contains('phone')) return 'mobile_no';
    if (lower.contains('अधिकतम') || lower.contains('मैट्रिक') || lower.contains('मत्रिक') || lower.contains('टन') || lower.contains('capacity')) return 'capacity_max';
    if (lower.contains('कम्पनी') || lower.contains('कंपनी') || lower.contains('मेक') || lower.contains('make')) return 'make';
    if (lower.contains('मॉडल') || lower.contains('model')) return 'model_number';
    if (lower.contains('सीरियल')) return 'serial_number';
    if (lower.contains('उपकरण')) return 'equipment_type';

    // Generic fallback: pure ASCII sanitization or phonetic transliteration
    return lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  }

  // ---------------------------------------------------------------------------
  // Internal Phonetic Parser (Devanagari Consonants + Matras)
  // ---------------------------------------------------------------------------

  static const Map<String, String> _consonants = {
    'ksha': 'क्ष', 'tra': 'त्र', 'gya': 'ज्ञ',
    'shh': 'ष', 'chh': 'छ', 'kh': 'ख', 'gh': 'घ',
    'ch': 'च', 'jh': 'झ', 'th': 'थ', 'dh': 'ध',
    'ph': 'फ', 'bh': 'भ', 'sh': 'श',
    'k': 'क', 'g': 'ग', 'j': 'ज', 't': 'त',
    'd': 'द', 'n': 'न', 'p': 'प', 'f': 'फ',
    'b': 'ब', 'm': 'म', 'y': 'य', 'r': 'र',
    'l': 'ल', 'v': 'व', 'w': 'व', 's': 'स', 'h': 'ह',
  };

  static const Map<String, String> _vowels = {
    'aa': 'आ', 'ee': 'ई', 'ii': 'ई', 'oo': 'ऊ', 'uu': 'ऊ',
    'ai': 'ऐ', 'au': 'औ', 'a': 'अ', 'i': 'इ', 'u': 'उ',
    'e': 'ए', 'o': 'ओ',
  };

  static const Map<String, String> _matras = {
    'aa': 'ा', 'ee': 'ी', 'ii': 'ी', 'oo': 'ू', 'uu': 'ू',
    'ai': 'ै', 'au': 'ौ', 'a': '', 'i': 'ि', 'u': 'ु',
    'e': 'े', 'o': 'ो',
  };

  static String _phoneticTransliterate(String text) {
    if (text.isEmpty) return '';
    final buffer = StringBuffer();
    int i = 0;
    final len = text.length;

    while (i < len) {
      // 1. Check for standalone nasal sound 'n'/'m' at end or before consonant
      if (text[i] == 'n' && i + 1 == len && buffer.isNotEmpty) {
        buffer.write('ं');
        i++;
        continue;
      }

      // 2. Multi-letter consonants first
      String? matchedConsonant;
      int cLen = 0;
      for (final cl in [4, 3, 2, 1]) {
        if (i + cl <= len) {
          final sub = text.substring(i, i + cl);
          if (_consonants.containsKey(sub)) {
            matchedConsonant = _consonants[sub];
            cLen = cl;
            break;
          }
        }
      }

      if (matchedConsonant != null) {
        buffer.write(matchedConsonant);
        i += cLen;

        // Check if followed by vowel/matra
        String? matchedMatra;
        int mLen = 0;
        for (final vl in [2, 1]) {
          if (i + vl <= len) {
            final sub = text.substring(i, i + vl);
            if (_matras.containsKey(sub)) {
              matchedMatra = _matras[sub];
              mLen = vl;
              break;
            }
          }
        }

        if (matchedMatra != null) {
          buffer.write(matchedMatra);
          i += mLen;
        } else if (i < len && _consonants.keys.any((k) => text.substring(i).startsWith(k))) {
          // Followed immediately by another consonant -> virama (half-consonant)
          buffer.write('्');
        }
        continue;
      }

      // 3. Standalone Vowels
      String? matchedVowel;
      int vLen = 0;
      for (final vl in [2, 1]) {
        if (i + vl <= len) {
          final sub = text.substring(i, i + vl);
          if (_vowels.containsKey(sub)) {
            matchedVowel = _vowels[sub];
            vLen = vl;
            break;
          }
        }
      }

      if (matchedVowel != null) {
        buffer.write(matchedVowel);
        i += vLen;
        continue;
      }

      // Punctuation / other symbols
      buffer.write(text[i]);
      i++;
    }

    return buffer.toString();
  }
}
