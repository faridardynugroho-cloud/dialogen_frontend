import 'package:flutter/material.dart';
import '../screens/home_screen.dart';
import '../screens/join_room_screen.dart';
import '../screens/create_room_screen.dart';
import '../screens/lobby_screen.dart';
import '../screens/game_page_screen.dart';
import '../screens/final_score_screen.dart';
import '../screens/settings_screen.dart';

class AppRouter {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/':
        return MaterialPageRoute(builder: (_) => const HomeScreen());
        
      case '/settings':
        return MaterialPageRoute(builder: (_) => const SettingsScreen());

      case '/create-room':
        return MaterialPageRoute(builder: (_) => const CreateRoomScreen());

      case '/join-room':
        return MaterialPageRoute(
          builder: (_) => const JoinRoomScreen(),
          settings: settings,
        );

      case '/lobby':
        return MaterialPageRoute(
          builder: (_) => const LobbyScreen(),
          settings: settings, // ← tambahkan ini
        );

      case '/game':
        return MaterialPageRoute(builder: (_) => const GameScreen(),
         settings: settings,
         );

      default:
        return MaterialPageRoute(
          builder: (_) =>
              Scaffold(body: Center(child: Text('404 — ${settings.name}'))),
        );
    }
  }
}
