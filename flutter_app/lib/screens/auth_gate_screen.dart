import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_target.dart';
import '../services/firebase_service.dart';
import '../theme/mobus_theme.dart';
import '../widgets/urban_facade_backdrop.dart';
import 'legal_compliance_screen.dart';

/// Exact Flutter replica of `AuthGatePanel` (light rider & dark driver mockups)
/// using the real MôBus logo PNGs, UrbanFacadeBackdrop, joined white inputs,
/// and sharp #E00000 CTA button.
class AuthGateScreen extends StatefulWidget {
  const AuthGateScreen({
    super.key,
    this.target = MobusAppTarget.unified,
  });

  final MobusAppTarget target;

  @override
  State<AuthGateScreen> createState() => _AuthGateScreenState();
}

class _AuthGateScreenState extends State<AuthGateScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _emailLogin() async {
    if (_emailCtrl.text.trim().isEmpty || _passCtrl.text.isEmpty) return;
    setState(() => _busy = true);
    try {
      await context
          .read<MobusFirebaseService>()
          .signInWithEmail(_emailCtrl.text, _passCtrl.text);
    } catch (_) {
      // error shown via authError banner
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final target = _emailCtrl.text.trim();
    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Introduza o seu utilizador ou e-mail primeiro.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<MobusFirebaseService>().sendPasswordResetEmail(target);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Se a conta existir, enviámos um link de recuperação para o seu e-mail.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erro ao enviar recuperação: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<MobusFirebaseService>();
    final isDark = widget.target != MobusAppTarget.client;
    final logoAsset = isDark
        ? 'assets/images/mobus-logo-dark.png'
        : 'assets/images/mobus-logo-light.png';

    return Scaffold(
      backgroundColor: isDark ? MobusColors.loginDark : MobusColors.bgLight,
      body: Stack(
        fit: StackFit.expand,
        children: [
          UrbanFacadeBackdrop(dark: isDark),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(height: 16),

                      // Centered brand logo + joined stacked white inputs + red CTA
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 348),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 16),
                              Center(
                                child: Image.asset(
                                  logoAsset,
                                  width: 245,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              if (widget.target != MobusAppTarget.unified) ...[
                                const SizedBox(height: 10),
                                Center(
                                  child: Text(
                                    widget.target.authSubtitle.toUpperCase(),
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.55)
                                          : MobusColors.paperInk
                                              .withValues(alpha: 0.55),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 44),

                              if (service.authError != null) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF450A0A)
                                            .withValues(alpha: 0.8)
                                        : const Color(0xFFFEF2F2),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFFEF4444)
                                              .withValues(alpha: 0.5)
                                          : const Color(0xFFFECACA),
                                    ),
                                  ),
                                  child: Text(
                                    service.authError!,
                                    style: TextStyle(
                                      color: isDark
                                          ? const Color(0xFFFEE2E2)
                                          : const Color(0xFF991B1B),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],

                              // Joined stacked white inputs matching AuthGatePanel.tsx
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: isDark
                                      ? null
                                      : Border.all(
                                          color: MobusColors.line
                                              .withValues(alpha: 0.9),
                                        ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: isDark ? 0.25 : 0.05,
                                      ),
                                      blurRadius: isDark ? 12 : 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  children: [
                                    SizedBox(
                                      height: 52,
                                      child: Row(
                                        children: [
                                          const SizedBox(width: 14),
                                          const Icon(
                                            Icons.person_outline_rounded,
                                            size: 18,
                                            color: Color(0xFFA1A1AA),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: TextField(
                                              controller: _emailCtrl,
                                              keyboardType: TextInputType.text,
                                              textInputAction:
                                                  TextInputAction.next,
                                              style: const TextStyle(
                                                color: Color(0xFF171717),
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: widget
                                                    .target.loginHintLabel,
                                                hintStyle: const TextStyle(
                                                  color: Color(0xFFA1A1AA),
                                                  fontSize: 14,
                                                ),
                                                filled: false,
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 14,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                        ],
                                      ),
                                    ),
                                    const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: MobusColors.line,
                                    ),
                                    SizedBox(
                                      height: 52,
                                      child: Row(
                                        children: [
                                          const SizedBox(width: 14),
                                          const Icon(
                                            Icons.lock_outline_rounded,
                                            size: 18,
                                            color: Color(0xFFA1A1AA),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: TextField(
                                              controller: _passCtrl,
                                              obscureText: _obscure,
                                              textInputAction:
                                                  TextInputAction.done,
                                              onSubmitted: (_) => _emailLogin(),
                                              style: const TextStyle(
                                                color: Color(0xFF171717),
                                                fontSize: 14,
                                                fontWeight: FontWeight.w500,
                                              ),
                                              decoration: const InputDecoration(
                                                hintText: 'Palavra-passe',
                                                hintStyle: TextStyle(
                                                  color: Color(0xFFA1A1AA),
                                                  fontSize: 14,
                                                ),
                                                filled: false,
                                                border: InputBorder.none,
                                                enabledBorder: InputBorder.none,
                                                focusedBorder: InputBorder.none,
                                                contentPadding:
                                                    EdgeInsets.symmetric(
                                                  vertical: 14,
                                                ),
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            onPressed: () => setState(
                                              () => _obscure = !_obscure,
                                            ),
                                            icon: Icon(
                                              _obscure
                                                  ? Icons.visibility_outlined
                                                  : Icons
                                                      .visibility_off_outlined,
                                              size: 18,
                                              color: const Color(0xFFA1A1AA),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),

                              // Sharp bold MôBus Red ENTRAR button
                              SizedBox(
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _busy ? null : _emailLogin,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: MobusColors.red,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.zero,
                                    ),
                                  ),
                                  child: _busy
                                      ? const Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2,
                                              ),
                                            ),
                                            SizedBox(width: 10),
                                            Text(
                                              'A ENTRAR...',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.8,
                                              ),
                                            ),
                                          ],
                                        )
                                      : const Text(
                                          'ENTRAR',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1.8,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 12),

                              Center(
                                child: TextButton(
                                  onPressed: _busy ? null : _resetPassword,
                                  child: Text(
                                    'Esqueceu a palavra-passe?',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.78)
                                          : const Color(0xFF52525B),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Quiet legal footer
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 18),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LegalComplianceScreen(),
                                ),
                              ),
                              child: Text(
                                'Privacidade',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.45)
                                      : const Color(0xFF71717A),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                '·',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.45)
                                      : const Color(0xFF71717A),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const LegalComplianceScreen(
                                    initialTabIndex: 1,
                                  ),
                                ),
                              ),
                              child: Text(
                                'Termos',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.45)
                                      : const Color(0xFF71717A),
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
