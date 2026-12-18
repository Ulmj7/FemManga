import '../domain/ranking.dart';

/// Mock ranking lists per period. Entries reference shipped catalog ids so
/// ranking taps resolve to real detail pages. Orders differ per period to
/// preserve the backend-facing period contract. Home currently renders the
/// first five weekly entries in the Figma top-five strip.
class MockRanking {
  const MockRanking._();

  static const _moonlit = 'assets/images/cover_moonlit_heir.png';
  static const _exiled = 'assets/images/cover_exiled_queen.png';
  static const _spring = 'assets/images/cover_spring_letter.png';
  static const _crown = 'assets/images/cover_golden_crown.png';
  static const _weeklyOne = 'assets/images/weekly_top/manga7.webp';
  static const _weeklyTwo = 'assets/images/weekly_top/manga5.webp';
  static const _weeklyThree = 'assets/images/weekly_top/manga4.webp';
  static const _weeklyFour = 'assets/images/weekly_top/manga3.webp';
  static const _weeklyFive = 'assets/images/weekly_top/manga2.webp';

  static const week = <RankingEntry>[
    RankingEntry(
      id: 'why-is-no-one-on-my-side',
      title: 'Яагаад хэн ч миний талд байдаггүй юм бэ?',
      coverPath: _weeklyOne,
    ),
    RankingEntry(
      id: 'cloud-guardian',
      title: 'Нөхрөө хэрхэн өөрийн талд оруулах вэ?',
      coverPath: _weeklyTwo,
    ),
    RankingEntry(
      id: 'toxic-husband',
      title: 'Хорон нөхөр',
      coverPath: _weeklyThree,
    ),
    RankingEntry(
      id: 'golden-crown',
      title: 'Аав аа, би гэрлэхийг хүсэхгүй байна!',
      coverPath: _weeklyFour,
    ),
    RankingEntry(
      id: 'the-broken-ring',
      title: 'Өвдэрхий бөгж: Энэ гэрлэлт бүтэлгүйтэх болно',
      coverPath: _weeklyFive,
    ),
    RankingEntry(
      id: 'time-whisper',
      title: 'Баяртай, Эрхи',
      coverPath: 'assets/images/manga_detail/time_whisper/background.png',
    ),
    RankingEntry(
      id: 'shadow-city',
      title: 'Сүүдрийн хотын домог',
      coverPath: _crown,
    ),
    RankingEntry(
      id: 'starlit-promise',
      title: 'Оддын дундах амлалт',
      coverPath: _spring,
    ),
    RankingEntry(
      id: 'azure-dragon',
      title: 'Хөх лууны тангараг',
      coverPath: _crown,
    ),
    RankingEntry(
      id: 'lovely-neighbor',
      title: 'Хөөрхөн хөрш',
      coverPath: _spring,
    ),
  ];

  static const month = <RankingEntry>[
    RankingEntry(
      id: 'exiled-queen',
      title: 'Мартагдсан хээр тал',
      coverPath: 'assets/images/home/manga-cover-1.webp',
    ),
    RankingEntry(
      id: 'azure-dragon',
      title: 'Хөх лууны тангараг',
      coverPath: _crown,
    ),
    RankingEntry(
      id: 'moonlit-heir',
      title: 'Гүнтний хүүхэд хэрэгтэй',
      coverPath: 'assets/images/home/manga-cover-2.webp',
    ),
    RankingEntry(
      id: 'time-whisper',
      title: 'Баяртай, Эрхи',
      coverPath: 'assets/images/manga_detail/time_whisper/background.png',
    ),
    RankingEntry(
      id: 'golden-crown',
      title: 'Аав аа, би гэрлэхийг хүсэхгүй байна!',
      coverPath: _weeklyFour,
    ),
    RankingEntry(
      id: 'royal-chef',
      title: 'Хааны ордны тогооч',
      coverPath: _exiled,
    ),
    RankingEntry(
      id: 'spring-letter',
      title: 'Нууц хэт таатай',
      coverPath: 'assets/images/home/manga-cover-5.webp',
    ),
    RankingEntry(
      id: 'silver-song',
      title: 'Мөнгөн сарны дууль',
      coverPath: _moonlit,
    ),
    RankingEntry(
      id: 'cloud-guardian',
      title: 'Нөхрөө хэрхэн өөрийн талд оруулах вэ?',
      coverPath: _weeklyTwo,
    ),
    RankingEntry(
      id: 'shadow-city',
      title: 'Сүүдрийн хотын домог',
      coverPath: _crown,
    ),
  ];

  static const all = <RankingEntry>[
    RankingEntry(
      id: 'azure-dragon',
      title: 'Хөх лууны тангараг',
      coverPath: _crown,
    ),
    RankingEntry(
      id: 'moonlit-heir',
      title: 'Гүнтний хүүхэд хэрэгтэй',
      coverPath: 'assets/images/home/manga-cover-2.webp',
    ),
    RankingEntry(
      id: 'exiled-queen',
      title: 'Мартагдсан хээр тал',
      coverPath: 'assets/images/home/manga-cover-1.webp',
    ),
    RankingEntry(
      id: 'starlit-promise',
      title: 'Оддын дундах амлалт',
      coverPath: _spring,
    ),
    RankingEntry(
      id: 'golden-crown',
      title: 'Аав аа, би гэрлэхийг хүсэхгүй байна!',
      coverPath: _weeklyFour,
    ),
    RankingEntry(
      id: 'time-whisper',
      title: 'Баяртай, Эрхи',
      coverPath: 'assets/images/manga_detail/time_whisper/background.png',
    ),
    RankingEntry(
      id: 'spring-letter',
      title: 'Нууц хэт таатай',
      coverPath: 'assets/images/home/manga-cover-5.webp',
    ),
    RankingEntry(
      id: 'royal-chef',
      title: 'Хааны ордны тогооч',
      coverPath: _exiled,
    ),
    RankingEntry(
      id: 'silver-song',
      title: 'Мөнгөн сарны дууль',
      coverPath: _moonlit,
    ),
    RankingEntry(
      id: 'cloud-guardian',
      title: 'Нөхрөө хэрхэн өөрийн талд оруулах вэ?',
      coverPath: _weeklyTwo,
    ),
  ];

  static const entries = <RankingPeriod, List<RankingEntry>>{
    RankingPeriod.week: week,
    RankingPeriod.month: month,
    RankingPeriod.all: all,
  };
}
