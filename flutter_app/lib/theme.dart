import 'package:flutter/material.dart';

const kBgA = Color(0xFFE9EEF1);
const kBgB = Color(0xFFD9E2E8);
const kBgC = Color(0xFFF0ECE5);
const kInk = Color(0xFF25313A);
const kInk2 = Color(0xFF5D6D78);
const kInk3 = Color(0xFF8D9AA4);
const kGold = Color(0xFFA38A5C);
const kAccent = Color(0xFF47606E);
const kDanger = Color(0xFF8B4A45);
const kGlass = Color(0x75FFFFFF);
const kGlass2 = Color(0xA8FFFFFF);
const kLine = Color(0x212B3C46);
const kLineHi = Color(0xB8FFFFFF);

const kBgGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kBgA, kBgB, kBgC],
  stops: [0.0, 0.48, 1.0],
);

const kShadow = [
  BoxShadow(color: Color(0x1A3E5460), blurRadius: 30, offset: Offset(0, 10)),
];

ThemeData buildAsterTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: kBgB,
    colorScheme: const ColorScheme.light(
      primary: kAccent,
      secondary: kGold,
      surface: kBgA,
    ),
    splashFactory: NoSplash.splashFactory,
  );
}

void asterToast(BuildContext context, String text) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(text, style: const TextStyle(fontSize: 13, letterSpacing: 0.5)),
      duration: const Duration(milliseconds: 1400),
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xEB25313A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      margin: const EdgeInsets.fromLTRB(48, 0, 48, 96),
    ),
  );
}
