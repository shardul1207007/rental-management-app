import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/enums.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/firestore_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/models.dart';
import '../../discovery/screens/vacancy_finder_screen.dart';
import '../../owner/screens/owner_dashboard_screen.dart';
import '../../owner/screens/property_setup_wizard_screen.dart';
import '../../tenant/screens/house_rules_signoff_screen.dart';
import '../../tenant/screens/tenant_dashboard_screen.dart';
import '../providers/auth_provider.dart';
import 'phone_login_screen.dart';
import 'role_selection_screen.dart';

class RoleRouterScreen extends StatelessWidget {
  const RoleRouterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStateProvider>();
    final firestore = context.read<FirestoreService>();

    if (auth.isInitializing) {
      return const _SplashLoadingView();
    }

    if (!auth.isSignedIn) {
      return const PhoneLoginScreen();
    }

    final user = auth.appUser;
    if (user == null) {
      return const RoleSelectionScreen();
    }

    if (user.role == UserRole.owner) {
      return _OwnerFlowRouter(
        user: user,
        firestore: firestore,
      );
    }

    return _TenantFlowRouter(
      user: user,
      firestore: firestore,
    );
  }
}

class _OwnerFlowRouter extends StatefulWidget {
  const _OwnerFlowRouter({
    required this.user,
    required this.firestore,
  });

  final User user;
  final FirestoreService firestore;

  @override
  State<_OwnerFlowRouter> createState() => _OwnerFlowRouterState();
}

class _OwnerFlowRouterState extends State<_OwnerFlowRouter> {
  late Stream<List<Property>> _propertiesStream;

  @override
  void initState() {
    super.initState();
    _propertiesStream = widget.firestore.watchOwnerProperties(widget.user.id);
  }

  @override
  void didUpdateWidget(covariant _OwnerFlowRouter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id) {
      _propertiesStream = widget.firestore.watchOwnerProperties(widget.user.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Property>>(
      stream: _propertiesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const _SplashLoadingView();
        }
        final properties = snapshot.data ?? const [];
        if (properties.isEmpty) {
          return PropertySetupWizardScreen(
            key: ValueKey('wizard_${widget.user.id}'),
            owner: widget.user,
          );
        }
        final activeProperty = properties.firstWhere(
          (p) => p.id == widget.user.activePropertyId,
          orElse: () => properties.first,
        );
        return OwnerDashboardScreen(
          owner: widget.user,
          property: activeProperty,
          allProperties: properties,
        );
      },
    );
  }
}

class _TenantFlowRouter extends StatefulWidget {
  const _TenantFlowRouter({
    required this.user,
    required this.firestore,
  });

  final User user;
  final FirestoreService firestore;

  @override
  State<_TenantFlowRouter> createState() => _TenantFlowRouterState();
}

class _TenantFlowRouterState extends State<_TenantFlowRouter> {
  late Stream<Tenancy?> _tenancyStream;
  String? _lastSyncedLinkKey;
  bool _checkedPreApproved = false;

  @override
  void initState() {
    super.initState();
    _tenancyStream = widget.firestore.watchActiveTenancyForUser(widget.user.id);
  }

  @override
  void didUpdateWidget(covariant _TenantFlowRouter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.id != widget.user.id) {
      _lastSyncedLinkKey = null;
      _checkedPreApproved = false;
      _tenancyStream =
          widget.firestore.watchActiveTenancyForUser(widget.user.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Tenancy?>(
      stream: _tenancyStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const _SplashLoadingView();
        }
        final activeTenancy = snapshot.data;
        if (activeTenancy == null) {
          if (snapshot.hasData &&
              !_checkedPreApproved &&
              widget.user.phoneNumber.isNotEmpty) {
            _checkedPreApproved = true;
            final authService = context.read<AuthService>();
            Future.microtask(() async {
              try {
                await authService.autoBindPreApprovedTenancy(
                  tenantUid: widget.user.id,
                  tenantPhone: widget.user.phoneNumber,
                );
              } catch (_) {}
            });
          }
          // Experience 3: Unassigned Seeker -> Public Room & Shop Vacancy Finder
          return VacancyFinderScreen(currentUser: widget.user);
        }

        if (widget.user.activePropertyId != activeTenancy.propertyId ||
            widget.user.activeTenancyId != activeTenancy.id) {
          final linkKey = '${activeTenancy.id}|${activeTenancy.propertyId}';
          if (_lastSyncedLinkKey != linkKey) {
            _lastSyncedLinkKey = linkKey;
            Future.microtask(() async {
              try {
                await widget.firestore.syncTenantActiveLinks(
                  uid: widget.user.id,
                  propertyId: activeTenancy.propertyId,
                  tenancyId: activeTenancy.id,
                );
              } catch (_) {
                _lastSyncedLinkKey = null;
              }
            });
          }
        }

        // Experience 2: Active Tenant
        if (activeTenancy.needsRulesAcceptance) {
          return HouseRulesSignoffScreen(
            user: widget.user,
            tenancy: activeTenancy,
          );
        }

        return TenantDashboardScreen(
          user: widget.user,
          tenancy: activeTenancy,
        );
      },
    );
  }
}

class _SplashLoadingView extends StatelessWidget {
  const _SplashLoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.heroGradient),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppTheme.creamWhite.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: AppTheme.creamHighlight.withValues(alpha: 0.3),
                  ),
                ),
                child: const Icon(
                  Icons.apartment_rounded,
                  size: 46,
                  color: AppTheme.creamWhite,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'RentFlow',
                style: TextStyle(
                  color: AppTheme.creamWhite,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 18),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(AppTheme.creamHighlight),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}