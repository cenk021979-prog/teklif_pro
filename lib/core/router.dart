import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'constants.dart';
import 'workspace.dart';
import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/devices/devices_screen.dart';
import '../screens/devices/qr_login_scanner_screen.dart';
import '../screens/home/company_home_screen.dart';
import '../screens/notifications/notification_settings_screen.dart';
import '../screens/customers/customers_screen.dart';
import '../screens/customers/customer_detail_screen.dart';
import '../screens/customers/customer_form_screen.dart';
import '../screens/products/product_detail_screen.dart';
import '../screens/products/product_form_screen.dart';
import '../screens/products/products_screen.dart';
import '../screens/service_requests/service_requests_screen.dart';
import '../screens/service_requests/service_request_detail_screen.dart';
import '../screens/service_requests/service_request_form_screen.dart';
import '../screens/quotes/quotes_screen.dart';
import '../screens/quotes/quote_detail_screen.dart';
import '../screens/quotes/quote_form_screen.dart';
import '../screens/visits/visits_screen.dart';
import '../screens/visits/visit_detail_screen.dart';
import '../screens/visits/service_form_screen.dart';
import '../screens/visits/visit_edit_screen.dart';
import '../screens/invoices/invoices_screen.dart';
import '../screens/invoices/invoice_detail_screen.dart';
import '../screens/invoices/invoice_form_screen.dart';
import '../screens/projects/projects_screen.dart';
import '../screens/accounting/accounting_screen.dart';
import '../screens/documents/document_draft_screen.dart';
import '../screens/documents/document_drafts_screen.dart';
import '../screens/documents/document_rules_screen.dart';
import '../screens/quotes/quote_comparison_screen.dart';
import '../screens/system/system_status_screen.dart';
import '../screens/workspaces/accounting_home_screen.dart';
import '../screens/workspaces/admin_home_screen.dart';
import '../screens/workspaces/profile_screen.dart';
import '../screens/workspaces/sales_home_screen.dart';
import '../screens/workspaces/service_home_screen.dart';
import '../screens/workspaces/users_screen.dart';

/// Oturuma ve yetkiye göre yönlendirme. Oturum açıksa tanıtım/giriş ekranları
/// ve eski `/panel` adresi kişinin açılış ekranına gider; yetkisi olmayan
/// bölüm açılmaz (kişinin kendi ana sayfasına döner).
String? appRedirect({
  required bool loggedIn,
  required String location,
  User? user,
}) {
  final home = Workspace.homeRoute(user);
  if (isDisabledFeatureRoute(location)) return loggedIn ? home : '/login';
  final onAuth = location == '/login' || location == '/register';
  final isPublic = location == '/' || onAuth;

  if (!loggedIn && !isPublic) return '/login';
  if (!loggedIn) return null;
  if (onAuth || location == '/' || location == '/panel') return home;
  if (!Workspace.canOpen(user, location)) return home;
  return null;
}

/// Sunucuda karşılığı olmayan özelliklerin ekranları (bkz. [AppConstants]).
/// Web'de adres çubuğundan da açılamazlar.
bool isDisabledFeatureRoute(String location) =>
    (!AppConstants.selfRegistration && location == '/register') ||
    (!AppConstants.deviceSessions && location.startsWith('/devices')) ||
    (!AppConstants.pushNotifications && location == '/notifications');

