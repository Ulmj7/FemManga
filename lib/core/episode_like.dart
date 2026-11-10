class EpisodeLike {
  const EpisodeLike({
    required this.episodeId,
    required this.seriesId,
    required this.liked,
    required this.likeCount,
  });
  final String episodeId, seriesId;
  final bool liked;
  final int likeCount;
}
