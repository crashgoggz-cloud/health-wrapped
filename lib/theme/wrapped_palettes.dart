import 'package:flutter/material.dart';

class WrappedPalette {
  const WrappedPalette({
    required this.id,
    required this.name,
    required this.bgColors,
    required this.orb1,
    required this.orb2,
    required this.orb3,
    required this.accent,
    required this.accent2,
    required this.cardBg,
    required this.cardBorder,
    required this.textPrimary,
    required this.textMuted,
  });

  final String id;
  final String name;
  final List<Color> bgColors;
  final Color orb1;
  final Color orb2;
  final Color orb3;
  final Color accent;
  final Color accent2;
  final Color cardBg;
  final Color cardBorder;
  final Color textPrimary;
  final Color textMuted;
}

const List<WrappedPalette> kSharePalettes = [
  WrappedPalette(
    id: 'neon',
    name: 'Neon Pulse',
    bgColors: [Color(0xFF0B061F), Color(0xFF1D0E4A), Color(0xFF0A1B33)],
    orb1: Color(0x55C8FF00),
    orb2: Color(0x60FF007A),
    orb3: Color(0x4500F5D4),
    accent: Color(0xFFC8FF00),
    accent2: Color(0xFF00F5D4),
    cardBg: Color(0x16FFFFFF),
    cardBorder: Color(0x2EFFFFFF),
    textPrimary: Colors.white,
    textMuted: Color(0xB8FFFFFF),
  ),
  WrappedPalette(
    id: 'sunset',
    name: 'Sunset Blaze',
    bgColors: [Color(0xFF1A0618), Color(0xFF56123E), Color(0xFF8E2339)],
    orb1: Color(0x58FFC300),
    orb2: Color(0x68FF4D6D),
    orb3: Color(0x4CA855F7),
    accent: Color(0xFFFFD166),
    accent2: Color(0xFFFF6B9D),
    cardBg: Color(0x440F0512),
    cardBorder: Color(0x32FFFFFF),
    textPrimary: Colors.white,
    textMuted: Color(0xC6FFF0F5),
  ),
  WrappedPalette(
    id: 'acid',
    name: 'Acid Pop',
    bgColors: [Color(0xFF061A12), Color(0xFF0D3D2B), Color(0xFF061422)],
    orb1: Color(0x6200F5D4),
    orb2: Color(0x54C8FF00),
    orb3: Color(0x4638BDF8),
    accent: Color(0xFF00F5D4),
    accent2: Color(0xFFC8FF00),
    cardBg: Color(0x16FFFFFF),
    cardBorder: Color(0x3C00F5D4),
    textPrimary: Colors.white,
    textMuted: Color(0xC2E2FFF7),
  ),
  WrappedPalette(
    id: 'luxe',
    name: 'Midnight Luxe',
    bgColors: [Color(0xFF08090C), Color(0xFF151824), Color(0xFF0A0B10)],
    orb1: Color(0x528B5CF6),
    orb2: Color(0x42F43F5E),
    orb3: Color(0x3838BDF8),
    accent: Color(0xFFF8FAFC),
    accent2: Color(0xFFA78BFA),
    cardBg: Color(0x12FFFFFF),
    cardBorder: Color(0x26FFFFFF),
    textPrimary: Colors.white,
    textMuted: Color(0xBDCBD5E1),
  ),
];

