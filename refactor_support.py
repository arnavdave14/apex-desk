import re

path = r'c:\flutterdev\project\project_office\lib\screens\employee\support_screen.dart'

with open(path, 'r', encoding='utf-8') as f:
    code = f.read()

# Add getters
getters = """
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _kBg => isDark ? const Color(0xFF111827) : AppColors.backgroundLight;
  Color get _kCard => isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
  Color get _kTextPrimary => isDark ? Colors.white : AppColors.textPrimaryLight;
  Color get _kTextSecondary => isDark ? Colors.white54 : AppColors.textSecondaryLight;
"""

code = code.replace("class _SupportScreenState extends ConsumerState<SupportScreen>\n    with SingleTickerProviderStateMixin {", 
                   "class _SupportScreenState extends ConsumerState<SupportScreen>\n    with SingleTickerProviderStateMixin {\n" + getters)

# Safe replacements for background and cards
code = code.replace("color: const Color(0xFF111827)", "color: _kBg")
code = code.replace("color: const Color(0xFF1E293B)", "color: _kCard")
code = code.replace("fillColor: const Color(0xFF1E293B)", "fillColor: _kCard")

# Safe replacements for text and icons
code = code.replace("color: Colors.white,", "color: _kTextPrimary,")
code = code.replace("color: Colors.white)", "color: _kTextPrimary)")
code = code.replace("color: Colors.white38", "color: _kTextSecondary.withValues(alpha: 0.5)")
code = code.replace("color: Colors.white54", "color: _kTextSecondary")
code = code.replace("color: Colors.white12", "color: _kTextSecondary.withValues(alpha: 0.2)")
code = code.replace("color: Colors.white.withValues(alpha: 0.3)", "color: _kTextSecondary.withValues(alpha: 0.5)")
code = code.replace("color: Colors.white.withValues(alpha: 0.1)", "color: _kTextSecondary.withValues(alpha: 0.2)")
code = code.replace("color: Colors.white.withValues(alpha: 0.7)", "color: _kTextSecondary")

# Revert specific cases where Colors.white is correct
# 1. Unread badge text
code = code.replace("""style: const TextStyle(
                                              color: _kTextPrimary,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold)""", 
                    """style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold)""")

# 2. FAB Icon
code = code.replace("Icon(Icons.add, color: _kTextPrimary)", "Icon(Icons.add, color: Colors.white)")

# 3. Message bubble text (My messages are primary, so text is white)
code = re.sub(r'color: isMe \? _kTextPrimary : _kTextPrimary,', r'color: isMe ? Colors.white : _kTextPrimary,', code)
code = re.sub(r'color: isMe \? Colors\.white54 : Colors\.white54,', r'color: isMe ? Colors.white70 : _kTextSecondary,', code)
code = re.sub(r'color: isMe \? _kTextSecondary : _kTextSecondary,', r'color: isMe ? Colors.white70 : _kTextSecondary,', code)

with open(path, 'w', encoding='utf-8') as f:
    f.write(code)
