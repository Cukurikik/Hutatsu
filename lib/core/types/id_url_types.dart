/// Extension types for identifiers and URLs (round 25).
///
/// Every type here is a zero-cost wrapper over its representation
/// type (`String` or `int`): at runtime a value IS the raw
/// string/int, so Hive/JSON/SharedPreferences/platform-channel/
/// JS-bridge/deep-link payloads are byte-identical to before.
/// The wrapper only exists at compile time, where it stops an ID
/// or URL of one role (say a [SourceId]) from being passed where
/// another role (say a [ShowUrl]) is expected.
///
/// Because each type `implements` its representation type, a
/// wrapped value can be used anywhere the raw `String`/`int` was
/// accepted (interpolation, JSON encoding, map keys, channel
/// arguments) with no unwrap. Wrapping happens where a raw value
/// enters typed code: `SourceId(raw)`, or
/// `SourceId.fromNullable(rawOrNull)` for nullable values.
library;

extension type const AnidbId(String value) implements String {
  AnidbId operator +(String other) => AnidbId(value + other);
  static AnidbId? fromNullable(String? value) =>
      value == null ? null : AnidbId(value);
}

extension type const AnilistId(int value) implements int {
  AnilistId operator +(int other) => AnilistId(value + other);
  static AnilistId? fromNullable(int? value) =>
      value == null ? null : AnilistId(value);
}

extension type const AnilistStringId(String value) implements String {
  AnilistStringId operator +(String other) => AnilistStringId(value + other);
  static AnilistStringId? fromNullable(String? value) =>
      value == null ? null : AnilistStringId(value);
}

extension type const ApiUrl(String value) implements String {
  ApiUrl operator +(String other) => ApiUrl(value + other);
  static ApiUrl? fromNullable(String? value) =>
      value == null ? null : ApiUrl(value);
}

extension type const AppId(String value) implements String {
  AppId operator +(String other) => AppId(value + other);
  static AppId? fromNullable(String? value) =>
      value == null ? null : AppId(value);
}

extension type const AudioTrackId(String value) implements String {
  AudioTrackId operator +(String other) => AudioTrackId(value + other);
  static AudioTrackId? fromNullable(String? value) =>
      value == null ? null : AudioTrackId(value);
}

extension type const AuthUrl(String value) implements String {
  AuthUrl operator +(String other) => AuthUrl(value + other);
  static AuthUrl? fromNullable(String? value) =>
      value == null ? null : AuthUrl(value);
}

extension type const BannerId(String value) implements String {
  BannerId operator +(String other) => BannerId(value + other);
  static BannerId? fromNullable(String? value) =>
      value == null ? null : BannerId(value);
}

extension type const BaseUrl(String value) implements String {
  BaseUrl operator +(String other) => BaseUrl(value + other);
  static BaseUrl? fromNullable(String? value) =>
      value == null ? null : BaseUrl(value);
}

extension type const BucketId(String value) implements String {
  BucketId operator +(String other) => BucketId(value + other);
  static BucketId? fromNullable(String? value) =>
      value == null ? null : BucketId(value);
}

extension type const CallId(String value) implements String {
  CallId operator +(String other) => CallId(value + other);
  static CallId? fromNullable(String? value) =>
      value == null ? null : CallId(value);
}

extension type const CatalogId(String value) implements String {
  CatalogId operator +(String other) => CatalogId(value + other);
  static CatalogId? fromNullable(String? value) =>
      value == null ? null : CatalogId(value);
}

extension type const CategoryId(String value) implements String {
  CategoryId operator +(String other) => CategoryId(value + other);
  static CategoryId? fromNullable(String? value) =>
      value == null ? null : CategoryId(value);
}

extension type const ChannelId(String value) implements String {
  ChannelId operator +(String other) => ChannelId(value + other);
  static ChannelId? fromNullable(String? value) =>
      value == null ? null : ChannelId(value);
}

extension type const ChapterId(String value) implements String {
  ChapterId operator +(String other) => ChapterId(value + other);
  static ChapterId? fromNullable(String? value) =>
      value == null ? null : ChapterId(value);
}

extension type const ChapterUrl(String value) implements String {
  ChapterUrl operator +(String other) => ChapterUrl(value + other);
  static ChapterUrl? fromNullable(String? value) =>
      value == null ? null : ChapterUrl(value);
}

extension type const ClientId(String value) implements String {
  ClientId operator +(String other) => ClientId(value + other);
  static ClientId? fromNullable(String? value) =>
      value == null ? null : ClientId(value);
}

extension type const CloudflareUrl(String value) implements String {
  CloudflareUrl operator +(String other) => CloudflareUrl(value + other);
  static CloudflareUrl? fromNullable(String? value) =>
      value == null ? null : CloudflareUrl(value);
}

