import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/localization/app_localizations.dart';
import 'core/localization/locale_provider.dart';
import 'core/services/auth_service.dart';
import 'core/services/billing_service.dart';
import 'core/services/firestore_service.dart';
import 'core/services/messaging_service.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/auth/screens/role_router_screen.dart';
import 'features/discovery/providers/discovery_provider.dart';
import 'features/owner/providers/owner_provider.dart';

class RentalManagementApp extends StatelessWidget {
  const RentalManagementApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AuthService>(create: (_) => AuthService()),
        Provider<StorageService>(create: (_) => StorageService()),
        Provider<MessagingService>(create: (_) => MessagingService()),
        Provider<BillingService>(create: (_) => BillingService()),
        Provider<FirestoreService>(
          create: (ctx) => FirestoreService(
            messaging: ctx.read<MessagingService>(),
          ),
        ),
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<AuthStateProvider>(
          create: (ctx) => AuthStateProvider(
            authService: ctx.read<AuthService>(),
            messagingService: ctx.read<MessagingService>(),
          ),
        ),
        ChangeNotifierProvider<OwnerStateProvider>(
          create: (ctx) => OwnerStateProvider(
            firestoreService: ctx.read<FirestoreService>(),
            billingService: ctx.read<BillingService>(),
          ),
        ),
        ChangeNotifierProvider<DiscoveryProvider>(
          create: (_) => DiscoveryProvider(),
        ),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, _) {
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme(),
            locale: localeProvider.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const RoleRouterScreen(),
          );
        },
      ),
    );
  }
}
