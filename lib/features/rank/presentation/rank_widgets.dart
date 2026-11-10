import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../domain/rank_user.dart';
import '../../../core/media/cover_image_provider.dart';
import 'rank_style.dart';

class RankBackdrop extends StatelessWidget {
  const RankBackdrop({super.key, required this.child, this.hasPodium = true});

  final Widget child;
  final bool hasPodium;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _RankBackdropPainter(hasPodium), child: child);
}

class _RankBackdropPainter extends CustomPainter {
  const _RankBackdropPainter(this.hasPodium);

  final bool hasPodium;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF10141B), Color(0xFF161B23), RankStyle.background],
          stops: [0, .38, 1],
        ).createShader(bounds),
    );
    void glow(Offset center, double radius, Color color, double blur) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = color
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur),
      );
    }

    glow(
      Offset(size.width / 2, 224),
      144,
      RankStyle.gold.withValues(alpha: .10),
      120,
    );
    glow(
      Offset(-size.width * .12 + 160, size.height * .30 + 160),
      160,
      const Color(0xFF00BCFF).withValues(alpha: .05),
      150,
    );
    glow(
      Offset(size.width * 1.14 - 192, size.height * .46 + 192),
      192,
      const Color(0xFFBB4D00).withValues(alpha: .10),
      160,
    );
    if (hasPodium) {
      glow(
        Offset(size.width / 2, 224),
        120,
        RankStyle.gold.withValues(alpha: .12),
        120,
      );
    }
    final bottom = Rect.fromLTWH(0, size.height - 288, size.width, 288);
    canvas.drawRect(
      bottom,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x0005080C), Color(0x7A05080C)],
        ).createShader(bottom),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RankBackdropPainter oldDelegate) =>
      oldDelegate.hasPodium != hasPodium;
}

class RankAvatar extends StatelessWidget {
  const RankAvatar({
    super.key,
    required this.user,
    required this.size,
    required this.borderColor,
    this.borderWidth = 2,
    this.innerPadding = 0,
    this.glow = false,
  });

  final RankUser user;
  final double size;
  final Color borderColor;
  final double borderWidth;
  final double innerPadding;
  final bool glow;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(innerPadding),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF1D293D),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: glow
          ? [
              BoxShadow(
                color: borderColor.withValues(alpha: .20),
                blurRadius: 30,
              ),
            ]
          : null,
    ),
    child: ClipOval(
      child: Image(
        image: coverImageProvider(user.avatarAsset),
        fit: BoxFit.cover,
        alignment: Alignment.center,
        errorBuilder: (_, _, _) => ColoredBox(
          color: const Color(0xFF1D293D),
          child: Center(
            child: Text(
              user.name.characters.take(2).toString().toUpperCase(),
              style: RankStyle.type(size * .26, color: Colors.white),
            ),
          ),
        ),
      ),
    ),
  );
}

class RankPointsIcon extends StatelessWidget {
  const RankPointsIcon({super.key, required this.size, required this.glow});

  final double size;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ExcludeSemantics(
      child: AnimatedBuilder(
        animation: glow,
        child: SvgPicture.asset(
          'assets/icons/reader/rank-points.svg',
          width: size,
          height: size,
        ),
        builder: (_, child) =>
            CustomPaint(painter: _PointsGlow(glow.value), child: child),
      ),
    ),
  );
}

class _PointsGlow extends CustomPainter {
  const _PointsGlow(this.amount);
  final double amount;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final path = Path()
      ..moveTo(12, 2.75)
      ..lineTo(14.564, 7.947)
      ..lineTo(20.3, 8.781)
      ..lineTo(16.15, 12.826)
      ..lineTo(17.129, 18.539)
      ..lineTo(12, 15.842)
      ..lineTo(6.871, 18.54)
      ..lineTo(7.85, 12.827)
      ..lineTo(3.7, 8.781)
      ..lineTo(9.436, 7.947)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = RankStyle.gold.withValues(alpha: .3 + .3 * amount)
        ..maskFilter = ui.MaskFilter.blur(
          ui.BlurStyle.normal,
          (2 + 6 * amount) * 24 / size.width,
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PointsGlow oldDelegate) => oldDelegate.amount != amount;
}

class RankPodium extends StatelessWidget {
  const RankPodium({super.key, required this.users, required this.glow});

  final List<RankUser> users;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 48, bottom: 56),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final wide = MediaQuery.sizeOf(context).width >= 768;
        final gap = wide ? 16.0 : 8.0;
        final slot = (constraints.maxWidth - gap * 2) / 3;
        final slots = [
          for (var rank = 1; rank <= 3; rank++)
            users.where((u) => u.rank == rank).firstOrNull,
        ];
        Widget place(int index) {
          final user = slots[index];
          if (user == null) return const SizedBox.shrink();
          final first = index == 0;
          return SizedBox(
            width: slot.clamp(0, first ? 140.0 : 120.0).toDouble(),
            child: Transform.translate(
              offset: Offset(0, first ? -24 : 0),
              child: _PodiumUser(
                user: user,
                place: index + 1,
                wide: wide,
                glow: glow,
              ),
            ),
          );
        }

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (slots[1] != null) ...[place(1), SizedBox(width: gap)],
            if (slots[0] != null) place(0),
            if (slots[2] != null) ...[SizedBox(width: gap), place(2)],
          ],
        );
      },
    ),
  );
}

class _PodiumUser extends StatelessWidget {
  const _PodiumUser({
    required this.user,
    required this.place,
    required this.wide,
    required this.glow,
  });