extension type const CollectionId(String value) implements String {
  CollectionId operator +(String other) => CollectionId(value + other);
  static CollectionId? fromNullable(String? value) =>
      value == null ? null : CollectionId(value);
}

extension type const DatabaseId(String value) implements String {
  DatabaseId operator +(String other) => DatabaseId(value + other);
  static DatabaseId? fromNullable(String? value) =>
      value == null ? null : DatabaseId(value);
}

extension type const DetailId(int value) implements int {
  DetailId operator +(int other) => DetailId(value + other);
  static DetailId? fromNullable(int? value) =>
      value == null ? null : DetailId(value);
}

extension type const DownloadUrl(String value) implements String {
  DownloadUrl operator +(String other) => DownloadUrl(value + other);
  static DownloadUrl? fromNullable(String? value) =>
      value == null ? null : DownloadUrl(value);
}

extension type const EdgeId(String value) implements String {
  EdgeId operator +(String other) => EdgeId(value + other);
  static EdgeId? fromNullable(String? value) =>
      value == null ? null : EdgeId(value);
}

extension type const EntityId(String value) implements String {
  EntityId operator +(String other) => EntityId(value + other);
  static EntityId? fromNullable(String? value) =>
      value == null ? null : EntityId(value);
}

extension type const EntityNumericId(int value) implements int {
  EntityNumericId operator +(int other) => EntityNumericId(value + other);
  static EntityNumericId? fromNullable(int? value) =>
      value == null ? null : EntityNumericId(value);
}

extension type const EpisodeId(String value) implements String {
  EpisodeId operator +(String other) => EpisodeId(value + other);
  static EpisodeId? fromNullable(String? value) =>
      value == null ? null : EpisodeId(value);
}

extension type const EpisodeUrl(String value) implements String {
  EpisodeUrl operator +(String other) => EpisodeUrl(value + other);
  static EpisodeUrl? fromNullable(String? value) =>
      value == null ? null : EpisodeUrl(value);
}

extension type const ExtractorId(String value) implements String {
  ExtractorId operator +(String other) => ExtractorId(value + other);
  static ExtractorId? fromNullable(String? value) =>
      value == null ? null : ExtractorId(value);
}

extension type const FileId(int value) implements int {
  FileId operator +(int other) => FileId(value + other);
  static FileId? fromNullable(int? value) =>
      value == null ? null : FileId(value);
}

extension type const GroupId(String value) implements String {
  GroupId operator +(String other) => GroupId(value + other);
  static GroupId? fromNullable(String? value) =>
      value == null ? null : GroupId(value);
}

extension type const HostId(String value) implements String {
  HostId operator +(String other) => HostId(value + other);
  static HostId? fromNullable(String? value) =>
      value == null ? null : HostId(value);
}

extension type const HostName(String value) implements String {
  HostName operator +(String other) => HostName(value + other);
  static HostName? fromNullable(String? value) =>
      value == null ? null : HostName(value);
}

extension type const ImageUrl(String value) implements String {
  ImageUrl operator +(String other) => ImageUrl(value + other);
  static ImageUrl? fromNullable(String? value) =>
      value == null ? null : ImageUrl(value);
}

extension type const ImdbId(String value) implements String {
  ImdbId operator +(String other) => ImdbId(value + other);
  static ImdbId? fromNullable(String? value) =>
      value == null ? null : ImdbId(value);
}

extension type const InstallationId(String value) implements String {
  InstallationId operator +(String other) => InstallationId(value + other);
  static InstallationId? fromNullable(String? value) =>
      value == null ? null : InstallationId(value);
}

extension type const ItemId(String value) implements String {
  ItemId operator +(String other) => ItemId(value + other);
  static ItemId? fromNullable(String? value) =>
      value == null ? null : ItemId(value);
}

extension type const KitsuId(String value) implements String {
  KitsuId operator +(String other) => KitsuId(value + other);
  static KitsuId? fromNullable(String? value) =>
      value == null ? null : KitsuId(value);
}

extension type const TapLayoutId(String value) implements String {
  TapLayoutId operator +(String other) => TapLayoutId(value + other);
  static TapLayoutId? fromNullable(String? value) =>
      value == null ? null : TapLayoutId(value);
}

extension type const MalId(int value) implements int {
  MalId operator +(int other) => MalId(value + other);
  static MalId? fromNullable(int? value) =>
      value == null ? null : MalId(value);
}

extension type const MalStringId(String value) implements String {
  MalStringId operator +(String other) => MalStringId(value + other);
  static MalStringId? fromNullable(String? value) =>
      value == null ? null : MalStringId(value);
}