/// Per-slide distinct mood palettes for the interactive Story player.
WrappedPalette paletteForSlide(String slideId) {
  switch (slideId) {
    case 'steps':
      return kSharePalettes[2]; // Acid Pop
    case 'hotdogs':
      return const WrappedPalette(
        id: 'hotdogs',
        name: 'Mustard & Ketchup',
        bgColors: [Color(0xFF1F0A07), Color(0xFF4D1812), Color(0xFF1C1308)],
        orb1: Color(0x66FFD166),
        orb2: Color(0x5EFF595E),
        orb3: Color(0x424ADE80),
        accent: Color(0xFFFFD166),
        accent2: Color(0xFFFF6B6B),
        cardBg: Color(0x1CFFFFFF),
        cardBorder: Color(0x38FFD166),
        textPrimary: Colors.white,
        textMuted: Color(0xC8FFF4E6),
      );
    case 'pizza-orbit':
      return const WrappedPalette(
        id: 'pizza-orbit',
        name: 'Pizzeria Neon',
        bgColors: [Color(0xFF1A070F), Color(0xFF47121E), Color(0xFF1A0E06)],
        orb1: Color(0x5EFFD166),
        orb2: Color(0x5EFF4D6D),
        orb3: Color(0x4022C55E),
        accent: Color(0xFFFFD166),
        accent2: Color(0xFF4ADE80),
        cardBg: Color(0x1CFFFFFF),
        cardBorder: Color(0x36FFD166),
        textPrimary: Colors.white,
        textMuted: Color(0xCCFFF5EB),
      );
    case 'peak-day':
      return kSharePalettes[1]; // Sunset Blaze
    case 'top-exercises':
      return const WrappedPalette(
        id: 'exercises',
        name: 'Electric Gold',
        bgColors: [Color(0xFF120B29), Color(0xFF2B124C), Color(0xFF0E162B)],
        orb1: Color(0x55FEE440),
        orb2: Color(0x55F97316),
        orb3: Color(0x45A855F7),
        accent: Color(0xFFFEE440),
        accent2: Color(0xFFFF6B6B),
        cardBg: Color(0x16FFFFFF),
        cardBorder: Color(0x2EFFFFFF),
        textPrimary: Colors.white,
        textMuted: Color(0xBCFFFFFF),
      );
    case 'rhythm':
      return const WrappedPalette(
        id: 'rhythm',
        name: 'Ultraviolet',
        bgColors: [Color(0xFF120724), Color(0xFF2B0F54), Color(0xFF0D1D3B)],
        orb1: Color(0x58A855F7),
        orb2: Color(0x52EC4899),
        orb3: Color(0x4200BBF9),
        accent: Color(0xFFD946EF),
        accent2: Color(0xFF38BDF8),
        cardBg: Color(0x16FFFFFF),
        cardBorder: Color(0x2EFFFFFF),
        textPrimary: Colors.white,
        textMuted: Color(0xBCFFFFFF),
      );
    case 'vitals':
      return const WrappedPalette(
        id: 'vitals',
        name: 'Ember',
        bgColors: [Color(0xFF1C0908), Color(0xFF47151B), Color(0xFF130B24)],
        orb1: Color(0x5AFF8E53),
        orb2: Color(0x55EF4444),
        orb3: Color(0x45A855F7),
        accent: Color(0xFFFF9F43),
        accent2: Color(0xFFFF6B6B),
        cardBg: Color(0x18FFFFFF),
        cardBorder: Color(0x2EFFFFFF),
        textPrimary: Colors.white,
        textMuted: Color(0xC2FFFFFF),
      );
    case 'weight':
      return const WrappedPalette(
        id: 'weight',
        name: 'Glacier Mint',
        bgColors: [Color(0xFF061520), Color(0xFF0C2E3F), Color(0xFF0A1428)],
        orb1: Color(0x5638BDF8),
        orb2: Color(0x5600F5D4),
        orb3: Color(0x42A78BFA),
        accent: Color(0xFF00F5D4),
        accent2: Color(0xFF38BDF8),
        cardBg: Color(0x18FFFFFF),
        cardBorder: Color(0x3238BDF8),
        textPrimary: Colors.white,
        textMuted: Color(0xC4E0F2FE),
      );
    case 'extras':
      return const WrappedPalette(
        id: 'extras',
        name: 'Deep Telemetry',
        bgColors: [Color(0xFF090C24), Color(0xFF1A174A), Color(0xFF091B2C)],
        orb1: Color(0x586366F1),
        orb2: Color(0x5622D3EE),
        orb3: Color(0x42C084FC),
        accent: Color(0xFF22D3EE),
        accent2: Color(0xFFA78BFA),
        cardBg: Color(0x18FFFFFF),
        cardBorder: Color(0x30818CF8),
        textPrimary: Colors.white,
        textMuted: Color(0xC4E0E7FF),
      );
    case 'archetype':
      return kSharePalettes[3]; // Midnight Luxe
    case 'intro':
    case 'summary':
    default:
      return kSharePalettes[0]; // Neon Pulse
  }
}

const LinearGradient kInstagramGradient = LinearGradient(
  colors: [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);
