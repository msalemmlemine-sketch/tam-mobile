import 'package:flutter/material.dart';

import '../repositories/user_repository.dart';
import '../services/auth_service.dart';
import 'auth/change_password_screen.dart';
import 'auth/login_screen.dart';
import 'root_shell.dart';

/// يقرر عند فتح التطبيق: هل هناك جلسة نشطة (يذهب للواجهة الرئيسية)
/// أم يجب تسجيل الدخول من جديد (لا توجد جلسة، أو انتهت بسبب الخمول).
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  final _auth = AuthService();
  late Future<AppUser?> _sessionValid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessionValid = _check();
  }

  Future<AppUser?> _check() async {
    try {
      final hasSession = await _auth.hasActiveSession();
      if (!hasSession) return null;
      final user = await _auth.currentUser();
      if (user == null || !user.isActive) {
        await _auth.logout();
        return null;
      }
      final expired = await _auth.isSessionExpired();
      if (expired) {
        await _auth.logout();
        return null;
      }
      await _auth.refreshActivity();
      return user;
    } catch (_) {
      // أي خطأ غير متوقع (غالباً انقطاع شبكة) يُعامَل كغياب جلسة
      // صالحة بدل تعليق الشاشة على دائرة تحميل دائمة.
      return null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() => _sessionValid = _check());
    } else if (state == AppLifecycleState.paused) {
      _auth.refreshActivity();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppUser?>(
      future: _sessionValid,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snapshot.data;
        if (user == null) return const LoginScreen();
        if (user.mustChangePassword)
          return ChangePasswordScreen(userId: user.id);
        return RootShell(key: ValueKey((user.id, user.role)));
      },
    );
  }
}
