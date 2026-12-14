import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/app_theme.dart';
import 'core/fcm_service.dart';
import 'core/router.dart';
import 'widgets/call_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  await Firebase.initializeApp();

  runApp(const ProviderScope(child: AstroBhushanUserApp()));
}

class AstroBhushanUserApp extends ConsumerStatefulWidget {
  const AstroBhushanUserApp({super.key});

  @override
  ConsumerState<AstroBhushanUserApp> createState() => _AstroBhushanUserAppState();
}

class _AstroBhushanUserAppState extends ConsumerState<AstroBhushanUserApp> {
  bool _fcmInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Init FCM once after first build so we have a valid WidgetRef
    if (!_fcmInitialized) {
      _fcmInitialized = true;
      FcmService.instance.init(ref).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Astro Bhushan',
      theme: AppTheme.light,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      // Keeps an ongoing call alive above every screen + the top call banner
      builder: (context, child) =>
          CallHost(child: child ?? const SizedBox.shrink()),
    );
  }
}