extension type const ManifestId(String value) implements String {
  ManifestId operator +(String other) => ManifestId(value + other);
  static ManifestId? fromNullable(String? value) =>
      value == null ? null : ManifestId(value);
}

extension type const MediaId(int value) implements int {
  MediaId operator +(int other) => MediaId(value + other);
  static MediaId? fromNullable(int? value) =>
      value == null ? null : MediaId(value);
}

extension type const MediaUrl(String value) implements String {
  MediaUrl operator +(String other) => MediaUrl(value + other);
  static MediaUrl? fromNullable(String? value) =>
      value == null ? null : MediaUrl(value);
}

extension type const NotificationId(int value) implements int {
  NotificationId operator +(int other) => NotificationId(value + other);
  static NotificationId? fromNullable(int? value) =>
      value == null ? null : NotificationId(value);
}

extension type const PageUrl(String value) implements String {
  PageUrl operator +(String other) => PageUrl(value + other);
  static PageUrl? fromNullable(String? value) =>
      value == null ? null : PageUrl(value);
}

extension type const PlayerId(String value) implements String {
  PlayerId operator +(String other) => PlayerId(value + other);
  static PlayerId? fromNullable(String? value) =>
      value == null ? null : PlayerId(value);
}

extension type const PluginId(String value) implements String {
  PluginId operator +(String other) => PluginId(value + other);
  static PluginId? fromNullable(String? value) =>
      value == null ? null : PluginId(value);
}

extension type const ProfileId(String value) implements String {
  ProfileId operator +(String other) => ProfileId(value + other);
  static ProfileId? fromNullable(String? value) =>
      value == null ? null : ProfileId(value);
}

extension type const ProviderId(int value) implements int {
  ProviderId operator +(int other) => ProviderId(value + other);
  static ProviderId? fromNullable(int? value) =>
      value == null ? null : ProviderId(value);
}

extension type const ProxyUrl(String value) implements String {
  ProxyUrl operator +(String other) => ProxyUrl(value + other);
  static ProxyUrl? fromNullable(String? value) =>
      value == null ? null : ProxyUrl(value);
}

extension type const RepoUrl(String value) implements String {
  RepoUrl operator +(String other) => RepoUrl(value + other);
  static RepoUrl? fromNullable(String? value) =>
      value == null ? null : RepoUrl(value);
}

extension type const ResourceUri(String value) implements String {
  ResourceUri operator +(String other) => ResourceUri(value + other);
  static ResourceUri? fromNullable(String? value) =>
      value == null ? null : ResourceUri(value);
}

extension type const RowId(String value) implements String {
  RowId operator +(String other) => RowId(value + other);
  static RowId? fromNullable(String? value) =>
      value == null ? null : RowId(value);
}

extension type const SectionId(String value) implements String {
  SectionId operator +(String other) => SectionId(value + other);
  static SectionId? fromNullable(String? value) =>
      value == null ? null : SectionId(value);
}

extension type const SeriesId(int value) implements int {
  SeriesId operator +(int other) => SeriesId(value + other);
  static SeriesId? fromNullable(int? value) =>
      value == null ? null : SeriesId(value);
}

extension type const SessionId(int value) implements int {
  SessionId operator +(int other) => SessionId(value + other);
  static SessionId? fromNullable(int? value) =>
      value == null ? null : SessionId(value);
}

extension type const ShowId(String value) implements String {
  ShowId operator +(String other) => ShowId(value + other);
  static ShowId? fromNullable(String? value) =>
      value == null ? null : ShowId(value);
}

extension type const ShowUrl(String value) implements String {
  ShowUrl operator +(String other) => ShowUrl(value + other);
  static ShowUrl? fromNullable(String? value) =>
      value == null ? null : ShowUrl(value);
}

extension type const SlugId(String value) implements String {
  SlugId operator +(String other) => SlugId(value + other);
  static SlugId? fromNullable(String? value) =>
      value == null ? null : SlugId(value);
}

extension type const SourceId(String value) implements String {
  SourceId operator +(String other) => SourceId(value + other);
  static SourceId? fromNullable(String? value) =>
      value == null ? null : SourceId(value);
}

extension type const SourceNumericId(int value) implements int {
  SourceNumericId operator +(int other) => SourceNumericId(value + other);
  static SourceNumericId? fromNullable(int? value) =>
      value == null ? null : SourceNumericId(value);
}

extension type const SubtitleTrackId(String value) implements String {
  SubtitleTrackId operator +(String other) => SubtitleTrackId(value + other);
  static SubtitleTrackId? fromNullable(String? value) =>
      value == null ? null : SubtitleTrackId(value);
}

