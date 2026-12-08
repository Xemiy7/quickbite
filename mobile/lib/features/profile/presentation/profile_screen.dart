import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/application/auth_controller.dart';
import '../../notifications/notifications.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _editProfile(BuildContext context, WidgetRef ref) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditProfileDialog(name: user.name, phone: user.phone),
    );
    if (saved == true && context.mounted) showSnack(context, 'Profile updated.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final reduceMotion = ref.watch(reduceMotionProvider);
    final text = Theme.of(context).textTheme;
    if (user == null) return const Scaffold(body: SizedBox.shrink());

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: context.centered(
          const EdgeInsets.fromLTRB(
            QbSpace.page,
            QbSpace.sm,
            QbSpace.page,
            QbSpace.xxxl,
          ),
        ),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: QbColors.tangerineSoft,
                foregroundColor: QbColors.tangerineDeep,
                child: Text(
                  user.name.isEmpty ? '?' : user.name.characters.first.toUpperCase(),
                  style: text.titleLarge,
                ),
              ),
              const SizedBox(width: QbSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name, style: text.titleLarge),
                    Text(
                      user.email,
                      style: text.bodyMedium?.copyWith(color: QbColors.muted),
                    ),
                    if (user.phone != null)
                      Text(
                        user.phone!,
                        style: text.bodyMedium?.copyWith(color: QbColors.muted),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit profile',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editProfile(context, ref),
              ),
            ],
          ),
          const SizedBox(height: QbSpace.xl),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.place_outlined),
                  title: const Text('Addresses'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/profile/addresses'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Order history'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go('/orders'),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.motion_photos_off_outlined),
                  title: const Text('Reduce motion'),
                  subtitle: const Text(
                    'Replace movement with simple fades and instant changes.',
                  ),
                  value: reduceMotion,
                  onChanged: (v) => unawaited(ref.read(reduceMotionProvider.notifier).set(v)),
                ),
              ],
            ),
          ),
          const SizedBox(height: QbSpace.xl),
          const _Notifications(),
          const SizedBox(height: QbSpace.xl),
          OutlinedButton.icon(
            onPressed: () => unawaited(ref.read(authControllerProvider.notifier).signOut()),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
          ),
          const SizedBox(height: QbSpace.lg),
          Text(
            'QuickBite is a portfolio demo. Restaurants, dishes and people are fictional, payments are simulated, '
            'and order progress is produced by a demo restaurant simulator.',
            style: text.bodySmall?.copyWith(color: QbColors.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Notifications extends ConsumerWidget {
  const _Notifications();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(notificationsProvider);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Order updates',
          trailing: notifications.value?.any((n) => !n.read) ?? false
              ? TextButton(
                  onPressed: () async {
                    try {
                      await ref.read(notificationsRepositoryProvider).markAllRead();
                      ref.invalidate(notificationsProvider);
                    } on ApiException catch (e) {
                      if (context.mounted) showSnack(context, e.message);
                    }
                  },
                  child: const Text('Mark all read'),
                )
              : null,
        ),
        notifications.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(QbSpace.lg),
            child: LinearProgressIndicator(color: QbColors.tangerine),
          ),
          error: (e, _) => ErrorView(
            error: e,
            compact: true,
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
          data: (list) => list.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: QbSpace.md),
                  child: Text(
                    'Updates about your orders will appear here.',
                    style: text.bodyMedium?.copyWith(color: QbColors.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final n in list.take(8))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          n.read ? Icons.notifications_none_rounded : Icons.notifications_active_rounded,
                          color: n.read ? QbColors.muted : QbColors.tangerineDeep,
                        ),
                        title: Text(
                          n.title,
                          style: n.read ? null : const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${n.body}\n${DateFormat('d MMM, HH:mm').format(n.createdAt)}',
                        ),
                        isThreeLine: true,
                        onTap: n.orderId == null ? null : () => context.push('/orders/${n.orderId}'),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog({required this.name, required this.phone});

  final String name;
  final String? phone;

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late final _phone = TextEditingController(text: widget.phone ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final phone = _phone.text.trim();
      await ref
          .read(authControllerProvider.notifier)
          .updateProfile(
            name: _name.text.trim(),
            phone: phone.isEmpty ? null : phone,
          );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit profile'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) Text(_error!, style: const TextStyle(color: QbColors.error)),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your name.' : null,
            ),
            const SizedBox(height: QbSpace.md),
            TextFormField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)'),
              keyboardType: TextInputType.phone,
              validator: (v) {
                final value = (v ?? '').trim();
                return value.isEmpty || RegExp(r'^\+?[0-9 ]{7,20}$').hasMatch(value)
                    ? null
                    : 'Enter a valid phone number.';
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
