import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/auth_screens.dart';
import '../../features/auth/presentation/launch_screen.dart';
import '../../features/auth/presentation/onboarding_screen.dart';
import '../../features/cart/presentation/cart_screen.dart';
import '../../features/catalog/presentation/discover_screen.dart';
import '../../features/catalog/presentation/dish_screen.dart';
import '../../features/catalog/presentation/restaurant_screen.dart';
import '../../features/catalog/presentation/search_screen.dart';
import '../../features/checkout/presentation/checkout_screen.dart';
import '../../features/checkout/presentation/payment_screen.dart';
import '../../features/favourites/presentation/favourites_screen.dart';
import '../../features/orders/presentation/order_tracking_screen.dart';
import '../../features/orders/presentation/orders_screen.dart';
import '../../features/profile/presentation/addresses_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../motion/motion.dart';
import '../providers.dart';
import 'app_shell.dart';

/// Set by the launch screen once its brand reveal has played.
final launchCompleteProvider = NotifierProvider<LaunchComplete, bool>(
  LaunchComplete.new,
);

class LaunchComplete extends Notifier<bool> {
  @override
  bool build() => false;

  void complete() => state = true;
}

/// Routes that need a signed-in customer. Browsing, search and the cart work as a guest.
const _protected = [
  '/checkout',
  '/payment',
  '/orders',
  '/favourites',
  '/profile',
];

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(authControllerProvider, (_, _) => refresh.value++)
    ..listen(launchCompleteProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: '/launch',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final launched = ref.read(launchCompleteProvider);
      final path = state.uri.path;

      if (auth is AuthRestoring || !launched) return path == '/launch' ? null : '/launch';
      if (path == '/launch') {
        return ref.read(preferencesProvider).onboardingSeen ? '/discover' : '/onboarding';
      }

      final signedIn = auth is SignedIn;
      if (!signedIn && _protected.any((p) => path == p || path.startsWith('$p/'))) {
        return '/sign-in?from=${Uri.encodeComponent(state.uri.toString())}';
      }
      if (signedIn && (path == '/sign-in' || path == '/register')) {
        final from = state.uri.queryParameters['from'];
        return from != null && from.startsWith('/') ? from : '/discover';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/launch', builder: (_, _) => const LaunchScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/sign-in',
        pageBuilder: (context, s) => _fadeThrough(
          context,
          s,
          SignInScreen(from: s.uri.queryParameters['from']),
        ),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (context, s) => _fadeThrough(
          context,
          s,
          RegisterScreen(from: s.uri.queryParameters['from']),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                builder: (_, _) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/favourites',
                builder: (_, _) => const FavouritesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/restaurant/:id',
        builder: (_, s) => RestaurantScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/dish/:id',
        builder: (_, s) => DishScreen(
          id: s.pathParameters['id']!,
          heroPrefix: s.uri.queryParameters['hero'] ?? 'menu',
        ),
      ),
      GoRoute(
        path: '/cart',
        pageBuilder: (context, s) => _slideUp(context, s, const CartScreen()),
      ),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(
        path: '/payment/:orderId',
        builder: (_, s) => PaymentScreen(orderId: s.pathParameters['orderId']!),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) => OrderTrackingScreen(orderId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/profile/addresses',
        builder: (_, _) => const AddressesScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// The cart rises from the bottom: it is a layer over browsing, not a new place.
Page<void> _slideUp(BuildContext context, GoRouterState state, Widget child) {
  final reduced = context.reduceMotion;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: reduced ? Duration.zero : QbDurations.emphasized,
    reverseTransitionDuration: reduced ? Duration.zero : QbDurations.standard,
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: QbCurves.emphasized,
        reverseCurve: QbCurves.exit,
      );
      return SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(curved),
        child: FadeTransition(opacity: curved, child: child),
      );
    },
  );
}

Page<void> _fadeThrough(
  BuildContext context,
  GoRouterState state,
  Widget child,
) {
  final reduced = context.reduceMotion;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: reduced ? Duration.zero : QbDurations.standard,
    transitionsBuilder: (context, animation, secondary, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: QbCurves.standard),
      child: child,
    ),
  );
}