extension type const SubtitleUrl(String value) implements String {
  SubtitleUrl operator +(String other) => SubtitleUrl(value + other);
  static SubtitleUrl? fromNullable(String? value) =>
      value == null ? null : SubtitleUrl(value);
}

extension type const TabId(String value) implements String {
  TabId operator +(String other) => TabId(value + other);
  static TabId? fromNullable(String? value) =>
      value == null ? null : TabId(value);
}

extension type const TmdbId(int value) implements int {
  TmdbId operator +(int other) => TmdbId(value + other);
  static TmdbId? fromNullable(int? value) =>
      value == null ? null : TmdbId(value);
}

extension type const TmdbStringId(String value) implements String {
  TmdbStringId operator +(String other) => TmdbStringId(value + other);
  static TmdbStringId? fromNullable(String? value) =>
      value == null ? null : TmdbStringId(value);
}

extension type const TorrentId(String value) implements String {
  TorrentId operator +(String other) => TorrentId(value + other);
  static TorrentId? fromNullable(String? value) =>
      value == null ? null : TorrentId(value);
}

extension type const TrackId(String value) implements String {
  TrackId operator +(String other) => TrackId(value + other);
  static TrackId? fromNullable(String? value) =>
      value == null ? null : TrackId(value);
}

extension type const TrackerId(String value) implements String {
  TrackerId operator +(String other) => TrackerId(value + other);
  static TrackerId? fromNullable(String? value) =>
      value == null ? null : TrackerId(value);
}

extension type const TreeUri(String value) implements String {
  TreeUri operator +(String other) => TreeUri(value + other);
  static TreeUri? fromNullable(String? value) =>
      value == null ? null : TreeUri(value);
}

extension type const TvdbId(String value) implements String {
  TvdbId operator +(String other) => TvdbId(value + other);
  static TvdbId? fromNullable(String? value) =>
      value == null ? null : TvdbId(value);
}

extension type const UserId(String value) implements String {
  UserId operator +(String other) => UserId(value + other);
  static UserId? fromNullable(String? value) =>
      value == null ? null : UserId(value);
}

extension type const UuidId(String value) implements String {
  UuidId operator +(String other) => UuidId(value + other);
  static UuidId? fromNullable(String? value) =>
      value == null ? null : UuidId(value);
}

extension type const VideoId(String value) implements String {
  VideoId operator +(String other) => VideoId(value + other);
  static VideoId? fromNullable(String? value) =>
      value == null ? null : VideoId(value);
}

extension type const ViewId(int value) implements int {
  ViewId operator +(int other) => ViewId(value + other);
  static ViewId? fromNullable(int? value) =>
      value == null ? null : ViewId(value);
}

extension type const VoiceId(String value) implements String {
  VoiceId operator +(String other) => VoiceId(value + other);
  static VoiceId? fromNullable(String? value) =>
      value == null ? null : VoiceId(value);
}

extension type const WebUrl(String value) implements String {
  WebUrl operator +(String other) => WebUrl(value + other);
  static WebUrl? fromNullable(String? value) =>
      value == null ? null : WebUrl(value);
}

extension type const YoutubeId(String value) implements String {
  YoutubeId operator +(String other) => YoutubeId(value + other);
  static YoutubeId? fromNullable(String? value) =>
      value == null ? null : YoutubeId(value);
}
extension type const ProviderStringId(String value) implements String {
  ProviderStringId operator +(String other) => ProviderStringId(value + other);
  static ProviderStringId? fromNullable(String? value) =>
      value == null ? null : ProviderStringId(value);
}
extension type const WatchUrl(String value) implements String {
  WatchUrl operator +(String other) => WatchUrl(value + other);
  static WatchUrl? fromNullable(String? value) =>
      value == null ? null : WatchUrl(value);
}
extension type const StremioMediaId(String value) implements String {
  StremioMediaId operator +(String other) => StremioMediaId(value + other);
  static StremioMediaId? fromNullable(String? value) =>
      value == null ? null : StremioMediaId(value);
}
extension type const StremioEpisodeId(String value) implements String {
  StremioEpisodeId operator +(String other) => StremioEpisodeId(value + other);
  static StremioEpisodeId? fromNullable(String? value) =>
      value == null ? null : StremioEpisodeId(value);
}
extension type const TmdbGenreId(int value) implements int {
  TmdbGenreId operator +(int other) => TmdbGenreId(value + other);
  static TmdbGenreId? fromNullable(int? value) =>
      value == null ? null : TmdbGenreId(value);
}
extension type const SourceWebUrl(String value) implements String {
  SourceWebUrl operator +(String other) => SourceWebUrl(value + other);
  static SourceWebUrl? fromNullable(String? value) =>
      value == null ? null : SourceWebUrl(value);
}
