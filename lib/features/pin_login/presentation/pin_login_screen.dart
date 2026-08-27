import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_shell.dart';
import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import 'pin_login_controller.dart';

/// Écran de connexion par PIN pour le propriétaire.
class PinLoginScreen extends ConsumerWidget {
  const PinLoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<PinLoginState>(pinLoginControllerProvider, (previous, next) {
      if (next.success && context.mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder<void>(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const AppShell(),
            transitionDuration: Duration.zero,
          ),
        );
      }
    });

    final state = ref.watch(pinLoginControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline,
                    size: 56,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    AppStrings.pinLoginTitle,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 32),
                  _PinDisplay(state: state),
                  if (state.error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      state.error!,
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 32),
                  _NumericKeypad(state: state),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinDisplay extends StatelessWidget {
  const _PinDisplay({required this.state});

  final PinLoginState state;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    const dotSize = 16.0;
    const dotCount = 4;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(dotCount, (index) {
        final filled = index < state.enteredPin.length;
        return Container(
          width: dotSize,
          height: dotSize,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        );
      }),
    );
  }
}

class _NumericKeypad extends ConsumerWidget {
  const _NumericKeypad({required this.state});

  final PinLoginState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(pinLoginControllerProvider.notifier);

    Widget keyButton(Widget child, VoidCallback? onPressed) => Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        height: 64,
        child: FilledButton.tonal(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            padding: EdgeInsets.zero,
          ),
          child: child,
        ),
      ),
    );

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _digitButton(controller, '1'),
            _digitButton(controller, '2'),
            _digitButton(controller, '3'),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _digitButton(controller, '4'),
            _digitButton(controller, '5'),
            _digitButton(controller, '6'),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _digitButton(controller, '7'),
            _digitButton(controller, '8'),
            _digitButton(controller, '9'),
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            keyButton(
              Text(
                AppStrings.pinDelete,
                style: Theme.of(context).textTheme.labelLarge,
              ),
              state.enteredPin.isEmpty ? null : controller.deleteLast,
            ),
            _digitButton(controller, '0'),
            keyButton(
              const Icon(Icons.backspace_outlined),
              state.enteredPin.isEmpty ? null : controller.deleteLast,
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            onPressed: state.canSubmit && !state.verifying
                ? controller.submit
                : null,
            child: state.verifying
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(AppStrings.pinValidate),
          ),
        ),
      ],
    );
  }

  Widget _digitButton(PinLoginController controller, String digit) => Padding(
    padding: const EdgeInsets.all(6),
    child: SizedBox(
      width: 96,
      height: 64,
      child: FilledButton.tonal(
        onPressed: () => controller.appendDigit(digit),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Text(digit, style: const TextStyle(fontSize: 24)),
      ),
    ),
  );
}
