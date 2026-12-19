import '../../../core/home_feed_data.dart';

/// The Home comment wall is fixed copy: these four never change.
const staticReaderComments =
    <({String name, String comment, String avatar, String time})>[
      (
        name: 'Саруул',
        comment: 'Зураглал нь үнэхээр гоё, дараагийн бүлгийг тэсэн ядан хүлээж байна!',
        avatar: 'assets/images/comments/saruul.jpg',
        time: '1 өдрийн өмнө',
      ),
      (
        name: 'Номин',
        comment: 'Дүрүүдийн харилцаа маш сонирхолтой өрнөж байна.',
        avatar: 'assets/images/comments/nomin.jpg',
        time: '6 цагийн өмнө',
      ),
      (
        name: 'Ану',
        comment: 'Энэ хэсгийн төгсгөл намайг бүр гайхшрууллаа.',
        avatar: 'assets/images/comments/anu.jpg',
        time: '2 өдрийн өмнө',
      ),
      (
        name: 'Мишээл',
        comment: 'Орой уншиж эхлээд зогсож чадсангүй, үнэхээр гоё манга байна.',
        avatar: 'assets/images/comments/saruul.jpg',
        time: '3 өдрийн өмнө',
      ),
    ];

typedef StaticNoteTitle = ({String id, String title, String? cover});

/// Each fixed comment sits on a title from [titles], in order, so the cards
/// show real covers. With no titles yet, the comments still show.
List<ReaderNote> staticReaderNotes(List<StaticNoteTitle> titles) => [
  for (final (index, note) in staticReaderComments.indexed)
    ReaderNote(
      id: 'home-note-${index + 1}',
      userId: 'reader-${index + 1}',
      displayName: note.name,
      comment: note.comment,
      mangaId: titles.isEmpty ? '' : titles[index % titles.length].id,
      mangaTitle: titles.isEmpty ? '' : titles[index % titles.length].title,
      mangaCoverAssetPath: titles.isEmpty
          ? null
          : titles[index % titles.length].cover,
      avatarAssetPath: note.avatar,
      publishedTimeLabel: note.time,
    ),
];
