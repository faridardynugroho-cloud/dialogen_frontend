import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'utils/app_router.dart';
import '../services/ad_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AdService.instance.initialize();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  runApp(const DialogenApp());
}

class DialogenApp extends StatelessWidget {
  const DialogenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scrollBehavior: const _NoOverscrollBehavior(),
      title: 'Dialogen',
      debugShowCheckedModeBanner: false,
      // theme tidak pakai AppTheme dulu — langsung ThemeData
      theme: ThemeData(
        brightness: Brightness.light,
        fontFamily: 'Inter',
      ),
      initialRoute: '/',
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}

class _NoOverscrollBehavior extends ScrollBehavior {
  const _NoOverscrollBehavior();
}