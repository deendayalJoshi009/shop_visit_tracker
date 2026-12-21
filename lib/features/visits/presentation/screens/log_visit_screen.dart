import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_providers.dart';
import '../../domain/visit.dart';
import '../../domain/visit_outcome.dart';

class LogVisitScreen extends ConsumerStatefulWidget {
  const LogVisitScreen({super.key});

  @override
  ConsumerState<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends ConsumerState<LogVisitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopController = TextEditingController();
  final _noteController = TextEditingController();
  VisitOutcome? _outcome;
  bool _saving = false;

  @override
  void dispose() {
    _shopController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final engine = await ref.read(visitSyncEngineProvider.future);
      final visit = Visit.newVisit(
        shopName: _shopController.text,
        outcome: _outcome!,
        note: _noteController.text,
      );
      await engine.saveVisit(visit);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Visit could not be saved on this device. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Log Visit')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Visit details',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Save your visit even when you are offline.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _shopController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Shop name *',
                      hintText: 'Enter shop name',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a shop name'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<VisitOutcome>(
                    initialValue: _outcome,
                    decoration: const InputDecoration(labelText: 'Outcome *'),
                    items: [
                      for (final outcome in VisitOutcome.values)
                        DropdownMenuItem(
                          value: outcome,
                          child: Text(outcome.label),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _outcome = value),
                    validator: (value) =>
                        value == null ? 'Choose an outcome' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _noteController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.newline,
                    keyboardType: TextInputType.multiline,
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      hintText: 'Add a short note',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save Visit'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