  final RankUser user;
  final int place;
  final bool wide;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) {
    final first = place == 1;
    final color = first
        ? RankStyle.gold
        : place == 2
        ? RankStyle.silver
        : RankStyle.bronze;
    final avatarSize = first ? (wide ? 112.0 : 80.0) : (wide ? 80.0 : 64.0);
    final badgeSize = first ? 32.0 : 24.0;
    return Semantics(
      label: '$place-р байр, ${user.name}, ${user.displayedPoints} оноо',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              RankAvatar(
                user: user,
                size: avatarSize,
                borderColor: color,
                borderWidth: first ? 4 : 3,
                innerPadding: first ? 4 : 2,
                glow: first,
              ),
              Positioned(
                top: -badgeSize / 2,
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1A1C23),
                    border: Border.all(color: color, width: 2),
                    boxShadow: first
                        ? [
                            BoxShadow(
                              color: RankStyle.gold.withValues(alpha: .5),
                              blurRadius: 15,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    '#$place',
                    style: RankStyle.type(
                      first ? 12 : 10,
                      weight: FontWeight.w900,
                      color: color,
                      height: 4 / 3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: first ? .42 : .28),
                  offset: Offset(0, first ? 18 : 12),
                  blurRadius: first ? 40 : 30,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(first ? 16 : 12),
                  decoration: BoxDecoration(
                    color: first ? null : const Color(0xD9171B24),
                    gradient: first
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xF51B1F28), Color(0xF512161E)],
                          )
                        : null,
                    border: Border.all(
                      color: first
                          ? RankStyle.gold.withValues(alpha: .3)
                          : Colors.white.withValues(alpha: .08),
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: RankStyle.type(
                          first ? 16 : 14,
                          weight: FontWeight.w900,
                          color: first ? RankStyle.gold : RankStyle.text,
                          height: first ? 1.5 : 10 / 7,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RankPointsIcon(size: first ? 18 : 14, glow: glow),
                            const SizedBox(width: 4),
                            Text(
                              '${user.displayedPoints}',
                              style: RankStyle.type(
                                first ? 14 : 12,
                                color: RankStyle.points,
                                height: first ? 10 / 7 : 4 / 3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RankTableHeader extends StatelessWidget {
  const RankTableHeader({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Эрэмбэ',
          style: RankStyle.type(
            12,
            weight: FontWeight.w700,
            color: RankStyle.label,
            height: 1.5,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Оноо',
              style: RankStyle.type(
                12,
                weight: FontWeight.w700,
                color: RankStyle.label,
                height: 1.5,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              width: 12,
              height: 12,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: RankStyle.label),
              ),
              child: Text(
                '?',
                style: RankStyle.type(
                  8,
                  color: RankStyle.label,
                  weight: FontWeight.w900,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class RankUserRow extends StatelessWidget {
  const RankUserRow({super.key, required this.user, required this.glow});

  final RankUser user;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${user.rank}-р байр, ${user.name}, ${user.displayedPoints} оноо',
    excludeSemantics: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            offset: Offset(0, 14),
            blurRadius: 28,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xD1151922),
              border: Border.all(color: Colors.white.withValues(alpha: .06)),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        (user.rank ?? 0).toString().padLeft(2, '0'),
                        style: RankStyle.type(
                          14,
                          weight: FontWeight.w900,
                          color: RankStyle.silver,
                          height: 10 / 7,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 6,
                        height: 2,
                        decoration: BoxDecoration(
                          color: RankStyle.levelColor(user.level)
                              .withValues(alpha: .4),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                RankAvatar(
                  user: user,
                  size: 44,
                  borderColor: const Color(0xFF1F222D),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RankStyle.type(15, height: 1.5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RankPointsIcon(size: 16, glow: glow),
                      const SizedBox(width: 6),
                      Text(
                        '${user.displayedPoints}',
                        style: RankStyle.type(
                          15,
                          weight: FontWeight.w900,
                          color: RankStyle.points,
                          height: 1.5,
                          monospace: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class RankOwnCard extends StatelessWidget {
  const RankOwnCard({super.key, required this.user, required this.glow});

  final RankUser user;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x000F141B), Color(0xF00F141B), RankStyle.background],
        stops: [0, .5, 1],
      ),
    ),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 672),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [
              BoxShadow(
                color: Color(0x6B000000),
                offset: Offset(0, -14),
                blurRadius: 40,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xF7181C24), Color(0xF710141B)],
                  ),
                  border: Border.all(
                    color: RankStyle.gold.withValues(alpha: .18),
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        RankAvatar(
                          user: user,
                          size: 48,
                          borderColor: user.id.isEmpty
                              ? RankStyle.muted
                              : RankStyle.levelColor(user.level),
                          glow: user.level >= 30,
                        ),
                        Positioned(
                          top: -4,
                          right: -4,
                          child: RankPointsIcon(size: 16, glow: glow),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rank',
                            style: RankStyle.type(
                              12,
                              weight: FontWeight.w700,
                              color: RankStyle.muted,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            user.rank == null ? 'Unranked' : '#${user.rank}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RankStyle.type(
                              20,
                              weight: FontWeight.w900,
                              color: Colors.white,
                              height: 1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Points',
                          style: RankStyle.type(
                            12,
                            weight: FontWeight.w700,
                            color: RankStyle.muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RankPointsIcon(size: 20, glow: glow),
                            const SizedBox(width: 6),
                            Text(
                              '${user.displayedPoints}',
                              style: RankStyle.type(
                                20,
                                weight: FontWeight.w900,
                                color: RankStyle.points,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
