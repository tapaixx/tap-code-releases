// 團隊成員固定顏色純函式測試。
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:tap_code/logic/member_color.dart';

void main() {
  group('memberPalette 與 memberColorAt', () {
    test('淺色與深色各固定 8 色且順序與規格逐一相符', () {
      expect(memberPaletteLight, const [
        Color(0xFF257DE0),
        Color(0xFFEE7FAC),
        Color(0xFF6A4CE2),
        Color(0xFF00A585),
        Color(0xFFE0641F),
        Color(0xFFA6409A),
        Color(0xFF4D8A00),
        Color(0xFF0089AD),
      ]);
      expect(memberPaletteDark, const [
        Color(0xFF338CED),
        Color(0xFFE8619B),
        Color(0xFF9887EF),
        Color(0xFF00A888),
        Color(0xFFE76624),
        Color(0xFFB659AB),
        Color(0xFF6AA322),
        Color(0xFF0F9DC4),
      ]);
      for (var i = 0; i < memberColorCount; i++) {
        expect(memberColorAt(i, dark: false), memberPaletteLight[i]);
        expect(memberColorAt(i, dark: true), memberPaletteDark[i]);
      }
    });

    test('超出範圍或負數色號以模 8 安全回繞', () {
      expect(normalizeMemberColorIndex(8), 0);
      expect(normalizeMemberColorIndex(11), 3);
      expect(normalizeMemberColorIndex(-1), 7);
      expect(memberColorAt(9, dark: false), memberPaletteLight[1]);
      expect(memberColorAt(-2, dark: true), memberPaletteDark[6]);
    });
  });

  group('memberColor 與舊版退回順序', () {
    const brand = Color(0xFFD97757);

    test('統籌固定使用品牌色，不佔用 8 色編號', () {
      expect(resolveMemberColorIndex(colorIndex: 2, isLeader: true, fallbackOrder: 1), isNull);
      expect(memberColor(colorIndex: 2, isLeader: true, dark: false, brandColor: brand), brand);
      expect(memberColor(isLeader: true, fallbackOrder: 4, dark: true, brandColor: brand), brand);
    });

    test('一般成員優先使用後端 colorIndex，缺失時依 fallbackOrder 取號', () {
      expect(memberColor(colorIndex: 5, fallbackOrder: 1, dark: false, brandColor: brand), memberPaletteLight[5]);
      expect(memberColor(colorIndex: null, fallbackOrder: 3, dark: true, brandColor: brand), memberPaletteDark[3]);
      expect(memberColor(colorIndex: null, fallbackOrder: null, dark: false, brandColor: brand), memberPaletteLight[0]);
    });

    test('memberColorIndicesOf 排除統籌、保留既有 colorIndex，舊版依非統籌順序取號', () {
      final legacy = [
        (id: 'lead', leader: true, color: null),
        (id: 'm1', leader: false, color: null),
        (id: 'm2', leader: false, color: null),
        (id: 'acting', leader: true, color: null),
        (id: 'm3', leader: false, color: null),
      ];
      expect(
        memberColorIndicesOf(legacy, idOf: (m) => m.id, isLeaderOf: (m) => m.leader, colorIndexOf: (m) => m.color),
        {'m1': 0, 'm2': 1, 'm3': 2},
      );

      final modern = [
        (id: 'lead', leader: true, color: null),
        (id: 'm1', leader: false, color: 6),
        (id: 'm2', leader: false, color: 2),
      ];
      expect(
        memberColorIndicesOf(modern, idOf: (m) => m.id, isLeaderOf: (m) => m.leader, colorIndexOf: (m) => m.color),
        {'m1': 6, 'm2': 2},
      );
    });
  });

  group('背景混色公式', () {
    test('頭像底色為成員色 16%（深色 24%）混合表面色；時段底色為 22%（深色 32%）', () {
      const member = Color(0xFF257DE0);
      const surfaceLight = Color(0xFFFFFFFF);
      const surfaceDark = Color(0xFF141413);
      expect(
        memberAvatarBackground(member, surface: surfaceLight, dark: false),
        Color.lerp(surfaceLight, member, 0.16),
      );
      expect(memberAvatarBackground(member, surface: surfaceDark, dark: true), Color.lerp(surfaceDark, member, 0.24));
      expect(
        memberSegmentBackground(member, surface: surfaceLight, dark: false),
        Color.lerp(surfaceLight, member, 0.22),
      );
      expect(memberSegmentBackground(member, surface: surfaceDark, dark: true), Color.lerp(surfaceDark, member, 0.32));
    });
  });
}
