import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../auth/application/auth_controller.dart';
import '../application/favourites_controller.dart';
import '../data/favourites_repository.dart';

/// Save / unsave a restaurant or dish. Guests are asked to sign in first.
class HeartButton extends ConsumerStatefulWidget {
  const HeartButton({
    super.key,
    required this.favourite,
    required this.name,
    this.onImage = false,
  });

  final FavouriteKey favourite;
  final String name;
  final bool onImage;

  @override
  ConsumerState<HeartButton> createState() => _HeartButtonState();
}

class _HeartButtonState extends ConsumerState<HeartButton> {
  bool _pop = false;

  Future<void> _toggle() async {
    if (ref.read(currentUserProvider) == null) {
      // Saving needs an account. After signing in the hearts reload with the account's saved items,
      // so the customer taps again rather than us toggling against a list that is still loading.
      unawaited(context.push<bool>('/sign-in'));
      return;
    }
    setState(() => _pop = true);
    final error = await ref.read(favouriteIdsProvider.notifier).toggle(widget.favourite);
    if (!mounted) return;
    setState(() => _pop = false);
    if (error != null) showSnack(context, error);
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(
      favouriteIdsProvider.select((ids) => ids.contains(widget.favourite)),
    );
    return Semantics(
      toggled: saved,
      label: saved ? 'Remove ${widget.name} from favourites' : 'Save ${widget.name} to favourites',
      excludeSemantics: true,
      child: IconButton(
        onPressed: _toggle,
        style: widget.onImage
            ? IconButton.styleFrom(
                backgroundColor: QbColors.surface.withValues(alpha: 0.92),
              )
            : null,
        icon: AnimatedScale(
          scale: _pop && !context.reduceMotion ? 1.25 : 1,
          duration: context.motion(QbDurations.quick),
          curve: Curves.easeOutBack,
          child: AnimatedSwitcher(
            duration: context.motion(QbDurations.quick),
            child: Icon(
              saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey(saved),
              color: saved ? QbColors.tangerineDeep : QbColors.charcoal,
            ),
          ),
        ),
      ),
    );
  }
}
