import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/app_shell.dart';
import '../../../app/providers.dart';
import '../../../core/app_strings.dart';
import 'onboarding_controller.dart';

/// Écran d'onboarding multi-étapes.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  @override
  void initState() {
    super.initState();
    final controller = ref.read(onboardingControllerProvider.notifier);
    controller.storeNameController.addListener(() {
      controller.setStoreName(controller.storeNameController.text);
    });
    controller.pinController.addListener(() {
      controller.setOwnerPin(controller.pinController.text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingControllerProvider);
    final controller = ref.read(onboardingControllerProvider.notifier);

    ref.listen(onboardingControllerProvider, (previous, next) async {
      if (next.completed && mounted) {
        // Le point d'entrée a pu mémoriser l'absence de magasin avant
        // l'onboarding. Résoudre le magasin créé avant d'ouvrir les écrans
        // métier évite des controllers liés à un storeId vide.
        ref.invalidate(currentStoreProvider);
        await ref.read(currentStoreProvider.future);
        if (!context.mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const AppShell()),
        );
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.welcomeTitle),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(
              value: (state.step + 1) / 6,
              semanticsLabel: 'Progression onboarding',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  _buildStepTitle(state.step),
                  const SizedBox(height: 24),
                  _buildStepContent(context, state, controller),
                  if (state.error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      state.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  if (state.step > 0)
                    OutlinedButton.icon(
                      onPressed: state.saving ? null : controller.previousStep,
                      icon: const Icon(Icons.arrow_back),
                      label: const Text(AppStrings.backButton),
                    )
                  else
                    const Spacer(),
                  const Spacer(),
                  if (state.step < 5)
                    FilledButton.icon(
                      onPressed: state.saving ? null : controller.nextStep,
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text(AppStrings.nextButton),
                    )
                  else
                    FilledButton.icon(
                      onPressed: state.saving ? null : controller.finish,
                      icon: state.saving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: const Text(AppStrings.startButton),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepTitle(int step) {
    final titles = [
      'Nom du magasin',
      'Langue et fuseau horaire',
      'Seuils de péremption',
      'Semaine et exercice',
      'Comptes de trésorerie',
      'Sécurité et démarrage',
    ];
    return Text(
      titles[step],
      style: Theme.of(context).textTheme.headlineSmall,
      semanticsLabel: titles[step],
    );
  }

  Widget _buildStepContent(
    BuildContext context,
    OnboardingState state,
    OnboardingController controller,
  ) {
    switch (state.step) {
      case 0:
        return TextField(
          controller: controller.storeNameController,
          autofocus: true,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: AppStrings.storeNameLabel,
            hintText: 'Ex : Magasin du coin',
          ),
          onSubmitted: (_) => controller.nextStep(),
        );
      case 1:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ListTile(
              leading: Icon(Icons.language),
              title: Text(AppStrings.languageTitle),
              subtitle: Text(AppStrings.languageFrench),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.schedule),
              title: const Text(AppStrings.timezoneTitle),
              subtitle: Text(state.timezone ?? AppStrings.timezoneSystem),
              trailing: const Icon(Icons.edit),
              onTap: () async {
                final zones = [
                  'UTC',
                  'Africa/Nairobi',
                  'Indian/Antananarivo',
                  'Europe/Paris',
                ];
                final selected = await showDialog<String>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: const Text(AppStrings.timezoneTitle),
                    children: zones
                        .map(
                          (z) => SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, z),
                            child: Text(z),
                          ),
                        )
                        .toList(),
                  ),
                );
                if (selected != null) controller.setTimezone(selected);
              },
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(AppStrings.expiryThresholdsTitle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: state.expiryThresholds
                  .map((days) => Chip(label: Text('$days j')))
                  .toList(),
            ),
            const SizedBox(height: 16),
            SegmentedButton<int>(
              multiSelectionEnabled: true,
              emptySelectionAllowed: false,
              segments: const [
                ButtonSegment(value: 3, label: Text('3 j')),
                ButtonSegment(value: 7, label: Text('7 j')),
                ButtonSegment(value: 14, label: Text('14 j')),
                ButtonSegment(value: 30, label: Text('30 j')),
              ],
              selected: state.expiryThresholds.toSet(),
              onSelectionChanged: (selection) {
                controller.setExpiryThresholds(selection.toList()..sort());
              },
            ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: const Icon(Icons.calendar_today),
              title: const Text(AppStrings.firstDayOfWeekTitle),
              subtitle: Text(
                state.firstDayOfWeek == 'monday' ? 'Lundi' : 'Dimanche',
              ),
              trailing: Switch(
                value: state.firstDayOfWeek == 'monday',
                onChanged: (value) =>
                    controller.setFirstDayOfWeek(value ? 'monday' : 'sunday'),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.date_range),
              title: const Text(AppStrings.fiscalYearStartTitle),
              subtitle: Text(
                state.fiscalYearStart == null
                    ? 'Début du mois courant'
                    : DateFormat('dd/MM/yyyy').format(state.fiscalYearStart!),
              ),
              trailing: const Icon(Icons.edit),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: state.fiscalYearStart ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null) controller.setFiscalYearStart(picked);
              },
            ),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(AppStrings.cashAccountsTitle),
            const SizedBox(height: 8),
            ...state.cashAccounts.map(
              (account) => ListTile(
                leading: const Icon(Icons.account_balance_wallet),
                title: Text(account.$1),
                subtitle: Text('Type : ${account.$2}'),
              ),
            ),
          ],
        );
      case 5:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller.pinController,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 8,
              decoration: const InputDecoration(
                labelText: AppStrings.pinTitle,
                hintText: AppStrings.pinHint,
              ),
            ),
            const SizedBox(height: 16),
            CheckboxListTile(
              title: const Text(AppStrings.demoButton),
              subtitle: const Text(AppStrings.demoConfirmation),
              value: state.loadDemo,
              onChanged: (value) => controller.setLoadDemo(value ?? false),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
