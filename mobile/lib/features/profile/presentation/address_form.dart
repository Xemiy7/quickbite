import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../auth/application/auth_controller.dart';
import '../../orders/application/order_providers.dart';
import '../data/address_repository.dart';

final _phonePattern = RegExp(r'^\+?[0-9 ]{7,20}$');

/// Opens the address form in a bottom sheet. Returns the saved address, or null if dismissed.
Future<Address?> showAddressForm(
  BuildContext context,
  WidgetRef ref, {
  Address? existing,
}) {
  return showModalBottomSheet<Address>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: QbRadius.sheet),
    builder: (_) => AddressForm(existing: existing),
  );
}

class AddressForm extends ConsumerStatefulWidget {
  const AddressForm({super.key, this.existing});

  final Address? existing;

  @override
  ConsumerState<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<AddressForm> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(
    text: widget.existing?.label ?? 'Home',
  );
  late final _recipient = TextEditingController(
    text: widget.existing?.recipient ?? ref.read(currentUserProvider)?.name ?? '',
  );
  late final _phone = TextEditingController(
    text: widget.existing?.phone ?? ref.read(currentUserProvider)?.phone ?? '',
  );
  late final _line = TextEditingController(
    text: widget.existing?.addressLine ?? '',
  );
  late final _city = TextEditingController(
    text: widget.existing?.city ?? 'Lagos',
  );
  late final _instructions = TextEditingController(
    text: widget.existing?.instructions ?? '',
  );
  late bool _isDefault = widget.existing?.isDefault ?? false;
  bool _busy = false;
  String? _error;
  Map<String, List<String>> _fieldErrors = const {};

  @override
  void dispose() {
    for (final c in [_label, _recipient, _phone, _line, _city, _instructions]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v, String what, String field, {int min = 2}) {
    if ((v ?? '').trim().length < min) return 'Enter $what.';
    return _fieldErrors[field]?.first;
  }

  Future<void> _save() async {
    setState(() => _fieldErrors = const {});
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final input = AddressInput(
      label: _label.text.trim(),
      recipient: _recipient.text.trim(),
      phone: _phone.text.trim(),
      addressLine: _line.text.trim(),
      city: _city.text.trim(),
      instructions: _instructions.text.trim().isEmpty ? null : _instructions.text.trim(),
      isDefault: _isDefault,
    );
    try {
      final repo = ref.read(addressRepositoryProvider);
      final saved = widget.existing == null ? await repo.create(input) : await repo.update(widget.existing!.id, input);
      if (mounted) Navigator.pop(context, saved);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.fieldErrors;
        _error = e.fieldErrors.isEmpty ? e.message : null;
      });
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          QbSpace.page,
          QbSpace.xl,
          QbSpace.page,
          QbSpace.xl,
        ),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'New address' : 'Edit address',
                style: text.titleLarge,
              ),
              const SizedBox(height: QbSpace.lg),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: QbSpace.md),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: QbColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              TextFormField(
                controller: _label,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  hintText: 'Home, Work…',
                ),
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                validator: (v) => _required(v, 'a label', 'label', min: 1),
              ),
              const SizedBox(height: QbSpace.md),
              TextFormField(
                controller: _recipient,
                decoration: const InputDecoration(labelText: 'Recipient name'),
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(80)],
                validator: (v) => _required(v, 'the recipient', 'recipient'),
              ),
              const SizedBox(height: QbSpace.md),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'Phone',
                  hintText: '+234 800 000 0000',
                ),
                keyboardType: TextInputType.phone,
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (!_phonePattern.hasMatch(value)) return 'Enter a valid phone number.';
                  return _fieldErrors['phone']?.first;
                },
              ),
              const SizedBox(height: QbSpace.md),
              TextFormField(
                controller: _line,
                decoration: const InputDecoration(labelText: 'Street address'),
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(160)],
                validator: (v) => _required(v, 'the street address', 'addressLine', min: 5),
              ),
              const SizedBox(height: QbSpace.md),
              TextFormField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'City'),
                textCapitalization: TextCapitalization.words,
                inputFormatters: [LengthLimitingTextInputFormatter(60)],
                validator: (v) => _required(v, 'the city', 'city'),
              ),
              const SizedBox(height: QbSpace.md),
              TextFormField(
                controller: _instructions,
                decoration: const InputDecoration(
                  labelText: 'Instructions for the rider (optional)',
                ),
                inputFormatters: [LengthLimitingTextInputFormatter(200)],
              ),
              SwitchListTile(
                value: _isDefault,
                contentPadding: EdgeInsets.zero,
                title: const Text('Use as my default address'),
                onChanged: (v) => setState(() => _isDefault = v),
              ),
              const SizedBox(height: QbSpace.md),
              PrimaryButton(
                label: 'Save address',
                busy: _busy,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
