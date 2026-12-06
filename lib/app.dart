import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'backend/constants/app_constants.dart';
import 'frontend/localization/app_localizations.dart';
import 'frontend/localization/locale_provider.dart';
import 'backend/services/auth_service.dart';
import 'backend/services/billing_service.dart';
import 'backend/services/firestore_service.dart';
import 'backend/services/messaging_service.dart';
import 'backend/services/storage_service.dart';
import 'frontend/theme/app_theme.dart';
import 'backend/providers/auth_provider.dart';
import 'frontend/screens/auth/role_router_screen.dart';
import 'backend/providers/discovery_provider.dart';
import 'backend/providers/owner_provider.dart';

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
