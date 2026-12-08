import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/application/order_providers.dart';
import '../data/address_repository.dart';
import 'address_form.dart';

class AddressesScreen extends ConsumerWidget {
  const AddressesScreen({super.key});

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() action,
    String done,
  ) async {
    try {
      await action();
      ref.invalidate(addressesProvider);
      if (context.mounted) showSnack(context, done);
    } on ApiException catch (e) {
      if (context.mounted) showSnack(context, e.message);
    }
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    Address? existing,
  ]) async {
    final saved = await showAddressForm(context, ref, existing: existing);
    if (saved != null) {
      ref.invalidate(addressesProvider);
      if (context.mounted) {
        showSnack(
          context,
          existing == null ? 'Address added.' : 'Address updated.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final addresses = ref.watch(addressesProvider);
    final repo = ref.read(addressRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Addresses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add address'),
      ),
      body: addresses.when(
        loading: () => const ListSkeleton(count: 3, imageHeight: 0),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(addressesProvider),
        ),
        data: (list) => list.isEmpty
            ? const EmptyView(
                icon: Icons.location_off_outlined,
                title: 'No saved addresses',
                message: 'Add one now so checkout is quicker.',
              )
            : ListView.separated(
                padding: context.centered(
                  const EdgeInsets.fromLTRB(
                    QbSpace.page,
                    QbSpace.sm,
                    QbSpace.page,
                    96,
                  ),
                ),
                itemCount: list.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, i) {
                  final a = list[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Row(
                      children: [
                        Text(a.label),
                        if (a.isDefault) ...[
                          const SizedBox(width: QbSpace.sm),
                          const Tag.neutral(label: 'Default'),
                        ],
                      ],
                    ),
                    subtitle: Text('${a.recipient} · ${a.phone}\n${a.oneLine}'),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Address actions',
                      onSelected: (v) async {
                        switch (v) {
                          case 'edit':
                            await _edit(context, ref, a);
                          case 'default':
                            await _run(
                              context,
                              ref,
                              () => repo.makeDefault(a.id),
                              '${a.label} is now your default.',
                            );
                          case 'delete':
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text('Delete "${a.label}"?'),
                                content: const Text(
                                  'Past orders keep their own copy of the address.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(c, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: const Text('Delete'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && context.mounted) {
                              await _run(
                                context,
                                ref,
                                () => repo.delete(a.id),
                                'Address deleted.',
                              );
                            }
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                        if (!a.isDefault)
                          const PopupMenuItem(
                            value: 'default',
                            child: Text('Make default'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
