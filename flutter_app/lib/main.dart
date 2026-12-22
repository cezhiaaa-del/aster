import 'dart:async';

import 'package:flutter/material.dart';

import 'chat_page.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AsterApp());
}

class AsterApp extends StatelessWidget {
  const AsterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aster',
      debugShowCheckedModeBanner: false,
      theme: buildAsterTheme(),
      home: const SplashGate(),
    );
  }
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _showSplash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ChatPage()),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !_showSplash,
            child: AnimatedOpacity(
              opacity: _showSplash ? 1 : 0,
              duration: const Duration(milliseconds: 300),
              child: const _Splash(),
            ),
          ),
        ),
      ],
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF6F4F1),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 11,
            height: 11,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: kGold,
            ),
          ),
          const SizedBox(height: 28),
          const Text(
            'Aster',
            style: TextStyle(
              fontFamily: 'serif',
              fontSize: 30,
              fontWeight: FontWeight.w500,
              letterSpacing: 6.0,
              color: kInk,
            ),
          ),
          Container(
            width: 34,
            height: 1,
            margin: const EdgeInsets.only(top: 11),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0x00A38A5C), kGold, Color(0x00A38A5C)],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'A QUIET PLACE',
            style: TextStyle(fontSize: 10, letterSpacing: 4.0, color: kGold),
          ),
        ],
      ),
    );
  }
}