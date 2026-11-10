/// A profile is a frame: an ordered list of sections, each one a
/// self-contained feature (identity header, message button, later shelf,
/// activity…). Every user can have their own frame — the backend sends it as
/// JSON, the user can rearrange it — and the app renders the sections it
/// knows, skipping the rest.
///
/// Not to be confused with [ProfileCosmeticType.profileFrame], the decorative
/// border cosmetic.
class ProfileFrame {
  const ProfileFrame(this.sections);

  /// Today's profile layout; every user starts with it.
  static const standard = ProfileFrame([
    ProfileFrameSection(ProfileFrameSection.header),
    ProfileFrameSection(ProfileFrameSection.message),
  ]);

  final List<ProfileFrameSection> sections;

  Map<String, Object?> toJson() => {
    'sections': [for (final section in sections) section.toJson()],
  };

  /// Malformed entries are dropped rather than failing the whole profile.
  factory ProfileFrame.fromJson(Map<String, Object?> json) => ProfileFrame([
    if (json['sections'] case final List sections)
      for (final item in sections)
        if (item case {'type': final String type})
          ProfileFrameSection(
            type,
            settings: switch (item['settings']) {
              final Map settings => Map<String, Object?>.from(settings),
              _ => const {},
            },
          ),
  ]);
}

class ProfileFrameSection {
  const ProfileFrameSection(this.type, {this.settings = const {}});

  static const header = 'header';
  static const message = 'message';

  /// Which section builder renders it; unknown types are skipped.
  final String type;

  /// The section's own options, passed to its builder untouched.
  final Map<String, Object?> settings;

  Map<String, Object?> toJson() => {
    'type': type,
    if (settings.isNotEmpty) 'settings': settings,
  };
}