GoRouter buildRouter(BuildContext context) {
  final auth = Provider.of<AuthProvider>(context, listen: false);

  return GoRouter(
    initialLocation: '/',
    redirect: (ctx, state) => appRedirect(
      loggedIn: auth.isLoggedIn,
      location: state.matchedLocation,
      user: auth.user,
    ),
    refreshListenable: auth,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const CompanyHomeScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/panel', builder: (_, _) => const DashboardScreen()),
      GoRoute(path: '/satis', builder: (_, _) => const SalesHomeScreen()),
      GoRoute(path: '/servis', builder: (_, _) => const ServiceHomeScreen()),
      GoRoute(
        path: '/muhasebe',
        builder: (_, _) => const AccountingHomeScreen(),
      ),
      GoRoute(path: '/yonetim', builder: (_, _) => const AdminHomeScreen()),
      GoRoute(path: '/profil', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/kullanicilar', builder: (_, _) => const UsersScreen()),
      GoRoute(path: '/devices', builder: (_, _) => const DevicesScreen()),
      GoRoute(
        path: '/devices/qr-login',
        builder: (_, _) => const QrLoginScannerScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationSettingsScreen(),
      ),
      GoRoute(path: '/products', builder: (_, _) => const ProductsScreen()),
      GoRoute(
        path: '/products/new',
        builder: (_, s) =>
            ProductFormScreen(returnTo: s.uri.queryParameters['returnTo']),
      ),
      GoRoute(
        path: '/products/:id/edit',
        builder: (_, s) => ProductFormScreen(
          productId: int.parse(s.pathParameters['id']!),
          returnTo: s.uri.queryParameters['returnTo'],
        ),
      ),
      GoRoute(
        path: '/products/:id',
        builder: (_, s) =>
            ProductDetailScreen(productId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(path: '/customers', builder: (_, _) => const CustomersScreen()),
      GoRoute(
        path: '/customers/new',
        builder: (_, s) =>
            CustomerFormScreen(returnTo: s.uri.queryParameters['returnTo']),
      ),
      GoRoute(
        path: '/customers/:id/edit',
        builder: (_, s) => CustomerFormScreen(
          customerId: int.parse(s.pathParameters['id']!),
          returnTo: s.uri.queryParameters['returnTo'],
        ),
      ),
      GoRoute(
        path: '/customers/:id',
        builder: (_, s) => CustomerDetailScreen(
          customerId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/service-requests',
        builder: (_, _) => const ServiceRequestsScreen(),
      ),
      GoRoute(
        path: '/service-requests/new',
        builder: (_, _) => const ServiceRequestFormScreen(),
      ),
      GoRoute(
        path: '/service-requests/:id/edit',
        builder: (_, s) => ServiceRequestFormScreen(
          requestId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/service-requests/:id',
        builder: (_, s) => ServiceRequestDetailScreen(
          requestId: int.parse(s.pathParameters['id']!),
        ),
      ),
      GoRoute(path: '/quotes', builder: (_, _) => const QuotesScreen()),
      GoRoute(path: '/projects', builder: (_, _) => const ProjectsScreen()),
      GoRoute(path: '/accounting', builder: (_, _) => const AccountingScreen()),
      GoRoute(
        path: '/documents',
        builder: (_, _) => const DocumentDraftsScreen(),
      ),
      GoRoute(
        path: '/documents/rules',
        builder: (_, _) => const DocumentRulesScreen(),
      ),
      GoRoute(
        path: '/documents/:id',
        builder: (_, s) =>
            DocumentDraftScreen(draftId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(path: '/system', builder: (_, _) => const SystemStatusScreen()),
      GoRoute(
        path: '/quotes/compare',
        builder: (_, _) => const QuoteComparisonScreen(),
      ),
      GoRoute(path: '/quotes/new', builder: (_, _) => const QuoteFormScreen()),
      GoRoute(
        path: '/quotes/:id/edit',
        builder: (_, s) =>
            QuoteFormScreen(quoteId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/quotes/:id',
        builder: (_, s) => QuoteDetailScreen(
          quoteId: int.parse(s.pathParameters['id']!),
          warningVisit: s.extra,
        ),
      ),
      GoRoute(path: '/visits', builder: (_, _) => const VisitsScreen()),
      // TP-021: yeni servis sade mobil formla; düzenleme kaydın sürümüne göre.
      GoRoute(
        path: '/visits/new',
        // ?request=<id>: talep (ör. takip talebi) için açılan servis formu.
        builder: (_, s) => ServiceFormScreen(
          serviceRequestId: int.tryParse(
            s.uri.queryParameters['request'] ?? '',
          ),
        ),
      ),
      GoRoute(
        path: '/visits/:id/edit',
        builder: (_, s) =>
            VisitEditScreen(visitId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/visits/:id',
        builder: (_, s) =>
            VisitDetailScreen(visitId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(path: '/invoices', builder: (_, _) => const InvoicesScreen()),
      GoRoute(
        path: '/invoices/new',
        builder: (_, _) => const InvoiceFormScreen(),
      ),
      GoRoute(
        path: '/invoices/:id/edit',
        builder: (_, s) =>
            InvoiceFormScreen(invoiceId: int.parse(s.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/invoices/:id',
        builder: (_, s) =>
            InvoiceDetailScreen(invoiceId: int.parse(s.pathParameters['id']!)),
      ),
    ],
  );
}
