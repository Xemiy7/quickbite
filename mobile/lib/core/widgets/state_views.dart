import 'package:material_ui/material_ui.dart';

import '../motion/motion_widgets.dart';
import '../networking/api_exception.dart';
import '../theme/tokens.dart';

/// A friendly error with a retry action. Offline errors get an offline illustration and copy.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    this.compact = false,
  });

  final Object error;
  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final offline = error is ApiException && (error as ApiException).isNetwork;
    return _Message(
      icon: offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      title: offline ? "You're offline" : 'Something went wrong',
      message: describeError(error),
      compact: compact,
      action: OutlinedButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('Try again'),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => _Message(icon: icon, title: title, message: message, action: action);
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? QbSpace.lg : QbSpace.xxxl),
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 56 : 76,
                height: compact ? 56 : 76,
                decoration: const BoxDecoration(
                  color: QbColors.tangerineSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: compact ? 28 : 36,
                  color: QbColors.tangerineDeep,
                ),
              ),
              const SizedBox(height: QbSpace.lg),
              Text(title, style: text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: QbSpace.sm),
              Text(
                message,
                style: text.bodyMedium?.copyWith(color: QbColors.muted),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[
                const SizedBox(height: QbSpace.xl),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton for a vertical list of cards while content loads.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 4, this.imageHeight = 150});

  final int count;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Shimmer(
        child: Column(
          children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  QbSpace.page,
                  0,
                  QbSpace.page,
                  QbSpace.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: imageHeight, radius: QbRadius.md),
                    const SizedBox(height: QbSpace.md),
                    const SkeletonBox(width: 180, height: 16),
                    const SizedBox(height: QbSpace.sm),
                    const SkeletonBox(width: 120, height: 12),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
