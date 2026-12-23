import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ordo/app/theme.dart';
import 'package:ordo/app/ui/app_footer.dart';
import 'package:ordo/app/ui/glass.dart';
import 'package:ordo/app/ui/motion.dart';
import 'package:ordo/app/ui/ordo_logo.dart';
import 'package:ordo/app/ui/segmented_tabs.dart';
import 'package:ordo/core/money/money.dart';
import 'package:ordo/features/auth/domain/credentials_validator.dart';
import 'package:ordo/features/auth/presentation/session_providers.dart';
import 'package:ordo/features/finance/presentation/account_labels.dart';
import 'package:ordo/features/profile/domain/profile.dart';

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _account = TextEditingController(text: 'Efectivo');
  Currency _currency = Currency.hnl;
  AccountKind _kind = AccountKind.cash;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _account.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .completeOnboarding(
            displayName: _name.text,
            currency: _currency,
            accountName: _account.text,
            accountKind: _kind,
          );
      // Reloading the profile flips the session to ready; the router moves on.
      ref.invalidate(profileProvider);
    } on ProfileFailure {
      if (mounted) {
        setState(() => _error = 'No pudimos guardar. Intenta de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      bottomNavigationBar: const AppFooter(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: FadeSlideIn(
                child: GlassCard(
                  padding: const EdgeInsets.all(28),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: OrdoMark(size: 48, animate: true),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          '¡Bienvenido a Ordo!',
                          style: theme.textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            GlassPill(
                              icon: Icons.flag_outlined,
                              color: OrdoColors.mint,
                              child: const Text('Misión 1'),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Cuéntanos lo básico. Te toma 30 segundos.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 32),
                        TextFormField(
                          key: const Key('onboarding.name'),
                          controller: _name,
                          decoration: const InputDecoration(
                            labelText: '¿Cómo te llamamos?',
                          ),
                          textCapitalization: TextCapitalization.words,
                          validator: CredentialsValidator.displayName,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Moneda principal',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        SegmentedTabs<Currency>(
                          maxWidth: double.infinity,
                          options: [
                            for (final c in Currency.values)
                              (c, '${c.code} (${c.symbol})'),
                          ],
                          selected: _currency,
                          onSelected: (c) => setState(() => _currency = c),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Tu primera cuenta',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          key: const Key('onboarding.account'),
                          controller: _account,
                          decoration: const InputDecoration(
                            labelText: 'Nombre',
                          ),
                          validator: CredentialsValidator.accountName,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final k in const [
                              AccountKind.cash,
                              AccountKind.debit,
                              AccountKind.credit,
                              AccountKind.savings,
                            ])
                              ChoiceChip(
                                label: Text(accountKindLabel(k)),
                                selected: _kind == k,
                                onSelected: (_) => setState(() => _kind = k),
                              ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 32),
                        FilledButton(
                          key: const Key('onboarding.submit'),
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Empezar'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
