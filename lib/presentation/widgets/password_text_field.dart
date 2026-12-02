import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Reusable password field with a crisp Linear show/hide visibility toggle.
class PasswordTextField extends StatefulWidget {
  const PasswordTextField({
    super.key,
    required this.controller,
    required this.labelText,
    this.fieldKey,
    this.toggleKey,
    this.helperText,
    this.enabled = true,
    this.autofillHints,
    this.textInputAction,
    this.validator,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String labelText;
  final Key? fieldKey;
  final Key? toggleKey;
  final String? helperText;
  final bool enabled;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  State<PasswordTextField> createState() => _PasswordTextFieldState();
}

class _PasswordTextFieldState extends State<PasswordTextField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return TextFormField(
      key: widget.fieldKey,
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _obscure,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      autocorrect: false,
      enableSuggestions: false,
      validator: widget.validator,
      onFieldSubmitted: widget.onFieldSubmitted,
      decoration: InputDecoration(
        labelText: widget.labelText,
        helperText: widget.helperText,
        suffixIcon: Tooltip(
          message: _obscure ? '显示密码' : '隐藏密码',
          child: InkWell(
            key: widget.toggleKey,
            onTap: widget.enabled
                ? () => setState(() => _obscure = !_obscure)
                : null,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            child: Icon(
              _obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
              size: 18,
              color: tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
